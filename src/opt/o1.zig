const std = @import("std");
const ids = @import("../core/ids.zig");
const diag_mod = @import("../core/diag.zig");
const module_mod = @import("../hir/module.zig");
const verifier_mod = @import("../hir/verifier.zig");
const target_mod = @import("../target/target.zig");
const analysis_mod = @import("analysis_manager.zig");
const budget_mod = @import("budget.zig");
const fold_mod = @import("fold.zig");
const sccp_mod = @import("sccp.zig");
const cfg_simplify_mod = @import("cfg_simplify.zig");
const dce_mod = @import("dce.zig");
const gvn_mod = @import("gvn.zig");
const known_bits_mod = @import("known_bits.zig");
const mem_opt_mod = @import("mem_opt.zig");
const promote_mod = @import("promote.zig");
const mem_expand_mod = @import("mem_expand.zig");
const inliner_mod = @import("inliner.zig");
const recursion_mod = @import("recursion.zig");
const loops_mod = @import("loops.zig");

pub const O1Options = struct {
    /// Functions to visit and verify, by index; the others are unchanged since the last gate (null = all).
    only: ?[]const bool = null,
    max_rounds: u32 = 2,
    /// P6.R12: rounds after the first only visit functions that tail recursion or inlining changed.
    /// The second round of the others costs compile time and hardly ever finds anything.
    repeat_grown_only: bool = false,
    verify_after: bool = true,
    /// `WorkBudget.forOptLevel` tier for this run (O1 = 1; O2 policies may raise it).
    budget_level: u32 = 1,
    enable_inline: bool = true,
    sccp: bool = true,
    inline_config: inliner_mod.InlineConfig = .{},
    /// M05P/P6.R3: tail recursion to loops, before inlining (a loop is no longer a recursive callee).
    tail_recursion: ?recursion_mod.Config = .{},
    /// P6.R14: the largest memory operations written out as loads and stores.
    mem_limits: mem_expand_mod.Limits = .{},
};

pub const O1Stats = struct {
    rounds_executed: u32 = 0,
    any_changed: bool = false,
    budget_exhausted: bool = false,
    rewrites: u64 = 0,
};

pub const O1Error = module_mod.ModuleError || error{
    /// A struct crosses a C boundary for which the target has no mapping here (`aggregates.zig`).
    UnsupportedAbiSignature,
    UnsupportedTailCall,
    ModuleNotVerified,
    PostOptVerifyFailed,
};

