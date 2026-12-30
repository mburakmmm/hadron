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
const cond_store = @import("cond_store.zig");
const slp_vec = @import("slp_vectorize.zig");

pub const Options = struct {
    enable_loop: bool = true,
    enable_slp: bool = true,
    loop: loop_vec.Options = .{},
    slp: slp_vec.Options = .{},
    /// Restricts the run to these functions (indices of `Module.functions`).
    only: ?[]const bool = null,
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
        if (opts.only) |o| if (!o[f_idx]) continue;
        const fid: ids.FuncId = @fromBackingInt(@intCast(f_idx));
        var own = budget.renewed();
        if (opts.enable_loop) stats.loops_vectorized += try loop_vec.run(allocator, mod, fid, target, cm, opts.loop, &own, remarks);
        if (opts.enable_loop) _ = try cond_store.run(mod, &mod.functions.items[f_idx]);
        if (opts.enable_slp) stats.slp_groups += try slp_vec.run(allocator, mod, fid, target, cm, opts.slp, &own, remarks);
        budget.record(own);
        try mod.functions.items[f_idx].trimSlack(mod.ctx.allocator);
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
    \\func @k_fp(%a: ptr<host>, %b: ptr<host>, %c: ptr<host>, %n: isize) -> f32 [export] {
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
    return checkDifferentialFrom(base, vec, tgt, 16);
}

/// As `checkDifferential`; vectorized loops must run fewer interpreter steps from `fast_from`
/// elements on (one full vector trip: VF * interleave).
fn checkDifferentialFrom(base: *module_mod.Module, vec: *module_mod.Module, tgt: target_mod.Target, fast_from: i64) !void {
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
            if (n >= fast_from and ovl == 9) try testing.expect(r_vec.steps_executed < r_base.steps_executed);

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
        if (n >= fast_from) try testing.expect(d_vec.steps_executed < d_base.steps_executed);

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
    try testing.expectEqual(v3.vectorCost(.int_alu, 16, false, 8).?, v3.vectorCost(.int_alu, 16, false, 16).?);
    // i8 multiplication has no VEX.256 form in the backend: split + join costs more than twice.
    try testing.expect(v3.vectorCost(.int_mul, 8, false, 32).? > 2 * v3.vectorCost(.int_mul, 8, false, 16).?);
    // P6.X: i64 multiplication has one, dearer than one of i32 and cheaper than two halves.
    try testing.expect(v3.vectorCost(.int_mul, 64, false, 4).? > v3.vectorCost(.int_mul, 32, false, 8).?);
    try testing.expect(v3.vectorCost(.int_mul, 64, false, 4).? < 2 * v3.vectorCost(.int_mul, 64, false, 2).?);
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

test "M05P/P4.3 interleave 4: interpreter parity; more than 2 copies only for small bodies; CPU models pick the counts" {
    const context = @import("../core/context.zig");
    const printer = @import("../hir/printer.zig");
    const pipeline = @import("pipeline.zig");
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;

    // 1. IC=4 on the H06 fixture (reductions, guarded copies, FP loops) keeps interpreter parity,
    //    with and without the small-body limit.
    for ([_]target_mod.Target{ .x86_64_linux, .aarch64_linux }) |tgt| {
        for ([_]?[]const u8{ null, "x86-64-v3" }) |cpu| {
            if (cpu != null and tgt.arch != .x86_64) continue;
            const feats = try features_mod.parseCpuAndFeatures(tgt, cpu, null);
            for ([_]u32{ 0, 8 }) |max_ops| {
                var base = try parseVerified(&ctx, fixture_src);
                defer base.deinit();
                var vec = try parseVerified(&ctx, fixture_src);
                defer vec.deinit();
                var budget = budget_mod.WorkBudget.forOptLevel(3);
                const stats = try run(testing.allocator, &vec, tgt, feats, .{ .loop = .{ .interleave = 4, .wide_interleave_max_ops = max_ops } }, &budget, null);
                try testing.expectEqual(@as(u32, 5), stats.loops_vectorized);
                // One vector trip: 4 copies of 4 (128-bit) or 8 (AVX2) i32 lanes.
                try checkDifferentialFrom(&base, &vec, tgt, if (cpu != null) 32 else 16);
            }
        }
    }

    // 2. A 2-operation body gets 4 copies, a 10-operation body 2 (limit 8), both 4 without a limit.
    const src =
        \\hir 0.1
        \\module @ic
        \\func @small(%a: ptr<host>, %n: isize) -> i32 {
        \\entry:
        \\    jump lp(0, 0)
        \\lp(%i: isize, %acc: i32):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done(%acc)
        \\body:
        \\    %p = ptrindex.i32 %a, %i
        \\    %x = load.i32 %p [align(4)]
        \\    %acc1 = add %acc, %x
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %acc1)
        \\done(%r: i32):
        \\    ret %r
        \\}
        \\func @big(%a: ptr<host>, %b: ptr<host>, %n: isize) -> i32 {
        \\entry:
        \\    jump lp(0)
        \\lp(%i: isize):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %pa = ptrindex.i32 %a, %i
        \\    %pb = ptrindex.i32 %b, %i
        \\    %x = load.i32 %pa [align(4)]
        \\    %y = load.i32 %pb [align(4)]
        \\    %t1 = add %x, %y
        \\    %t2 = xor %t1, %x
        \\    %t3 = sub %t2, %y
        \\    %t4 = and %t3, %t1
        \\    %t5 = or %t4, %t2
        \\    %t6 = add %t5, %t3
        \\    %t7 = xor %t6, %t4
        \\    store %pb, %t7 [align(4)]
        \\    %i1 = add %i, 1
        \\    jump lp(%i1)
        \\done:
        \\    ret 0
        \\}
    ;
    const Case = struct { max_ops: u32, small: usize, big: usize };
    for ([_]Case{ .{ .max_ops = 8, .small = 4, .big = 2 }, .{ .max_ops = 0, .small = 4, .big = 4 } }) |c| {
        var m = try parseVerified(&ctx, src);
        defer m.deinit();
        var budget = budget_mod.WorkBudget.forOptLevel(3);
        const tgt = target_mod.Target.aarch64_linux;
        const stats = try run(testing.allocator, &m, tgt, features_mod.TargetFeatures.baselineFor(tgt), .{ .loop = .{ .interleave = 4, .wide_interleave_max_ops = c.max_ops } }, &budget, null);
        try testing.expectEqual(@as(u32, 2), stats.loops_vectorized);
        var aw: std.Io.Writer.Allocating = .init(testing.allocator);
        defer aw.deinit();
        try printer.printModule(&m, &aw.writer);
        const text = aw.written();
        const split = std.mem.indexOf(u8, text, "func @big").?;
        // One vector load per copy in `small`; two per copy in `big` (plus one `ic=1` vector epilogue copy).
        try testing.expectEqual(c.small + 1, std.mem.count(u8, text[0..split], "load.vec<4, i32>"));
        try testing.expectEqual(2 * (c.big + 1), std.mem.count(u8, text[split..], "load.vec<4, i32>"));
    }

    // 2b. Address registers: a 4-stream copy loop (4 operations) keeps 4 copies within 16 address
    //     registers but drops to 2 with 12 (x86-64), where 4 streams * 4 copies would not fit.
    const cp4 =
        \\hir 0.1
        \\module @cp4
        \\func @cp(%a: ptr<host>, %b: ptr<host>, %c: ptr<host>, %d: ptr<host>, %n: isize) -> i32 {
        \\entry:
        \\    jump lp(0)
        \\lp(%i: isize):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %pa = ptrindex.i32 %a, %i
        \\    %pb = ptrindex.i32 %b, %i
        \\    %pc = ptrindex.i32 %c, %i
        \\    %pd = ptrindex.i32 %d, %i
        \\    %x = load.i32 %pa [align(4)]
        \\    %y = load.i32 %pc [align(4)]
        \\    store %pb, %x [align(4)]
        \\    store %pd, %y [align(4)]
        \\    %i1 = add %i, 1
        \\    jump lp(%i1)
        \\done:
        \\    ret 0
        \\}
    ;
    for ([_]struct { regs: u32, ic: usize }{ .{ .regs = 0, .ic = 4 }, .{ .regs = 16, .ic = 4 }, .{ .regs = 12, .ic = 2 } }) |c| {
        var m = try parseVerified(&ctx, cp4);
        defer m.deinit();
        var budget = budget_mod.WorkBudget.forOptLevel(3);
        const tgt = target_mod.Target.x86_64_linux;
        const stats = try run(testing.allocator, &m, tgt, features_mod.TargetFeatures.baselineFor(tgt), .{ .loop = .{ .interleave = 4, .wide_interleave_max_ops = 8, .wide_interleave_addr_regs = c.regs } }, &budget, null);
        try testing.expectEqual(@as(u32, 1), stats.loops_vectorized);
        var aw: std.Io.Writer.Allocating = .init(testing.allocator);
        defer aw.deinit();
        try printer.printModule(&m, &aw.writer);
        try testing.expectEqual(2 * (c.ic + 1), std.mem.count(u8, aw.written(), "load.vec<4, i32>"));
    }

    // Streams are distinct base pointers, not accesses: `big` loads and stores through %b (3
    // accesses, 2 streams), so 8 address registers still allow 4 copies.
    {
        var m = try parseVerified(&ctx, src);
        defer m.deinit();
        var budget = budget_mod.WorkBudget.forOptLevel(3);
        const tgt = target_mod.Target.x86_64_linux;
        _ = try run(testing.allocator, &m, tgt, features_mod.TargetFeatures.baselineFor(tgt), .{ .loop = .{ .interleave = 4, .wide_interleave_addr_regs = 8 } }, &budget, null);
        var aw: std.Io.Writer.Allocating = .init(testing.allocator);
        defer aw.deinit();
        try printer.printModule(&m, &aw.writer);
        const text = aw.written();
        try testing.expectEqual(@as(usize, 10), std.mem.count(u8, text[std.mem.indexOf(u8, text, "func @big").?..], "load.vec<4, i32>"));
    }
    // Through the pipeline: x86-64 (12 address registers) keeps 2 copies of the 4-stream loop at O3,
    // Apple M (24) takes 4.
    for ([_]struct { tgt: target_mod.Target, ic: usize }{ .{ .tgt = .x86_64_linux, .ic = 2 }, .{ .tgt = .aarch64_macos, .ic = 4 } }) |c| {
        var m = try parseVerified(&ctx, cp4);
        defer m.deinit();
        _ = try pipeline.runWithFeatures(testing.allocator, &m, c.tgt, features_mod.TargetFeatures.baselineFor(c.tgt), .o3, null);
        var aw: std.Io.Writer.Allocating = .init(testing.allocator);
        defer aw.deinit();
        try printer.printModule(&m, &aw.writer);
        try testing.expectEqual(2 * (c.ic + 1), std.mem.count(u8, aw.written(), "load.vec<4, i32>"));
    }

    // 3. The pipeline takes the counts from the CPU model: Apple M and generic x86-64 interleave 4
    //    small loops, generic AArch64 keeps 2; O2 follows it too (P6.R11).
    const Pick = struct { tgt: target_mod.Target, cpu: ?[]const u8, copies: usize };
    for ([_]Pick{
        .{ .tgt = .aarch64_macos, .cpu = null, .copies = 4 },
        .{ .tgt = .aarch64_linux, .cpu = "apple-m4", .copies = 4 },
        .{ .tgt = .aarch64_linux, .cpu = null, .copies = 2 },
        .{ .tgt = .aarch64_linux, .cpu = "neoverse-n1", .copies = 2 },
        .{ .tgt = .x86_64_linux, .cpu = null, .copies = 4 },
        .{ .tgt = .x86_64_linux, .cpu = "znver4", .copies = 4 },
    }) |pk| {
        const feats = try features_mod.parseCpuAndFeatures(pk.tgt, pk.cpu, null);
        const vt: []const u8 = if (feats == .x86_64 and feats.x86_64.avx2) "load.vec<8, i32>" else "load.vec<4, i32>";
        for ([_]pipeline.OptLevel{ .o2, .o3 }) |lvl| {
            var m = try parseVerified(&ctx, src);
            defer m.deinit();
            const metrics = try pipeline.runWithFeatures(testing.allocator, &m, pk.tgt, feats, lvl, null);
            try testing.expectEqual(@as(u32, 2), metrics.loops_vectorized);
            var aw: std.Io.Writer.Allocating = .init(testing.allocator);
            defer aw.deinit();
            try printer.printModule(&m, &aw.writer);
            const text = aw.written();
            const split = std.mem.indexOf(u8, text, "func @big").?;
            try testing.expectEqual(pk.copies + 1, std.mem.count(u8, text[0..split], vt));
            try testing.expectEqual(@as(usize, 6), std.mem.count(u8, text[split..], vt));
        }
    }

    // 4. The O3 unroll budget also comes from the CPU model: a 3-round xorshift body (not
    //    vectorizable: carried state) fits 2 copies in generic AArch64's 64-instruction budget and 4
    //    in Apple M's 128; each copy has one `mul`, plus one in the scalar remainder loop.
    const xs =
        \\hir 0.1
        \\module @un
        \\func @h(%n: isize, %s0: i64) -> i64 {
        \\entry:
        \\    jump lp(0, %s0)
        \\lp(%i: isize, %s: i64):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done(%s)
        \\body:
        \\    %a1 = lshr %s, 12
        \\    %s1 = xor %s, %a1
        \\    %a2 = shl %s1, 25
        \\    %s2 = xor %s1, %a2
        \\    %a3 = lshr %s2, 27
        \\    %s3 = xor %s2, %a3
        \\    %b1 = lshr %s3, 13
        \\    %t1 = xor %s3, %b1
        \\    %b2 = shl %t1, 7
        \\    %t2 = xor %t1, %b2
        \\    %b3 = lshr %t2, 17
        \\    %t3 = xor %t2, %b3
        \\    %c1 = lshr %t3, 11
        \\    %u1 = xor %t3, %c1
        \\    %c2 = shl %u1, 5
        \\    %u2 = xor %u1, %c2
        \\    %c3 = lshr %u2, 29
        \\    %u3 = xor %u2, %c3
        \\    %s4 = mul %u3, 0x2545f4914f6cdd1d
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %s4)
        \\done(%r: i64):
        \\    ret %r
        \\}
    ;
    for ([_]struct { cpu: ?[]const u8, muls: usize }{ .{ .cpu = null, .muls = 3 }, .{ .cpu = "apple-m4", .muls = 5 } }) |u| {
        const tgt = target_mod.Target.aarch64_linux;
        const feats = try features_mod.parseCpuAndFeatures(tgt, u.cpu, null);
        var base = try parseVerified(&ctx, xs);
        defer base.deinit();
        var m = try parseVerified(&ctx, xs);
        defer m.deinit();
        const metrics = try pipeline.runWithFeatures(testing.allocator, &m, tgt, feats, .o3, null);
        try testing.expectEqual(@as(u32, 1), metrics.loops_unrolled);
        var aw: std.Io.Writer.Allocating = .init(testing.allocator);
        defer aw.deinit();
        try printer.printModule(&m, &aw.writer);
        try testing.expectEqual(u.muls, std.mem.count(u8, aw.written(), " mul "));
        const interp = @import("../interp/interp.zig");
        for ([_]i64{ 0, 1, 2, 3, 4, 5, 7, 8, 9, 13 }) |n| {
            const args = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .i64_val = 0x9E3779B97F4A7C15 } };
            var rb = try interp.runFunction(testing.allocator, &base, "h", &args, .{ .target = tgt });
            defer rb.deinit();
            var rm = try interp.runFunction(testing.allocator, &m, "h", &args, .{ .target = tgt });
            defer rm.deinit();
            try testing.expectEqual(rb.status.returned[0].i64_val, rm.status.returned[0].i64_val);
        }
    }
}

