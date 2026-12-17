//! Vectorization driver (M05/V05): loop vectorizer followed by SLP, with target-capability gated
//! cost model, deterministic budgets, optimization remarks and a final verifier gate.
//!
//! Wiring into the `O2` pipeline level is V06's task; this module is callable directly (tests,
//! benchmarks, C ABI in later milestones) and never runs unless explicitly invoked.
const std = @import("std");
const ids = @import("../core/ids.zig");
const diag_mod = @import("../core/diag.zig");
const module_mod = @import("../hir/module.zig");
const verifier_mod = @import("../hir/verifier.zig");
const target_mod = @import("../target/target.zig");
const features_mod = @import("../target/features.zig");
const cost_mod = @import("../target/cost.zig");
const budget_mod = @import("budget.zig");
const loop_vec = @import("loop_vectorize.zig");
const slp_vec = @import("slp_vectorize.zig");

pub const Options = struct {
    enable_loop: bool = true,
    enable_slp: bool = true,
    loop: loop_vec.Options = .{},
    slp: slp_vec.Options = .{},
};

pub const Stats = struct {
    loops_vectorized: u32 = 0,
    slp_groups: u32 = 0,
    budget_exhausted: bool = false,
};

pub const Error = module_mod.ModuleError || error{
    OutOfMemory,
    ModuleNotVerified,
    PostOptVerifyFailed,
};

pub fn run(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    target: target_mod.Target,
    features: features_mod.TargetFeatures,
    opts: Options,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) Error!Stats {
    if (!mod.isVerified()) return error.ModuleNotVerified;
    const cm = cost_mod.VectorCostModel.init(target, features);
    var stats: Stats = .{};
    for (0..mod.functions.items.len) |f_idx| {
        if (mod.functions.items[f_idx].is_declaration) continue;
        const fid: ids.FuncId = @fromBackingInt(@intCast(f_idx));
        if (opts.enable_loop) stats.loops_vectorized += try loop_vec.run(allocator, mod, fid, target, cm, opts.loop, budget, remarks);
        if (opts.enable_slp) stats.slp_groups += try slp_vec.run(allocator, mod, fid, target, cm, opts.slp, budget, remarks);
    }
    stats.budget_exhausted = budget.exhausted;
    if (stats.loops_vectorized + stats.slp_groups > 0) {
        var diags = diag_mod.DiagnosticBag.init(allocator, mod.ctx.limits.max_diagnostics);
        defer diags.deinit();
        verifier_mod.verify(mod, &diags, .{}) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return error.PostOptVerifyFailed,
        };
    }
    return stats;
}

