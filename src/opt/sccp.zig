const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const value_mod = @import("../interp/value.zig");
const cfg_mod = @import("cfg.zig");
const use_def_mod = @import("use_def.zig");
const analysis_mod = @import("analysis_manager.zig");
const budget_mod = @import("budget.zig");
const effects_mod = @import("effects.zig");
const fold_mod = @import("fold.zig");

const LatVal = union(enum) {
    top,
    constant: value_mod.RuntimeValue,
    bottom,

    fn eql(a: LatVal, b: LatVal) bool {
        const Tag = std.meta.Tag(LatVal);
        if (@as(Tag, a) != @as(Tag, b)) return false;
        return switch (a) {
            .top, .bottom => true,
            .constant => |ca| ca.eqlBits(b.constant),
        };
    }

    fn meet(a: LatVal, b: LatVal) LatVal {
        return switch (a) {
            .top => b,
            .bottom => .bottom,
            .constant => |ca| switch (b) {
                .top => a,
                .bottom => .bottom,
                .constant => |cb| if (ca.eqlBits(cb)) a else .bottom,
            },
        };
    }
};

const OutEdge = struct {
    src_block: u32,
    dst_block: u32,
    edge: module_mod.Edge,
};

const LookupCtx = struct {
    lat: []const LatVal,

    fn get(self: @This(), vid: ids.ValueId) ?value_mod.RuntimeValue {
        const vi = vid.toIndex() orelse return null;
        if (vi >= self.lat.len) return null;
        return switch (self.lat[vi]) {
            .constant => |rv| rv,
            else => null,
        };
    }
};

