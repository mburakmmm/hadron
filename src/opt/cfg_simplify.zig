const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const use_def_mod = @import("use_def.zig");
const analysis_mod = @import("analysis_manager.zig");
const budget_mod = @import("budget.zig");
const cfg_mod = @import("cfg.zig");

fn edgesIdentical(f: *const module_mod.Function, a: module_mod.Edge, b: module_mod.Edge) bool {
    if (!ids.BlockId.eql(a.target, b.target)) return false;
    const aa = a.args.slice(module_mod.Operand, f.edge_arg_pool.items);
    const ba = b.args.slice(module_mod.Operand, f.edge_arg_pool.items);
    if (aa.len != ba.len) return false;
    for (aa, ba) |x, y| {
        switch (x) {
            .value => |vx| if (y != .value or !ids.ValueId.eql(vx, y.value)) return false,
            .literal => |lx| {
                if (y != .literal) return false;
                if (@as(std.meta.Tag(module_mod.Literal), lx) != @as(std.meta.Tag(module_mod.Literal), y.literal)) return false;
                switch (lx) {
                    .int => |v| if (v != y.literal.int) return false,
                    .boolean => |v| if (v != y.literal.boolean) return false,
                    .float_f64 => |v| if (@as(u64, @bitCast(v)) != @as(u64, @bitCast(y.literal.float_f64))) return false,
                    .float_bits => |fb| if (!ids.TypeId.eql(fb.ty, y.literal.float_bits.ty) or fb.bits != y.literal.float_bits.bits) return false,
                    .null_ptr => {},
                }
            },
        }
    }
    return true;
}

/// True when a branch goes to one block on both sides with different arguments.
fn hasUnequalTwinEdges(func: *const module_mod.Function) bool {
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive or blk.insts.items.len == 0) continue;
        const extra = func.inst_extras.items[blk.insts.items[blk.insts.items.len - 1].toIndex().?];
        if (extra == .branch and ids.BlockId.eql(extra.branch.then_edge.target, extra.branch.else_edge.target)) return true;
    }
    return false;
}

/// Deletes the blocks no path from the entry reaches. The caller bumps the module revision.
pub fn removeUnreachable(func: *module_mod.Function, cfg: *const cfg_mod.CfgAnalysis) bool {
    var changed = false;
    for (func.block_order.items) |bid| {
        const bi = bid.toIndex().?;
        const blk = &func.blocks.items[bi];
        if (!blk.alive or cfg.reachable[bi]) continue;
        for (blk.insts.items) |iid| func.insts.items[iid.toIndex().?].alive = false;
        blk.insts.clearRetainingCapacity();
        blk.params.clearRetainingCapacity();
        blk.alive = false;
        changed = true;
    }
    return changed;
}