test "M05P/P4.2 min/max reductions: integer icmp+select and fmin/fmax vectorize on every target with bit-exact interpreter parity; strict folds stay scalar" {
    const context = @import("../core/context.zig");
    const printer = @import("../hir/printer.zig");
    const interp = @import("../interp/interp.zig");
    const io = testing.io;
    const src = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/minmax_red.hir", testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(src);
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var base = try parseVerified(&ctx, src);
    defer base.deinit();

    const Kernel = struct { name: []const u8, ty: enum { i8, i16, i32, i64, f32, f64 }, vectorized: bool };
    const kernels = [_]Kernel{
        .{ .name = "smin_i32", .ty = .i32, .vectorized = true },  .{ .name = "smax_i32", .ty = .i32, .vectorized = true },
        .{ .name = "umin_i8", .ty = .i8, .vectorized = true },    .{ .name = "smax_i8", .ty = .i8, .vectorized = true },
        .{ .name = "umax_i16", .ty = .i16, .vectorized = true },  .{ .name = "smin_i16", .ty = .i16, .vectorized = true },
        .{ .name = "smin_i64", .ty = .i64, .vectorized = true },  .{ .name = "umax_i64", .ty = .i64, .vectorized = true },
        .{ .name = "umin_u32", .ty = .i32, .vectorized = true },  .{ .name = "fmin_f32", .ty = .f32, .vectorized = true },
        .{ .name = "fmax_f32", .ty = .f32, .vectorized = true },  .{ .name = "fmin_f64", .ty = .f64, .vectorized = true },
        .{ .name = "fmax_f64", .ty = .f64, .vectorized = true },  .{ .name = "fminnum_f32", .ty = .f32, .vectorized = false },
        .{ .name = "fsum_f32", .ty = .f32, .vectorized = false }, .{ .name = "eqsel_i32", .ty = .i32, .vectorized = false },
        .{ .name = "mms_i32", .ty = .i32, .vectorized = true },
    };
    const lens = [_]i64{ 0, 1, 2, 3, 5, 7, 8, 15, 16, 17, 31, 32, 33, 63, 64, 65, 70 };
    const seeds = [_]u64{ 0x9E3779B97F4A7C15, 0x2545F4914F6CDD1D };

    const Cfg = struct { t: target_mod.Target, cpu: ?[]const u8, ic: u32 };
    for ([_]Cfg{
        .{ .t = .aarch64_macos, .cpu = null, .ic = 1 },
        .{ .t = .aarch64_linux, .cpu = null, .ic = 2 },
        .{ .t = .x86_64_linux, .cpu = null, .ic = 1 },
        .{ .t = .x86_64_linux, .cpu = "x86-64-v3", .ic = 2 },
    }) |cfg| {
        const feats = try features_mod.parseCpuAndFeatures(cfg.t, cfg.cpu, null);
        var vec = try parseVerified(&ctx, src);
        defer vec.deinit();
        var budget = budget_mod.WorkBudget.forOptLevel(3);
        var rl = budget_mod.RemarkLog.init(testing.allocator, 256);
        defer rl.deinit();
        const stats = try run(testing.allocator, &vec, cfg.t, feats, .{ .loop = .{ .interleave = cfg.ic } }, &budget, &rl);
        // 14 kernels; the `d_*` fill loops carry a non-reduction recurrence and stay scalar.
        try testing.expectEqual(@as(u32, 14), stats.loops_vectorized);
        try testing.expectEqual(@as(u32, 1), countRemarks(&rl, loop_vec.pass_id, .missed, "missed: operation has no native vector lowering"));
        try testing.expectEqual(@as(u32, 1), countRemarks(&rl, loop_vec.pass_id, .missed, "missed: strict FP reduction cannot be reassociated without HIR permission"));
        try testing.expect(vec.isVerified());
        var aw: std.Io.Writer.Allocating = .init(testing.allocator);
        defer aw.deinit();
        try printer.printModule(&vec, &aw.writer);
        const text = aw.written();
        for ([_][]const u8{ "reduce.min.s", "reduce.min.u", "reduce.max.s", "reduce.max.u", "reduce.fmin", "reduce.fmax", "vselect" }) |want| {
            if (std.mem.indexOf(u8, text, want) == null) {
                std.debug.print("missing {s}\n", .{want});
                return error.TestUnexpectedResult;
            }
        }
        // No vector FP add/mul fold was introduced (fsum stays a strict left fold).
        try testing.expect(std.mem.indexOf(u8, text, "reduce.fadd") == null);
        var rt = try parseVerified(&ctx, text);
        defer rt.deinit();

        for (kernels) |k| {
            const dname = try std.fmt.allocPrint(testing.allocator, "d_{s}", .{k.name});
            defer testing.allocator.free(dname);
            const inits: [3]interp.RuntimeValue = switch (k.ty) {
                .i8 => .{ .{ .i8_val = 0 }, .{ .i8_val = 0xff }, .{ .i8_val = 0x80 } },
                .i16 => .{ .{ .i16_val = 0 }, .{ .i16_val = 0xffff }, .{ .i16_val = 0x8000 } },
                .i32 => .{ .{ .i32_val = 0 }, .{ .i32_val = 0xffffffff }, .{ .i32_val = 0x80000000 } },
                .i64 => .{ .{ .i64_val = 0 }, .{ .i64_val = 0xffffffffffffffff }, .{ .i64_val = 0x8000000000000000 } },
                // A NaN with a payload (kept bit-exactly by a zero-trip loop), -0 and a number.
                .f32 => .{ .{ .f32_bits = 0x7fa00042 }, .{ .f32_bits = 0x80000000 }, .{ .f32_bits = 0x40600000 } },
                .f64 => .{ .{ .f64_bits = 0x7ff4000000000042 }, .{ .f64_bits = 0x8000000000000000 }, .{ .f64_bits = 0x400c000000000000 } },
            };
            for (lens) |n| for (seeds) |seed| for (inits) |init| {
                const args = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .i64_val = seed }, init };
                var rb = try interp.runFunction(testing.allocator, &base, dname, &args, .{ .target = cfg.t });
                defer rb.deinit();
                var rv = try interp.runFunction(testing.allocator, &vec, dname, &args, .{ .target = cfg.t });
                defer rv.deinit();
                try testing.expect(rb.status == .returned and rv.status == .returned);
                if (!rb.status.returned[0].eqlBits(rv.status.returned[0])) {
                    std.debug.print("{s} {s} n={d} seed={x}: scalar {any} vector {any}\n", .{ cfg.t.canonical_triple, k.name, n, seed, rb.status.returned[0], rv.status.returned[0] });
                    return error.TestUnexpectedResult;
                }
                if (n == 64) {
                    if (k.vectorized) try testing.expect(rv.steps_executed < rb.steps_executed) else try testing.expectEqual(rb.steps_executed, rv.steps_executed);
                }
            };
        }
    }

    // P6.R5: integer min/max has a 256-bit form; `fmin`/`fmax` with its fix-up has only a 128-bit one.
    const v3 = cost_mod.VectorCostModel.init(.x86_64_linux, try features_mod.parseCpuAndFeatures(.x86_64_linux, "x86-64-v3", null));
    try testing.expect(v3.vectorCost(.int_minmax, 32, false, 8) != null);
    try testing.expectEqual(@as(?u32, null), v3.vectorCost(.fp_minmax, 32, true, 8));
    try testing.expect(v3.vectorCost(.int_minmax, 32, false, 4) != null);
    try testing.expect(v3.vectorCost(.fp_minmax, 64, true, 2) != null);
    try testing.expectEqual(@as(?u32, null), v3.vectorCost(.fp_minmax, 32, false, 4));
    try testing.expectEqual(@as(?u32, null), v3.vectorCost(.int_minmax, 32, true, 4));
}