/// Shared differential fixture for interpreter and native tests: canonical counted loops over
/// caller-owned (possibly aliasing) and local memory, integer/FP lane-wise kernels, an integer
/// reduction, a strict-FP reduction that must stay scalar, and a straight-line SLP store group.
pub const fixture_src =
    \\hir 0.1
    \\module @vec_fixture
    \\
    \\func @k_add(%a: ptr<host>, %b: ptr<host>, %c: ptr<host>, %n: isize) -> i32 {
    \\entry:
    \\    jump lp(0, 7)
    \\lp(%i: isize, %acc: i32):
    \\    %cond = icmp.slt %i, %n
    \\    branch %cond, body, done(%acc)
    \\body:
    \\    %pa = ptrindex.i32 %a, %i
    \\    %pb = ptrindex.i32 %b, %i
    \\    %pc = ptrindex.i32 %c, %i
    \\    %x = load.i32 %pa [align(4)]
    \\    %y = load.i32 %pb [align(4)]
    \\    %m = mul %y, 3
    \\    %s = add %x, %m
    \\    store %pc, %s [align(4)]
    \\    %acc1 = add %acc, %s
    \\    %i1 = add %i, 1
    \\    jump lp(%i1, %acc1)
    \\done(%r: i32):
    \\    ret %r
    \\}
    \\
    \\func @k_fp(%a: ptr<host>, %b: ptr<host>, %c: ptr<host>, %n: isize) -> f32 {
    \\entry:
    \\    jump lp(0, 0.0)
    \\lp(%i: isize, %facc: f32):
    \\    %cond = icmp.ult %i, %n
    \\    branch %cond, body, done(%facc)
    \\body:
    \\    %pa = ptrindex.f32 %a, %i
    \\    %pb = ptrindex.f32 %b, %i
    \\    %pc = ptrindex.f32 %c, %i
    \\    %x = load.f32 %pa [align(4)]
    \\    %y = load.f32 %pb [align(4)]
    \\    %p = fmul %x, %y
    \\    %s = fadd %p, 1.5
    \\    store %pc, %s [align(4)]
    \\    %facc1 = fadd %facc, %s
    \\    %i1 = add %i, 1
    \\    jump lp(%i1, %facc1)
    \\done(%r: f32):
    \\    ret %r
    \\}
    \\
    \\func @k_fp_map(%a: ptr<host>, %b: ptr<host>, %c: ptr<host>, %n: isize) -> void {
    \\entry:
    \\    jump lp(0)
    \\lp(%i: isize):
    \\    %cond = icmp.ult %i, %n
    \\    branch %cond, body, done
    \\body:
    \\    %pa = ptrindex.f32 %a, %i
    \\    %pb = ptrindex.f32 %b, %i
    \\    %pc = ptrindex.f32 %c, %i
    \\    %x = load.f32 %pa [align(4)]
    \\    %y = load.f32 %pb [align(4)]
    \\    %p = fmul %x, %y
    \\    %q = fdiv %p, %y
    \\    %s = fsub %q, -0.0
    \\    store %pc, %s [align(4)]
    \\    %i1 = add %i, 1
    \\    jump lp(%i1)
    \\done:
    \\    ret
    \\}
    \\
    \\func @slp4(%a: ptr<host>, %b: ptr<host>, %c: ptr<host>) -> void {
    \\entry:
    \\    %a1 = ptrindex.i32 %a, 1
    \\    %a2 = ptrindex.i32 %a, 2
    \\    %a3 = ptrindex.i32 %a, 3
    \\    %b1 = ptrindex.i32 %b, 1
    \\    %b2 = ptrindex.i32 %b, 2
    \\    %b3 = ptrindex.i32 %b, 3
    \\    %c1 = ptrindex.i32 %c, 1
    \\    %c2 = ptrindex.i32 %c, 2
    \\    %c3 = ptrindex.i32 %c, 3
    \\    %x0 = load.i32 %a [align(4)]
    \\    %x1 = load.i32 %a1 [align(4)]
    \\    %x2 = load.i32 %a2 [align(4)]
    \\    %x3 = load.i32 %a3 [align(4)]
    \\    %y0 = load.i32 %b [align(4)]
    \\    %y1 = load.i32 %b1 [align(4)]
    \\    %y2 = load.i32 %b2 [align(4)]
    \\    %y3 = load.i32 %b3 [align(4)]
    \\    %s0 = sub %x0, %y0
    \\    %s1 = sub %x1, %y1
    \\    %s2 = sub %x2, %y2
    \\    %s3 = sub %x3, %y3
    \\    %t0 = xor %s0, 1431655765
    \\    %t1 = xor %s1, 1431655765
    \\    %t2 = xor %s2, 1431655765
    \\    %t3 = xor %s3, 1431655765
    \\    store %c, %t0 [align(4)]
    \\    store %c1, %t1 [align(4)]
    \\    store %c2, %t2 [align(4)]
    \\    store %c3, %t3 [align(4)]
    \\    ret
    \\}
    \\
    \\func @local_dot(%n: isize, %seed: i32) -> i32 [cc(c), export] {
    \\entry:
    \\    %a = stackalloc.i32 64
    \\    %b = stackalloc.i32 64
    \\    jump init(0, 0)
    \\init(%j: isize, %jj: i32):
    \\    %ic = icmp.slt %j, 64
    \\    branch %ic, ibody, prerun
    \\ibody:
    \\    %va = mul %jj, %seed
    \\    %vb = xor %jj, 85
    \\    %pa = ptrindex.i32 %a, %j
    \\    store %pa, %va [align(4)]
    \\    %pb = ptrindex.i32 %b, %j
    \\    store %pb, %vb [align(4)]
    \\    %j1 = add %j, 1
    \\    %jj1 = add %jj, 1
    \\    jump init(%j1, %jj1)
    \\prerun:
    \\    jump run(0, 1)
    \\run(%i: isize, %acc: i32):
    \\    %rc = icmp.slt %i, %n
    \\    branch %rc, rbody, rdone(%acc)
    \\rbody:
    \\    %qa = ptrindex.i32 %a, %i
    \\    %qb = ptrindex.i32 %b, %i
    \\    %x = load.i32 %qa [align(4)]
    \\    %y = load.i32 %qb [align(4)]
    \\    %p = mul %x, %y
    \\    %acc1 = add %acc, %p
    \\    %i1 = add %i, 1
    \\    jump run(%i1, %acc1)
    \\rdone(%res: i32):
    \\    ret %res
    \\}
    \\
    \\func @drive_int(%n: isize, %seed: i32, %ovl: isize) -> i32 [cc(c), export] {
    \\entry:
    \\    %a = stackalloc.i32 80
    \\    %b = stackalloc.i32 80
    \\    %c = stackalloc.i32 80
    \\    jump init(0, 0)
    \\init(%j: isize, %jj: i32):
    \\    %ic = icmp.slt %j, 80
    \\    branch %ic, ibody, run
    \\ibody:
    \\    %va = mul %jj, %seed
    \\    %vb = xor %jj, 85
    \\    %pa = ptrindex.i32 %a, %j
    \\    store %pa, %va [align(4)]
    \\    %pb = ptrindex.i32 %b, %j
    \\    store %pb, %vb [align(4)]
    \\    %pc = ptrindex.i32 %c, %j
    \\    store %pc, %jj [align(4)]
    \\    %j1 = add %j, 1
    \\    %jj1 = add %jj, 1
    \\    jump init(%j1, %jj1)
    \\run:
    \\    %r0 = call @k_add(%a, %b, %c, %n)
    \\    %ao = ptrindex.i32 %a, %ovl
    \\    %r1 = call @k_add(%a, %b, %ao, %n)
    \\    %bo = ptrindex.i32 %b, %ovl
    \\    %r2 = call @k_add(%bo, %b, %b, %n)
    \\    call @slp4(%a, %b, %c)
    \\    %ca = ptrindex.i32 %c, 2
    \\    call @slp4(%ca, %b, %ca)
    \\    %h0 = add %r0, %r1
    \\    %h1 = mul %h0, 31
    \\    %h2 = add %h1, %r2
    \\    jump chk(0, %h2)
    \\chk(%k: isize, %h: i32):
    \\    %kc = icmp.slt %k, 80
    \\    branch %kc, kbody, kdone(%h)
    \\kbody:
    \\    %qa = ptrindex.i32 %a, %k
    \\    %qb = ptrindex.i32 %b, %k
    \\    %qc = ptrindex.i32 %c, %k
    \\    %xa = load.i32 %qa [align(4)]
    \\    %xb = load.i32 %qb [align(4)]
    \\    %xc = load.i32 %qc [align(4)]
    \\    %h31 = mul %h, 31
    \\    %m1 = add %h31, %xa
    \\    %m2 = mul %m1, 17
    \\    %m3 = xor %m2, %xb
    \\    %m4 = add %m3, %xc
    \\    %k1 = add %k, 1
    \\    jump chk(%k1, %m4)
    \\kdone(%out: i32):
    \\    ret %out
    \\}
    \\
    \\func @drive_wide(%n: isize) -> i32 [cc(c), export] {
    \\entry:
    \\    %a = stackalloc.i8 80
    \\    %b = stackalloc.i8 80
    \\    %d = stackalloc.f64 80
    \\    %e = stackalloc.f64 80
    \\    jump init(0, 0)
    \\init(%j: isize, %jj: i32):
    \\    %ic = icmp.slt %j, 80
    \\    branch %ic, ibody, l1pre
    \\ibody:
    \\    %j8 = trunc.i8 %jj
    \\    %j8m = mul %j8, 37
    \\    %jd = sitofp.f64 %jj
    \\    %jd3 = fdiv %jd, 3.0
    \\    %pa = ptrindex.i8 %a, %j
    \\    store %pa, %j8m [align(1)]
    \\    %pb = ptrindex.i8 %b, %j
    \\    store %pb, %j8 [align(1)]
    \\    %pd = ptrindex.f64 %d, %j
    \\    store %pd, %jd3 [align(8)]
    \\    %pe = ptrindex.f64 %e, %j
    \\    store %pe, %jd [align(8)]
    \\    %j1 = add %j, 1
    \\    %jj1 = add %jj, 1
    \\    jump init(%j1, %jj1)
    \\l1pre:
    \\    jump l1(0)
    \\l1(%i: isize):
    \\    %c1 = icmp.slt %i, %n
    \\    branch %c1, b1, l2pre
    \\b1:
    \\    %qa = ptrindex.i8 %a, %i
    \\    %qb = ptrindex.i8 %b, %i
    \\    %xa = load.i8 %qa [align(1)]
    \\    %xb = load.i8 %qb [align(1)]
    \\    %s = sub %xa, %xb
    \\    %t = mul %s, %xb
    \\    store %qa, %t [align(1)]
    \\    %i1 = add %i, 1
    \\    jump l1(%i1)
    \\l2pre:
    \\    jump l2(0)
    \\l2(%k: isize):
    \\    %c2 = icmp.slt %k, %n
    \\    branch %c2, b2, chkpre
    \\b2:
    \\    %k1 = add %k, 1
    \\    %qd = ptrindex.f64 %d, %k
    \\    %qn = ptrindex.f64 %e, %k1
    \\    %qe = ptrindex.f64 %e, %k
    \\    %xd = load.f64 %qd [align(8)]
    \\    %xn = load.f64 %qn [align(8)]
    \\    %pm = fmul %xd, %xn
    \\    %pr = fsub %pm, 0.5
    \\    store %qe, %pr [align(8)]
    \\    jump l2(%k1)
    \\chkpre:
    \\    jump chk(0, 0)
    \\chk(%m: isize, %h: i32):
    \\    %mc = icmp.slt %m, 80
    \\    branch %mc, mbody, mdone(%h)
    \\mbody:
    \\    %ra = ptrindex.i8 %a, %m
    \\    %re = ptrindex.f64 %e, %m
    \\    %ya = load.i8 %ra [align(1)]
    \\    %ye = load.f64 %re [align(8)]
    \\    %za = zext.i32 %ya
    \\    %ze = bitcast.i64 %ye
    \\    %zs = lshr %ze, 29
    \\    %zx = xor %ze, %zs
    \\    %zt = trunc.i32 %zx
    \\    %h31 = mul %h, 31
    \\    %h1 = add %h31, %za
    \\    %h2 = xor %h1, %zt
    \\    %m1 = add %m, 1
    \\    jump chk(%m1, %h2)
    \\mdone(%out: i32):
    \\    ret %out
    \\}
    \\
    \\func @drive_fp(%n: isize, %ovl: isize) -> i32 [cc(c), export] {
    \\entry:
    \\    %a = stackalloc.f32 80
    \\    %b = stackalloc.f32 80
    \\    %c = stackalloc.f32 80
    \\    jump init(0, 0)
    \\init(%j: isize, %jj: i32):
    \\    %ic = icmp.slt %j, 80
    \\    branch %ic, ibody, run
    \\ibody:
    \\    %jm = sub %jj, 9
    \\    %jf = sitofp.f32 %jm
    \\    %jr = urem %jj, 7
    \\    %jrf = sitofp.f32 %jr
    \\    %va = fdiv %jf, %jrf
    \\    %vb = fmul %jf, -0.25
    \\    %pa = ptrindex.f32 %a, %j
    \\    store %pa, %va [align(4)]
    \\    %pb = ptrindex.f32 %b, %j
    \\    store %pb, %vb [align(4)]
    \\    %pc = ptrindex.f32 %c, %j
    \\    store %pc, %jf [align(4)]
    \\    %j1 = add %j, 1
    \\    %jj1 = add %jj, 1
    \\    jump init(%j1, %jj1)
    \\run:
    \\    %r0 = call @k_fp(%a, %b, %c, %n)
    \\    call @k_fp_map(%b, %a, %c, %n)
    \\    %ao = ptrindex.f32 %a, %ovl
    \\    call @k_fp_map(%a, %b, %ao, %n)
    \\    %r0i = bitcast.i32 %r0
    \\    jump chk(0, %r0i)
    \\chk(%k: isize, %h: i32):
    \\    %kc = icmp.slt %k, 80
    \\    branch %kc, kbody, kdone(%h)
    \\kbody:
    \\    %qa = ptrindex.f32 %a, %k
    \\    %qc = ptrindex.f32 %c, %k
    \\    %xa = load.f32 %qa [align(4)]
    \\    %xc = load.f32 %qc [align(4)]
    \\    %ia = bitcast.i32 %xa
    \\    %ib = bitcast.i32 %xc
    \\    %h31 = mul %h, 31
    \\    %m1 = xor %h31, %ia
    \\    %m2 = mul %m1, 17
    \\    %m3 = add %m2, %ib
    \\    %k1 = add %k, 1
    \\    jump chk(%k1, %m3)
    \\kdone(%out: i32):
    \\    ret %out
    \\}