/// Simplifies trivial branches, removes unreachable blocks, and merges single-predecessor `jump` chains.
pub fn run(
    allocator: std.mem.Allocator,
    am: *analysis_mod.AnalysisManager,
    mod: *module_mod.Module,
    func_id: ids.FuncId,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) module_mod.ModuleError!bool {
    const f_idx = func_id.toIndex() orelse return error.InvalidFunction;
    const func = &mod.functions.items[f_idx];
    if (func.is_declaration or func.blocks.items.len == 0) return false;

    var any_changed = false;
    var iter_changed = true;

    while (iter_changed) {
        iter_changed = false;
        if (!budget.consumeVisit(1)) {
            // Not optional: an earlier pass (tail recursion, inlining) may have taken the last edge to a
            // block, and the verifier refuses blocks nothing reaches.
            if (removeUnreachable(func, try am.getCfg(mod, func_id))) {
                any_changed = true;
                _ = mod.bumpRevision();
            }
            break;
        }

        // 1. Fold `branch cond, B(args), B(args)` with identical target & args -> `jump B(args)`.
        for (func.block_order.items) |bid| {
            const blk = &func.blocks.items[bid.toIndex().?];
            if (!blk.alive or blk.insts.items.len == 0) continue;
            const term_id = blk.insts.items[blk.insts.items.len - 1];
            const ti = term_id.toIndex().?;
            const extra = func.inst_extras.items[ti];
            if (extra == .branch and edgesIdentical(func, extra.branch.then_edge, extra.branch.else_edge)) {
                if (budget.consumeRewrite(1)) {
                    func.insts.items[ti].opcode = opcodes.info(.jump).id;
                    func.insts.items[ti].ty = types.TypePool.void_id;
                    func.insts.items[ti].operands = .empty;
                    func.insts.items[ti].uses_rich_operands = false;
                    func.inst_extras.items[ti] = .{ .jump = extra.branch.then_edge };
                    iter_changed = true;
                    any_changed = true;
                }
            }
        }

        if (iter_changed) _ = mod.bumpRevision();
        var merged = false;
        const cfg = try am.getCfg(mod, func_id);

        // 2. Delete unreachable blocks cleanly.
        if (removeUnreachable(func, cfg)) {
            iter_changed = true;
            any_changed = true;
        }

        if (iter_changed) {
            _ = mod.bumpRevision();
            continue;
        }

        // 3. Merge every `A -> jump B(args)` edge where `B != entry`, `B != A`, and `preds(B).len == 1`.
        // One analysis serves all of them: a merge hands B's edges to A, so no block gains or loses a
        // predecessor and no block in front of A becomes mergeable. Each merge is charged as the
        // iteration it used to be.
        var renames: use_def_mod.Renames = .{};
        defer renames.deinit(allocator);
        const twins = hasUnequalTwinEdges(func);
        merging: for (func.block_order.items) |aid| {
            const ai = aid.toIndex().?;
            while (true) {
                const a_blk = &func.blocks.items[ai];
                if (!a_blk.alive or a_blk.insts.items.len == 0) break;
                const term_id = a_blk.insts.items[a_blk.insts.items.len - 1];
                const ti = term_id.toIndex().?;
                const extra = func.inst_extras.items[ti];
                if (extra != .jump) break;
                const bid = extra.jump.target;
                const bi = bid.toIndex().?;
                if (bi == cfg.entry_block or bi == ai) break;
                const b_blk = &func.blocks.items[bi];
                if (!b_blk.alive) break;
                if (cfg.preds(bid).len != 1) break;
                if (!budget.consumeRewrite(1)) break :merging;

                // Remove A's jump terminator.
                _ = a_blk.insts.pop();
                func.insts.items[ti].alive = false;

                // Substitute B's parameters with A's incoming jump arguments.
                const j_args = extra.jump.args.slice(module_mod.Operand, func.edge_arg_pool.items);
                for (b_blk.params.items, j_args) |bp, arg| {
                    const to = switch (arg) {
                        .value => |v| v,
                        .literal => |lit| lit: {
                            const bp_ty = func.values.items[bp.toIndex().?].ty;
                            const c_inst = try func.appendRichInst(
                                allocator,
                                aid,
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
                            break :lit func.instResults(c_inst).?[0];
                        },
                    };
                    try renames.put(allocator, func, bp, to);
                }

                // Re-home B's instructions into A.
                for (b_blk.insts.items) |iid| {
                    const i_idx = iid.toIndex().?;
                    if (!func.insts.items[i_idx].alive) continue;
                    func.insts.items[i_idx].block = aid;
                    try func.blocks.items[ai].insts.append(allocator, iid);
                }
                func.blocks.items[bi].insts.clearRetainingCapacity();
                func.blocks.items[bi].params.clearRetainingCapacity();
                func.blocks.items[bi].alive = false;

                if (remarks) |rl| try rl.record(.{ .pass_id = "O1-CFG", .func = func_id, .kind = .applied, .reason = "merged single-predecessor block" });
                any_changed = true;
                // New arguments may make the two edges of a branch equal, which step 1 folds.
                merged = true;
                if (twins) {
                    iter_changed = true;
                    break :merging;
                }
                if (!budget.consumeVisit(1)) break :merging;
            }
        }
        if (merged) {
            renames.apply(func);
            _ = mod.bumpRevision();
        }
    }

    return any_changed;
}

test "CFG simplification removes unreachable blocks and merges single-predecessor param blocks" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @cfg_simp_test
        \\func @f(%x: i64, %b: bool) -> i64 {
        \\entry:
        \\    %t = add %x, 1
        \\    branch %b, mid(%t), mid(%t)
        \\mid(%v: i64):
        \\    %u = mul %v, 2
        \\    jump tail(10, %u)
        \\tail(%k: i64, %w: i64):
        \\    %out = add %w, %k
        \\    ret %out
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

    const changed = try run(std.testing.allocator, &am, &mod, @fromBackingInt(0), &budget, null);
    try std.testing.expect(changed);
    try verifier.verify(&mod, &diags, .{});

    // Entire chain entry -> mid -> tail collapsed into entry alone!
    const f = &mod.functions.items[0];
    try std.testing.expect(f.blocks.items[0].alive);
    try std.testing.expect(!f.blocks.items[1].alive);
    try std.testing.expect(!f.blocks.items[2].alive);
}

test "CFG simplification deletes unreachable blocks also without a budget" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const o1 = @import("o1.zig");
    const alloc = std.testing.allocator;

    // Enough functions to use up the visits of O1: tail recursion takes the last edge to every
    // `back`, and each function needs this pass to drop it.
    var src: std.ArrayList(u8) = .empty;
    defer src.deinit(alloc);
    try src.appendSlice(alloc, "hir 0.1\nmodule @many\n");
    for (0..64) |i| {
        const f = try std.fmt.allocPrint(alloc,
            \\func @f{d}(%n: i64, %s: i64) -> i64 [export] {{
            \\entry:
            \\    %c = icmp.sgt %n, 0
            \\    branch %c, go, out
            \\go:
            \\    %t = xor %s, %n
            \\    %n1 = sub %n, 1
            \\    %r = call @f{d}(%n1, %t)
            \\    jump back(%r)
            \\back(%rr: i64):
            \\    ret %rr
            \\out:
            \\    ret %s
            \\}}
            \\
        , .{ i, i });
        defer alloc.free(f);
        try src.appendSlice(alloc, f);
    }
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src.items, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    // `runO1` verifies its result.
    _ = try o1.runO1(alloc, &mod, @import("../target/target.zig").Target.x86_64_linux, .{ .budget_level = 0 }, null);

    var am = analysis_mod.AnalysisManager.init(alloc);
    defer am.deinit();
    var none = budget_mod.WorkBudget.forOptLevel(0);
    try std.testing.expect(!try run(alloc, &am, &mod, @fromBackingInt(0), &none, null)); // nothing left
}