test "M05P/P4.4 vector shifts: constant in-range shl/lshr/ashr vectorize where the target has an immediate form, with interpreter parity; variable and out-of-range amounts stay scalar" {
    const context = @import("../core/context.zig");
    const printer = @import("../hir/printer.zig");
    const interp = @import("../interp/interp.zig");
    const pipeline = @import("pipeline.zig");
    const io = testing.io;
    const src = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/vec_shift.hir", testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(src);
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var base = try parseVerified(&ctx, src);
    defer base.deinit();

    // Every `d_*` driver of the fixture (kernel name after the prefix).
    var names: std.ArrayList([]const u8) = .empty;
    defer names.deinit(testing.allocator);
    var lines = std.mem.splitScalar(u8, src, '\n');
    while (lines.next()) |line| {
        if (!std.mem.startsWith(u8, line, "func @d_")) continue;
        const end = std.mem.indexOfScalar(u8, line, '(').?;
        try names.append(testing.allocator, line["func @d_".len..end]);
    }
    try testing.expectEqual(@as(usize, 56), names.items.len);

    // Expected vector form per target: NEON has immediate shifts for every lane size; SSE2/AVX2 have
    // no byte shifts and no 64-bit arithmetic right shift.
    const Expect = struct {
        fn vectorizes(is_x86: bool, name: []const u8) bool {
            if (!is_x86) return true;
            if (std.mem.indexOf(u8, name, "i8") != null) return false;
            return !std.mem.eql(u8, name[0..@min(name.len, 9)], "ashr_i64_");
        }
    };
    const lens = [_]i64{ 0, 1, 2, 3, 7, 8, 15, 16, 17, 31, 32, 33, 64, 65, 70 };
    const seeds = [_]u64{ 0x9E3779B97F4A7C15, 0x2545F4914F6CDD1D };
    const Cfg = struct { t: target_mod.Target, cpu: ?[]const u8, ic: u32 };
    for ([_]Cfg{
        .{ .t = .aarch64_macos, .cpu = null, .ic = 1 },
        .{ .t = .aarch64_linux, .cpu = null, .ic = 2 },
        .{ .t = .x86_64_linux, .cpu = null, .ic = 1 },
        .{ .t = .x86_64_linux, .cpu = "x86-64-v3", .ic = 2 },
    }) |cfg| {
        const is_x86 = cfg.t.arch == .x86_64;
        const feats = try features_mod.parseCpuAndFeatures(cfg.t, cfg.cpu, null);
        var vec = try parseVerified(&ctx, src);
        defer vec.deinit();
        var budget = budget_mod.WorkBudget.forOptLevel(3);
        var rl = budget_mod.RemarkLog.init(testing.allocator, 1024);
        defer rl.deinit();
        _ = try run(testing.allocator, &vec, cfg.t, feats, .{ .loop = .{ .interleave = cfg.ic } }, &budget, &rl);
        try testing.expect(vec.isVerified());
        // oobl_shl_i32 (32), oobl_lshr_i16 (16), oobl_ashr_i8 (-1 = 255) and var_shl_i32 (argument).
        try testing.expectEqual(@as(u32, 4), countRemarks(&rl, loop_vec.pass_id, .missed, "missed: shift amount is not a constant below the element width"));
        var aw: std.Io.Writer.Allocating = .init(testing.allocator);
        defer aw.deinit();
        try printer.printModule(&vec, &aw.writer);
        var rt = try parseVerified(&ctx, aw.written());
        defer rt.deinit();
        var n_vec: u32 = 0;
        for (names.items) |k| {
            const dname = try std.fmt.allocPrint(testing.allocator, "d_{s}", .{k});
            defer testing.allocator.free(dname);
            for (lens) |n| for (seeds) |seed| {
                const args = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .i64_val = seed } };
                var rb = try interp.runFunction(testing.allocator, &base, dname, &args, .{ .target = cfg.t });
                defer rb.deinit();
                var rv = try interp.runFunction(testing.allocator, &rt, dname, &args, .{ .target = cfg.t });
                defer rv.deinit();
                try testing.expect(rb.status == .returned and rv.status == .returned);
                if (!rb.status.returned[0].eqlBits(rv.status.returned[0])) {
                    std.debug.print("{s} {s} n={d} seed={x}: scalar {any} vector {any}\n", .{ cfg.t.canonical_triple, k, n, seed, rb.status.returned[0], rv.status.returned[0] });
                    return error.TestUnexpectedResult;
                }
                if (n == 64) {
                    const want = Expect.vectorizes(is_x86, k);
                    const got = rv.steps_executed < rb.steps_executed;
                    if (want != got) {
                        std.debug.print("{s} {s}: vectorized={} expected {}\n", .{ cfg.t.canonical_triple, k, got, want });
                        return error.TestUnexpectedResult;
                    }
                    if (got and seed == seeds[0]) n_vec += 1;
                }
            };
        }
        try testing.expectEqual(@as(u32, if (is_x86) 38 else 56), n_vec);
    }

    // A pure-scalar pipeline input whose body O1 rewrites (`mul %x1, 2`) leaves dead instructions in
    // the block list; the vectorizer skips them (the three-point stencil vectorizes at O2).
    for ([_]target_mod.Target{ .aarch64_macos, .x86_64_linux }) |tgt| {
        var o2 = try parseVerified(&ctx, src);
        defer o2.deinit();
        var rl = budget_mod.RemarkLog.init(testing.allocator, 4096);
        defer rl.deinit();
        _ = try pipeline.runWithFeatures(testing.allocator, &o2, tgt, features_mod.TargetFeatures.baselineFor(tgt), .o2, &rl);
        const sym = o2.symbols.lookup("stencil_i32").?;
        var fi: ?usize = null;
        for (o2.functions.items, 0..) |f, idx| {
            if (ids.SymbolId.eql(f.name, sym)) fi = idx;
        }
        var found = false;
        for (rl.items.items) |r| {
            if (std.mem.eql(u8, r.pass_id, loop_vec.pass_id) and r.kind == .applied and r.func.toIndex().? == fi.?) found = true;
        }
        try testing.expect(found);
        for (lens) |n| for (seeds) |seed| {
            const args = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .i64_val = seed } };
            var rb = try interp.runFunction(testing.allocator, &base, "d_stencil_i32", &args, .{ .target = tgt });
            defer rb.deinit();
            var rv = try interp.runFunction(testing.allocator, &o2, "d_stencil_i32", &args, .{ .target = tgt });
            defer rv.deinit();
            try testing.expect(rb.status == .returned and rv.status == .returned);
            try testing.expect(rb.status.returned[0].eqlBits(rv.status.returned[0]));
        };
    }
}

