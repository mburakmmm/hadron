const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const value_mod = @import("../interp/value.zig");
const cfg_mod = @import("cfg.zig");
const use_def_mod = @import("use_def.zig");
const effects_mod = @import("effects.zig");
const gvn_mod = @import("gvn.zig");
const analysis_mod = @import("analysis_manager.zig");
const budget_mod = @import("budget.zig");

pub const NaturalLoop = struct {
    header: ids.BlockId,
    preheader: ?ids.BlockId,
    latches: []ids.BlockId,
    body_blocks: []ids.BlockId, // sorted in deterministic RPO order (includes header)
    nesting_depth: u32,
};

/// Natural loop forest built from dominating backedges.
/// Immediately falls back (`skipped_irreducible = true`) on irreducible CFGs.
pub const LoopInfo = struct {
    loops: []NaturalLoop,
    skipped_irreducible: bool,

    pub fn deinit(self: *LoopInfo, allocator: std.mem.Allocator) void {
        for (self.loops) |lp| {
            allocator.free(lp.latches);
            allocator.free(lp.body_blocks);
        }
        allocator.free(self.loops);
    }

    pub fn compute(
        allocator: std.mem.Allocator,
        func: *const module_mod.Function,
        cfg: *const cfg_mod.CfgAnalysis,
    ) error{OutOfMemory}!LoopInfo {
        if (cfg.is_irreducible or !cfg.has_cycle) {
            return .{
                .loops = try allocator.alloc(NaturalLoop, 0),
                .skipped_irreducible = cfg.is_irreducible,
            };
        }

        const num_blocks = cfg.num_blocks;
        const invalid_u32 = std.math.maxInt(u32);

        // Group dominating backedges `latch -> header` by header block.
        const hdr_latches = try allocator.alloc(std.ArrayList(u32), num_blocks);
        defer {
            for (hdr_latches) |*l| l.deinit(allocator);
            allocator.free(hdr_latches);
        }
        for (hdr_latches) |*l| l.* = .empty;

        var hdr_order: std.ArrayList(u32) = .empty;
        defer hdr_order.deinit(allocator);

        for (cfg.rpo) |b_idx| {
            const bid: ids.BlockId = @fromBackingInt(b_idx);
            for (cfg.succs(bid)) |succ| {
                const succ_bid: ids.BlockId = @fromBackingInt(succ);
                if (cfg.dominates(succ_bid, bid)) {
                    if (hdr_latches[succ].items.len == 0) {
                        try hdr_order.append(allocator, succ);
                    }
                    var dup = false;
                    for (hdr_latches[succ].items) |prev| {
                        if (prev == b_idx) {
                            dup = true;
                            break;
                        }
                    }
                    if (!dup) try hdr_latches[succ].append(allocator, b_idx);
                }
            }
        }

        if (hdr_order.items.len == 0) {
            return .{
                .loops = try allocator.alloc(NaturalLoop, 0),
                .skipped_irreducible = false,
            };
        }

        const in_loop = try allocator.alloc(bool, num_blocks);
        defer allocator.free(in_loop);
        var queue: std.ArrayList(u32) = .empty;
        defer queue.deinit(allocator);

        var loops_list: std.ArrayList(NaturalLoop) = .empty;
        errdefer {
            for (loops_list.items) |lp| {
                allocator.free(lp.latches);
                allocator.free(lp.body_blocks);
            }
            loops_list.deinit(allocator);
        }

        for (hdr_order.items) |h_idx| {
            const h_bid: ids.BlockId = @fromBackingInt(h_idx);
            @memset(in_loop, false);
            queue.clearRetainingCapacity();

            in_loop[h_idx] = true;
            for (hdr_latches[h_idx].items) |latch| {
                if (!in_loop[latch]) {
                    in_loop[latch] = true;
                    try queue.append(allocator, latch);
                }
            }

            var q_head: usize = 0;
            while (q_head < queue.items.len) : (q_head += 1) {
                const cur = queue.items[q_head];
                for (cfg.preds(@fromBackingInt(cur))) |pred| {
                    if (!cfg.reachable[pred]) continue;
                    if (!in_loop[pred]) {
                        in_loop[pred] = true;
                        try queue.append(allocator, pred);
                    }
                }
            }

            var body_buf: std.ArrayList(ids.BlockId) = .empty;
            errdefer body_buf.deinit(allocator);
            for (cfg.rpo) |b_idx| {
                if (in_loop[b_idx]) {
                    const blk = &func.blocks.items[b_idx];
                    if (blk.alive) try body_buf.append(allocator, @fromBackingInt(b_idx));
                }
            }

            const latch_buf = try allocator.alloc(ids.BlockId, hdr_latches[h_idx].items.len);
            errdefer allocator.free(latch_buf);
            for (hdr_latches[h_idx].items, 0..) |li, k| {
                latch_buf[k] = @fromBackingInt(li);
            }

            // Dedicated preheader exists iff header has a unique reachable outside predecessor
            // whose sole successor is header.
            var pre_idx: u32 = invalid_u32;
            var outside_count: u32 = 0;
            for (cfg.preds(h_bid)) |pred| {
                if (!cfg.reachable[pred] or in_loop[pred]) continue;
                outside_count += 1;
                if (outside_count == 1) {
                    pre_idx = pred;
                } else {
                    pre_idx = invalid_u32;
                    break;
                }
            }
            const preheader: ?ids.BlockId = if (outside_count == 1 and pre_idx != invalid_u32 and cfg.succs(@fromBackingInt(pre_idx)).len == 1)
                @fromBackingInt(pre_idx)
            else
                null;

            try loops_list.append(allocator, .{
                .header = h_bid,
                .preheader = preheader,
                .latches = latch_buf,
                .body_blocks = try body_buf.toOwnedSlice(allocator),
                .nesting_depth = 1,
            });
        }

        // Compute nesting depth by body containment.
        for (loops_list.items, 0..) |*lp, i| {
            var depth: u32 = 1;
            for (loops_list.items, 0..) |other, j| {
                if (i == j) continue;
                for (other.body_blocks) |ob| {
                    if (ids.BlockId.eql(ob, lp.header)) {
                        depth += 1;
                        break;
                    }
                }
            }
            lp.nesting_depth = depth;
        }

        // Sort innermost-first (descending nesting depth, then deterministic RPO header order).
        const Ctx = struct { rpo_index: []const u32 };
        std.mem.sort(NaturalLoop, loops_list.items, Ctx{ .rpo_index = cfg.rpo_index }, struct {
            fn lessThan(ctx: Ctx, a: NaturalLoop, b: NaturalLoop) bool {
                if (a.nesting_depth != b.nesting_depth) return a.nesting_depth > b.nesting_depth;
                return ctx.rpo_index[a.header.toIndex().?] < ctx.rpo_index[b.header.toIndex().?];
            }
        }.lessThan);

        return .{
            .loops = try loops_list.toOwnedSlice(allocator),
            .skipped_irreducible = false,
        };
    }
};

