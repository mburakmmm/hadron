const std = @import("std");
const ids = @import("../core/ids.zig");
const module_mod = @import("../hir/module.zig");
const analysis_mod = @import("analysis_manager.zig");
const use_def_mod = @import("use_def.zig");
const budget_mod = @import("budget.zig");
const effects_mod = @import("effects.zig");

/// Takes removed instructions out of the block lists. Passes that remove a duplicate only mark it, and
/// passes that match whole loop bodies refuse a list with marked entries.
pub fn dropDead(func: *module_mod.Function) void {
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        var kept: usize = 0;
        for (blk.insts.items) |iid| {
            if (!func.insts.items[iid.toIndex().?].alive) continue;
            blk.insts.items[kept] = iid;
            kept += 1;
        }
        blk.insts.shrinkRetainingCapacity(kept);
    }
}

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

    const num_insts = func.insts.items.len;

    var total_uses: u32 = 0;
    const use_counts = try use_def_mod.UseDefAnalysis.countUses(allocator, func, &total_uses);
    defer allocator.free(use_counts);

    var wl: std.ArrayList(u32) = .empty;
    defer wl.deinit(allocator);
    const queued = try allocator.alloc(bool, num_insts);
    defer allocator.free(queued);
    @memset(queued, false);

    const isInstDead = struct {
        fn check(f: *const module_mod.Function, counts: []const u32, iid: ids.InstId) bool {
            if (!f.insts.items[iid.toIndex().?].alive) return false;
            const res = f.instResults(iid) orelse return false;
            for (res) |rv| {
                if (counts[rv.toIndex().?] != 0) return false;
            }
            return effects_mod.classifyInst(f, iid).isSafeToDeleteIfDead();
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
        dropDead(func);
        if (remarks) |rl| try rl.record(.{ .pass_id = "O1-DCE", .func = func_id, .kind = .applied, .reason = "eliminated dead pure instructions" });
        am.bumpKeepingCfg(mod, func_id);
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

/// Drops block parameters whose value reaches no instruction with an effect, no condition and no
/// result, together with the edge arguments and pure instructions that only feed them: a value that
/// merely travels around a loop keeps a register busy in all of it. Liveness starts from the
/// instructions that must stay, so cycles through parameters die too. The control flow stays as it
/// is (HIR §nontermination: a loop without effects still runs). Linear in the function.
pub fn dropDeadParams(allocator: std.mem.Allocator, am: *analysis_mod.AnalysisManager, mod: *module_mod.Module, func_id: ids.FuncId, budget: *budget_mod.WorkBudget) error{ InvalidFunction, OutOfMemory, IdOverflow }!bool {
    const func = &mod.functions.items[func_id.toIndex() orelse return error.InvalidFunction];
    if (func.is_declaration or func.block_order.items.len < 2) return false;
    var n_params: usize = 0;
    for (func.block_order.items[1..]) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (blk.alive) n_params += blk.params.items.len;
    }
    if (n_params == 0 or budget.exhausted) return false;

    // Edges into each block, as chains through `next`.
    const EdgeRef = struct { args: ids.IndexSpan, next: u32 };
    const none = std.math.maxInt(u32);
    var edges: std.ArrayList(EdgeRef) = .empty;
    defer edges.deinit(allocator);
    const heads = try allocator.alloc(u32, func.blocks.items.len);
    defer allocator.free(heads);
    @memset(heads, none);
    const live = try allocator.alloc(bool, func.values.items.len);
    defer allocator.free(live);
    @memset(live, false);
    // Decided once, before anything is deleted: whether a shift may trap depends on the constant that
    // gives its amount, which may be deleted first.
    const removable = try allocator.alloc(bool, func.insts.items.len);
    defer allocator.free(removable);
    @memset(removable, false);
    var wl: std.ArrayList(ids.ValueId) = .empty;
    defer wl.deinit(allocator);

    const mark = struct {
        fn value(gpa: std.mem.Allocator, lv: []bool, list: *std.ArrayList(ids.ValueId), v: ids.ValueId) error{OutOfMemory}!void {
            const vi = v.toIndex() orelse return;
            if (lv[vi]) return;
            lv[vi] = true;
            try list.append(gpa, v);
        }
        fn operands(gpa: std.mem.Allocator, f: *const module_mod.Function, lv: []bool, list: *std.ArrayList(ids.ValueId), iid: ids.InstId) error{OutOfMemory}!void {
            if (f.instRichOperands(iid)) |rich| {
                for (rich) |o| if (o == .value) try value(gpa, lv, list, o.value);
            } else if (f.instOperands(iid)) |vals| {
                for (vals) |v| try value(gpa, lv, list, v);
            }
        }
    };
    const EdgeWalk = struct {
        /// Calls `ctx.edge(*Edge)` for every edge of a terminator.
        fn each(f: *module_mod.Function, iid: ids.InstId, ctx: anytype) !void {
            const ii = iid.toIndex() orelse return;
            if (ii >= f.inst_extras.items.len) return;
            switch (f.inst_extras.items[ii]) {
                .jump => |*e| try ctx.edge(e),
                .branch => |*br| {
                    try ctx.edge(&br.then_edge);
                    try ctx.edge(&br.else_edge);
                },
                .switch_data => |*sw| {
                    try ctx.edge(&sw.default_edge);
                    for (0..sw.cases.len) |k| try ctx.edge(&f.switch_cases.items[sw.cases.start + k].edge);
                },
                else => {},
            }
        }
    };
    const Collect = struct {
        gpa: std.mem.Allocator,
        edges: *std.ArrayList(EdgeRef),
        heads: []u32,
        fn edge(c: @This(), e: *module_mod.Edge) error{OutOfMemory}!void {
            if (e.args.len == 0) return;
            const t = e.target.toIndex() orelse return;
            try c.edges.append(c.gpa, .{ .args = e.args, .next = c.heads[t] });
            c.heads[t] = @intCast(c.edges.items.len - 1);
        }
    };

    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            if (!func.insts.items[iid.toIndex().?].alive) continue;
            if (!budget.consumeVisit(1)) return false;
            if (effects_mod.classifyInst(func, iid).isSafeToDeleteIfDead()) removable[iid.toIndex().?] = true else try mark.operands(allocator, func, live, &wl, iid);
        }
        if (blk.insts.items.len > 0) try EdgeWalk.each(func, blk.insts.items[blk.insts.items.len - 1], Collect{ .gpa = allocator, .edges = &edges, .heads = heads });
    }
    while (wl.pop()) |v| switch (func.values.items[v.toIndex().?].def) {
        .inst_result => |r| try mark.operands(allocator, func, live, &wl, r.inst),
        .block_param => |bp| {
            var e = heads[bp.block.toIndex().?];
            while (e != none) : (e = edges.items[e].next) {
                const args = edges.items[e].args.slice(module_mod.Operand, func.edge_arg_pool.items);
                if (bp.index < args.len and args[bp.index] == .value) try mark.value(allocator, live, &wl, args[bp.index].value);
            }
        },
        else => {},
    };

    var any = false;
    for (func.block_order.items[1..]) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.params.items) |p| any = any or !live[p.toIndex().?];
    }
    if (!any or !budget.consumeRewrite(1)) return false;

    // Edge arguments first (they are matched with the parameters by position), then the parameters.
    const Drop = struct {
        gpa: std.mem.Allocator,
        mod_gpa: std.mem.Allocator,
        f: *module_mod.Function,
        lv: []const bool,
        buf: *std.ArrayList(module_mod.Operand),
        fn edge(c: @This(), e: *module_mod.Edge) error{ OutOfMemory, IdOverflow }!void {
            const t = e.target.toIndex() orelse return;
            if (ids.BlockId.eql(e.target, c.f.block_order.items[0])) return;
            const params = c.f.blocks.items[t].params.items;
            const args = e.args.slice(module_mod.Operand, c.f.edge_arg_pool.items);
            c.buf.clearRetainingCapacity();
            for (args, params) |a, p| {
                if (c.lv[p.toIndex().?]) try c.buf.append(c.gpa, a);
            }
            if (c.buf.items.len == args.len) return;
            e.args = try c.f.appendEdgeArgs(c.mod_gpa, c.buf.items);
        }
    };
    var buf: std.ArrayList(module_mod.Operand) = .empty;
    defer buf.deinit(allocator);
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive or blk.insts.items.len == 0) continue;
        try EdgeWalk.each(func, blk.insts.items[blk.insts.items.len - 1], Drop{ .gpa = allocator, .mod_gpa = mod.ctx.allocator, .f = func, .lv = live, .buf = &buf });
    }
    for (func.block_order.items, 0..) |bid, pos| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        if (pos > 0) {
            var k: usize = 0;
            for (blk.params.items) |p| {
                if (!live[p.toIndex().?]) continue;
                func.values.items[p.toIndex().?].def.block_param.index = @intCast(k);
                blk.params.items[k] = p;
                k += 1;
            }
            blk.params.shrinkRetainingCapacity(k);
        }
        var w: usize = 0;
        for (blk.insts.items) |iid| {
            const inst = &func.insts.items[iid.toIndex().?];
            if (inst.alive and removable[iid.toIndex().?]) {
                const res = func.instResults(iid) orelse &.{};
                const used = for (res) |r| {
                    if (live[r.toIndex().?]) break true;
                } else false;
                if (!used) inst.alive = false;
            }
            if (!inst.alive) continue;
            blk.insts.items[w] = iid;
            w += 1;
        }
        blk.insts.shrinkRetainingCapacity(w);
    }
    am.bumpKeepingCfg(mod, func_id);
    return true;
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