test "M05P/P4.4 if-conversion: hammock loop bodies become selects and vectorize after O1 (diamond, triangle, nested, sequential, FP predicates, conditional reductions) with interpreter parity; trapping or unsafe arms stay branches" {
    const context = @import("../core/context.zig");
    const interp = @import("../interp/interp.zig");
    const pipeline = @import("pipeline.zig");
    const io = testing.io;
    const src = try std.Io.Dir.cwd().readFileAlloc(io, "tests/fixtures/if_conv.hir", testing.allocator, .limited(1 << 20));
    defer testing.allocator.free(src);
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var base = try parseVerified(&ctx, src);
    defer base.deinit();

    var names: std.ArrayList([]const u8) = .empty;
    defer names.deinit(testing.allocator);
    var lines = std.mem.splitScalar(u8, src, '\n');
    while (lines.next()) |line| {
        if (!std.mem.startsWith(u8, line, "func @d_")) continue;
        const end = std.mem.indexOfScalar(u8, line, '(').?;
        try names.append(testing.allocator, line["func @d_".len..end]);
    }
    try testing.expectEqual(@as(usize, 33), names.items.len);
    // Converted but a mixed add/xor recurrence (stays scalar); never converted: a trapping
    // division and loads of memory the iteration does not access before the branch; a single-block
    // select reduction whose mask is computed after the add is not vectorized.
    const scalar_converted = [_][]const u8{"mixed_i64"};
    const unconverted = [_][]const u8{ "cdiv_i32", "cload_i32", "lateguard_i32", "latemask_i32" };

    const lens = [_]i64{ 0, 1, 2, 3, 7, 8, 15, 16, 17, 31, 33, 64, 70 };
    const seeds = [_]u64{ 0x9E3779B97F4A7C15, 0x2545F4914F6CDD1D };
    const Cfg = struct { t: target_mod.Target, cpu: ?[]const u8, level: pipeline.OptLevel };
    var n_conv: u32 = 0;
    for ([_]Cfg{
        .{ .t = .aarch64_macos, .cpu = null, .level = .o2 },
        .{ .t = .aarch64_linux, .cpu = null, .level = .o3 },
        .{ .t = .x86_64_linux, .cpu = null, .level = .o2 },
        .{ .t = .x86_64_linux, .cpu = "x86-64-v3", .level = .o3 },
    }) |cfg| {
        const feats = try features_mod.parseCpuAndFeatures(cfg.t, cfg.cpu, null);
        var opt = try parseVerified(&ctx, src);
        defer opt.deinit();
        var rl = budget_mod.RemarkLog.init(testing.allocator, 1 << 16);
        defer rl.deinit();
        _ = try pipeline.runWithFeatures(testing.allocator, &opt, cfg.t, feats, cfg.level, &rl);
        try testing.expect(opt.isVerified());
        for (names.items) |k| {
            const fi = funcIndex(&opt, k).?;
            var converted = false;
            var vectorized = false;
            for (rl.items.items) |r| {
                if (!std.mem.eql(u8, r.pass_id, loop_vec.pass_id) or r.kind != .applied or r.func.toIndex().? != fi) continue;
                if (std.mem.startsWith(u8, r.reason, "if-converted")) converted = true else vectorized = true;
            }
            var want_conv = true;
            var want_vec = true;
            for (scalar_converted) |x| {
                if (std.mem.eql(u8, x, k)) want_vec = false;
            }
            for (unconverted) |x| {
                if (std.mem.eql(u8, x, k)) {
                    want_vec = false;
                    want_conv = false;
                }
            }
            if (cfg.level == .o2 and cfg.t.arch == .aarch64 and want_conv) n_conv += 1;
            if (converted != want_conv or vectorized != want_vec) {
                std.debug.print("{s} {s}: converted={} vectorized={} expected {} {}\n", .{ cfg.t.canonical_triple, k, converted, vectorized, want_conv, want_vec });
                return error.TestUnexpectedResult;
            }
            const dname = try std.fmt.allocPrint(testing.allocator, "d_{s}", .{k});
            defer testing.allocator.free(dname);
            for (lens) |n| for (seeds) |seed| {
                const args = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .i64_val = seed } };
                var rb = try interp.runFunction(testing.allocator, &base, dname, &args, .{ .target = cfg.t });
                defer rb.deinit();
                var rv = try interp.runFunction(testing.allocator, &opt, dname, &args, .{ .target = cfg.t });
                defer rv.deinit();
                if (rb.status != .returned or rv.status != .returned) {
                    std.debug.print("{s} {s} n={d}: scalar {any} optimized {any}\n", .{ cfg.t.canonical_triple, k, n, rb.status, rv.status });
                    return error.TestUnexpectedResult;
                }
                if (!rb.status.returned[0].eqlBits(rv.status.returned[0])) {
                    std.debug.print("{s} {s} n={d} seed={x}: scalar {any} optimized {any}\n", .{ cfg.t.canonical_triple, k, n, seed, rb.status.returned[0], rv.status.returned[0] });
                    return error.TestUnexpectedResult;
                }
            };
        }
    }

    try testing.expectEqual(@as(u32, 29), n_conv);

    // The vectorizer alone (no O1 cleanup) on the source shapes: three-predecessor joins (shared
    // diamond and both triangles), arms with block parameters, literal edge arguments, and arm
    // loads GVN would otherwise remove (same or weaker alignment than the earlier access).
    for ([_]target_mod.Target{ .aarch64_macos, .x86_64_linux }) |tgt| {
        var raw = try parseVerified(&ctx, src);
        defer raw.deinit();
        var budget = budget_mod.WorkBudget.forOptLevel(3);
        var rl = budget_mod.RemarkLog.init(testing.allocator, 4096);
        defer rl.deinit();
        _ = try run(testing.allocator, &raw, tgt, features_mod.TargetFeatures.baselineFor(tgt), .{}, &budget, &rl);
        try testing.expect(raw.isVerified());
        for ([_][]const u8{ "shared3_i32", "shared4_i32", "shared5_i32", "argarm_i32", "nested_i32", "clamp_i32", "reload_i32", "reload2_i32" }) |k| {
            const fi = funcIndex(&raw, k).?;
            var n_applied: u32 = 0;
            for (rl.items.items) |r| {
                if (std.mem.eql(u8, r.pass_id, loop_vec.pass_id) and r.kind == .applied and r.func.toIndex().? == fi) n_applied += 1;
            }
            try testing.expectEqual(@as(u32, 2), n_applied);
        }
        for (names.items) |k| {
            const dname = try std.fmt.allocPrint(testing.allocator, "d_{s}", .{k});
            defer testing.allocator.free(dname);
            for (lens) |n| {
                const args = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .i64_val = seeds[0] } };
                var rb = try interp.runFunction(testing.allocator, &base, dname, &args, .{ .target = tgt });
                defer rb.deinit();
                var rv = try interp.runFunction(testing.allocator, &raw, dname, &args, .{ .target = tgt });
                defer rv.deinit();
                try testing.expect(rb.status == .returned and rv.status == .returned);
                if (!rb.status.returned[0].eqlBits(rv.status.returned[0])) {
                    std.debug.print("raw {s} {s} n={d}\n", .{ tgt.canonical_triple, k, n });
                    return error.TestUnexpectedResult;
                }
            }
        }
    }

    // With if-conversion disabled no hammock body vectorizes.
    var off = try parseVerified(&ctx, src);
    defer off.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(3);
    var rl = budget_mod.RemarkLog.init(testing.allocator, 4096);
    defer rl.deinit();
    _ = try run(testing.allocator, &off, .aarch64_macos, features_mod.TargetFeatures.baselineFor(.aarch64_macos), .{ .loop = .{ .if_convert = false } }, &budget, &rl);
    for (names.items) |k| {
        if (std.mem.eql(u8, k, "latemask_i32")) continue; // single block
        const fi = funcIndex(&off, k).?;
        for (rl.items.items) |r| {
            if (std.mem.eql(u8, r.pass_id, loop_vec.pass_id) and r.kind == .applied and r.func.toIndex().? == fi) return error.TestUnexpectedResult;
        }
    }
}