/// Runs the bounded O1 scalar optimization pipeline (`TailRec -> Inline -> [SCCP -> CFG Simplify -> Peepholes -> KnownBits -> MemExpand -> MemOpt -> IndVar -> LICM -> GVN -> DCE -> CFG Simplify]`)
/// on a verified `Module` and re-verifies invariants after mutation.
pub fn runO1(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    target: target_mod.Target,
    opts: O1Options,
    remarks: ?*budget_mod.RemarkLog,
) O1Error!O1Stats {
    if (!mod.isVerified()) return error.ModuleNotVerified;

    var am = analysis_mod.AnalysisManager.init(allocator);
    defer am.deinit();
    var total = budget_mod.WorkBudget.forOptLevel(opts.budget_level);
    var stats: O1Stats = .{};

    // Whether a pass before the rounds changed a function. The inliner removes functions.
    const insts_storage = try allocator.alloc(usize, mod.functions.items.len);
    defer allocator.free(insts_storage);
    var insts_before = insts_storage;
    for (insts_before, mod.functions.items) |*n, *f| n.* = f.insts.items.len;

    // First: a function without allocations can become a loop, and be inlined.
    if (opts.only == null and try promote_mod.run(allocator, mod, target, &total, remarks)) stats.any_changed = true;
    if (opts.tail_recursion) |cfg| {
        if (try recursion_mod.run(allocator, mod, cfg, &total, remarks)) stats.any_changed = true;
    }
    if (opts.enable_inline and try inliner_mod.runTracked(allocator, mod, opts.inline_config, &total, &insts_before, remarks)) {
        stats.any_changed = true;
    }

    const n_funcs = mod.functions.items.len;
    // Whether a function deserves a further round.
    const again = try allocator.alloc(bool, n_funcs);
    defer allocator.free(again);
    const func_insts = try allocator.alloc(usize, n_funcs);
    defer allocator.free(func_insts);
    for (func_insts, mod.functions.items) |*n, *f| n.* = f.insts.items.len;

    var round: u32 = 0;
    while (round < opts.max_rounds) : (round += 1) {
        stats.rounds_executed += 1;
        var round_changed = false;

        for (mod.functions.items, 0..) |*func, f_idx| {
            if (func.is_declaration) continue;
            if (opts.only) |only| if (!only[f_idx]) continue;
            const fid: ids.FuncId = @fromBackingInt(@intCast(f_idx));
            if (round > 0) {
                if (!again[f_idx]) continue; // the passes are deterministic: nothing new to find
                if (opts.repeat_grown_only and func_insts[f_idx] == insts_before[f_idx]) continue;
            }
            var own = total.renewed();
            const revision = mod.revision;

            if (opts.sccp and try sccp_mod.run(allocator, &am, mod, fid, target, &own, remarks)) round_changed = true;
            if (try cfg_simplify_mod.run(allocator, &am, mod, fid, &own, remarks)) round_changed = true;
            if (try fold_mod.runPeepholes(allocator, mod, fid, target, &own, remarks)) round_changed = true;
            if (try known_bits_mod.simplifyKnownComparisons(allocator, &am, mod, fid, target, &own, remarks)) {
                round_changed = true;
                // This may be the last round: a `select` of such a comparison goes away now.
                _ = try fold_mod.runPeepholes(allocator, mod, fid, target, &own, remarks);
            }
            if (try mem_expand_mod.run(allocator, mod, fid, opts.mem_limits, &own, remarks)) round_changed = true;
            // What inlining brought: results by address, and copies that were written out.
            if (try promote_mod.runFunc(allocator, mod, func, target, &own) > 0) {
                round_changed = true;
                am.invalidateFunc(fid, .{});
            }
            if (try mem_opt_mod.run(allocator, &am, mod, fid, target, &own, remarks)) round_changed = true;
            if (try loops_mod.runIndVarSimplify(allocator, &am, mod, fid, target, &own, remarks)) round_changed = true;
            if (try loops_mod.runLicm(allocator, &am, mod, fid, &own, remarks)) round_changed = true;
            if (try gvn_mod.run(allocator, &am, mod, fid, &own, remarks)) round_changed = true;
            if (try dce_mod.run(allocator, &am, mod, fid, &own, remarks)) round_changed = true;
            {
                // Linear and with a budget of its own: the other one is for the passes that made the
                // values.
                var last = total.renewed();
                if (try dce_mod.dropDeadParams(allocator, &am, mod, fid, &last)) {
                    round_changed = true;
                    stats.rewrites += last.rewrites;
                }
            }
            if (try cfg_simplify_mod.run(allocator, &am, mod, fid, &own, remarks)) round_changed = true;

            total.record(own);
            again[f_idx] = !std.meta.eql(revision, mod.revision);
            if (again[f_idx]) dce_mod.dropDead(func);

            // Analyses are keyed by the module revision, so they rarely outlive a visit to another
            // function: dropping them keeps the peak at one function instead of the whole module.
            am.invalidateFunc(fid, .{});
            try func.trimSlack(mod.ctx.allocator);
        }

        if (round_changed) stats.any_changed = true;
        if (!round_changed) break;
    }

    stats.budget_exhausted = total.exhausted;
    stats.rewrites += total.rewrites;

    if (opts.verify_after and !mod.isVerified()) {
        var diags = diag_mod.DiagnosticBag.init(allocator, mod.ctx.limits.max_diagnostics);
        defer diags.deinit();
        const res = if (opts.only) |only| verifier_mod.verifyChanged(mod, &diags, .{}, only) else verifier_mod.verify(mod, &diags, .{});
        res catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return error.PostOptVerifyFailed,
        };
    }

    return stats;
}