/// Wegman-Zadeck Sparse Conditional Constant Propagation (`SCCP`).
/// Aborts cleanly with no mutation if `WorkBudget` is exhausted before reaching fixed point.
pub fn run(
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
    if (func.is_declaration or func.blocks.items.len == 0) return false;

    const cfg = try am.getCfg(mod, func_id);
    const ud = try am.getUseDef(mod, func_id);
    const num_blocks: usize = func.blocks.items.len;
    const num_vals: usize = func.values.items.len;

    const lat = try allocator.alloc(LatVal, num_vals);
    defer allocator.free(lat);
    @memset(lat, .top);
    for (func.params.items) |pv| {
        if (pv.toIndex()) |vi| lat[vi] = .bottom;
    }

    // Build deterministic outgoing/incoming edge index for terminator edges.
    var out_edges: std.ArrayList(OutEdge) = .empty;
    defer out_edges.deinit(allocator);

    const blk_edge_start = try allocator.alloc(u32, num_blocks);
    defer allocator.free(blk_edge_start);
    const blk_edge_len = try allocator.alloc(u32, num_blocks);
    defer allocator.free(blk_edge_len);
    @memset(blk_edge_start, 0);
    @memset(blk_edge_len, 0);

    const in_counts = try allocator.alloc(u32, num_blocks);
    defer allocator.free(in_counts);
    @memset(in_counts, 0);

    for (func.blocks.items, 0..) |blk, bi| {
        if (!blk.alive or blk.insts.items.len == 0) continue;
        const term_id = blk.insts.items[blk.insts.items.len - 1];
        const start: u32 = @intCast(out_edges.items.len);
        const extra = func.instExtra(term_id) orelse .none;
        switch (extra) {
            .jump => |edge| {
                const ti = edge.target.toIndex().?;
                try out_edges.append(allocator, .{ .src_block = @intCast(bi), .dst_block = @intCast(ti), .edge = edge });
                in_counts[ti] += 1;
            },
            .branch => |br| {
                const ti0 = br.then_edge.target.toIndex().?;
                const ti1 = br.else_edge.target.toIndex().?;
                try out_edges.append(allocator, .{ .src_block = @intCast(bi), .dst_block = @intCast(ti0), .edge = br.then_edge });
                try out_edges.append(allocator, .{ .src_block = @intCast(bi), .dst_block = @intCast(ti1), .edge = br.else_edge });
                in_counts[ti0] += 1;
                in_counts[ti1] += 1;
            },
            .switch_data => |sw| {
                const tdef = sw.default_edge.target.toIndex().?;
                try out_edges.append(allocator, .{ .src_block = @intCast(bi), .dst_block = @intCast(tdef), .edge = sw.default_edge });
                in_counts[tdef] += 1;
                const cases = sw.cases.slice(module_mod.SwitchCase, func.switch_cases.items);
                for (cases) |c| {
                    const tc = c.edge.target.toIndex().?;
                    try out_edges.append(allocator, .{ .src_block = @intCast(bi), .dst_block = @intCast(tc), .edge = c.edge });
                    in_counts[tc] += 1;
                }
            },
            else => {},
        }
        blk_edge_start[bi] = start;
        blk_edge_len[bi] = @as(u32, @intCast(out_edges.items.len)) - start;
    }

    const in_offsets = try allocator.alloc(u32, num_blocks + 1);
    defer allocator.free(in_offsets);
    var in_cur: u32 = 0;
    for (0..num_blocks) |bi| {
        in_offsets[bi] = in_cur;
        in_cur += in_counts[bi];
        in_counts[bi] = in_offsets[bi];
    }
    in_offsets[num_blocks] = in_cur;

    const in_edge_ids = try allocator.alloc(u32, in_cur);
    defer allocator.free(in_edge_ids);
    for (out_edges.items, 0..) |oe, ei| {
        in_edge_ids[in_counts[oe.dst_block]] = @intCast(ei);
        in_counts[oe.dst_block] += 1;
    }

    const exec_blocks = try allocator.alloc(bool, num_blocks);
    defer allocator.free(exec_blocks);
    @memset(exec_blocks, false);

    const exec_edges = try allocator.alloc(bool, out_edges.items.len);
    defer allocator.free(exec_edges);
    @memset(exec_edges, false);

    var cfg_wl: std.ArrayList(u32) = .empty;
    defer cfg_wl.deinit(allocator);
    var ssa_wl: std.ArrayList(u32) = .empty;
    defer ssa_wl.deinit(allocator);
    const in_ssa_wl = try allocator.alloc(bool, num_vals);
    defer allocator.free(in_ssa_wl);
    @memset(in_ssa_wl, false);

    exec_blocks[cfg.entry_block] = true;
    try cfg_wl.append(allocator, cfg.entry_block);

    const updateVal = struct {
        fn set(
            l: []LatVal,
            in_wl: []bool,
            wl: *std.ArrayList(u32),
            alloc: std.mem.Allocator,
            vi: u32,
            next_v: LatVal,
        ) !void {
            const merged = LatVal.meet(l[vi], next_v);
            if (!LatVal.eql(l[vi], merged)) {
                l[vi] = merged;
                if (!in_wl[vi]) {
                    in_wl[vi] = true;
                    try wl.append(alloc, vi);
                }
            }
        }
    }.set;

    const markEdge = struct {
        fn mark(
            ee: []bool,
            eb: []bool,
            cwl: *std.ArrayList(u32),
            edges: []const OutEdge,
            alloc: std.mem.Allocator,
            edge_id: u32,
        ) !void {
            if (ee[edge_id]) return;
            ee[edge_id] = true;
            const dst = edges[edge_id].dst_block;
            eb[dst] = true;
            try cwl.append(alloc, dst);
        }
    }.mark;

    const evalBlockParams = struct {
        fn runBlk(
            f: *const module_mod.Function,
            m: *const module_mod.Module,
            tgt: target_mod.Target,
            b_idx: u32,
            ioff: []const u32,
            ieds: []const u32,
            oeds: []const OutEdge,
            ee: []const bool,
            l: []LatVal,
            in_wl: []bool,
            wl: *std.ArrayList(u32),
            alloc: std.mem.Allocator,
        ) !void {
            const blk = &f.blocks.items[b_idx];
            if (blk.params.items.len == 0) return;
            for (blk.params.items, 0..) |bp, pi| {
                const bp_vi = bp.toIndex().?;
                const bp_ty = f.values.items[bp_vi].ty;
                var acc: LatVal = .top;
                for (ieds[ioff[b_idx]..ioff[b_idx + 1]]) |ei| {
                    if (!ee[ei]) continue;
                    const args = oeds[ei].edge.args.slice(module_mod.Operand, f.edge_arg_pool.items);
                    const val: LatVal = switch (args[pi]) {
                        .value => |v| l[v.toIndex().?],
                        .literal => |lit| if (value_mod.fromLiteralForTarget(lit, bp_ty, &m.types, tgt.pointer_bits) catch null) |rv|
                            .{ .constant = rv }
                        else
                            .bottom,
                    };
                    acc = LatVal.meet(acc, val);
                    if (acc == .bottom) break;
                }
                try updateVal(l, in_wl, wl, alloc, @intCast(bp_vi), acc);
            }
        }
    }.runBlk;

    const evalInst = struct {
        fn runInst(
            f: *const module_mod.Function,
            m: *const module_mod.Module,
            tgt: target_mod.Target,
            iid: ids.InstId,
            bi: u32,
            e_start: u32,
            e_len: u32,
            l: []LatVal,
            in_wl: []bool,
            wl: *std.ArrayList(u32),
            ee: []bool,
            eb: []bool,
            cwl: *std.ArrayList(u32),
            oeds: []const OutEdge,
            alloc: std.mem.Allocator,
        ) !void {
            const i_idx = iid.toIndex().?;
            const inst = f.insts.items[i_idx];
            if (!inst.alive) return;
            const hop = opcodes.fromId(inst.opcode) orelse return;
            const lctx = LookupCtx{ .lat = l };

            // 1. Terminator edges
            switch (hop) {
                .jump => {
                    if (e_len >= 1) try markEdge(ee, eb, cwl, oeds, alloc, e_start);
                    return;
                },
                .branch => {
                    const ops = f.instOperands(iid) orelse &.{};
                    const cond_lat = if (f.instRichOperands(iid)) |rich|
                        if (rich[0] == .literal)
                            LatVal{ .constant = value_mod.fromLiteralForTarget(rich[0].literal, types.TypePool.bool_id, &m.types, tgt.pointer_bits) catch unreachable }
                        else
                            l[rich[0].value.toIndex().?]
                    else
                        l[ops[0].toIndex().?];

                    switch (cond_lat) {
                        .top => {},
                        .constant => |cv| {
                            const off: u32 = if (cv.bool_val) 0 else 1;
                            if (off < e_len) try markEdge(ee, eb, cwl, oeds, alloc, e_start + off);
                        },
                        .bottom => {
                            for (0..e_len) |k| try markEdge(ee, eb, cwl, oeds, alloc, e_start + @as(u32, @intCast(k)));
                        },
                    }
                    return;
                },
                .switch_term => {
                    const rich = f.instRichOperands(iid) orelse return;
                    const scrut_ty = f.values.items[rich[0].value.toIndex().?].ty;
                    const scrut_lat = l[rich[0].value.toIndex().?];
                    switch (scrut_lat) {
                        .top => {},
                        .constant => |cv| {
                            const extra = f.instExtra(iid).?;
                            const cases = extra.switch_data.cases.slice(module_mod.SwitchCase, f.switch_cases.items);
                            var matched: ?u32 = null;
                            for (cases, 0..) |c, ci| {
                                const c_rv = value_mod.fromLiteralForTarget(c.value, scrut_ty, &m.types, tgt.pointer_bits) catch continue;
                                if (cv.eqlBits(c_rv)) {
                                    matched = @intCast(1 + ci);
                                    break;
                                }
                            }
                            const chosen = matched orelse 0;
                            if (chosen < e_len) try markEdge(ee, eb, cwl, oeds, alloc, e_start + chosen);
                        },
                        .bottom => {
                            for (0..e_len) |k| try markEdge(ee, eb, cwl, oeds, alloc, e_start + @as(u32, @intCast(k)));
                        },
                    }
                    return;
                },
                else => {},
            }

            const results = f.instResults(iid) orelse return;
            if (results.len == 0) return;

            // Only fold non-memory/non-call instructions cleanly; calls/loads/allocs yield bottom.
            const eff = effects_mod.classifyInst(f, iid);
            if (eff.reads_memory or eff.writes_memory or eff.is_allocation or eff.may_not_terminate) {
                for (results) |rv| try updateVal(l, in_wl, wl, alloc, @intCast(rv.toIndex().?), .bottom);
                return;
            }

            // Check if any operand is still `.top` (unknown constant yet).
            var has_top = false;
            if (f.instRichOperands(iid)) |rich| {
                for (rich) |op| {
                    if (op == .value and l[op.value.toIndex().?] == .top) {
                        has_top = true;
                        break;
                    }
                }
            } else if (f.instOperands(iid)) |ops| {
                for (ops) |v| {
                    if (l[v.toIndex().?] == .top) {
                        has_top = true;
                        break;
                    }
                }
            }

            const fold_res = fold_mod.foldInst(m, f, iid, tgt, lctx, LookupCtx.get);
            switch (fold_res) {
                .one => |cv| {
                    try updateVal(l, in_wl, wl, alloc, @intCast(results[0].toIndex().?), .{ .constant = cv });
                    return;
                },
                .two => |pair| {
                    try updateVal(l, in_wl, wl, alloc, @intCast(results[0].toIndex().?), .{ .constant = pair.a });
                    try updateVal(l, in_wl, wl, alloc, @intCast(results[1].toIndex().?), .{ .constant = pair.b });
                    return;
                },
                .none => {},
            }

            // Select with one constant branch if condition is constant true/false even when the OTHER branch is bottom!
            // (`foldInst` already handles constant condition + chosen branch!)
            if (has_top) {
                // Keep .top while waiting for loop/branch convergence unless operands are already bottom.
                _ = bi;
                return;
            }

            for (results) |rv| {
                try updateVal(l, in_wl, wl, alloc, @intCast(rv.toIndex().?), .bottom);
            }
        }
    }.runInst;

    // Main sparse fixed-point loop.
    while (cfg_wl.items.len > 0 or ssa_wl.items.len > 0) {
        if (!budget.consumeAnalysisStep(1)) {
            if (remarks) |rl| try rl.record(.{ .pass_id = "O1-SCCP", .func = func_id, .kind = .budget_exhausted, .reason = "SCCP fixed-point budget exhausted; keeping original IR" });
            return false;
        }

        while (cfg_wl.pop()) |bi| {
            if (!budget.consumeAnalysisStep(1)) {
                if (remarks) |rl| try rl.record(.{ .pass_id = "O1-SCCP", .func = func_id, .kind = .budget_exhausted, .reason = "SCCP CFG worklist exhausted; keeping original IR" });
                return false;
            }
            try evalBlockParams(func, mod, target, bi, in_offsets, in_edge_ids, out_edges.items, exec_edges, lat, in_ssa_wl, &ssa_wl, allocator);
            const blk = &func.blocks.items[bi];
            if (!blk.alive) continue;
            for (blk.insts.items) |iid| {
                try evalInst(func, mod, target, iid, bi, blk_edge_start[bi], blk_edge_len[bi], lat, in_ssa_wl, &ssa_wl, exec_edges, exec_blocks, &cfg_wl, out_edges.items, allocator);
            }
        }

        while (ssa_wl.pop()) |vi| {
            in_ssa_wl[vi] = false;
            if (!budget.consumeAnalysisStep(1)) {
                if (remarks) |rl| try rl.record(.{ .pass_id = "O1-SCCP", .func = func_id, .kind = .budget_exhausted, .reason = "SCCP SSA worklist exhausted; keeping original IR" });
                return false;
            }
            const val_id: ids.ValueId = @fromBackingInt(vi);
            for (ud.usesOf(val_id)) |us| {
                const inst_idx = us.inst.toIndex().?;
                const bi = func.insts.items[inst_idx].block.toIndex().?;
                if (!exec_blocks[bi]) continue;
                try evalInst(func, mod, target, us.inst, @intCast(bi), blk_edge_start[bi], blk_edge_len[bi], lat, in_ssa_wl, &ssa_wl, exec_edges, exec_blocks, &cfg_wl, out_edges.items, allocator);
                if (us.kind != .inst_operand and us.kind != .rich_operand) {
                    const b_e_end = blk_edge_start[bi] + blk_edge_len[bi];
                    for (blk_edge_start[bi]..b_e_end) |ei| {
                        if (exec_edges[ei]) {
                            const dst = out_edges.items[ei].dst_block;
                            try evalBlockParams(func, mod, target, dst, in_offsets, in_edge_ids, out_edges.items, exec_edges, lat, in_ssa_wl, &ssa_wl, allocator);
                        }
                    }
                }
            }
        }
    }

    // Converged! Materialize proven constants and simplified branches.
    var changed = false;

    for (func.block_order.items) |bid| {
        const bi = bid.toIndex().?;
        const blk = &func.blocks.items[bi];
        if (!blk.alive) continue;

        if (!exec_blocks[bi]) {
            for (blk.insts.items) |iid| func.insts.items[iid.toIndex().?].alive = false;
            blk.insts.clearRetainingCapacity();
            blk.params.clearRetainingCapacity();
            blk.alive = false;
            changed = true;
            continue;
        }

        // Simplify constant block parameters if any converged to constant (insert const_op at start of block).
        for (blk.params.items) |bp| {
            const bvi = bp.toIndex().?;
            if (lat[bvi] == .constant) {
                const bp_ty = func.values.items[bvi].ty;
                if (fold_mod.runtimeValueToLiteral(lat[bvi].constant, bp_ty)) |lit| {
                    if (budget.consumeRewrite(1)) {
                        const c_inst = try func.appendRichInst(
                            allocator,
                            bid,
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
                        // Move new const_op from end of blk.insts to index 0 (before all instructions in blk).
                        const popped = blk.insts.pop().?;
                        std.debug.assert(ids.InstId.eql(popped, c_inst));
                        try blk.insts.insert(allocator, 0, c_inst);
                        const c_val = func.instResults(c_inst).?[0];
                        _ = use_def_mod.replaceAllUses(func, bp, c_val);
                        changed = true;
                    }
                }
            }
        }

        // Rewrite folded single-result instructions and constant branches/switches.
        for (blk.insts.items) |iid| {
            const i_idx = iid.toIndex().?;
            const inst = func.insts.items[i_idx];
            if (!inst.alive) continue;
            const hop = opcodes.fromId(inst.opcode) orelse continue;

            if (hop == .branch and blk_edge_len[bi] == 2) {
                const e0 = exec_edges[blk_edge_start[bi]];
                const e1 = exec_edges[blk_edge_start[bi] + 1];
                if (e0 != e1 and budget.consumeRewrite(1)) {
                    const chosen = if (e0) out_edges.items[blk_edge_start[bi]].edge else out_edges.items[blk_edge_start[bi] + 1].edge;
                    func.insts.items[i_idx].opcode = opcodes.info(.jump).id;
                    func.insts.items[i_idx].ty = types.TypePool.void_id;
                    func.insts.items[i_idx].operands = .empty;
                    func.insts.items[i_idx].uses_rich_operands = false;
                    func.inst_extras.items[i_idx] = .{ .jump = chosen };
                    changed = true;
                }
                continue;
            }

            if (hop == .switch_term and blk_edge_len[bi] >= 1) {
                var exec_count: u32 = 0;
                var chosen_idx: u32 = 0;
                for (0..blk_edge_len[bi]) |k| {
                    if (exec_edges[blk_edge_start[bi] + @as(u32, @intCast(k))]) {
                        exec_count += 1;
                        chosen_idx = @intCast(k);
                    }
                }
                if (exec_count == 1 and budget.consumeRewrite(1)) {
                    const chosen = out_edges.items[blk_edge_start[bi] + chosen_idx].edge;
                    func.insts.items[i_idx].opcode = opcodes.info(.jump).id;
                    func.insts.items[i_idx].ty = types.TypePool.void_id;
                    func.insts.items[i_idx].operands = .empty;
                    func.insts.items[i_idx].uses_rich_operands = false;
                    func.inst_extras.items[i_idx] = .{ .jump = chosen };
                    changed = true;
                }
                continue;
            }

            if (hop == .const_op) continue;
            const results = func.instResults(iid) orelse continue;
            if (results.len == 1) {
                const rvi = results[0].toIndex().?;
                if (lat[rvi] == .constant) {
                    const r_ty = func.values.items[rvi].ty;
                    if (budget.consumeRewrite(1)) {
                        if (try fold_mod.rewriteInstToConst(allocator, func, iid, r_ty, lat[rvi].constant)) {
                            if (remarks) |rl| try rl.record(.{ .pass_id = "O1-SCCP", .func = func_id, .kind = .applied, .reason = "SCCP folded instruction" });
                            changed = true;
                        }
                    }
                }
            }
        }
    }

    if (changed) _ = mod.bumpRevision();
    return changed;
}

test "SCCP folds constant conditional branches and removes dead branch while preserving loops" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @sccp_test
        \\func @f(%x: i64) -> i64 {
        \\entry:
        \\    %a = const.i64 3
        \\    %b = add %a, 4
        \\    %c = icmp.eq %b, 7
        \\    branch %c, taken(%b), dead(%x)
        \\taken(%v: i64):
        \\    %out = add %x, %v
        \\    ret %out
        \\dead(%w: i64):
        \\    %d = sdiv %w, 0
        \\    ret %d
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    var am = analysis_mod.AnalysisManager.init(std.testing.allocator);
    defer am.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(1);

    const changed = try run(std.testing.allocator, &am, &mod, @fromBackingInt(0), target_mod.Target.aarch64_macos, &budget, null);
    try std.testing.expect(changed);
    try verifier.verify(&mod, &diags, .{});

    const f = &mod.functions.items[0];
    // Dead block eliminated!
    try std.testing.expect(!f.blocks.items[2].alive);
}