fn funcIndex(mod: *const module_mod.Module, name: []const u8) ?usize {
    const sym = mod.symbols.lookup(name) orelse return null;
    for (mod.functions.items, 0..) |f, idx| {
        if (ids.SymbolId.eql(f.name, sym)) return idx;
    }
    return null;
}

test "H06 O3 pipeline: interleaving + unrolling keep interpreter parity; O2 unrolls small bodies; vector epilogues stay rolled" {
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
        try testing.expectEqual(@as(u32, 6), m2.loops_unrolled);
        // P6.V3: on AArch64 the copy of @drive_wide for long loops brings its own two scalar loops.
        var copies: u32 = 0;
        for (o3.functions.items) |f| copies += @intFromBool(f.default_nan);
        try testing.expectEqual(@as(u32, @intFromBool(tgt.arch == .aarch64)), copies);
        try testing.expectEqual(@as(u32, 9) + 2 * copies, m3.loops_unrolled);
        try testing.expect(m3.loops_vectorized > 0);
        // Only the fixture's scalar init loops (not vectorized epilogues) are unrolled (P6.R8: at O2 too).
        try checkDifferential(&base, &o2, tgt);
        try checkDifferential(&base, &o3, tgt);
    }
}

test "M05P/P4.4 IV-as-data and base+iv: legality, interpreter parity, and negative cases" {
    const context = @import("../core/context.zig");
    const interp = @import("../interp/interp.zig");
    const pipeline = @import("pipeline.zig");
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;

    // 1. Positive + negative legality cases via remarks.
    const pos_src =
        \\hir 0.1
        \\module @iv_pos
        \\func @red_i32(%n: i32) -> i32 {
        \\entry:
        \\    jump lp(0, 0)
        \\lp(%i: i32, %acc: i32):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done(%acc)
        \\body:
        \\    %c = const.i32 3
        \\    %v = mul %i, %c
        \\    %acc1 = add %acc, %v
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %acc1)
        \\done(%r: i32):
        \\    ret %r
        \\}
        \\func @signed_sext(%start: i32, %end: i32) -> i64 {
        \\entry:
        \\    jump lp(%start, 0)
        \\lp(%i: i32, %acc: i64):
        \\    %go = icmp.slt %i, %end
        \\    branch %go, body, done(%acc)
        \\body:
        \\    %i64 = sext.i64 %i
        \\    %acc1 = add %acc, %i64
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %acc1)
        \\done(%r: i64):
        \\    ret %r
        \\}
        \\func @unsigned_zext(%start: i32, %end: i32) -> i64 {
        \\entry:
        \\    jump lp(%start, 0)
        \\lp(%i: i32, %acc: i64):
        \\    %go = icmp.ult %i, %end
        \\    branch %go, body, done(%acc)
        \\body:
        \\    %i64 = zext.i64 %i
        \\    %acc1 = add %acc, %i64
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %acc1)
        \\done(%r: i64):
        \\    ret %r
        \\}
        \\func @base_off_ok(%n: isize, %base: isize) -> i64 {
        \\entry:
        \\    %buf = stackalloc.i64 128 [align(8)]
        \\    jump lp(0, 0)
        \\lp(%j: isize, %acc: i64):
        \\    %go = icmp.slt %j, %n
        \\    branch %go, body, done(%acc)
        \\body:
        \\    %idx = add %base, %j
        \\    %p = ptrindex.i64 %buf, %idx
        \\    %x = load.i64 %p [align(8)]
        \\    %j64 = sext.i64 %j
        \\    %v = xor %x, %j64
        \\    %acc1 = add %acc, %v
        \\    %j1 = add %j, 1
        \\    jump lp(%j1, %acc1)
        \\done(%r: i64):
        \\    ret %r
        \\}
    ;
    const neg_src =
        \\hir 0.1
        \\module @iv_neg
        \\func @signed_zext_bad(%start: i32, %end: i32) -> i64 {
        \\entry:
        \\    jump lp(%start, 0)
        \\lp(%i: i32, %acc: i64):
        \\    %go = icmp.slt %i, %end
        \\    branch %go, body, done(%acc)
        \\body:
        \\    %i64 = zext.i64 %i
        \\    %acc1 = add %acc, %i64
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %acc1)
        \\done(%r: i64):
        \\    ret %r
        \\}
        \\func @unsigned_sext_bad(%start: i32, %end: i32) -> i64 {
        \\entry:
        \\    jump lp(%start, 0)
        \\lp(%i: i32, %acc: i64):
        \\    %go = icmp.ult %i, %end
        \\    branch %go, body, done(%acc)
        \\body:
        \\    %i64 = sext.i64 %i
        \\    %acc1 = add %acc, %i64
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %acc1)
        \\done(%r: i64):
        \\    ret %r
        \\}
        \\func @isize_direct_bad(%s: ptr, %n: isize) -> void {
        \\entry:
        \\    jump lp(0)
        \\lp(%i: isize):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %p = ptrindex.isize %s, %i
        \\    store %p, %i [align(8)]
        \\    %i1 = add %i, 1
        \\    jump lp(%i1)
        \\done:
        \\    ret
        \\}
        \\func @base_off_alias(%a: ptr, %b: ptr, %base: isize, %n: isize) -> void {
        \\entry:
        \\    jump lp(0)
        \\lp(%j: isize):
        \\    %go = icmp.slt %j, %n
        \\    branch %go, body, done
        \\body:
        \\    %idx = add %base, %j
        \\    %pa = ptrindex.i32 %a, %idx
        \\    %x = load.i32 %pa [align(4)]
        \\    %pb = ptrindex.i32 %b, %j
        \\    store %pb, %x [align(4)]
        \\    %j1 = add %j, 1
        \\    jump lp(%j1)
        \\done:
        \\    ret
        \\}
        \\func @base_off_mismatch(%a: ptr, %b1: isize, %b2: isize, %n: isize) -> void {
        \\entry:
        \\    jump lp(0)
        \\lp(%j: isize):
        \\    %go = icmp.slt %j, %n
        \\    branch %go, body, done
        \\body:
        \\    %i1x = add %b1, %j
        \\    %p1 = ptrindex.i32 %a, %i1x
        \\    %x = load.i32 %p1 [align(4)]
        \\    %i2x = add %b2, %j
        \\    %p2 = ptrindex.i32 %a, %i2x
        \\    store %p2, %x [align(4)]
        \\    %j1 = add %j, 1
        \\    jump lp(%j1)
        \\done:
        \\    ret
        \\}
    ;

    const tgt = target_mod.Target.aarch64_macos;
    const feats = features_mod.TargetFeatures.baselineFor(tgt);
    const cm = cost_mod.VectorCostModel.init(tgt, feats);
    const printer = @import("../hir/printer.zig");

    // Positive: every function vectorizes AND matches interpreter exactly (incl. sign/wrap boundaries).
    var base_pos = try parseVerified(&ctx, pos_src);
    defer base_pos.deinit();
    var vec_pos = try parseVerified(&ctx, pos_src);
    defer vec_pos.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(3);
    var rl = budget_mod.RemarkLog.init(testing.allocator, 64);
    defer rl.deinit();
    const lv_mod = @import("loop_vectorize.zig");
    var total_vec: u32 = 0;
    for (0..vec_pos.functions.items.len) |fi| {
        const fid: ids.FuncId = @fromBackingInt(@intCast(fi));
        const n = try lv_mod.run(testing.allocator, &vec_pos, fid, tgt, cm, .{ .interleave = 2 }, &budget, &rl);
        try testing.expectEqual(@as(u32, 1), n);
        total_vec += n;
    }
    try testing.expectEqual(@as(u32, 4), total_vec);
    var aw: std.Io.Writer.Allocating = .init(testing.allocator);
    defer aw.deinit();
    try printer.printModule(&vec_pos, &aw.writer);
    var rt_pos = try parseVerified(&ctx, aw.written());
    defer rt_pos.deinit();

    // Interpreter parity on red_i32, signed_sext (crossing 0), unsigned_zext (crossing INT32_MAX).
    for ([_]i64{ 0, 1, 3, 4, 7, 8, 9, 15, 17, 33 }) |n| {
        const args = [_]interp.RuntimeValue{.{ .i32_val = @intCast(n) }};
        var r0 = try interp.runFunction(testing.allocator, &base_pos, "red_i32", &args, .{ .target = tgt });
        defer r0.deinit();
        var r1 = try interp.runFunction(testing.allocator, &rt_pos, "red_i32", &args, .{ .target = tgt });
        defer r1.deinit();
        try testing.expect(r0.status == .returned and r1.status == .returned);
        try testing.expect(r0.status.returned[0].eqlBits(r1.status.returned[0]));
    }
    for ([_]i64{ -10, -5, -1, 0, 1, 5, 15, 25 }) |end| {
        const args = [_]interp.RuntimeValue{ .{ .i32_val = @bitCast(@as(i32, -10)) }, .{ .i32_val = @bitCast(@as(i32, @intCast(end))) } };
        var r0 = try interp.runFunction(testing.allocator, &base_pos, "signed_sext", &args, .{ .target = tgt });
        defer r0.deinit();
        var r1 = try interp.runFunction(testing.allocator, &rt_pos, "signed_sext", &args, .{ .target = tgt });
        defer r1.deinit();
        try testing.expect(r0.status == .returned and r1.status == .returned);
        try testing.expect(r0.status.returned[0].eqlBits(r1.status.returned[0]));
    }
    for ([_]u32{ 0x7ffffff8, 0x7fffffff, 0x80000000, 0x80000008, 0x80000018 }) |end| {
        const args = [_]interp.RuntimeValue{ .{ .i32_val = 0x7ffffff8 }, .{ .i32_val = end } };
        var r0 = try interp.runFunction(testing.allocator, &base_pos, "unsigned_zext", &args, .{ .target = tgt });
        defer r0.deinit();
        var r1 = try interp.runFunction(testing.allocator, &rt_pos, "unsigned_zext", &args, .{ .target = tgt });
        defer r1.deinit();
        try testing.expect(r0.status == .returned and r1.status == .returned);
        try testing.expect(r0.status.returned[0].eqlBits(r1.status.returned[0]));
    }
    _ = pipeline;

    // Negative: every function must stay scalar with the expected rejection reason.
    const expected_reasons = [_][]const u8{
        "missed: induction variable used as data",
        "missed: induction variable used as data",
        "missed: induction variable used as data",
        "missed: alias unproven and runtime guards disabled",
        "missed: alias unproven and runtime guards disabled",
    };
    var neg_mod = try parseVerified(&ctx, neg_src);
    defer neg_mod.deinit();
    for (expected_reasons, 0..) |want, fi| {
        var b_neg = budget_mod.WorkBudget.forOptLevel(3);
        var rl_neg = budget_mod.RemarkLog.init(testing.allocator, 16);
        defer rl_neg.deinit();
        const fid: ids.FuncId = @fromBackingInt(@intCast(fi));
        const n = try lv_mod.run(testing.allocator, &neg_mod, fid, tgt, cm, .{ .allow_runtime_alias_guards = false }, &b_neg, &rl_neg);
        try testing.expectEqual(@as(u32, 0), n);
        try testing.expect(rl_neg.items.items.len > 0);
        try testing.expectEqualStrings(want, rl_neg.items.items[0].reason);
    }
    // P6.R11: with runtime guards the last two vectorize (results: `tests/fixtures/short_loops.hir`).
    for (3..5) |fi| {
        const fid: ids.FuncId = @fromBackingInt(@intCast(fi));
        try testing.expectEqual(@as(u32, 1), try lv_mod.run(testing.allocator, &neg_mod, fid, tgt, cm, .{}, &budget, null));
    }
}