fn valueDefinedInLoop(func: *const module_mod.Function, val: ids.ValueId, in_loop: []const bool) bool {
    const vi = val.toIndex() orelse return true;
    const vd = func.values.items[vi];
    return switch (vd.def) {
        .func_param => false,
        .block_param => |bp| in_loop[bp.block.toIndex().?],
        .inst_result => |ir| blk: {
            const inst = func.insts.items[ir.inst.toIndex().?];
            if (!inst.alive) break :blk true;
            break :blk in_loop[inst.block.toIndex().?];
        },
    };
}

/// True when `iid` is a live, speculatable instruction whose operands are all defined outside the loop.
fn isHoistable(func: *const module_mod.Function, iid: ids.InstId, in_loop: []const bool) bool {
    const inst = func.insts.items[iid.toIndex().?];
    if (!inst.alive) return false;
    if (!effects_mod.classifyInst(func, iid).isSafeToSpeculate()) return false;
    if (func.instRichOperands(iid)) |rich| {
        for (rich) |op| {
            if (op == .value and valueDefinedInLoop(func, op.value, in_loop)) return false;
        }
    } else if (func.instOperands(iid)) |ops| {
        for (ops) |v| {
            if (valueDefinedInLoop(func, v, in_loop)) return false;
        }
    }
    return true;
}

fn loopHasHoistable(func: *const module_mod.Function, lp: NaturalLoop, in_loop: []const bool) bool {
    for (lp.body_blocks) |bb| {
        const blk = &func.blocks.items[bb.toIndex().?];
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            if (isHoistable(func, iid, in_loop)) return true;
        }
    }
    return false;
}

/// The unique predecessor of `lp.header` outside the loop, or null when there are several (or none).
pub fn uniqueOutsidePred(cfg: *const cfg_mod.CfgAnalysis, lp: NaturalLoop, in_loop: []const bool) ?ids.BlockId {
    var found: ?u32 = null;
    for (cfg.preds(lp.header)) |p| {
        if (in_loop[p]) continue;
        if (found != null and found.? != p) return null;
        found = p;
    }
    const p = found orelse return null;
    return @fromBackingInt(p);
}

