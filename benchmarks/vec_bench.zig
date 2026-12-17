//! M05/V06 SIMD performance suite: Hadron AOT at every optimization level versus the host
//! LLVM-based C compiler (`/usr/bin/cc -O2 -ffp-contract=off`, same strict semantics: wrapping
//! unsigned integers, no FP contraction/reassociation) on identical kernels.
//!
//! Environment (H08, development-only): `HADRON_BENCH_CC` selects the reference C compiler
//! (default `/usr/bin/cc`); `HADRON_BENCH_CPU` selects a CPU profile (e.g. `x86-64-v3`) used for
//! both Hadron's target features and the reference's `-march=`, so both sides get the same ISA.
//!
//! Development-only tool. The reference compiler is an optional measurement oracle, never a build
//! or runtime dependency of Hadron. Every timed run also checks bit-identical results between
//! Hadron and the reference before any number is reported.
const std = @import("std");
const builtin = @import("builtin");
const hadron = @import("hadron");

const compile_samples = 9;
const exec_samples = 7;

const kernels_hir =
    \\hir 0.1
    \\module @vec_bench
    \\func @h_vadd(%a: ptr<host>, %b: ptr<host>, %c: ptr<host>, %n: isize) -> void [cc(c), export] {
    \\entry:
    \\    jump lp(0)
    \\lp(%i: isize):
    \\    %go = icmp.slt %i, %n
    \\    branch %go, body, done
    \\body:
    \\    %pa = ptrindex.i32 %a, %i
    \\    %pb = ptrindex.i32 %b, %i
    \\    %pc = ptrindex.i32 %c, %i
    \\    %x = load.i32 %pa [align(4)]
    \\    %y = load.i32 %pb [align(4)]
    \\    %s = add %x, %y
    \\    store %pc, %s [align(4)]
    \\    %i1 = add %i, 1
    \\    jump lp(%i1)
    \\done:
    \\    ret
    \\}
    \\func @h_dot(%a: ptr<host>, %b: ptr<host>, %n: isize) -> i32 [cc(c), export] {
    \\entry:
    \\    jump lp(0, 0)
    \\lp(%i: isize, %acc: i32):
    \\    %go = icmp.slt %i, %n
    \\    branch %go, body, done(%acc)
    \\body:
    \\    %pa = ptrindex.i32 %a, %i
    \\    %pb = ptrindex.i32 %b, %i
    \\    %x = load.i32 %pa [align(4)]
    \\    %y = load.i32 %pb [align(4)]
    \\    %m = mul %x, %y
    \\    %acc1 = add %acc, %m
    \\    %i1 = add %i, 1
    \\    jump lp(%i1, %acc1)
    \\done(%r: i32):
    \\    ret %r
    \\}
    \\func @h_fmap(%a: ptr<host>, %b: ptr<host>, %c: ptr<host>, %n: isize) -> void [cc(c), export] {
    \\entry:
    \\    jump lp(0)
    \\lp(%i: isize):
    \\    %go = icmp.slt %i, %n
    \\    branch %go, body, done
    \\body:
    \\    %pa = ptrindex.f32 %a, %i
    \\    %pb = ptrindex.f32 %b, %i
    \\    %pc = ptrindex.f32 %c, %i
    \\    %x = load.f32 %pa [align(4)]
    \\    %y = load.f32 %pb [align(4)]
    \\    %p = fmul %x, %y
    \\    %s = fadd %p, %x
    \\    store %pc, %s [align(4)]
    \\    %i1 = add %i, 1
    \\    jump lp(%i1)
    \\done:
    \\    ret
    \\}
    \\func @h_bytes(%a: ptr<host>, %b: ptr<host>, %n: isize) -> void [cc(c), export] {
    \\entry:
    \\    jump lp(0)
    \\lp(%i: isize):
    \\    %go = icmp.slt %i, %n
    \\    branch %go, body, done
    \\body:
    \\    %pa = ptrindex.i8 %a, %i
    \\    %pb = ptrindex.i8 %b, %i
    \\    %x = load.i8 %pa
    \\    %y = load.i8 %pb
    \\    %s = xor %x, %y
    \\    %t = add %s, %y
    \\    store %pa, %t
    \\    %i1 = add %i, 1
    \\    jump lp(%i1)
    \\done:
    \\    ret
    \\}