test "P5.1 vector loop guards: single-compare limits keep interpreter parity at the type's bounds (saturating limit)" {
    const context = @import("../core/context.zig");
    const interp = @import("../interp/interp.zig");
    const pipeline = @import("pipeline.zig");
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    const src =
        \\hir 0.1
        \\module @guards
        \\func @sred(%start: i32, %end: i32) -> i64 {
        \\entry:
        \\    jump lp(%start, 0)
        \\lp(%i: i32, %acc: i64):
        \\    %go = icmp.slt %i, %end
        \\    branch %go, body, done(%acc)
        \\body:
        \\    %w = sext.i64 %i
        \\    %acc1 = add %acc, %w
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %acc1)
        \\done(%r: i64):
        \\    ret %r
        \\}
        \\func @ured(%start: i32, %end: i32) -> i64 {
        \\entry:
        \\    jump lp(%start, 0)
        \\lp(%i: i32, %acc: i64):
        \\    %go = icmp.ult %i, %end
        \\    branch %go, body, done(%acc)
        \\body:
        \\    %w = zext.i64 %i
        \\    %acc1 = add %acc, %w
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %acc1)
        \\done(%r: i64):
        \\    ret %r
        \\}
    ;
    const mn: i64 = std.math.minInt(i32);
    const mx: i64 = std.math.maxInt(i32);
    for ([_]target_mod.Target{ .x86_64_linux, .aarch64_linux }) |tgt| {
        const feats = if (tgt.arch == .x86_64) try features_mod.parseCpuAndFeatures(tgt, "x86-64-v3", null) else features_mod.TargetFeatures.baselineFor(tgt);
        for ([_]pipeline.OptLevel{ .o2, .o3 }) |lvl| {
            var base = try parseVerified(&ctx, src);
            defer base.deinit();
            var opt = try parseVerified(&ctx, src);
            defer opt.deinit();
            const m = try pipeline.runWithFeatures(testing.allocator, &opt, tgt, feats, lvl, null);
            try testing.expectEqual(@as(u32, 2), m.loops_vectorized);
            // Starts/ends straddling the points where `end - (K-1)` saturates (signed: near
            // INT32_MIN; unsigned: near 0) plus the top of the range.
            const sig = [_][2]i64{ .{ mn, mn + 40 }, .{ mx - 40, mx }, .{ -20, 20 } };
            const uns = [_][2]i64{ .{ 0, 40 }, .{ mx - 20, mx + 20 }, .{ 0xFFFFFFFF - 40, 0xFFFFFFFF } };
            inline for (.{ "sred", "ured" }, .{ sig, uns }) |name, ranges| {
                for (ranges) |rg| {
                    var a = rg[0];
                    while (a <= rg[1]) : (a += 3) {
                        var b = rg[0];
                        while (b <= rg[1]) : (b += 1) {
                            const sa: i32 = @truncate(a);
                            const sb: i32 = @truncate(b);
                            const args = [_]interp.RuntimeValue{ .{ .i32_val = @bitCast(sa) }, .{ .i32_val = @bitCast(sb) } };
                            var rb = try interp.runFunction(testing.allocator, &base, name, &args, .{ .target = tgt });
                            defer rb.deinit();
                            var ro = try interp.runFunction(testing.allocator, &opt, name, &args, .{ .target = tgt });
                            defer ro.deinit();
                            try testing.expect(std.meta.eql(rb.status.returned[0], ro.status.returned[0]));
                        }
                    }
                }
            }
        }
    }
}