/// M05P/P4.1 loop simplification: when the header's single outside predecessor ends in a two-way
/// branch, splits that edge with a new block holding only `jump header(args)` (the edge's
/// arguments move to it unchanged), so the loop gets a dedicated preheader. The block is laid
/// out right before the header, so it costs no branch when empty. Returns the new block, or null
/// when the shape does not apply (several outside predecessors, a `switch`, or a branch whose
/// two edges both enter the header). Mutates the CFG: callers must bump the revision and
/// recompute loop information before using block indices again.
pub fn insertPreheader(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func: *module_mod.Function,
    cfg: *const cfg_mod.CfgAnalysis,
    lp: NaturalLoop,
    in_loop: []const bool,
) module_mod.ModuleError!?ids.BlockId {
    const pred = uniqueOutsidePred(cfg, lp, in_loop) orelse return null;
    const pblk = func.blocks.items[pred.toIndex().?];
    if (!pblk.alive or pblk.insts.items.len == 0) return null;
    const term = pblk.insts.items[pblk.insts.items.len - 1];
    const extra = func.instExtra(term) orelse return null;
    if (extra != .branch) return null;
    const br = extra.branch;
    const then_hit = ids.BlockId.eql(br.then_edge.target, lp.header);
    const else_hit = ids.BlockId.eql(br.else_edge.target, lp.header);
    if (then_hit == else_hit) return null;
    const args = if (then_hit) br.then_edge.args else br.else_edge.args;

    const ph = try func.createBlock(allocator, mod.ctx.limits);
    const jump_iid = try func.appendRichInst(allocator, ph, opcodes.info(.jump).id, types.TypePool.void_id, &.{}, &.{}, &.{}, .{ .jump = .{ .target = lp.header, .args = args } }, func.inst_spans.items[term.toIndex().?], false, &mod.types, mod.ctx.limits);
    _ = jump_iid;
    var nb = br;
    if (then_hit) nb.then_edge = .{ .target = ph } else nb.else_edge = .{ .target = ph };
    func.inst_extras.items[term.toIndex().?] = .{ .branch = nb };

    // Lay the preheader out immediately before the header.
    const order = &func.block_order;
    _ = order.pop();
    for (order.items, 0..) |b, k| {
        if (ids.BlockId.eql(b, lp.header)) {
            try order.insert(allocator, k, ph);
            break;
        }
    } else try order.append(allocator, ph);
    return ph;
}

/// Loop simplification for loop transforms that need a dedicated preheader (the loop vectorizer):
/// applies `insertPreheader` to every natural loop of `func_id` that lacks one. Returns the number
/// of preheaders inserted; bumps the module revision when it is not zero.
pub fn insertAllPreheaders(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func_id: ids.FuncId,
) module_mod.ModuleError!u32 {
    const f_idx = func_id.toIndex() orelse return error.InvalidFunction;
    const func = &mod.functions.items[f_idx];
    if (func.is_declaration) return 0;
    var cfg = try cfg_mod.CfgAnalysis.compute(allocator, func);
    defer cfg.deinit(allocator);
    var li = try LoopInfo.compute(allocator, func, &cfg);
    defer li.deinit(allocator);
    return insertMissingPreheaders(allocator, mod, func, &cfg, &li);
}

/// `insertAllPreheaders` on already computed (and current) CFG and loop information, which the
/// caller must recompute when the result is not zero.
pub fn insertMissingPreheaders(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func: *module_mod.Function,
    cfg: *const cfg_mod.CfgAnalysis,
    li: *const LoopInfo,
) module_mod.ModuleError!u32 {
    if (li.skipped_irreducible) return 0;
    var missing = false;
    for (li.loops) |lp| missing = missing or lp.preheader == null;
    if (!missing) return 0;
    const in_loop = try allocator.alloc(bool, cfg.num_blocks);
    defer allocator.free(in_loop);
    // Splitting the outside edge of one loop leaves every other header's predecessors intact,
    // so one snapshot serves all loops.
    var n: u32 = 0;
    for (li.loops) |lp| {
        if (lp.preheader != null) continue;
        @memset(in_loop, false);
        for (lp.body_blocks) |bb| in_loop[bb.toIndex().?] = true;
        if ((try insertPreheader(allocator, mod, func, cfg, lp, in_loop)) != null) n += 1;
    }
    if (n > 0) _ = mod.bumpRevision();
    return n;
}

/// P5.3: the value of a constant in `blk` that equals the constant `iid`. In the loop each use has
/// its own `const`, which costs nothing where it becomes an immediate; in front of the loop each one
/// would hold a register for the whole loop.
fn equalConstantIn(func: *const module_mod.Function, blk: *const module_mod.Block, iid: ids.InstId) ?ids.ValueId {
    if (opcodes.fromId(func.insts.items[iid.toIndex().?].opcode) != .const_op) return null;
    const v = func.instResults(iid).?[0];
    const insts = blk.insts.items;
    for (insts[insts.len -| 64..]) |other| {
        if (opcodes.fromId(func.insts.items[other.toIndex().?].opcode) != .const_op) continue;
        const o = func.instResults(other).?[0];
        if (gvn_mod.sameConstant(func, o, v)) return o;
    }
    return null;
}