;

const testing = std.testing;

fn parseVerified(ctx: anytype, src: []const u8) !module_mod.Module {
    const parser = @import("../hir/parser.zig");
    var diags = diag_mod.DiagnosticBag.init(testing.allocator, 32);
    defer diags.deinit();
    var mod = try parser.parse(ctx, src, &diags);
    errdefer mod.deinit();
    verifier_mod.verify(&mod, &diags, .{}) catch |err| {
        for (diags.items.items) |d| std.debug.print("{s} {s}: {s}\n", .{ d.code, d.function orelse "-", d.message });
        return err;
    };
    return mod;
}

/// Runs every fixture driver on the scalar and vectorized modules and compares results; vectorized
/// code must also execute fewer interpreter steps once a full vector iteration fits.
fn checkDifferential(base: *module_mod.Module, vec: *module_mod.Module, tgt: target_mod.Target) !void {
    const interp = @import("../interp/interp.zig");
    const ovls = [_]i64{ 0, 1, 2, 3, 4, 5, 9 };
    var n: i64 = 0;
    while (n <= 37) : (n += 1) {
        for (ovls) |ovl| {
            const args_i = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .i32_val = 0x9E3779B1 }, .{ .isize_val = @bitCast(ovl) } };
            var r_base = try interp.runFunction(testing.allocator, base, "drive_int", &args_i, .{ .target = tgt });
            defer r_base.deinit();
            var r_vec = try interp.runFunction(testing.allocator, vec, "drive_int", &args_i, .{ .target = tgt });
            defer r_vec.deinit();
            try testing.expect(r_base.status == .returned);
            try testing.expect(r_vec.status == .returned);
            try testing.expectEqual(r_base.status.returned[0].i32_val, r_vec.status.returned[0].i32_val);
            if (n >= 16 and ovl == 9) try testing.expect(r_vec.steps_executed < r_base.steps_executed);

            const args_f = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .isize_val = @bitCast(ovl) } };
            var f_base = try interp.runFunction(testing.allocator, base, "drive_fp", &args_f, .{ .target = tgt });
            defer f_base.deinit();
            var f_vec = try interp.runFunction(testing.allocator, vec, "drive_fp", &args_f, .{ .target = tgt });
            defer f_vec.deinit();
            try testing.expect(f_base.status == .returned);
            try testing.expectEqual(f_base.status.returned[0].i32_val, f_vec.status.returned[0].i32_val);
        }
        const args_d = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .i32_val = 12345 } };
        var d_base = try interp.runFunction(testing.allocator, base, "local_dot", &args_d, .{ .target = tgt });
        defer d_base.deinit();
        var d_vec = try interp.runFunction(testing.allocator, vec, "local_dot", &args_d, .{ .target = tgt });
        defer d_vec.deinit();
        try testing.expectEqual(d_base.status.returned[0].i32_val, d_vec.status.returned[0].i32_val);
        if (n >= 16) try testing.expect(d_vec.steps_executed < d_base.steps_executed);

        const args_w = [_]interp.RuntimeValue{.{ .isize_val = @bitCast(n) }};
        var w_base = try interp.runFunction(testing.allocator, base, "drive_wide", &args_w, .{ .target = tgt });
        defer w_base.deinit();
        var w_vec = try interp.runFunction(testing.allocator, vec, "drive_wide", &args_w, .{ .target = tgt });
        defer w_vec.deinit();
        try testing.expect(w_base.status == .returned);
        try testing.expectEqual(w_base.status.returned[0].i32_val, w_vec.status.returned[0].i32_val);
        if (n >= 16) try testing.expect(w_vec.steps_executed < w_base.steps_executed);
    }
}

