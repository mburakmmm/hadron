const std = @import("std");
const ids = @import("../core/ids.zig");
const module_mod = @import("../hir/module.zig");
const analysis_mod = @import("analysis_manager.zig");
const budget_mod = @import("budget.zig");
const effects_mod = @import("effects.zig");

/// Effect-, trap-, volatile-, and nontermination-preserving Dead Code Elimination (`DCE`).
/// Iterates over a linear O(N) def-use count worklist so dead pure dependency chains collapse cleanly.
pub fn run(
    allocator: std.mem.Allocator,
    am: *analysis_mod.AnalysisManager,
    mod: *module_mod.Module,
    func_id: ids.FuncId,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) error{ InvalidFunction, OutOfMemory }!bool {
    const f_idx = func_id.toIndex() orelse return error.InvalidFunction;
    const func = &mod.functions.items[f_idx];
    if (func.is_declaration) return false;

    const ud = try am.getUseDef(mod, func_id);
    const num_vals = func.values.items.len;
    const num_insts = func.insts.items.len;

    const use_counts = try allocator.alloc(u32, num_vals);
    defer allocator.free(use_counts);
    for (0..num_vals) |vi| {
        use_counts[vi] = ud.useCount(@fromBackingInt(@intCast(vi)));
    }

    var wl: std.ArrayList(u32) = .empty;
    defer wl.deinit(allocator);
    const queued = try allocator.alloc(bool, num_insts);
    defer allocator.free(queued);
    @memset(queued, false);

    const isInstDead = struct {
        fn check(f: *const module_mod.Function, counts: []const u32, iid: ids.InstId) bool {
            const inst = f.insts.items[iid.toIndex().?];
            if (!inst.alive) return false;
            if (!effects_mod.classifyInst(f, iid).isSafeToDeleteIfDead()) return false;
            const res = f.instResults(iid) orelse return false;
            for (res) |rv| {
                if (counts[rv.toIndex().?] != 0) return false;
            }
            return true;
        }
    }.check;

    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            if (!budget.consumeVisit(1)) return false;
            if (isInstDead(func, use_counts, iid)) {
                const ii: u32 = @intCast(iid.toIndex().?);
                queued[ii] = true;
                try wl.append(allocator, ii);
            }
        }
    }

    var changed = false;
    while (wl.pop()) |ii| {
        const iid: ids.InstId = @fromBackingInt(ii);
        if (!isInstDead(func, use_counts, iid)) continue;
        if (!budget.consumeRewrite(1)) break;

        func.insts.items[ii].alive = false;
        changed = true;

        // Decrement operand use counts and enqueue newly dead pure definitions.
        if (func.instRichOperands(iid)) |rich| {
            for (rich) |op| {
                if (op == .value) {
                    if (decrementAndMaybeQueue(func, use_counts, queued, &wl, allocator, op.value)) |err_v| return err_v;
                }
            }
        } else if (func.instOperands(iid)) |ops| {
            for (ops) |v| {
                if (decrementAndMaybeQueue(func, use_counts, queued, &wl, allocator, v)) |err_v| return err_v;
            }
        }
    }

    if (changed) {
        for (func.block_order.items) |bid| {
            const blk = &func.blocks.items[bid.toIndex().?];
            if (!blk.alive) continue;
            var write_idx: usize = 0;
            for (blk.insts.items) |iid| {
                if (func.insts.items[iid.toIndex().?].alive) {
                    blk.insts.items[write_idx] = iid;
                    write_idx += 1;
                }
            }
            blk.insts.shrinkRetainingCapacity(write_idx);
        }
        if (remarks) |rl| try rl.record(.{ .pass_id = "O1-DCE", .func = func_id, .kind = .applied, .reason = "eliminated dead pure instructions" });
        _ = mod.bumpRevision();
    }
    return changed;
}

fn decrementAndMaybeQueue(
    func: *const module_mod.Function,
    use_counts: []u32,
    queued: []bool,
    wl: *std.ArrayList(u32),
    allocator: std.mem.Allocator,
    val_id: ids.ValueId,
) ?error{OutOfMemory} {
    const vi = val_id.toIndex() orelse return null;
    if (use_counts[vi] == 0) return null;
    use_counts[vi] -= 1;
    if (use_counts[vi] == 0 and func.values.items[vi].def == .inst_result) {
        const def_iid = func.values.items[vi].def.inst_result.inst;
        const di: u32 = @intCast(def_iid.toIndex().?);
        if (!queued[di] and func.insts.items[di].alive and effects_mod.classifyInst(func, def_iid).isSafeToDeleteIfDead()) {
            const res = func.instResults(def_iid) orelse return null;
            for (res) |rv| {
                if (use_counts[rv.toIndex().?] != 0) return null;
            }
            queued[di] = true;
            wl.append(allocator, di) catch |e| return e;
        }
    }
    return null;
}

test "DCE eliminates dead pure chains while preserving trapping sdiv and volatile load" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @dce_test
        \\func @f(%x: i64, %y: i64, %p: ptr) -> i64 {
        \\entry:
        \\    %dead1 = add %x, 5
        \\    %dead2 = mul %dead1, 9
        \\    %trap_div = sdiv %x, %y
        \\    %vol_ld = load.i64 %p [align(8), volatile]
        \\    ret %x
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

    // Only trap_div, vol_ld, ret remain in entry block.
    try std.testing.expectEqual(@as(usize, 3), mod.functions.items[0].blocks.items[0].insts.items.len);
}