test "O1 differential correctness vs interpreter across folding, SCCP, GVN, DCE, -0.0/NaN, and traps" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const interp = @import("../interp/interp.zig");

    const src =
        \\hir 0.1
        \\module @o1_diff
        \\func @opt_const_branch(%x: i64) -> i64 {
        \\entry:
        \\    %k = const.i64 10
        \\    %m = mul %k, 3
        \\    %cmp = icmp.sgt %m, 25
        \\    branch %cmp, hit(%m), miss(%x)
        \\hit(%v: i64):
        \\    %p1 = add %x, 0
        \\    %p2 = mul %p1, 1
        \\    %dup1 = add %p2, 5
        \\    %dup2 = add 5, %p2
        \\    %dead_pure = mul %x, 99
        \\    %s0 = add %dup1, %dup2
        \\    %out = add %s0, %v
        \\    ret %out
        \\miss(%w: i64):
        \\    %z = sdiv %w, 0
        \\    ret %z
        \\}
        \\func @loop_sum(%n: i64) -> i64 {
        \\entry:
        \\    jump lp(0, 0)
        \\lp(%i: i64, %acc: i64):
        \\    %go = icmp.ult %i, %n
        \\    branch %go, body, done(%acc)
        \\body:
        \\    %z = xor %i, %i
        \\    %a0 = add %acc, %z
        \\    %ni = add %i, 1
        \\    %na = add %a0, %i
        \\    jump lp(%ni, %na)
        \\done(%res: i64):
        \\    ret %res
        \\}
        \\func @fp_strict(%f: f64) -> i64 {
        \\entry:
        \\    %z0 = const.f64 0.0
        \\    %neg0 = fneg %z0
        \\    %sum = fadd %f, %neg0
        \\    %is_neg = fsignbit %sum
        \\    %nan_v = fdiv %z0, 0.0
        \\    %is_nan = fisnan %nan_v
        \\    %b0 = booltoint.i64 %is_neg
        \\    %b1 = booltoint.i64 %is_nan
        \\    %sh = shl %b1, 1
        \\    %out = or %b0, %sh
        \\    ret %out
        \\}
        \\func @must_trap(%a: i64) -> i64 {
        \\entry:
        \\    %q = sdiv %a, 0
        \\    ret %q
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag_mod.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    // Parse baseline unoptimized copy
    var mod_o0 = try parser.parse(&ctx, src, &diags);
    defer mod_o0.deinit();
    try verifier_mod.verify(&mod_o0, &diags, .{});

    // Parse copy for O1 optimization
    var mod_o1 = try parser.parse(&ctx, src, &diags);
    defer mod_o1.deinit();
    try verifier_mod.verify(&mod_o1, &diags, .{});

    const tgt = target_mod.Target.aarch64_macos;

    var count_before: usize = 0;
    for (mod_o1.functions.items[0].blocks.items) |blk| {
        if (blk.alive) {
            for (blk.insts.items) |iid| {
                if (mod_o1.functions.items[0].insts.items[iid.toIndex().?].alive) count_before += 1;
            }
        }
    }

    var rl = budget_mod.RemarkLog.init(std.testing.allocator, 64);
    defer rl.deinit();
    const stats = try runO1(std.testing.allocator, &mod_o1, tgt, .{}, &rl);
    try std.testing.expect(stats.any_changed);
    try std.testing.expect(mod_o1.isVerified());

    var count_after: usize = 0;
    for (mod_o1.functions.items[0].blocks.items) |blk| {
        if (blk.alive) {
            for (blk.insts.items) |iid| {
                if (mod_o1.functions.items[0].insts.items[iid.toIndex().?].alive) count_after += 1;
            }
        }
    }
    try std.testing.expect(count_after < count_before);

    // 1. Differential check: @opt_const_branch(12) -> (12+5)+(12+5)+30 = 64
    var r0_cb = try interp.runFunction(std.testing.allocator, &mod_o0, "opt_const_branch", &.{.{ .i64_val = 12 }}, .{ .target = tgt });
    defer r0_cb.deinit();
    var r1_cb = try interp.runFunction(std.testing.allocator, &mod_o1, "opt_const_branch", &.{.{ .i64_val = 12 }}, .{ .target = tgt });
    defer r1_cb.deinit();
    try std.testing.expectEqual(@as(u64, 64), r0_cb.status.returned[0].i64_val);
    try std.testing.expectEqual(r0_cb.status.returned[0].i64_val, r1_cb.status.returned[0].i64_val);

    // 2. Differential check: @loop_sum(50) -> 1225
    var r0_lp = try interp.runFunction(std.testing.allocator, &mod_o0, "loop_sum", &.{.{ .i64_val = 50 }}, .{ .target = tgt });
    defer r0_lp.deinit();
    var r1_lp = try interp.runFunction(std.testing.allocator, &mod_o1, "loop_sum", &.{.{ .i64_val = 50 }}, .{ .target = tgt });
    defer r1_lp.deinit();
    try std.testing.expectEqual(@as(u64, 1225), r0_lp.status.returned[0].i64_val);
    try std.testing.expectEqual(r0_lp.status.returned[0].i64_val, r1_lp.status.returned[0].i64_val);

    // 3. Strict IEEE -0.0 + -0.0 (-0.0 -> signbit=1) and NaN -> (1 | 2) = 3; vs +0.0 + -0.0 (+0.0 -> signbit=0) -> 2.
    var r0_fp_neg = try interp.runFunction(std.testing.allocator, &mod_o0, "fp_strict", &.{.{ .f64_bits = 0x8000_0000_0000_0000 }}, .{ .target = tgt });
    defer r0_fp_neg.deinit();
    var r1_fp_neg = try interp.runFunction(std.testing.allocator, &mod_o1, "fp_strict", &.{.{ .f64_bits = 0x8000_0000_0000_0000 }}, .{ .target = tgt });
    defer r1_fp_neg.deinit();
    try std.testing.expectEqual(@as(u64, 3), r0_fp_neg.status.returned[0].i64_val);
    try std.testing.expectEqual(r0_fp_neg.status.returned[0].i64_val, r1_fp_neg.status.returned[0].i64_val);

    var r0_fp_pos = try interp.runFunction(std.testing.allocator, &mod_o0, "fp_strict", &.{.{ .f64_bits = 0 }}, .{ .target = tgt });
    defer r0_fp_pos.deinit();
    var r1_fp_pos = try interp.runFunction(std.testing.allocator, &mod_o1, "fp_strict", &.{.{ .f64_bits = 0 }}, .{ .target = tgt });
    defer r1_fp_pos.deinit();
    try std.testing.expectEqual(@as(u64, 2), r0_fp_pos.status.returned[0].i64_val);
    try std.testing.expectEqual(r0_fp_pos.status.returned[0].i64_val, r1_fp_pos.status.returned[0].i64_val);

    // 4. Preserved trap: @must_trap(42) -> division_by_zero
    var r0_tr = try interp.runFunction(std.testing.allocator, &mod_o0, "must_trap", &.{.{ .i64_val = 42 }}, .{ .target = tgt });
    defer r0_tr.deinit();
    var r1_tr = try interp.runFunction(std.testing.allocator, &mod_o1, "must_trap", &.{.{ .i64_val = 42 }}, .{ .target = tgt });
    defer r1_tr.deinit();
    try std.testing.expectEqualStrings("division_by_zero", r0_tr.status.trapped);
    try std.testing.expectEqualStrings(r0_tr.status.trapped, r1_tr.status.trapped);
}