test "P6.R11 dropDeadParams removes values that only travel, keeps the loop and every read parameter" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    // %w and %k only feed themselves, through a shift that cannot trap as long as its amount is
    // there; %z is read by the store, %s through `done`; the `switch` case
    // passes a dead value too.
    const src =
        \\hir 0.1
        \\module @m
        \\func @f(%p: ptr<host>, %n: i64, %x: i64) -> i64 {
        \\entry:
        \\    jump head(%n, 0, %x, 1)
        \\head(%i: i64, %w: i64, %s: i64, %z: i64):
        \\    %amount = const.i64 3
        \\    %w1 = shl %w, %amount
        \\    %w2 = add %w1, 3
        \\    %s2 = xor %s, %i
        \\    store %p, %z [align(8)]
        \\    %i2 = sub %i, 1
        \\    %c = icmp.ne %i2, 0
        \\    branch %c, head(%i2, %w2, %s2, %s2), mid(%w2, %s2)
        \\mid(%k: i64, %r: i64):
        \\    switch %r, done(%k, %r), [1: done(%x, %n), 2: done(%w2, 7)]
        \\done(%d: i64, %q: i64):
        \\    ret %q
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
    var budget = budget_mod.WorkBudget.forOptLevel(2);
    const fid: ids.FuncId = @fromBackingInt(0);
    try std.testing.expect(try dropDeadParams(std.testing.allocator, &am, &mod, fid, &budget));
    try verifier.verify(&mod, &diags, .{});
    const f = &mod.functions.items[0];
    const counts = [_]usize{ 0, 3, 1, 1 }; // function parameters are not block parameters
    for (f.block_order.items, counts) |b, n| try std.testing.expectEqual(n, f.blocks.items[b.toIndex().?].params.items.len);
    try std.testing.expectEqual(@as(usize, 5), f.blocks.items[f.block_order.items[1].toIndex().?].insts.items.len); // %w2 is gone
    try std.testing.expect(!try dropDeadParams(std.testing.allocator, &am, &mod, fid, &budget));
}