;

const reference_c =
    \\#include <stdint.h>
    \\#include <stddef.h>
    \\void r_vadd(const uint32_t *a, const uint32_t *b, uint32_t *c, intptr_t n) {
    \\    for (intptr_t i = 0; i < n; i++) c[i] = a[i] + b[i];
    \\}
    \\uint32_t r_dot(const uint32_t *a, const uint32_t *b, intptr_t n) {
    \\    uint32_t acc = 0;
    \\    for (intptr_t i = 0; i < n; i++) acc += a[i] * b[i];
    \\    return acc;
    \\}
    \\void r_fmap(const float *a, const float *b, float *c, intptr_t n) {
    \\    for (intptr_t i = 0; i < n; i++) c[i] = a[i] * b[i] + a[i];
    \\}
    \\void r_bytes(uint8_t *a, const uint8_t *b, intptr_t n) {
    \\    for (intptr_t i = 0; i < n; i++) a[i] = (uint8_t)((a[i] ^ b[i]) + b[i]);
    \\}
;

// Driver: runs each kernel `reps` times over N elements, verifies bit-identical output against the
// reference implementation, then prints `name ns_hadron ns_reference` per kernel. Exit != 0 on any
// mismatch, so a wrong-code vectorizer can never produce a benchmark number.
const driver_c =
    \\#define _POSIX_C_SOURCE 199309L
    \\#include <stdint.h>
    \\#include <stdio.h>
    \\#include <string.h>
    \\#include <time.h>
    \\#define N 4099
    \\#define REPS 4000
    \\void h_vadd(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
    \\uint32_t h_dot(const uint32_t *, const uint32_t *, intptr_t);
    \\void h_fmap(const float *, const float *, float *, intptr_t);
    \\void h_bytes(uint8_t *, const uint8_t *, intptr_t);
    \\void r_vadd(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
    \\uint32_t r_dot(const uint32_t *, const uint32_t *, intptr_t);
    \\void r_fmap(const float *, const float *, float *, intptr_t);
    \\void r_bytes(uint8_t *, const uint8_t *, intptr_t);
    \\static uint32_t ua[N], ub[N], uc[N], ud[N];
    \\static float fa[N], fb[N], fc[N], fd[N];
    \\static uint8_t ba[N], bb[N], bc[N];
    \\static long long now_ns(void) {
    \\    struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t);
    \\    return (long long)t.tv_sec * 1000000000LL + t.tv_nsec;
    \\}
    \\int main(void) {
    \\    for (int i = 0; i < N; i++) {
    \\        ua[i] = (uint32_t)i * 2654435761u; ub[i] = (uint32_t)(i ^ 0x5a5a) * 40503u;
    \\        fa[i] = (float)(i % 97) * 0.37f - 11.0f; fb[i] = (float)(i % 13) * -1.25f + 0.5f;
    \\        bb[i] = (uint8_t)(i * 7 + 3);
    \\    }
    \\    fa[5] = -0.0f; fb[6] = 1.0f / 0.0f; fa[7] = 0.0f; fb[7] = 1.0f / 0.0f;
    \\    volatile uint32_t sink = 0;
    \\    long long t0, t1, th, tr;
    \\    /* vadd */
    \\    h_vadd(ua, ub, uc, N); r_vadd(ua, ub, ud, N);
    \\    if (memcmp(uc, ud, sizeof uc) != 0) return 10;
    \\    t0 = now_ns(); for (int r = 0; r < REPS; r++) h_vadd(ua, ub, uc, N); t1 = now_ns(); th = t1 - t0;
    \\    t0 = now_ns(); for (int r = 0; r < REPS; r++) r_vadd(ua, ub, ud, N); t1 = now_ns(); tr = t1 - t0;
    \\    printf("vadd_u32 %lld %lld\n", th, tr);
    \\    /* dot */
    \\    if (h_dot(ua, ub, N) != r_dot(ua, ub, N)) return 11;
    \\    t0 = now_ns(); for (int r = 0; r < REPS; r++) sink += h_dot(ua, ub, N); t1 = now_ns(); th = t1 - t0;
    \\    t0 = now_ns(); for (int r = 0; r < REPS; r++) sink += r_dot(ua, ub, N); t1 = now_ns(); tr = t1 - t0;
    \\    printf("dot_u32 %lld %lld\n", th, tr);
    \\    /* fmap (strict IEEE): non-NaN lanes compared bitwise; where the reference is NaN (its payload
    \\       is host-defined, e.g. x86 SSE yields 0xFFC00000) Hadron must give HIR's canonical positive
    \\       quiet NaN 0x7FC00000 (HIR.md §5.2). */
    \\    h_fmap(fa, fb, fc, N); r_fmap(fa, fb, fd, N);
    \\    for (int i = 0; i < N; i++) {
    \\        uint32_t hb, rb; memcpy(&hb, &fc[i], 4); memcpy(&rb, &fd[i], 4);
    \\        if (fd[i] != fd[i]) { if (hb != 0x7FC00000u) return 12; } else if (hb != rb) return 12;
    \\    }
    \\    t0 = now_ns(); for (int r = 0; r < REPS; r++) h_fmap(fa, fb, fc, N); t1 = now_ns(); th = t1 - t0;
    \\    t0 = now_ns(); for (int r = 0; r < REPS; r++) r_fmap(fa, fb, fd, N); t1 = now_ns(); tr = t1 - t0;
    \\    printf("fmap_f32 %lld %lld\n", th, tr);
    \\    /* bytes (in-place, state evolves identically in both copies) */
    \\    memset(ba, 0x11, sizeof ba); memset(bc, 0x11, sizeof bc);
    \\    t0 = now_ns(); for (int r = 0; r < REPS; r++) h_bytes(ba, bb, N); t1 = now_ns(); th = t1 - t0;
    \\    t0 = now_ns(); for (int r = 0; r < REPS; r++) r_bytes(bc, bb, N); t1 = now_ns(); tr = t1 - t0;
    \\    if (memcmp(ba, bc, sizeof ba) != 0) return 13;
    \\    printf("bytes_u8 %lld %lld\n", th, tr);
    \\    return (int)(sink & 0);
    \\}
;

const kernel_names = [_][]const u8{ "vadd_u32", "dot_u32", "fmap_f32", "bytes_u8" };

const LevelResult = struct {
    level: hadron.opt.pipeline.OptLevel,
    compile_median_ns: i96,
    obj_bytes: usize,
    loops_vectorized: u32,
    slp_groups: u32,
    /// Per kernel: median Hadron ns, median reference ns (over `exec_samples` process runs).
    exec: ?[kernel_names.len][2]i96,
};

fn median(samples: []i96) i96 {
    std.mem.sort(i96, samples, {}, std.sort.asc(i96));
    return samples[samples.len / 2];
}

fn runChecked(allocator: std.mem.Allocator, io: std.Io, dir: std.Io.Dir, argv: []const []const u8) ![]u8 {
    const res = try std.process.run(allocator, io, .{ .argv = argv, .cwd = .{ .dir = dir } });
    defer allocator.free(res.stderr);
    if (res.term != .exited or res.term.exited != 0) {
        std.debug.print("command failed ({any}): {s}\n{s}\n", .{ res.term, argv[0], res.stderr });
        allocator.free(res.stdout);
        return error.BenchmarkCommandFailed;
    }
    return res.stdout;
}

/// Reference compiler invocation shared by every level.
const RefConfig = struct {
    cc: []const u8,
    /// `-march=<cpu>` when a CPU profile is selected, else null.
    march: ?[]const u8,

    fn argv(self: RefConfig, buf: *[12][]const u8, tail: []const []const u8) []const []const u8 {
        var n: usize = 0;
        buf[n] = self.cc;
        n += 1;
        buf[n] = "-O2";
        n += 1;
        buf[n] = "-ffp-contract=off";
        n += 1;
        if (self.march) |m| {
            buf[n] = m;
            n += 1;
        }
        for (tail) |t| {
            buf[n] = t;
            n += 1;
        }
        return buf[0..n];
    }
};

fn benchLevel(
    allocator: std.mem.Allocator,
    io: std.Io,
    ref: RefConfig,
    tgt: hadron.target.descriptor.Target,
    tf: hadron.target.features.TargetFeatures,
    level: hadron.opt.pipeline.OptLevel,
    dir: ?std.Io.Dir,
) !LevelResult {
    var ctx = hadron.context.Context.init(allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = hadron.diag.DiagnosticBag.init(allocator, 32);
    defer diags.deinit();

    var samples: [compile_samples]i96 = undefined;
    var result: LevelResult = .{ .level = level, .compile_median_ns = 0, .obj_bytes = 0, .loops_vectorized = 0, .slp_groups = 0, .exec = null };
    var last_obj: ?[]u8 = null;
    defer if (last_obj) |o| allocator.free(o);
    for (0..compile_samples) |si| {
        var mod = try hadron.hir.parser.parse(&ctx, kernels_hir, &diags);
        defer mod.deinit();
        try hadron.hir.verifier.verify(&mod, &diags, .{});
        // Timed scope: optimization pipeline + native object emission (no parsing, no linking).
        const t0 = std.Io.Clock.awake.now(io);
        const pm = try hadron.opt.pipeline.runWithFeatures(allocator, &mod, tgt, tf, level, null);
        const obj = try hadron.codegen.aot.compileModuleToObjectWithOptions(allocator, tgt, tf, &mod, .{ .opt_level = @backingInt(level) });
        const t1 = std.Io.Clock.awake.now(io);
        samples[si] = t0.durationTo(t1).toNanoseconds();
        result.obj_bytes = obj.len;
        result.loops_vectorized = pm.loops_vectorized;
        result.slp_groups = pm.slp_groups;
        if (last_obj) |o| allocator.free(o);
        last_obj = obj;
    }
    result.compile_median_ns = median(&samples);

    const d = dir orelse return result;
    try d.writeFile(io, .{ .sub_path = "kernels.o", .data = last_obj.? });
    var av: [12][]const u8 = undefined;
    allocator.free(try runChecked(allocator, io, d, ref.argv(&av, &.{ "driver.c", "kernels.o", "ref.o", "-o", "bench_bin" })));

    var per: [kernel_names.len][2][exec_samples]i96 = undefined;
    for (0..exec_samples) |si| {
        const out = try runChecked(allocator, io, d, &.{"./bench_bin"});
        defer allocator.free(out);
        var lines = std.mem.tokenizeScalar(u8, out, '\n');
        var k: usize = 0;
        while (lines.next()) |line| : (k += 1) {
            if (k >= kernel_names.len) return error.BenchmarkOutputMalformed;
            var parts = std.mem.tokenizeScalar(u8, line, ' ');
            const name = parts.next() orelse return error.BenchmarkOutputMalformed;
            if (!std.mem.eql(u8, name, kernel_names[k])) return error.BenchmarkOutputMalformed;
            per[k][0][si] = try std.fmt.parseInt(i96, parts.next() orelse return error.BenchmarkOutputMalformed, 10);
            per[k][1][si] = try std.fmt.parseInt(i96, parts.next() orelse return error.BenchmarkOutputMalformed, 10);
        }
        if (k != kernel_names.len) return error.BenchmarkOutputMalformed;
    }
    var exec: [kernel_names.len][2]i96 = undefined;
    for (0..kernel_names.len) |k| {
        exec[k][0] = median(&per[k][0]);
        exec[k][1] = median(&per[k][1]);
    }
    result.exec = exec;
    return result;
}

pub fn main(init: std.process.Init) !void {
    const allocator = init.gpa;
    const io = init.io;

    const native_tgt = try hadron.target.descriptor.Target.native();
    const cpu_env = init.environ_map.get("HADRON_BENCH_CPU");
    const tf = if (cpu_env) |cpu|
        try hadron.target.features.parseCpuAndFeatures(native_tgt, cpu, null)
    else
        hadron.target.features.TargetFeatures.baselineFor(native_tgt);
    const march_owned: ?[]u8 = if (cpu_env) |cpu| try std.fmt.allocPrint(allocator, "-march={s}", .{cpu}) else null;
    defer if (march_owned) |m| allocator.free(m);
    const ref: RefConfig = .{ .cc = init.environ_map.get("HADRON_BENCH_CC") orelse "/usr/bin/cc", .march = march_owned };
    const can_execute = builtin.os.tag == .macos or builtin.os.tag == .linux;

    const tmp_rel = ".zig-cache/bench_vec_tmp";
    const cwd = std.Io.Dir.cwd();
    var dir_opt: ?std.Io.Dir = null;
    var cc_version: []const u8 = "unavailable";
    var cc_version_owned: ?[]u8 = null;
    defer if (cc_version_owned) |v| allocator.free(v);
    if (can_execute) {
        cwd.deleteTree(io, tmp_rel) catch {};
        const d = try cwd.createDirPathOpen(io, tmp_rel, .{});
        dir_opt = d;
        try d.writeFile(io, .{ .sub_path = "ref.c", .data = reference_c });
        try d.writeFile(io, .{ .sub_path = "driver.c", .data = driver_c });
        var av: [12][]const u8 = undefined;
        allocator.free(try runChecked(allocator, io, d, ref.argv(&av, &.{ "-c", "ref.c", "-o", "ref.o" })));
        const ver = try runChecked(allocator, io, d, &.{ ref.cc, "--version" });
        cc_version_owned = ver;
        cc_version = std.mem.trim(u8, ver[0 .. std.mem.indexOfScalar(u8, ver, '\n') orelse ver.len], " \t\r");
    }
    defer if (dir_opt) |d| {
        var dd = d;
        dd.close(io);
        cwd.deleteTree(io, tmp_rel) catch {};
    };

    const levels = [_]hadron.opt.pipeline.OptLevel{ .o0, .o1, .o2, .o3, .os, .oz };
    var results: [levels.len]LevelResult = undefined;
    for (levels, 0..) |lvl, li| results[li] = try benchLevel(allocator, io, ref, native_tgt, tf, lvl, dir_opt);

    var buf: [4096]u8 = undefined;
    var fw: std.Io.File.Writer = .init(.stdout(), io, &buf);
    const w = &fw.interface;
    try w.print(
        \\{{
        \\  "milestone": "M05-V06",
        \\  "zig_version": "{s}",
        \\  "hadron_build_mode": "{s}",
        \\  "target": "{s}",
        \\  "cpu": "{s}",
        \\  "reference_compiler": "{s}",
        \\  "reference_path": "{s}",
        \\  "reference_flags": "-O2 -ffp-contract=off{s}{s}",
        \\  "compile_scope": "optimize+emit object (no parse, no link), median of {d}",
        \\  "exec_scope": "N=4099 elements x 4000 reps per kernel, median of {d} process runs, results bit-checked vs reference",
        \\  "levels": [
        \\
    , .{ builtin.zig_version_string, @tagName(builtin.mode), native_tgt.canonical_triple, cpu_env orelse "baseline", cc_version, ref.cc, if (ref.march != null) " " else "", ref.march orelse "", compile_samples, exec_samples });
    for (results, 0..) |r, ri| {
        try w.print("    {{ \"opt_level\": \"{s}\", \"compile_median_ns\": {d}, \"obj_bytes\": {d}, \"loops_vectorized\": {d}, \"slp_groups\": {d}, \"kernels\": ", .{ r.level.label(), r.compile_median_ns, r.obj_bytes, r.loops_vectorized, r.slp_groups });
        if (r.exec) |ex| {
            try w.writeAll("[");
            for (kernel_names, 0..) |name, k| {
                const ratio = @as(f64, @floatFromInt(ex[k][0])) / @as(f64, @floatFromInt(@max(ex[k][1], 1)));
                try w.print("{s}{{ \"name\": \"{s}\", \"hadron_ns\": {d}, \"reference_ns\": {d}, \"hadron_over_reference\": {d:.3} }}", .{ if (k == 0) "" else ", ", name, ex[k][0], ex[k][1], ratio });
            }
            try w.writeAll("]");
        } else {
            try w.writeAll("null");
        }
        try w.print(" }}{s}\n", .{if (ri + 1 < results.len) "," else ""});
    }
    try w.writeAll("  ]\n}\n");
    try w.flush();
}