test "M05P/P4.4 reverse-stride loads and vector epilogues: legality, interpreter parity, and negative cases" {
    const context = @import("../core/context.zig");
    const interp = @import("../interp/interp.zig");
    const printer = @import("../hir/printer.zig");
    const lv_mod = @import("loop_vectorize.zig");
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;

    const pos_src =
        \\hir 0.1
        \\module @rev_vepi_pos
        \\func @rev_red_i32(%n: isize) -> i32 {
        \\entry:
        \\    %buf = stackalloc.i32 64 [align(4)]
        \\    jump fill(0)
        \\fill(%i: isize):
        \\    %fc = icmp.slt %i, 64
        \\    branch %fc, fb, rev(0, 0)
        \\fb:
        \\    %v = trunc.i32 %i
        \\    %p = ptrindex.i32 %buf, %i
        \\    store %p, %v [align(4)]
        \\    %i1 = add %i, 1
        \\    jump fill(%i1)
        \\rev(%k: isize, %acc: i32):
        \\    %rc = icmp.slt %k, %n
        \\    branch %rc, rb, done(%acc)
        \\rb:
        \\    %ri = sub 63, %k
        \\    %pr = ptrindex.i32 %buf, %ri
        \\    %x = load.i32 %pr [align(4)]
        \\    %k32 = trunc.i32 %k
        \\    %t = mul %x, %k32
        \\    %acc1 = add %acc, %t
        \\    %k1 = add %k, 1
        \\    jump rev(%k1, %acc1)
        \\done(%r: i32):
        \\    ret %r
        \\}
    ;
    const neg_src =
        \\hir 0.1
        \\module @rev_neg
        \\func @rev_store_bad(%a: ptr, %n: isize) -> void {
        \\entry:
        \\    jump lp(0)
        \\lp(%k: isize):
        \\    %go = icmp.slt %k, %n
        \\    branch %go, body, done
        \\body:
        \\    %ri = sub 63, %k
        \\    %p = ptrindex.i32 %a, %ri
        \\    %k32 = trunc.i32 %k
        \\    store %p, %k32 [align(4)]
        \\    %k1 = add %k, 1
        \\    jump lp(%k1)
        \\done:
        \\    ret
        \\}
        \\func @rev_same_base_bad(%a: ptr, %n: isize) -> void {
        \\entry:
        \\    jump lp(0)
        \\lp(%k: isize):
        \\    %go = icmp.slt %k, %n
        \\    branch %go, body, done
        \\body:
        \\    %ri = sub 63, %k
        \\    %pr = ptrindex.i32 %a, %ri
        \\    %x = load.i32 %pr [align(4)]
        \\    %pw = ptrindex.i32 %a, %k
        \\    store %pw, %x [align(4)]
        \\    %k1 = add %k, 1
        \\    jump lp(%k1)
        \\done:
        \\    ret
        \\}
        \\func @rev_alias_bad(%a: ptr, %b: ptr, %n: isize) -> void {
        \\entry:
        \\    jump lp(0)
        \\lp(%k: isize):
        \\    %go = icmp.slt %k, %n
        \\    branch %go, body, done
        \\body:
        \\    %ri = sub 63, %k
        \\    %pr = ptrindex.i32 %a, %ri
        \\    %x = load.i32 %pr [align(4)]
        \\    %pw = ptrindex.i32 %b, %k
        \\    store %pw, %x [align(4)]
        \\    %k1 = add %k, 1
        \\    jump lp(%k1)
        \\done:
        \\    ret
        \\}
    ;

    const tgt = target_mod.Target.aarch64_macos;
    const feats = features_mod.TargetFeatures.baselineFor(tgt);
    const cm = cost_mod.VectorCostModel.init(tgt, feats);

    // Positive: both `fill` and `rev` vectorize with ic=2 and emit `ic=1` vector epilogue loops.
    var base = try parseVerified(&ctx, pos_src);
    defer base.deinit();
    var vec = try parseVerified(&ctx, pos_src);
    defer vec.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(3);
    var rl = budget_mod.RemarkLog.init(testing.allocator, 32);
    defer rl.deinit();
    const n_vec = try lv_mod.run(testing.allocator, &vec, @fromBackingInt(0), tgt, cm, .{ .interleave = 2 }, &budget, &rl);
    try testing.expectEqual(@as(u32, 2), n_vec);

    var aw: std.Io.Writer.Allocating = .init(testing.allocator);
    defer aw.deinit();
    try printer.printModule(&vec, &aw.writer);
    const text = aw.written();
    // Reverse-stride load emits a `shuffle` lane reversal, and ic=2 emits a vector epilogue: the
    // single-compare guards use the last multiples of 8 (vf*ic) and 4 (vf) below the bound, which are
    // `sat(n - 7)` and `sat(n - 3)` for a loop that does not start at zero.
    try testing.expect(std.mem.indexOf(u8, text, "shuffle") != null);
    try testing.expect(std.mem.indexOf(u8, text, "icmp.uge %") == null);
    try testing.expect(std.mem.indexOf(u8, text, "and %n, -8\n") != null);
    try testing.expect(std.mem.indexOf(u8, text, "and %n, -4\n") != null);

    var rt = try parseVerified(&ctx, text);
    defer rt.deinit();
    // Check interpreter parity across main loop, vector epilogue (n=4..7, 12..15), and scalar tails.
    var s0_n3: u64 = 0;
    var s1_n3: u64 = 0;
    var s0_n7: u64 = 0;
    var s1_n7: u64 = 0;
    for ([_]i64{ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 12, 15, 16, 17, 35, 64 }) |n| {
        const args = [_]interp.RuntimeValue{.{ .isize_val = @bitCast(n) }};
        var r0 = try interp.runFunction(testing.allocator, &base, "rev_red_i32", &args, .{ .target = tgt });
        defer r0.deinit();
        var r1 = try interp.runFunction(testing.allocator, &rt, "rev_red_i32", &args, .{ .target = tgt });
        defer r1.deinit();
        try testing.expect(r0.status == .returned and r1.status == .returned);
        try testing.expect(r0.status.returned[0].eqlBits(r1.status.returned[0]));
        if (n == 3) {
            s0_n3 = r0.steps_executed;
            s1_n3 = r1.steps_executed;
        } else if (n == 7) {
            s0_n7 = r0.steps_executed;
            s1_n7 = r1.steps_executed;
        }
    }
    // For n=7 vs n=3 (vf=4, ic=2): main vector loop runs 0 times in both; the vector epilogue must
    // handle those 4 extra elements in 1 vector iteration (strictly fewer steps than 4 scalar trips).
    try testing.expect(s1_n7 - s1_n3 < s0_n7 - s0_n3);

    // Negative: reverse store, mixed forward/reverse same-base, and unknown-alias reverse load must reject.
    const expected_reasons = [_][]const u8{
        // Falling addresses, but the stored counter rises with the lanes.
        "missed: non-affine or non-contiguous address",
        "missed: loop-carried dependence distance below vector factor",
        "missed: alias unproven and runtime guards disabled",
    };
    var neg_mod = try parseVerified(&ctx, neg_src);
    defer neg_mod.deinit();
    for (expected_reasons, 0..) |want, fi| {
        var b_neg = budget_mod.WorkBudget.forOptLevel(3);
        var rl_neg = budget_mod.RemarkLog.init(testing.allocator, 16);
        defer rl_neg.deinit();
        const n = try lv_mod.run(testing.allocator, &neg_mod, @fromBackingInt(@intCast(fi)), tgt, cm, .{ .allow_runtime_alias_guards = fi != 2 }, &b_neg, &rl_neg);
        try testing.expectEqual(@as(u32, 0), n);
        try testing.expect(rl_neg.items.items.len > 0);
        try testing.expectEqualStrings(want, rl_neg.items.items[0].reason);
    }
    // P6.Z2: with a guard, `b[k] = a[63 - k]` is a vector loop.
    var b_pos = budget_mod.WorkBudget.forOptLevel(3);
    try testing.expectEqual(1, try lv_mod.run(testing.allocator, &neg_mod, @fromBackingInt(2), tgt, cm, .{}, &b_pos, null));
}