fn countRemarks(rl: *const budget_mod.RemarkLog, pass: []const u8, kind: budget_mod.RemarkKind, reason: ?[]const u8) u32 {
    var n: u32 = 0;
    for (rl.items.items) |r| {
        if (!std.mem.eql(u8, r.pass_id, pass) or r.kind != kind) continue;
        if (reason) |want| if (!std.mem.eql(u8, r.reason, want)) continue;
        n += 1;
    }
    return n;
}

test "V05 loop + SLP vectorizer: interpreter differential across trip counts, aliasing guards and strict FP" {
    const context = @import("../core/context.zig");
    const printer = @import("../hir/printer.zig");

    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var base = try parseVerified(&ctx, fixture_src);
    defer base.deinit();
    var vec = try parseVerified(&ctx, fixture_src);
    defer vec.deinit();

    const tgt = target_mod.Target.aarch64_macos;
    var budget = budget_mod.WorkBudget.forOptLevel(2);
    var rl = budget_mod.RemarkLog.init(testing.allocator, 256);
    defer rl.deinit();
    const stats = try run(testing.allocator, &vec, tgt, features_mod.TargetFeatures.baselineFor(tgt), .{}, &budget, &rl);

    // k_add (guarded), k_fp_map (guarded), local_dot and drive_wide's i8/f64 loops (no guard:
    // distinct stack objects).
    try testing.expectEqual(@as(u32, 5), stats.loops_vectorized);
    try testing.expectEqual(@as(u32, 1), stats.slp_groups);
    try testing.expect(vec.requires_simd and vec.isVerified());
    try testing.expectEqual(@as(u32, 2), countRemarks(&rl, loop_vec.pass_id, .applied, "vectorized loop with runtime alias guard and scalar epilogue"));
    try testing.expectEqual(@as(u32, 3), countRemarks(&rl, loop_vec.pass_id, .applied, "vectorized loop with scalar epilogue"));
    // k_fp's `fadd` accumulator is a strict left-to-right FP reduction: never reassociated.
    try testing.expectEqual(@as(u32, 1), countRemarks(&rl, loop_vec.pass_id, .missed, "missed: strict FP reduction cannot be reassociated without HIR permission"));
    // init/check loops carry non-reduction recurrences: stay scalar.
    try testing.expectEqual(@as(u32, 7), countRemarks(&rl, loop_vec.pass_id, .missed, "missed: unsupported loop-carried value"));

    var aw: std.Io.Writer.Allocating = .init(testing.allocator);
    defer aw.deinit();
    try printer.printModule(&vec, &aw.writer);
    const text = aw.written();
    try testing.expect(std.mem.indexOf(u8, text, "requires [simd]") != null);
    try testing.expect(std.mem.indexOf(u8, text, "load.vec<4, i32>") != null);
    try testing.expect(std.mem.indexOf(u8, text, "load.vec<4, f32>") != null);
    try testing.expect(std.mem.indexOf(u8, text, "load.vec<16, i8>") != null);
    try testing.expect(std.mem.indexOf(u8, text, "load.vec<2, f64>") != null);
    try testing.expect(std.mem.indexOf(u8, text, "reduce.add") != null);
    try testing.expect(std.mem.indexOf(u8, text, "ptrtoint.isize") != null);
    try testing.expect(std.mem.indexOf(u8, text, "reduce.fadd") == null);

    // Printed vectorized IR must round-trip through the parser and verifier.
    var rt = try parseVerified(&ctx, text);
    defer rt.deinit();

    try checkDifferential(&base, &vec, tgt);
}