test "O1 known-bits branch elimination and MemorySSA forwarding/DSE match interpreter semantics" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const interp = @import("../interp/interp.zig");

    const src =
        \\hir 0.1
        \\module @o03_diff
        \\type @pair = struct<i64, i64>
        \\func @kb_branch_and_mem(%x: i64, %y: i64) -> i64 {
        \\entry:
        \\    %m = and %x, 7
        \\    %ok = icmp.ult %m, 8
        \\    branch %ok, fast, slow
        \\fast:
        \\    %p = stackalloc.@pair 1 [align(8)]
        \\    %f0 = fieldaddr.@pair %p, 0
        \\    %f1 = fieldaddr.@pair %p, 1
        \\    store %f0, %x [align(8)]
        \\    store %f0, %y [align(8)]
        \\    store %f1, %m [align(8)]
        \\    %a0 = load.i64 %f0 [align(8)]
        \\    %a1 = load.i64 %f0 [align(8)]
        \\    %b0 = load.i64 %f1 [align(8)]
        \\    %s0 = add %a0, %a1
        \\    %s1 = add %s0, %b0
        \\    ret %s1
        \\slow:
        \\    %z = sdiv %x, 0
        \\    ret %z
        \\}
        \\func @aliased_and_volatile(%cond: bool, %a: i64, %b: i64) -> i64 {
        \\entry:
        \\    %buf = stackalloc.i64 1 [align(8)]
        \\    %c0 = const.i64 5
        \\    store %buf, %c0 [align(8), volatile]
        \\    %alias_ptr = select %cond, %buf, %buf
        \\    store %alias_ptr, %a [align(8)]
        \\    %r_vol = load.i64 %buf [align(8), volatile]
        \\    %r_alias = load.i64 %alias_ptr [align(8)]
        \\    %out = add %r_vol, %r_alias
        \\    %out2 = add %out, %b
        \\    ret %out2
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag_mod.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    var mod_o0 = try parser.parse(&ctx, src, &diags);
    defer mod_o0.deinit();
    try verifier_mod.verify(&mod_o0, &diags, .{});

    var mod_o1 = try parser.parse(&ctx, src, &diags);
    defer mod_o1.deinit();
    try verifier_mod.verify(&mod_o1, &diags, .{});

    const tgt = target_mod.Target.aarch64_macos;
    const stats = try runO1(std.testing.allocator, &mod_o1, tgt, .{}, null);
    try std.testing.expect(stats.any_changed);
    try std.testing.expect(mod_o1.isVerified());

    // `@kb_branch_and_mem`: `slow` branch eliminated & all loads/stores forwarded/DSE'd.
    var live_blocks_f0: usize = 0;
    for (mod_o1.functions.items[0].blocks.items) |blk| {
        if (blk.alive) live_blocks_f0 += 1;
    }
    try std.testing.expectEqual(@as(usize, 1), live_blocks_f0);

    var r0_a = try interp.runFunction(std.testing.allocator, &mod_o0, "kb_branch_and_mem", &.{ .{ .i64_val = 19 }, .{ .i64_val = 100 } }, .{ .target = tgt });
    defer r0_a.deinit();
    var r1_a = try interp.runFunction(std.testing.allocator, &mod_o1, "kb_branch_and_mem", &.{ .{ .i64_val = 19 }, .{ .i64_val = 100 } }, .{ .target = tgt });
    defer r1_a.deinit();
    // 100 + 100 + (19 & 7) = 203
    try std.testing.expectEqual(@as(u64, 203), r0_a.status.returned[0].i64_val);
    try std.testing.expectEqual(r0_a.status.returned[0].i64_val, r1_a.status.returned[0].i64_val);

    var r0_v = try interp.runFunction(std.testing.allocator, &mod_o0, "aliased_and_volatile", &.{ .{ .bool_val = true }, .{ .i64_val = 17 }, .{ .i64_val = 4 } }, .{ .target = tgt });
    defer r0_v.deinit();
    var r1_v = try interp.runFunction(std.testing.allocator, &mod_o1, "aliased_and_volatile", &.{ .{ .bool_val = true }, .{ .i64_val = 17 }, .{ .i64_val = 4 } }, .{ .target = tgt });
    defer r1_v.deinit();
    // volatile store sets 5, store %alias_ptr sets 17 -> volatile load reads 17, %r_alias reads 17 -> 17+17+4 = 38
    try std.testing.expectEqual(@as(u64, 38), r0_v.status.returned[0].i64_val);
    try std.testing.expectEqual(r0_v.status.returned[0].i64_val, r1_v.status.returned[0].i64_val);
}