/// Hoists pure, non-trapping, loop-invariant instructions from natural loop bodies into dedicated
/// preheaders, first creating a preheader (`insertPreheader`) for loops that have something to
/// hoist but no dedicated preheader. Skips irreducible CFGs safely without mutation.
pub fn runLicm(
    allocator: std.mem.Allocator,
    am: *analysis_mod.AnalysisManager,
    mod: *module_mod.Module,
    func_id: ids.FuncId,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) error{ InvalidFunction, OutOfMemory }!bool {
    const f_idx = func_id.toIndex() orelse return error.InvalidFunction;
    const func = &mod.functions.items[f_idx];
    if (func.is_declaration or budget.exhausted) return false;

    var cfg = try am.getCfg(mod, func_id);
    var li = try LoopInfo.compute(allocator, func, cfg);
    defer li.deinit(allocator);

    if (li.skipped_irreducible) {
        if (remarks) |rl| try rl.record(.{ .pass_id = "O1-LICM", .func = func_id, .kind = .missed, .reason = "irreducible CFG skipped safely" });
        return false;
    }
    if (li.loops.len == 0) return false;

    var in_loop = try allocator.alloc(bool, cfg.num_blocks);
    defer allocator.free(in_loop);

    var any_changed = false;

    // Loop simplification: dedicated preheaders where something would be hoisted. Splitting an
    // edge leaves every other loop's header predecessors intact, so all splits use one snapshot;
    // loop information is recomputed once afterwards.
    var created = false;
    for (li.loops) |lp| {
        if (lp.preheader != null or budget.exhausted) continue;
        @memset(in_loop, false);
        for (lp.body_blocks) |bb| in_loop[bb.toIndex().?] = true;
        if (!loopHasHoistable(func, lp, in_loop)) continue;
        if (!budget.consumeGrowth(1)) break;
        if ((insertPreheader(allocator, mod, func, cfg, lp, in_loop) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return error.InvalidFunction,
        }) != null) {
            created = true;
            if (remarks) |rl| try rl.record(.{ .pass_id = "O1-LICM", .func = func_id, .kind = .applied, .reason = "inserted loop preheader" });
        }
    }
    if (created) {
        any_changed = true;
        _ = mod.bumpRevision();
        cfg = try am.getCfg(mod, func_id);
        li.deinit(allocator);
        li = try LoopInfo.compute(allocator, func, cfg);
        allocator.free(in_loop);
        in_loop = try allocator.alloc(bool, cfg.num_blocks);
    }

    for (li.loops) |lp| {
        if (budget.exhausted) break;
        const preheader_bid = lp.preheader orelse continue;
        const pre_idx = preheader_bid.toIndex().?;
        const pre_blk = &func.blocks.items[pre_idx];
        if (!pre_blk.alive or pre_blk.insts.items.len == 0) continue;

        @memset(in_loop, false);
        for (lp.body_blocks) |bb| in_loop[bb.toIndex().?] = true;

        var loop_changed = true;
        while (loop_changed and !budget.exhausted) {
            loop_changed = false;
            for (lp.body_blocks) |bb| {
                if (budget.exhausted) break;
                const b_idx = bb.toIndex().?;
                const blk = &func.blocks.items[b_idx];
                if (!blk.alive) continue;

                var pos: usize = 0;
                while (pos < blk.insts.items.len) {
                    if (!budget.consumeVisit(1)) break;
                    const iid = blk.insts.items[pos];
                    if (!isHoistable(func, iid, in_loop)) {
                        pos += 1;
                        continue;
                    }
                    if (!budget.consumeRewrite(1)) break;

                    // Move `iid` immediately before `preheader`'s terminator.
                    _ = blk.insts.orderedRemove(pos);
                    if (equalConstantIn(func, pre_blk, iid)) |first| {
                        _ = use_def_mod.replaceAllUses(func, func.instResults(iid).?[0], first);
                        func.insts.items[iid.toIndex().?].alive = false;
                        loop_changed = true;
                        any_changed = true;
                        if (remarks) |rl| try rl.record(.{ .pass_id = "O1-LICM", .func = func_id, .kind = .applied, .reason = "merged equal constants of a loop" });
                        continue;
                    }
                    const term_pos = pre_blk.insts.items.len - 1;
                    try pre_blk.insts.insert(allocator, term_pos, iid);
                    func.insts.items[iid.toIndex().?].block = preheader_bid;

                    loop_changed = true;
                    any_changed = true;
                    if (remarks) |rl| try rl.record(.{ .pass_id = "O1-LICM", .func = func_id, .kind = .applied, .reason = "hoisted invariant instruction" });
                }
            }
        }
    }

    if (any_changed) am.bumpKeepingCfg(mod, func_id);
    return any_changed;
}

fn edgeArgsFromPredToHeader(
    func: *const module_mod.Function,
    pred_id: ids.BlockId,
    header_id: ids.BlockId,
) ?[]const module_mod.Operand {
    const blk = &func.blocks.items[pred_id.toIndex().?];
    if (!blk.alive or blk.insts.items.len == 0) return null;
    const term_id = blk.insts.items[blk.insts.items.len - 1];
    const extra = func.instExtra(term_id) orelse return null;
    switch (extra) {
        .jump => |e| if (ids.BlockId.eql(e.target, header_id)) {
            return e.args.slice(module_mod.Operand, func.edge_arg_pool.items);
        },
        .branch => |br| {
            const t_hit = ids.BlockId.eql(br.then_edge.target, header_id);
            const e_hit = ids.BlockId.eql(br.else_edge.target, header_id);
            if (t_hit and !e_hit) return br.then_edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);
            if (e_hit and !t_hit) return br.else_edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);
        },
        else => {},
    }
    return null;
}