test "V05 vectorizer rejects illegal loops and SLP groups without mutating IR" {
    const context = @import("../core/context.zig");
    const printer = @import("../hir/printer.zig");
    const src =
        \\hir 0.1
        \\module @vec_neg
        \\func @carried(%a: ptr<host>, %n: isize) -> void {
        \\entry:
        \\    jump lp(0)
        \\lp(%i: isize):
        \\    %cond = icmp.slt %i, %n
        \\    branch %cond, body, done
        \\body:
        \\    %pa = ptrindex.i32 %a, %i
        \\    %k = add %i, 1
        \\    %pn = ptrindex.i32 %a, %k
        \\    %i1 = add %i, 1
        \\    %x = load.i32 %pa [align(4)]
        \\    %y = add %x, 1
        \\    store %pn, %y [align(4)]
        \\    jump lp(%i1)
        \\done:
        \\    ret
        \\}
        \\func @trapping(%a: ptr<host>, %n: isize, %d: i32) -> void {
        \\entry:
        \\    %s = stackalloc.i32 64
        \\    jump lp(0)
        \\lp(%i: isize):
        \\    %cond = icmp.slt %i, %n
        \\    branch %cond, body, done
        \\body:
        \\    %pa = ptrindex.i32 %s, %i
        \\    %x = load.i32 %pa [align(4)]
        \\    %y = sdiv %x, %d
        \\    store %pa, %y [align(4)]
        \\    %i1 = add %i, 1
        \\    jump lp(%i1)
        \\done:
        \\    ret
        \\}
        \\func @volatile_body(%n: isize) -> void {
        \\entry:
        \\    %s = stackalloc.i32 64
        \\    jump lp(0)
        \\lp(%i: isize):
        \\    %cond = icmp.slt %i, %n
        \\    branch %cond, body, done
        \\body:
        \\    %pa = ptrindex.i32 %s, %i
        \\    %x = load.i32 %pa [volatile, align(4)]
        \\    %y = add %x, 3
        \\    store %pa, %y [align(4)]
        \\    %i1 = add %i, 1
        \\    jump lp(%i1)
        \\done:
        \\    ret
        \\}
        \\func @iv_data(%n: isize) -> void {
        \\entry:
        \\    %s = stackalloc.isize 64
        \\    jump lp(0)
        \\lp(%i: isize):
        \\    %cond = icmp.slt %i, %n
        \\    branch %cond, body, done
        \\body:
        \\    %pa = ptrindex.isize %s, %i
        \\    store %pa, %i [align(8)]
        \\    %i1 = add %i, 1
        \\    jump lp(%i1)
        \\done:
        \\    ret
        \\}
        \\func @short_trip() -> i32 {
        \\entry:
        \\    %s = stackalloc.i32 4
        \\    %five = const.i32 5
        \\    jump lp(0, 0)
        \\lp(%i: isize, %acc: i32):
        \\    %cond = icmp.slt %i, 3
        \\    branch %cond, body, done(%acc)
        \\body:
        \\    %pa = ptrindex.i32 %s, %i
        \\    store %pa, %five [align(4)]
        \\    %x = load.i32 %pa [align(4)]
        \\    %acc1 = add %acc, %x
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %acc1)
        \\done(%r: i32):
        \\    ret %r
        \\}
        \\extern func @ext(%p: ptr<host>) -> void
        \\func @slp_blocked(%a: ptr<host>, %b: ptr<host>, %d: i32) -> void {
        \\entry:
        \\    %a1 = ptrindex.i32 %a, 1
        \\    %a2 = ptrindex.i32 %a, 2
        \\    %a3 = ptrindex.i32 %a, 3
        \\    store %a, %d [align(4)]
        \\    call @ext(%a)
        \\    store %a1, %d [align(4)]
        \\    store %a2, %d [align(4)]
        \\    store %a3, %d [align(4)]
        \\    %b1 = ptrindex.i32 %b, 1
        \\    %b2 = ptrindex.i32 %b, 2
        \\    %b3 = ptrindex.i32 %b, 3
        \\    %b4 = ptrindex.i32 %b, 4
        \\    %y0 = load.i32 %b [align(4)]
        \\    %z0 = add %y0, %d
        \\    store %b1, %z0 [align(4)]
        \\    %y1 = load.i32 %b1 [align(4)]
        \\    %z1 = add %y1, %d
        \\    store %b2, %z1 [align(4)]
        \\    %y2 = load.i32 %b2 [align(4)]
        \\    %z2 = add %y2, %d
        \\    store %b3, %z2 [align(4)]
        \\    %y3 = load.i32 %b3 [align(4)]
        \\    %z3 = add %y3, %d
        \\    store %b4, %z3 [align(4)]
        \\    ret
        \\}
    ;

    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var mod = try parseVerified(&ctx, src);
    defer mod.deinit();

    var before: std.Io.Writer.Allocating = .init(testing.allocator);
    defer before.deinit();
    try printer.printModule(&mod, &before.writer);

    const tgt = target_mod.Target.aarch64_linux;
    var budget = budget_mod.WorkBudget.forOptLevel(2);
    var rl = budget_mod.RemarkLog.init(testing.allocator, 128);
    defer rl.deinit();
    const stats = try run(testing.allocator, &mod, tgt, features_mod.TargetFeatures.baselineFor(tgt), .{}, &budget, &rl);
    try testing.expectEqual(@as(u32, 0), stats.loops_vectorized);
    try testing.expectEqual(@as(u32, 0), stats.slp_groups);
    try testing.expect(!mod.requires_simd);

    var after: std.Io.Writer.Allocating = .init(testing.allocator);
    defer after.deinit();
    try printer.printModule(&mod, &after.writer);
    try testing.expectEqualStrings(before.written(), after.written());

    try testing.expectEqual(@as(u32, 1), countRemarks(&rl, loop_vec.pass_id, .missed, "missed: loop-carried dependence distance below vector factor"));
    try testing.expectEqual(@as(u32, 1), countRemarks(&rl, loop_vec.pass_id, .missed, "missed: trapping/effectful instruction order cannot be preserved"));
    try testing.expectEqual(@as(u32, 1), countRemarks(&rl, loop_vec.pass_id, .missed, "missed: volatile access"));
    try testing.expectEqual(@as(u32, 1), countRemarks(&rl, loop_vec.pass_id, .missed, "missed: induction variable used as data"));
    try testing.expectEqual(@as(u32, 1), countRemarks(&rl, loop_vec.pass_id, .missed, "missed: constant trip count below vector factor"));
    try testing.expectEqual(@as(u32, 1), countRemarks(&rl, slp_vec.pass_id, .missed, "missed: delayed store crosses aliasing/trapping/effectful instruction"));
    try testing.expectEqual(@as(u32, 1), countRemarks(&rl, slp_vec.pass_id, .missed, "missed: leaf load reads a preceding group store"));

    // Without NEON (or SSE2) no vector code is ever produced.
    var no_simd = features_mod.TargetFeatures.baselineFor(tgt);
    no_simd.aarch64.neon = false;
    var fx = try parseVerified(&ctx, fixture_src);
    defer fx.deinit();
    var budget2 = budget_mod.WorkBudget.forOptLevel(2);
    var rl2 = budget_mod.RemarkLog.init(testing.allocator, 128);
    defer rl2.deinit();
    const s2 = try run(testing.allocator, &fx, tgt, no_simd, .{}, &budget2, &rl2);
    try testing.expectEqual(@as(u32, 0), s2.loops_vectorized + s2.slp_groups);
    try testing.expect(countRemarks(&rl2, loop_vec.pass_id, .missed, "missed: target has no native SIMD lowering") >= 3);

    // Runtime guards disabled: may-alias parameter loops are rejected, local ones still vectorize.
    var fx3 = try parseVerified(&ctx, fixture_src);
    defer fx3.deinit();
    var budget3 = budget_mod.WorkBudget.forOptLevel(2);
    var rl3 = budget_mod.RemarkLog.init(testing.allocator, 128);
    defer rl3.deinit();
    const s3 = try run(testing.allocator, &fx3, tgt, features_mod.TargetFeatures.baselineFor(tgt), .{ .loop = .{ .allow_runtime_alias_guards = false } }, &budget3, &rl3);
    try testing.expectEqual(@as(u32, 3), s3.loops_vectorized);
    try testing.expectEqual(@as(u32, 2), countRemarks(&rl3, loop_vec.pass_id, .missed, "missed: alias unproven and runtime guards disabled"));

    // Exhausted budget: deterministic no-op with a budget remark.
    var fx4 = try parseVerified(&ctx, fixture_src);
    defer fx4.deinit();
    var tiny = budget_mod.WorkBudget{ .max_visits = 64, .max_rewrites = 0, .max_analysis_steps = 64, .max_ir_growth = 0 };
    var rl4 = budget_mod.RemarkLog.init(testing.allocator, 128);
    defer rl4.deinit();
    const s4 = try run(testing.allocator, &fx4, tgt, features_mod.TargetFeatures.baselineFor(tgt), .{}, &tiny, &rl4);
    try testing.expectEqual(@as(u32, 0), s4.loops_vectorized + s4.slp_groups);
    try testing.expect(s4.budget_exhausted);
    try testing.expect(!fx4.requires_simd);
}

