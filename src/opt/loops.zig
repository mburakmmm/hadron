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

/// Hoists pure, non-trapping, loop-invariant instructions from natural loop bodies into dedicated
/// preheaders. Skips irreducible CFGs safely without mutation.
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

    const cfg = try am.getCfg(mod, func_id);
    var li = try LoopInfo.compute(allocator, func, cfg);
    defer li.deinit(allocator);

    if (li.skipped_irreducible) {
        if (remarks) |rl| try rl.record(.{ .pass_id = "O1-LICM", .func = func_id, .kind = .missed, .reason = "irreducible CFG skipped safely" });
        return false;
    }
    if (li.loops.len == 0) return false;

    const in_loop = try allocator.alloc(bool, cfg.num_blocks);
    defer allocator.free(in_loop);

    var any_changed = false;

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
                    const inst = func.insts.items[iid.toIndex().?];
                    if (!inst.alive) {
                        pos += 1;
                        continue;
                    }
                    const eff = effects_mod.classifyInst(func, iid);
                    if (!eff.isSafeToSpeculate()) {
                        pos += 1;
                        continue;
                    }

                    var invariant = true;
                    if (func.instRichOperands(iid)) |rich| {
                        for (rich) |op| {
                            if (op == .value and valueDefinedInLoop(func, op.value, in_loop)) {
                                invariant = false;
                                break;
                            }
                        }
                    } else if (func.instOperands(iid)) |ops| {
                        for (ops) |v| {
                            if (valueDefinedInLoop(func, v, in_loop)) {
                                invariant = false;
                                break;
                            }
                        }
                    }
                    if (!invariant) {
                        pos += 1;
                        continue;
                    }
                    if (!budget.consumeRewrite(1)) break;

                    // Move `iid` immediately before `preheader`'s terminator.
                    _ = blk.insts.orderedRemove(pos);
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

    if (any_changed) _ = mod.bumpRevision();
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

    if (any_changed) _ = mod.bumpRevision();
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