fn operandsEquivalentForType(
    mod: *const module_mod.Module,
    target: target_mod.Target,
    a: module_mod.Operand,
    b: module_mod.Operand,
    ty_id: ids.TypeId,
) bool {
    switch (a) {
        .value => |va| return b == .value and ids.ValueId.eql(va, b.value),
        .literal => |la| {
            if (b != .literal) return false;
            const ra = value_mod.fromLiteralForTarget(la, ty_id, &mod.types, target.pointer_bits) catch return false;
            const rb = value_mod.fromLiteralForTarget(b.literal, ty_id, &mod.types, target.pointer_bits) catch return false;
            return value_mod.RuntimeValue.eqlBits(ra, rb);
        },
    }
}

const IvStep = struct {
    op: opcodes.Opcode,
    step_op: module_mod.Operand,
};

fn matchAffineStep(
    func: *const module_mod.Function,
    step_val: ids.ValueId,
    bp: ids.ValueId,
    in_loop: []const bool,
) ?IvStep {
    const vd = func.values.items[step_val.toIndex() orelse return null];
    if (vd.def != .inst_result) return null;
    const iid = vd.def.inst_result.inst;
    const inst = func.insts.items[iid.toIndex().?];
    if (!inst.alive or !in_loop[inst.block.toIndex().?]) return null;
    const hop = opcodes.fromId(inst.opcode) orelse return null;
    if (hop != .add and hop != .sub) return null;

    var scratch: [2]module_mod.Operand = undefined;
    const ops: []const module_mod.Operand = if (func.instRichOperands(iid)) |rich|
        rich
    else blk: {
        const v_ops = func.instOperands(iid) orelse return null;
        if (v_ops.len != 2) return null;
        scratch[0] = .{ .value = v_ops[0] };
        scratch[1] = .{ .value = v_ops[1] };
        break :blk &scratch;
    };
    if (ops.len != 2) return null;

    if (ops[0] == .value and ids.ValueId.eql(ops[0].value, bp)) {
        if (ops[1] == .value and valueDefinedInLoop(func, ops[1].value, in_loop)) return null;
        return .{ .op = hop, .step_op = ops[1] };
    }
    if (hop == .add and ops[1] == .value and ids.ValueId.eql(ops[1].value, bp)) {
        if (ops[0] == .value and valueDefinedInLoop(func, ops[0].value, in_loop)) return null;
        return .{ .op = hop, .step_op = ops[0] };
    }
    return null;
}