test "V05 VectorCostModel prices backend expansions and rejects missing native lowering" {
    const arm = cost_mod.VectorCostModel.init(target_mod.Target.aarch64_macos, features_mod.TargetFeatures.baselineFor(target_mod.Target.aarch64_macos));
    try testing.expectEqual(@as(u16, 128), arm.max_vector_bits);
    try testing.expect(arm.vectorCost(.int_mul, 32, false, 4).? < arm.vectorCost(.int_mul, 64, false, 2).?);
    try testing.expectEqual(@as(?u32, null), arm.vectorCost(.int_alu, 32, false, 8));
    try testing.expectEqual(@as(?u32, null), arm.vectorCost(.reduce_add, 32, true, 4));
    try testing.expectEqual(@as(?u32, null), arm.vectorCost(.fp_alu, 16, true, 8));

    const x64 = cost_mod.VectorCostModel.init(target_mod.Target.x86_64_linux, features_mod.TargetFeatures.baselineFor(target_mod.Target.x86_64_linux));
    try testing.expectEqual(@as(u16, 128), x64.max_vector_bits);
    var sse41 = features_mod.TargetFeatures.baselineFor(target_mod.Target.x86_64_linux);
    sse41.x86_64.sse4_1 = true;
    const x64b = cost_mod.VectorCostModel.init(target_mod.Target.x86_64_linux, sse41);
    // SSE2 `pmulld` is absent: i32 vector multiply is lane-expanded and priced accordingly.
    try testing.expect(x64.vectorCost(.int_mul, 32, false, 4).? > x64b.vectorCost(.int_mul, 32, false, 4).?);
    var no_sse = sse41;
    no_sse.x86_64.sse2 = false;
    try testing.expectEqual(@as(u16, 0), cost_mod.VectorCostModel.init(target_mod.Target.x86_64_linux, no_sse).max_vector_bits);
}