test "P6.R11 integer loops with values of different widths and interleaved channels: interpreter parity, and negative cases" {
    const context = @import("../core/context.zig");
    const interp = @import("../interp/interp.zig");
    const lv_mod = @import("loop_vectorize.zig");
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;

    const fill =
        \\    %buf = stackalloc.i8 512 [align(8)]
        \\    jump fill(0)
        \\fill(%f: isize):
        \\    %fc = icmp.slt %f, 512
        \\    branch %fc, fb, start
        \\fb:
        \\    %f8 = trunc.i8 %f
        \\    %fv = mul %f8, 77
        \\    %fp = ptrindex.i8 %buf, %f
        \\    store %fp, %fv [align(1)]
        \\    %f1 = add %f, 1
        \\    jump fill(%f1)
        \\start:
        \\    %out = ptrindex.i8 %buf, 320
        \\
    ;
    // RGB to gray; a clamped difference with its extremes; the sum of what is stored.
    const src = "hir 0.1\nmodule @mixed_ints\nfunc @pixels(%n: isize) -> i64 {\nentry:\n" ++ fill ++
        \\    jump gray(0)
        \\gray(%i: isize):
        \\    %gc = icmp.slt %i, %n
        \\    branch %gc, gb, mid
        \\gb:
        \\    %i3 = mul %i, 3
        \\    %pr = ptrindex.i8 %buf, %i3
        \\    %r = load.i8 %pr [align(1)]
        \\    %ig = add %i3, 1
        \\    %pg = ptrindex.i8 %buf, %ig
        \\    %g = load.i8 %pg [align(1)]
        \\    %ib = add %i3, 2
        \\    %pb = ptrindex.i8 %buf, %ib
        \\    %b = load.i8 %pb [align(1)]
        \\    %rw = zext.i32 %r
        \\    %gw = zext.i32 %g
        \\    %bw = zext.i32 %b
        \\    %r1 = mul %rw, 77
        \\    %g1 = mul %gw, 150
        \\    %b1 = mul %bw, 29
        \\    %s1 = add %r1, %g1
        \\    %s2 = add %s1, %b1
        \\    %y = lshr %s2, 8
        \\    %y8 = trunc.i8 %y
        \\    %po = ptrindex.i8 %out, %i
        \\    store %po, %y8 [align(1)]
        \\    %i1 = add %i, 1
        \\    jump gray(%i1)
        \\mid:
        \\    jump diff(0, 100000, -100000)
        \\diff(%k: isize, %lo: i32, %hi: i32):
        \\    %dc = icmp.slt %k, %n
        \\    branch %dc, db, last
        \\db:
        \\    %p0 = ptrindex.i8 %out, %k
        \\    %x0 = load.i8 %p0 [align(1)]
        \\    %p1 = ptrindex.i8 %p0, 1
        \\    %x1 = load.i8 %p1 [align(1)]
        \\    %w0 = sext.i32 %x0
        \\    %w1 = zext.i32 %x1
        \\    %m0 = mul %w0, 5
        \\    %d = sub %m0, %w1
        \\    %neg = icmp.slt %d, -300
        \\    %e = select %neg, -300, %d
        \\    %lc = icmp.slt %e, %lo
        \\    %lo1 = select %lc, %e, %lo
        \\    %hc = icmp.sgt %e, %hi
        \\    %hi1 = select %hc, %e, %hi
        \\    %k1 = add %k, 1
        \\    jump diff(%k1, %lo1, %hi1)
        \\last:
        \\    jump sum(0, 0)
        \\sum(%j: isize, %acc: i32):
        \\    %sc = icmp.slt %j, %n
        \\    branch %sc, sb, done
        \\sb:
        \\    %ps = ptrindex.i8 %out, %j
        \\    %xs = load.i8 %ps [align(1)]
        \\    %ws = sext.i32 %xs
        \\    %qs = mul %ws, %ws
        \\    %us = xor %qs, %ws
        \\    %acc1 = add %acc, %us
        \\    %j1 = add %j, 1
        \\    jump sum(%j1, %acc1)
        \\done:
        \\    %z0 = sext.i64 %lo
        \\    %z1 = sext.i64 %hi
        \\    %z2 = sext.i64 %acc
        \\    %h1 = mul %z1, 1000003
        \\    %h2 = mul %z2, 1000000007
        \\    %q1 = xor %z0, %h1
        \\    %q2 = xor %q1, %h2
        \\    ret %q2
        \\}
    ;
    // Two of three channels are read: a vector would touch the third. A strided store.
    const neg_src =
        \\hir 0.1
        \\module @mixed_neg
        \\func @two_of_three(%a: ptr, %d: ptr, %n: isize) -> void {
        \\entry:
        \\    jump lp(0)
        \\lp(%i: isize):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %i3 = mul %i, 3
        \\    %p0 = ptrindex.i8 %a, %i3
        \\    %x = load.i8 %p0 [align(1)]
        \\    %i4 = add %i3, 1
        \\    %p1 = ptrindex.i8 %a, %i4
        \\    %y = load.i8 %p1 [align(1)]
        \\    %z = add %x, %y
        \\    %po = ptrindex.i8 %d, %i
        \\    store %po, %z [align(1)]
        \\    %i1 = add %i, 1
        \\    jump lp(%i1)
        \\done:
        \\    ret
        \\}
        \\func @strided_store(%a: ptr, %d: ptr, %n: isize) -> void {
        \\entry:
        \\    jump lp(0)
        \\lp(%i: isize):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %p0 = ptrindex.i8 %a, %i
        \\    %x = load.i8 %p0 [align(1)]
        \\    %i2 = mul %i, 2
        \\    %po = ptrindex.i8 %d, %i2
        \\    store %po, %x [align(1)]
        \\    %i1 = add %i, 1
        \\    jump lp(%i1)
        \\done:
        \\    ret
        \\}
    ;
    for ([_]target_mod.Target{ .aarch64_macos, .x86_64_linux }) |tgt| {
        const cm = cost_mod.VectorCostModel.init(tgt, features_mod.TargetFeatures.baselineFor(tgt));
        var base = try parseVerified(&ctx, src);
        defer base.deinit();
        for ([_]u32{ 1, 2, 4 }) |copies| {
            var vec = try parseVerified(&ctx, src);
            defer vec.deinit();
            var budget = budget_mod.WorkBudget.forOptLevel(3);
            const n_vec = try lv_mod.run(testing.allocator, &vec, @fromBackingInt(0), tgt, cm, .{ .interleave = copies }, &budget, null);
            try testing.expect(n_vec >= 3);
            var diags = diag_mod.DiagnosticBag.init(testing.allocator, 16);
            defer diags.deinit();
            try verifier_mod.verify(&vec, &diags, .{});
            for ([_]i64{ 0, 1, 15, 16, 17, 31, 33, 48, 63, 64, 100 }) |n| {
                const args = [_]interp.RuntimeValue{.{ .isize_val = @bitCast(n) }};
                var r0 = try interp.runFunction(testing.allocator, &base, "pixels", &args, .{ .target = tgt });
                defer r0.deinit();
                var r1 = try interp.runFunction(testing.allocator, &vec, "pixels", &args, .{ .target = tgt });
                defer r1.deinit();
                try testing.expect(r0.status == .returned and r1.status == .returned);
                try testing.expect(r0.status.returned[0].eqlBits(r1.status.returned[0]));
            }
        }
        var neg = try parseVerified(&ctx, neg_src);
        defer neg.deinit();
        for (0..2) |f| {
            var budget = budget_mod.WorkBudget.forOptLevel(3);
            try testing.expectEqual(@as(u32, 0), try lv_mod.run(testing.allocator, &neg, @fromBackingInt(@intCast(f)), tgt, cm, .{}, &budget, null));
        }
    }
}

test "P6.R15 loops that shift by masked amounts: vectors where the target shifts every lane by its own" {
    const context = @import("../core/context.zig");
    const Case = struct { ty: []const u8, op: []const u8, mask: u32, v3: bool, arm: bool = true };
    for ([_]Case{
        .{ .ty = "i64", .op = "lshr", .mask = 63, .v3 = true },
        .{ .ty = "i64", .op = "shl", .mask = 7, .v3 = true },
        .{ .ty = "i32", .op = "ashr", .mask = 31, .v3 = true },
        .{ .ty = "i64", .op = "ashr", .mask = 63, .v3 = false }, // no `vpsravq` before AVX-512
        .{ .ty = "i16", .op = "lshr", .mask = 15, .v3 = false },
        .{ .ty = "i32", .op = "shl", .mask = 63, .v3 = false, .arm = false }, // may trap
    }) |c| for ([_]bool{ true, false }) |varies| {
        const src = try std.fmt.allocPrint(testing.allocator, "hir 0.1\nmodule @m\nfunc @f(%a: ptr, %d: ptr, %k: {0s}, %n: isize) -> void {{\nentry:\n    %ki = and %k, {2d}\n    jump h(0)\nh(%i: isize):\n    %c = icmp.slt %i, %n\n    branch %c, b, x\nb:\n    %p = ptrindex.{0s} %a, %i\n    %x = load.{0s} %p [align(1)]\n    %m = and %x, {2d}\n    %s = {1s} %x, {3s}\n    %q = ptrindex.{0s} %d, %i\n    store %q, %s [align(1)]\n    %i1 = add %i, 1\n    jump h(%i1)\nx:\n    ret\n}}\n", .{ c.ty, c.op, c.mask, if (varies) "%m" else "%ki" });
        defer testing.allocator.free(src);
        for ([_]struct { t: target_mod.Target, cpu: ?[]const u8, want: bool }{
            .{ .t = .aarch64_macos, .cpu = null, .want = c.arm },
            .{ .t = .x86_64_linux, .cpu = "x86-64-v3", .want = c.v3 },
            .{ .t = .x86_64_linux, .cpu = null, .want = false },
        }) |on| {
            var ctx = context.Context.init(testing.allocator, .{});
            defer ctx.deinit() catch unreachable;
            var m = try parseVerified(&ctx, src);
            defer m.deinit();
            var budget = budget_mod.WorkBudget.forOptLevel(2);
            const stats = try run(testing.allocator, &m, on.t, try features_mod.parseCpuAndFeatures(on.t, on.cpu, null), .{}, &budget, null);
            errdefer std.debug.print("shift {s} {s} {d} varies={} {t} {?s}\n", .{ c.op, c.ty, c.mask, varies, on.t.arch, on.cpu });
            try testing.expectEqual(@intFromBool(on.want), stats.loops_vectorized);
        }
    };
}