/// Bounded induction-variable simplification: eliminates loop-invariant header parameters and merges
/// duplicate parallel affine induction variables in single-latch natural loops.
pub fn runIndVarSimplify(
    allocator: std.mem.Allocator,
    am: *analysis_mod.AnalysisManager,
    mod: *module_mod.Module,
    func_id: ids.FuncId,
    target: target_mod.Target,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) module_mod.ModuleError!bool {
    const f_idx = func_id.toIndex() orelse return error.InvalidFunction;
    const func = &mod.functions.items[f_idx];
    if (func.is_declaration or budget.exhausted) return false;

    const cfg = try am.getCfg(mod, func_id);
    var li = try LoopInfo.compute(allocator, func, cfg);
    defer li.deinit(allocator);

    if (li.skipped_irreducible or li.loops.len == 0) return false;

    const in_loop = try allocator.alloc(bool, cfg.num_blocks);
    defer allocator.free(in_loop);

    var any_changed = false;

    for (li.loops) |lp| {
        if (budget.exhausted) break;
        const pre_bid = lp.preheader orelse continue;
        if (lp.latches.len != 1) continue;
        const latch_bid = lp.latches[0];

        const h_idx = lp.header.toIndex().?;
        const h_blk = &func.blocks.items[h_idx];
        const num_params = h_blk.params.items.len;
        if (num_params == 0) continue;

        const pre_args = edgeArgsFromPredToHeader(func, pre_bid, lp.header) orelse continue;
        const latch_args = edgeArgsFromPredToHeader(func, latch_bid, lp.header) orelse continue;
        if (pre_args.len != num_params or latch_args.len != num_params) continue;

        @memset(in_loop, false);
        for (lp.body_blocks) |bb| in_loop[bb.toIndex().?] = true;

        const ud = try am.getUseDef(mod, func_id);

        // 1. Loop-invariant header parameters: bp(x, ..., latch_arg == bp) -> replace uses with pre_args[k].
        for (h_blk.params.items, 0..) |bp, pi| {
            if (!budget.consumeVisit(1)) break;
            if (!ud.hasUses(bp)) continue;
            if (latch_args[pi] != .value or !ids.ValueId.eql(latch_args[pi].value, bp)) continue;

            const bp_ty = func.values.items[bp.toIndex().?].ty;
            const replacement_val: ids.ValueId = switch (pre_args[pi]) {
                .value => |v| blk_v: {
                    const vd = func.values.items[v.toIndex().?];
                    const ok_dom = switch (vd.def) {
                        .func_param => true,
                        .block_param => |bpd| cfg.dominates(bpd.block, lp.header),
                        .inst_result => |ir| cfg.dominates(func.insts.items[ir.inst.toIndex().?].block, lp.header),
                    };
                    if (!ok_dom) continue;
                    break :blk_v v;
                },
                .literal => |lit| blk_lit: {
                    if (!budget.consumeGrowth(1)) continue;
                    const c_inst = try func.appendRichInst(
                        allocator,
                        pre_bid,
                        opcodes.info(.const_op).id,
                        bp_ty,
                        &.{.{ .literal = lit }},
                        &.{bp_ty},
                        &.{},
                        .none,
                        func.span,
                        false,
                        &mod.types,
                        mod.ctx.limits,
                    );
                    const p_insts = &func.blocks.items[pre_bid.toIndex().?].insts;
                    if (p_insts.items.len >= 2) {
                        std.mem.swap(ids.InstId, &p_insts.items[p_insts.items.len - 2], &p_insts.items[p_insts.items.len - 1]);
                    }
                    break :blk_lit func.instResults(c_inst).?[0];
                },
            };

            if (!budget.consumeRewrite(1)) break;
            _ = use_def_mod.replaceAllUses(func, bp, replacement_val);
            any_changed = true;
            if (remarks) |rl| try rl.record(.{ .pass_id = "O1-INDVAR", .func = func_id, .kind = .applied, .reason = "eliminated invariant loop parameter" });
        }

        // 2. Duplicate parallel affine IVs with identical init and step (`bp_a`, `bp_b`).
        if (num_params >= 2) {
            var a: usize = 0;
            while (a < num_params) : (a += 1) {
                const bp_a = h_blk.params.items[a];
                if (latch_args[a] != .value) continue;
                const step_a = matchAffineStep(func, latch_args[a].value, bp_a, in_loop) orelse continue;
                const ty_a = func.values.items[bp_a.toIndex().?].ty;

                var b: usize = a + 1;
                while (b < num_params) : (b += 1) {
                    if (!budget.consumeVisit(1)) break;
                    const bp_b = h_blk.params.items[b];
                    const ty_b = func.values.items[bp_b.toIndex().?].ty;
                    if (!ids.TypeId.eql(ty_a, ty_b)) continue;
                    if (!operandsEquivalentForType(mod, target, pre_args[a], pre_args[b], ty_a)) continue;
                    if (latch_args[b] != .value) continue;
                    const step_b = matchAffineStep(func, latch_args[b].value, bp_b, in_loop) orelse continue;
                    if (step_a.op != step_b.op) continue;
                    if (!operandsEquivalentForType(mod, target, step_a.step_op, step_b.step_op, ty_a)) continue;

                    // If bp_b still has uses (beyond dead latch loop), collapse it onto bp_a.
                    if (!budget.consumeRewrite(1)) break;
                    const replaced = use_def_mod.replaceAllUses(func, bp_b, bp_a);
                    if (replaced > 0) {
                        any_changed = true;
                        if (remarks) |rl| try rl.record(.{ .pass_id = "O1-INDVAR", .func = func_id, .kind = .applied, .reason = "merged duplicate affine induction variable" });
                    }
                }
            }
        }
    }

    if (any_changed) am.bumpKeepingCfg(mod, func_id);
    return any_changed;
}