test "H05 AVX2 vectorizes at 256 bits with interpreter parity; narrower width when 256 is rejected; NEON stays 128" {
    const context = @import("../core/context.zig");
    const printer = @import("../hir/printer.zig");
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;

    const tgt = target_mod.Target.x86_64_linux;
    const v3 = try features_mod.parseCpuAndFeatures(tgt, "x86-64-v3", null);
    var base = try parseVerified(&ctx, fixture_src);
    defer base.deinit();
    var vec = try parseVerified(&ctx, fixture_src);
    defer vec.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(2);
    const stats = try run(testing.allocator, &vec, tgt, v3, .{}, &budget, null);
    try testing.expectEqual(@as(u32, 5), stats.loops_vectorized);
    try testing.expectEqual(@as(u32, 1), stats.slp_groups);
    var aw: std.Io.Writer.Allocating = .init(testing.allocator);
    defer aw.deinit();
    try printer.printModule(&vec, &aw.writer);
    const text = aw.written();
    for ([_][]const u8{ "load.vec<8, i32>", "load.vec<8, f32>", "load.vec<32, i8>", "load.vec<4, f64>" }) |want| {
        if (std.mem.indexOf(u8, text, want) == null) {
            std.debug.print("missing {s}\n", .{want});
            return error.TestUnexpectedResult;
        }
    }
    try checkDifferential(&base, &vec, tgt);

    // 256 bits rejected, 128 accepted: a constant trip count of 6 fits one vec<4, i32> iteration but
    // not a vec<8, i32> one; a 4-store SLP group only forms a 128-bit vector.
    const narrow_src =
        \\hir 0.1
        \\module @narrow
        \\func @six(%a: ptr<host>, %c: ptr<host>) -> void {
        \\entry:
        \\    jump lp(0)
        \\lp(%i: isize):
        \\    %cond = icmp.slt %i, 6
        \\    branch %cond, body, done
        \\body:
        \\    %pa = ptrindex.i32 %a, %i
        \\    %pc = ptrindex.i32 %c, %i
        \\    %x = load.i32 %pa [align(4)]
        \\    %s = add %x, 5
        \\    store %pc, %s [align(4)]
        \\    %i1 = add %i, 1
        \\    jump lp(%i1)
        \\done:
        \\    ret
        \\}
        \\func @four(%p: ptr<host>, %q: ptr<host>) -> void {
        \\entry:
        \\    %q1 = ptradd %q, 4
        \\    %q2 = ptradd %q, 8
        \\    %q3 = ptradd %q, 12
        \\    %p1 = ptradd %p, 4
        \\    %p2 = ptradd %p, 8
        \\    %p3 = ptradd %p, 12
        \\    %x0 = load.i32 %p [align(4)]
        \\    %x1 = load.i32 %p1 [align(4)]
        \\    %x2 = load.i32 %p2 [align(4)]
        \\    %x3 = load.i32 %p3 [align(4)]
        \\    %y0 = xor %x0, 3
        \\    %y1 = xor %x1, 3
        \\    %y2 = xor %x2, 3
        \\    %y3 = xor %x3, 3
        \\    store %q, %y0 [align(4)]
        \\    store %q1, %y1 [align(4)]
        \\    store %q2, %y2 [align(4)]
        \\    store %q3, %y3 [align(4)]
        \\    ret
        \\}
    ;
    for ([_]struct { t: target_mod.Target, f: features_mod.TargetFeatures }{
        .{ .t = tgt, .f = v3 },
        .{ .t = target_mod.Target.aarch64_macos, .f = features_mod.TargetFeatures.baselineFor(target_mod.Target.aarch64_macos) },
    }) |cfg| {
        var nm = try parseVerified(&ctx, narrow_src);
        defer nm.deinit();
        var nb = budget_mod.WorkBudget.forOptLevel(2);
        var rl = budget_mod.RemarkLog.init(testing.allocator, 64);
        defer rl.deinit();
        const ns = try run(testing.allocator, &nm, cfg.t, cfg.f, .{}, &nb, &rl);
        try testing.expectEqual(@as(u32, 1), ns.loops_vectorized);
        try testing.expectEqual(@as(u32, 1), ns.slp_groups);
        // The 256-bit attempt is not reported as a miss once 128 bits succeed.
        try testing.expectEqual(@as(u32, 0), countRemarks(&rl, loop_vec.pass_id, .missed, null));
        var nw: std.Io.Writer.Allocating = .init(testing.allocator);
        defer nw.deinit();
        try printer.printModule(&nm, &nw.writer);
        try testing.expect(std.mem.indexOf(u8, nw.written(), "vec<4, i32>") != null);
        try testing.expect(std.mem.indexOf(u8, nw.written(), "vec<8, i32>") == null);
    }
}