test "P6.R12 O1: later rounds visit only functions that inlining changed" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const interp = @import("../interp/interp.zig");
    const alloc = std.testing.allocator;
    // Both functions do the same work after inlining. The equal products are found by GVN, behind the
    // pass that folds `k ^ k`, so only a second round removes them.
    const src =
        \\hir 0.1
        \\module @t
        \\func @id(%x: i64) -> i64 {
        \\entry:
        \\    ret %x
        \\}
        \\func @plain(%n: i64) -> i64 [export] {
        \\entry:
        \\    %k = mul %n, %n
        \\    %k2 = mul %n, %n
        \\    %d = xor %k, %k2
        \\    %r = add %d, %n
        \\    ret %r
        \\}
        \\func @grown(%n: i64) -> i64 [export] {
        \\entry:
        \\    %m = call @id(%n)
        \\    %k = mul %n, %n
        \\    %k2 = mul %n, %n
        \\    %d = xor %k, %k2
        \\    %r = add %d, %m
        \\    ret %r
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag_mod.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var live: [2][2]usize = undefined;
    for ([_]bool{ false, true }, &live) |grown_only, *counts| {
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier_mod.verify(&mod, &diags, .{});
        _ = try runO1(alloc, &mod, .x86_64_linux, .{ .repeat_grown_only = grown_only }, null);
        // `id` left the module: every call of it was inlined.
        try std.testing.expectEqual(@as(usize, 2), mod.functions.items.len);
        for (counts, mod.functions.items, [_][]const u8{ "plain", "grown" }) |*n, *f, name| {
            n.* = 0;
            for (f.insts.items) |inst| n.* += @intFromBool(inst.alive);
            var out = try interp.runFunction(alloc, &mod, name, &.{.{ .i64_val = 41 }}, .{});
            defer out.deinit();
            try std.testing.expectEqual(@as(u64, 41), out.status.returned[0].i64_val);
        }
    }
    try std.testing.expectEqual([2]usize{ 1, 1 }, live[0]);
    try std.testing.expectEqual(@as(usize, 1), live[1][1]);
    try std.testing.expect(live[1][0] > 1);
}