test "LICM hoists pure invariant instructions, IV simplify collapses invariant/duplicate IVs, and irreducible CFG skips safely" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");

    const src =
        \\hir 0.1
        \\module @loops_test
        \\func @loop_hoist_and_iv(%n: i64, %k: i64) -> i64 {
        \\entry:
        \\    jump lp(0, 0, %k, 0)
        \\lp(%i: i64, %j: i64, %inv: i64, %acc: i64):
        \\    %cond = icmp.ult %i, %n
        \\    branch %cond, body, done(%acc)
        \\body:
        \\    %hoist_val = mul %inv, 3
        \\    %unsafe_div = sdiv %inv, %n
        \\    %t0 = add %acc, %hoist_val
        \\    %t1 = add %t0, %j
        \\    %n_acc = add %t1, %unsafe_div
        \\    %ni = add %i, 1
        \\    %nj = add %j, 1
        \\    jump lp(%ni, %nj, %inv, %n_acc)
        \\done(%res: i64):
        \\    ret %res
        \\}
        \\func @irred(%c0: bool, %c1: bool, %x: i64) -> i64 {
        \\entry:
        \\    branch %c0, L, R
        \\L:
        \\    %l1 = add %x, 2
        \\    branch %c1, R, exit(%l1)
        \\R:
        \\    %r1 = mul %x, 3
        \\    branch %c1, L, exit(%r1)
        \\exit(%out: i64):
        \\    ret %out
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod_base = try parser.parse(&ctx, src, &diags);
    defer mod_base.deinit();
    try verifier.verify(&mod_base, &diags, .{});

    var mod_opt = try parser.parse(&ctx, src, &diags);
    defer mod_opt.deinit();
    try verifier.verify(&mod_opt, &diags, .{});

    var am = analysis_mod.AnalysisManager.init(std.testing.allocator);
    defer am.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(1);
    const tgt = target_mod.Target.aarch64_macos;

    // 1. Run IV Simplify then LICM on @loop_hoist_and_iv:
    // - `%inv` loop-invariant param collapses to `%k`,
    // - `%j` duplicate affine IV collapses to `%i`,
    // - `%hoist_val = mul %k, 3` becomes loop-invariant and hoists into `entry` preheader,
    // - `%unsafe_div = sdiv %k, %n` (may_trap) stays inside `body`!
    const iv_changed = try runIndVarSimplify(std.testing.allocator, &am, &mod_opt, @fromBackingInt(0), tgt, &budget, null);
    try std.testing.expect(iv_changed);
    const licm_changed = try runLicm(std.testing.allocator, &am, &mod_opt, @fromBackingInt(0), &budget, null);
    try std.testing.expect(licm_changed);
    try verifier.verify(&mod_opt, &diags, .{});

    const f0 = &mod_opt.functions.items[0];
    // `entry` now has hoisted `%hoist_val` + `jump` (2 insts), while `body` still retains `%unsafe_div`.
    try std.testing.expect(f0.blocks.items[0].insts.items.len >= 2);
    var body_has_mul = false;
    var body_has_sdiv = false;
    for (f0.blocks.items[2].insts.items) |iid| {
        const hop = opcodes.fromId(f0.insts.items[iid.toIndex().?].opcode).?;
        if (hop == .mul) body_has_mul = true;
        if (hop == .sdiv) body_has_sdiv = true;
    }
    try std.testing.expect(!body_has_mul);
    try std.testing.expect(body_has_sdiv);

    // Differential correctness check vs interpreter on @loop_hoist_and_iv(5, 7) -> 5*(21) + 10 + 5*1 = 120
    var rb = try interp.runFunction(std.testing.allocator, &mod_base, "loop_hoist_and_iv", &.{ .{ .i64_val = 5 }, .{ .i64_val = 7 } }, .{ .target = tgt });
    defer rb.deinit();
    var ro = try interp.runFunction(std.testing.allocator, &mod_opt, "loop_hoist_and_iv", &.{ .{ .i64_val = 5 }, .{ .i64_val = 7 } }, .{ .target = tgt });
    defer ro.deinit();
    try std.testing.expectEqual(@as(u64, 120), rb.status.returned[0].i64_val);
    try std.testing.expectEqual(rb.status.returned[0].i64_val, ro.status.returned[0].i64_val);

    // 2. Irreducible CFG skips LoopInfo transforms safely without mutating IR.
    const cfg_irred = try am.getCfg(&mod_opt, @fromBackingInt(1));
    var li_irred = try LoopInfo.compute(std.testing.allocator, &mod_opt.functions.items[1], cfg_irred);
    defer li_irred.deinit(std.testing.allocator);
    try std.testing.expect(li_irred.skipped_irreducible);
    try std.testing.expect(!try runIndVarSimplify(std.testing.allocator, &am, &mod_opt, @fromBackingInt(1), tgt, &budget, null));
    try std.testing.expect(!try runLicm(std.testing.allocator, &am, &mod_opt, @fromBackingInt(1), &budget, null));
}