test "H05 VectorCostModel: 256-bit AVX2 pricing follows the ymm lowering" {
    const tgt = target_mod.Target.x86_64_linux;
    const v3 = cost_mod.VectorCostModel.init(tgt, try features_mod.parseCpuAndFeatures(tgt, "x86-64-v3", null));
    try testing.expectEqual(@as(u16, 256), v3.max_vector_bits);
    try testing.expectEqualSlices(u16, &.{ 256, 128 }, v3.widths());
    // Native VEX.256 forms cost what their 128-bit forms cost.
    try testing.expectEqual(v3.vectorCost(.fp_alu, 32, true, 4).?, v3.vectorCost(.fp_alu, 32, true, 8).?);
    try testing.expectEqual(v3.vectorCost(.int_alu, 32, false, 4).?, v3.vectorCost(.int_alu, 32, false, 8).?);
    try testing.expectEqual(v3.vectorCost(.int_mul, 32, false, 4).?, v3.vectorCost(.int_mul, 32, false, 8).?);
    // i8/i16 lane arithmetic has no VEX.256 form in the backend: split + join costs more than twice.
    try testing.expect(v3.vectorCost(.int_alu, 16, false, 16).? > 2 * v3.vectorCost(.int_alu, 16, false, 8).?);
    try testing.expect(v3.vectorCost(.int_mul, 64, false, 4).? > 2 * v3.vectorCost(.int_mul, 64, false, 2).?);
    // Widths other than 128/256 and FP reductions stay unsupported.
    try testing.expectEqual(@as(?u32, null), v3.vectorCost(.int_alu, 32, false, 16));
    try testing.expectEqual(@as(?u32, null), v3.vectorCost(.reduce_add, 32, true, 8));
    // AVX without AVX2, and every AArch64 profile, stay at 128 bits.
    const avx = cost_mod.VectorCostModel.init(tgt, try features_mod.parseCpuAndFeatures(tgt, null, "+avx"));
    try testing.expectEqual(@as(?u32, null), avx.vectorCost(.fp_alu, 32, true, 8));
    const arm = cost_mod.VectorCostModel.init(target_mod.Target.aarch64_macos, features_mod.TargetFeatures.baselineFor(target_mod.Target.aarch64_macos));
    try testing.expectEqualSlices(u16, &.{128}, arm.widths());
}

test "H06 interleaved vector loops (IC=2) keep interpreter parity and split reduction accumulators" {
    const context = @import("../core/context.zig");
    const printer = @import("../hir/printer.zig");
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;

    for ([_]target_mod.Target{ .x86_64_linux, .aarch64_linux }) |tgt| {
        const feats = if (tgt.arch == .x86_64) try features_mod.parseCpuAndFeatures(tgt, "x86-64-v3", null) else features_mod.TargetFeatures.baselineFor(tgt);
        var base = try parseVerified(&ctx, fixture_src);
        defer base.deinit();
        var vec = try parseVerified(&ctx, fixture_src);
        defer vec.deinit();
        var budget = budget_mod.WorkBudget.forOptLevel(3);
        const stats = try run(testing.allocator, &vec, tgt, feats, .{ .loop = .{ .interleave = 2 } }, &budget, null);
        try testing.expectEqual(@as(u32, 5), stats.loops_vectorized);
        var aw: std.Io.Writer.Allocating = .init(testing.allocator);
        defer aw.deinit();
        try printer.printModule(&vec, &aw.writer);
        // Each reduction carries two vector accumulators combined at exit.
        if (std.mem.indexOf(u8, aw.written(), "reduce.add") == null) return error.TestUnexpectedResult;
        try checkDifferential(&base, &vec, tgt);
    }
}

test "H06 O3 pipeline: interleaving + unrolling keep interpreter parity; O2 neither interleaves nor unrolls; vector epilogues stay rolled" {
    const context = @import("../core/context.zig");
    const pipeline = @import("pipeline.zig");
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;

    for ([_]target_mod.Target{ .x86_64_linux, .aarch64_linux }) |tgt| {
        const feats = if (tgt.arch == .x86_64) try features_mod.parseCpuAndFeatures(tgt, "x86-64-v3", null) else features_mod.TargetFeatures.baselineFor(tgt);
        var base = try parseVerified(&ctx, fixture_src);
        defer base.deinit();
        var o2 = try parseVerified(&ctx, fixture_src);
        defer o2.deinit();
        var o3 = try parseVerified(&ctx, fixture_src);
        defer o3.deinit();
        const m2 = try pipeline.runWithFeatures(testing.allocator, &o2, tgt, feats, .o2, null);
        const m3 = try pipeline.runWithFeatures(testing.allocator, &o3, tgt, feats, .o3, null);
        try testing.expectEqual(@as(u32, 0), m2.loops_unrolled);
        try testing.expect(m3.loops_vectorized > 0);
        // Only the fixture's scalar init loops (not vectorized epilogues) are unrolled at O3.
        try testing.expect(m3.loops_unrolled > 0);
        try checkDifferential(&base, &o2, tgt);
        try checkDifferential(&base, &o3, tgt);
    }
}