test "O1 inliner, LICM, duplicate IV collapse, and irreducible CFG fallback match interpreter" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const interp = @import("../interp/interp.zig");

    const src =
        \\hir 0.1
        \\module @o04_diff
        \\func @scale(%x: i64) -> i64 {
        \\entry:
        \\    %r = mul %x, 5
        \\    ret %r
        \\}
        \\func @sum_with_helper(%n: i64, %k: i64) -> i64 {
        \\entry:
        \\    jump lp(0, 0, 0)
        \\lp(%i: i64, %j: i64, %acc: i64):
        \\    %c = icmp.ult %i, %n
        \\    branch %c, body, done(%acc)
        \\body:
        \\    %h = call @scale(%k)
        \\    %t0 = add %acc, %h
        \\    %t1 = add %t0, %j
        \\    %ni = add %i, 1
        \\    %nj = add %j, 1
        \\    jump lp(%ni, %nj, %t1)
        \\done(%out: i64):
        \\    ret %out
        \\}
        \\func @irred_safe(%c0: bool, %c1: bool, %v: i64) -> i64 {
        \\entry:
        \\    branch %c0, L, R
        \\L:
        \\    %a = call @scale(%v)
        \\    branch %c1, R, exit(%a)
        \\R:
        \\    %b = add %v, 9
        \\    branch %c1, L, exit(%b)
        \\exit(%res: i64):
        \\    ret %res
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag_mod.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    var mod_o0 = try parser.parse(&ctx, src, &diags);
    defer mod_o0.deinit();
    try verifier_mod.verify(&mod_o0, &diags, .{});

    var mod_o1 = try parser.parse(&ctx, src, &diags);
    defer mod_o1.deinit();
    try verifier_mod.verify(&mod_o1, &diags, .{});

    const tgt = target_mod.Target.aarch64_macos;
    const stats = try runO1(std.testing.allocator, &mod_o1, tgt, .{}, null);
    try std.testing.expect(stats.any_changed);
    try std.testing.expect(mod_o1.isVerified());

    // Helper @scale must be inlined out of @sum_with_helper.
    const f_sum = &mod_o1.functions.items[1];
    for (f_sum.blocks.items) |blk| {
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            const inst = f_sum.insts.items[iid.toIndex().?];
            if (inst.alive) {
                try std.testing.expect(@import("../hir/opcodes.zig").fromId(inst.opcode) != .call);
            }
        }
    }

    var r0 = try interp.runFunction(std.testing.allocator, &mod_o0, "sum_with_helper", &.{ .{ .i64_val = 6 }, .{ .i64_val = 4 } }, .{ .target = tgt });
    defer r0.deinit();
    var r1 = try interp.runFunction(std.testing.allocator, &mod_o1, "sum_with_helper", &.{ .{ .i64_val = 6 }, .{ .i64_val = 4 } }, .{ .target = tgt });
    defer r1.deinit();
    // 6*(4*5) + (0+1+2+3+4+5) = 120 + 15 = 135
    try std.testing.expectEqual(@as(u64, 135), r0.status.returned[0].i64_val);
    try std.testing.expectEqual(r0.status.returned[0].i64_val, r1.status.returned[0].i64_val);

    var ri0 = try interp.runFunction(std.testing.allocator, &mod_o0, "irred_safe", &.{ .{ .bool_val = true }, .{ .bool_val = false }, .{ .i64_val = 7 } }, .{ .target = tgt });
    defer ri0.deinit();
    var ri1 = try interp.runFunction(std.testing.allocator, &mod_o1, "irred_safe", &.{ .{ .bool_val = true }, .{ .bool_val = false }, .{ .i64_val = 7 } }, .{ .target = tgt });
    defer ri1.deinit();
    try std.testing.expectEqual(@as(u64, 35), ri0.status.returned[0].i64_val);
    try std.testing.expectEqual(ri0.status.returned[0].i64_val, ri1.status.returned[0].i64_val);
}