test "M05P/P4.1 loop simplification: a loop entered from a two-way branch gets a preheader; LICM hoists into it; interpreter-equivalent" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    const testing = std.testing;
    const alloc = testing.allocator;

    // The inner loop `lk` is entered from `lj`'s two-way branch, so it has no dedicated
    // preheader; `%ri = mul %i, 32` is invariant in it.
    const src =
        \\hir 0.1
        \\module @presimp
        \\func @f(%n: isize) -> isize {
        \\entry:
        \\    jump lj(0, 0)
        \\lj(%i: isize, %s: isize):
        \\    %c = icmp.slt %i, %n
        \\    branch %c, lk(0, %s), done
        \\lk(%k: isize, %a: isize):
        \\    %kc = icmp.slt %k, 8
        \\    branch %kc, kb, knext
        \\kb:
        \\    %ri = mul %i, 32
        \\    %x = add %ri, %k
        \\    %a1 = add %a, %x
        \\    %k1 = add %k, 1
        \\    jump lk(%k1, %a1)
        \\knext:
        \\    %i1 = add %i, 1
        \\    jump lj(%i1, %a)
        \\done:
        \\    ret %s
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var base = try parser.parse(&ctx, src, &diags);
    defer base.deinit();
    try verifier.verify(&base, &diags, .{});
    var m = try parser.parse(&ctx, src, &diags);
    defer m.deinit();
    try verifier.verify(&m, &diags, .{});

    const fid: ids.FuncId = @fromBackingInt(0);
    var am = analysis_mod.AnalysisManager.init(alloc);
    defer am.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(1);
    const blocks_before = m.functions.items[0].blocks.items.len;
    try testing.expect(try runLicm(alloc, &am, &m, fid, &budget, null));
    const func = &m.functions.items[0];
    try testing.expectEqual(blocks_before + 1, func.blocks.items.len);
    const ph: ids.BlockId = @fromBackingInt(@intCast(blocks_before));
    const lk: ids.BlockId = @fromBackingInt(2);
    // The preheader holds the hoisted multiply, ends in `jump lk(0, %s)` and is laid out
    // right before `lk`.
    const ph_insts = func.blocks.items[blocks_before].insts.items;
    try testing.expectEqual(@as(usize, 2), ph_insts.len);
    try testing.expectEqual(opcodes.Opcode.mul, opcodes.fromId(func.insts.items[ph_insts[0].toIndex().?].opcode).?);
    const j = func.instExtra(ph_insts[1]).?.jump;
    try testing.expect(ids.BlockId.eql(j.target, lk));
    try testing.expectEqual(@as(u32, 2), j.args.len);
    const order = func.block_order.items;
    const ph_pos = std.mem.indexOfScalar(ids.BlockId, order, ph).?;
    try testing.expect(ids.BlockId.eql(order[ph_pos + 1], lk));
    // A second run finds nothing more to hoist and creates no further block.
    try testing.expect(!(try runLicm(alloc, &am, &m, fid, &budget, null)));
    try testing.expectEqual(blocks_before + 1, func.blocks.items.len);
    // insertAllPreheaders: every loop already has one now.
    try testing.expectEqual(@as(u32, 0), try insertAllPreheaders(alloc, &m, fid));
    try verifier.verify(&m, &diags, .{});

    for ([_]i64{ 0, 1, 3, 9 }) |n| {
        const args = [_]value_mod.RuntimeValue{.{ .isize_val = @bitCast(n) }};
        var r0 = try interp.runFunction(alloc, &base, "f", &args, .{ .target = target_mod.Target.aarch64_macos });
        defer r0.deinit();
        var r1 = try interp.runFunction(alloc, &m, "f", &args, .{ .target = target_mod.Target.aarch64_macos });
        defer r1.deinit();
        try testing.expect(r0.status == .returned and r1.status == .returned);
        try testing.expectEqual(r0.status.returned[0].isize_val, r1.status.returned[0].isize_val);
    }
}

test "M05P/P4.1 insertAllPreheaders: splits only single two-way entries; switch and shared entries are left alone" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const testing = std.testing;
    const alloc = testing.allocator;
    // `l1`: entered from `entry`'s branch (split). `l2`: entered from two outside blocks (left).
    const src =
        \\hir 0.1
        \\module @presimp2
        \\func @g(%n: isize, %c: bool) -> isize {
        \\entry:
        \\    branch %c, l1(0), mid
        \\l1(%i: isize):
        \\    %t = icmp.slt %i, %n
        \\    branch %t, b1, mid
        \\b1:
        \\    %i1 = add %i, 1
        \\    jump l1(%i1)
        \\mid:
        \\    branch %c, l2(1), l2(2)
        \\l2(%j: isize):
        \\    %u = icmp.slt %j, %n
        \\    branch %u, b2, out
        \\b2:
        \\    %j1 = add %j, 2
        \\    jump l2(%j1)
        \\out:
        \\    ret %n
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var m = try parser.parse(&ctx, src, &diags);
    defer m.deinit();
    try verifier.verify(&m, &diags, .{});
    const fid: ids.FuncId = @fromBackingInt(0);
    try testing.expectEqual(@as(u32, 1), try insertAllPreheaders(alloc, &m, fid));
    try verifier.verify(&m, &diags, .{});
    try testing.expectEqual(@as(u32, 0), try insertAllPreheaders(alloc, &m, fid));
}

test "P5.3 LICM: equal constants of a loop leave it as one value, unequal ones as two" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    for ([_]struct { second: []const u8, left: u32 }{ .{ .second = "i64 123456789", .left = 1 }, .{ .second = "i64 123456788", .left = 2 } }) |c| {
        const src = try std.fmt.allocPrint(alloc,
            \\hir 0.1
            \\module @t
            \\func @f(%n: i64) -> i64 {{
            \\entry:
            \\    jump lp(0, 0)
            \\lp(%i: i64, %s: i64):
            \\    %go = icmp.slt %i, %n
            \\    branch %go, body, done
            \\body:
            \\    %a = const.i64 123456789
            \\    %t = xor %s, %a
            \\    %b = const.{s}
            \\    %u = mul %t, %b
            \\    %i1 = add %i, 1
            \\    jump lp(%i1, %u)
            \\done:
            \\    ret %s
            \\}}
        , .{c.second});
        defer alloc.free(src);
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var am = analysis_mod.AnalysisManager.init(alloc);
        defer am.deinit();
        var budget = budget_mod.WorkBudget.forOptLevel(1);
        try std.testing.expect(try runLicm(alloc, &am, &mod, @fromBackingInt(0), &budget, null));
        try verifier.verify(&mod, &diags, .{});
        const f = &mod.functions.items[0];
        var in_front: u32 = 0;
        for (f.blocks.items[0].insts.items) |iid| in_front += @intFromBool(opcodes.fromId(f.insts.items[iid.toIndex().?].opcode) == .const_op);
        try std.testing.expectEqual(c.left, in_front);
    }
}