test "M06/N04 CFG simplification merges whole chains under one analysis, and folds edges that become equal" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;

    // `@back` lists its chain from the end, so a new name gets a newer one. In `@twins` the arguments of
    // the last branch are the same value once `m` is merged.
    const src =
        \\hir 0.1
        \\module @chains
        \\func @back(%x: i64) -> i64 [export] {
        \\entry:
        \\    jump a(%x)
        \\c(%q: i64):
        \\    %r = mul %q, 3
        \\    ret %r
        \\b(%p: i64):
        \\    jump c(%p)
        \\a(%o: i64):
        \\    jump b(%o)
        \\}
        \\func @twins(%x: i64, %k: bool) -> i64 [export] {
        \\entry:
        \\    jump m(%x)
        \\m(%y: i64):
        \\    branch %k, out(%x), out(%y)
        \\out(%z: i64):
        \\    ret %z
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    var am = analysis_mod.AnalysisManager.init(alloc);
    defer am.deinit();
    for (0..2) |i| {
        var budget = budget_mod.WorkBudget.forOptLevel(1);
        try std.testing.expect(try run(alloc, &am, &mod, @fromBackingInt(@intCast(i)), &budget, null));
        var alive: usize = 0;
        for (mod.functions.items[i].blocks.items) |b| alive += @intFromBool(b.alive);
        try std.testing.expectEqual(@as(usize, 1), alive);
        // Three merges; a merge, a fold and a merge.
        try std.testing.expectEqual(@as(u64, 3), budget.rewrites);
    }
    try verifier.verify(&mod, &diags, .{});
    const f = &mod.functions.items[0];
    const mul = f.blocks.items[0].insts.items[0];
    const op = if (f.instRichOperands(mul)) |r| r[0].value else f.instOperands(mul).?[0];
    try std.testing.expect(ids.ValueId.eql(op, f.params.items[0]));
}
