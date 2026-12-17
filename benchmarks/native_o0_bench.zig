const std = @import("std");
const builtin = @import("builtin");
const hadron = @import("hadron");

const sample_count = 15;

const Stats = struct {
    min_ns: i96,
    median_ns: i96,
    max_ns: i96,
};

fn computeStats(samples: *[sample_count]i96) Stats {
    std.mem.sort(i96, samples, {}, std.sort.asc(i96));
    return .{
        .min_ns = samples[0],
        .median_ns = samples[sample_count / 2],
        .max_ns = samples[sample_count - 1],
    };
}

const bench_hir_src =
    \\hir 0.1
    \\module @native_m04_bench
    \\func @sum_loop(%n: i64) -> i64 [cc(c), export] {
    \\entry:
    \\    jump loop(0, 0)
    \\loop(%i: i64, %acc: i64):
    \\    %more = icmp.ult %i, %n
    \\    branch %more, body, exit(%acc)
    \\body:
    \\    %next = add %i, 1
    \\    %step = mul %i, 3
    \\    %mix = xor %step, %i
    \\    %sub_acc = sub %mix, %i
    \\    %inc = add %acc, %i
    \\    %mask = and %sub_acc, 0
    \\    %total = add %inc, %mask
    \\    jump loop(%next, %total)
    \\exit(%res: i64):
    \\    ret %res
    \\}
;

const OptBenchResult = struct {
    level: hadron.opt.pipeline.OptLevel,
    obj_bytes: usize,
    compile_ns: Stats,
    native_exec_ns: ?Stats,
};

fn benchOptLevel(
    allocator: std.mem.Allocator,
    io: std.Io,
    cc: []const u8,
    native_tgt: hadron.target.descriptor.Target,
    level: hadron.opt.pipeline.OptLevel,
) !OptBenchResult {
    const tf = hadron.target.features.TargetFeatures.baselineFor(native_tgt);
    var samples: [sample_count]i96 = undefined;
    var obj_bytes: usize = 0;

    var ctx = hadron.context.Context.init(allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = hadron.diag.DiagnosticBag.init(allocator, 32);
    defer diags.deinit();

    for (0..sample_count) |si| {
        var mod = try hadron.hir.parser.parse(&ctx, bench_hir_src, &diags);
        defer mod.deinit();
        try hadron.hir.verifier.verify(&mod, &diags, .{});

        const t0 = std.Io.Clock.awake.now(io);
        _ = try hadron.opt.pipeline.run(allocator, &mod, native_tgt, level, null);
        const obj = try hadron.codegen.aot.compileModuleToObjectWithOptions(allocator, native_tgt, tf, &mod, .{ .opt_level = @backingInt(level) });
        const t1 = std.Io.Clock.awake.now(io);
        obj_bytes = obj.len;
        allocator.free(obj);
        samples[si] = t0.durationTo(t1).toNanoseconds();
    }

    var exec_stats: ?Stats = null;
    if (native_tgt.os == .macos or native_tgt.os == .linux) {
        const tmp_dir_rel = ".zig-cache/bench_native_tmp";
        const cwd = std.Io.Dir.cwd();
        cwd.deleteTree(io, tmp_dir_rel) catch {};
        var bench_dir = try cwd.createDirPathOpen(io, tmp_dir_rel, .{});
        defer {
            bench_dir.close(io);
            cwd.deleteTree(io, tmp_dir_rel) catch {};
        }

        var mod = try hadron.hir.parser.parse(&ctx, bench_hir_src, &diags);
        defer mod.deinit();
        try hadron.hir.verifier.verify(&mod, &diags, .{});
        _ = try hadron.opt.pipeline.run(allocator, &mod, native_tgt, level, null);
        const obj = try hadron.codegen.aot.compileModuleToObjectWithOptions(allocator, native_tgt, tf, &mod, .{ .opt_level = @backingInt(level) });
        defer allocator.free(obj);

        try bench_dir.writeFile(io, .{ .sub_path = "bench_mod.o", .data = obj });
        try bench_dir.writeFile(io, .{
            .sub_path = "driver.c",
            .data =
            \\#define _POSIX_C_SOURCE 199309L
            \\#include <stdint.h>
            \\#include <stdio.h>
            \\#include <time.h>
            \\extern int64_t sum_loop(int64_t n);
            \\int main(void) {
            \\    volatile int64_t sink = 0;
            \\    struct timespec t0, t1;
            \\    clock_gettime(CLOCK_MONOTONIC, &t0);
            \\    int64_t r = sum_loop(1000000);
            \\    clock_gettime(CLOCK_MONOTONIC, &t1);
            \\    sink = r;
            \\    if (sink != 499999500000LL) return 1;
            \\    long long ns = (long long)(t1.tv_sec - t0.tv_sec) * 1000000000LL + (t1.tv_nsec - t0.tv_nsec);
            \\    printf("%lld\n", ns);
            \\    return 0;
            \\}
            ,
        });

        const link_res = try std.process.run(allocator, io, .{
            .argv = &.{ cc, "-O2", "driver.c", "bench_mod.o", "-o", "bench_bin" },
            .cwd = .{ .dir = bench_dir },
        });
        defer allocator.free(link_res.stdout);
        defer allocator.free(link_res.stderr);
        if (link_res.term != .exited or link_res.term.exited != 0) {
            return error.BenchmarkLinkFailed;
        }

        var exec_samples: [sample_count]i96 = undefined;
        for (0..sample_count) |si| {
            const run_res = try std.process.run(allocator, io, .{
                .argv = &.{"./bench_bin"},
                .cwd = .{ .dir = bench_dir },
            });
            defer allocator.free(run_res.stdout);
            defer allocator.free(run_res.stderr);
            if (run_res.term != .exited or run_res.term.exited != 0) {
                return error.BenchmarkSemanticFailure;
            }
            const trimmed = std.mem.trim(u8, run_res.stdout, " \t\r\n");
            exec_samples[si] = try std.fmt.parseInt(i96, trimmed, 10);
        }
        exec_stats = computeStats(&exec_samples);
    }

    return .{
        .level = level,
        .obj_bytes = obj_bytes,
        .compile_ns = computeStats(&samples),
        .native_exec_ns = exec_stats,
    };
}

pub fn main(init: std.process.Init) !void {
    const allocator = init.gpa;
    const io = init.io;

    const targets = [_]hadron.target.descriptor.Target{
        hadron.target.descriptor.Target.aarch64_macos,
        hadron.target.descriptor.Target.aarch64_linux,
        hadron.target.descriptor.Target.x86_64_linux,
        hadron.target.descriptor.Target.x86_64_windows,
    };

    var ctx = hadron.context.Context.init(allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = hadron.diag.DiagnosticBag.init(allocator, 32);
    defer diags.deinit();

    var mod_o0 = try hadron.hir.parser.parse(&ctx, bench_hir_src, &diags);
    defer mod_o0.deinit();
    try hadron.hir.verifier.verify(&mod_o0, &diags, .{});

    var compile_stats: [targets.len]Stats = undefined;
    var obj_sizes: [targets.len]usize = undefined;

    for (targets, 0..) |tgt, ti| {
        const tf = hadron.target.features.TargetFeatures.baselineFor(tgt);
        var samples: [sample_count]i96 = undefined;
        for (0..sample_count) |si| {
            const t0 = std.Io.Clock.awake.now(io);
            const obj = try hadron.codegen.aot.compileModuleToObjectWithFeatures(allocator, tgt, tf, &mod_o0);
            const t1 = std.Io.Clock.awake.now(io);
            obj_sizes[ti] = obj.len;
            allocator.free(obj);
            samples[si] = t0.durationTo(t1).toNanoseconds();
        }
        compile_stats[ti] = computeStats(&samples);
    }

    const native_tgt = hadron.target.descriptor.Target.native() catch hadron.target.descriptor.Target.aarch64_macos;
    // H08: the driver C compiler (link only; the timed code is Hadron's) is selectable for hosts
    // without /usr/bin/cc. Development-only.
    const cc = init.environ_map.get("HADRON_BENCH_CC") orelse "/usr/bin/cc";
    const levels = [_]hadron.opt.pipeline.OptLevel{ .o0, .o1, .o2, .o3, .os, .oz };
    var level_results: [levels.len]OptBenchResult = undefined;
    for (levels, 0..) |lvl, li| {
        level_results[li] = try benchOptLevel(allocator, io, cc, native_tgt, lvl);
    }

    var stdout_buf: [4096]u8 = undefined;
    var stdout_fw: std.Io.File.Writer = .init(.stdout(), io, &stdout_buf);
    const w = &stdout_fw.interface;

    try w.print(
        \\{{
        \\  "milestone": "M04",
        \\  "zig_version": "{s}",
        \\  "optimize_mode": "{s}",
        \\  "host_arch": "{s}",
        \\  "host_os": "{s}",
        \\  "driver_cc": "{s}",
        \\  "samples": {d},
        \\  "workload": "sum_loop(1000000)",
        \\  "compile_o0_matrix": [
        \\
    ,
        .{
            builtin.zig_version_string,
            @tagName(builtin.mode),
            @tagName(builtin.cpu.arch),
            @tagName(builtin.os.tag),
            cc,
            sample_count,
        },
    );

    for (targets, 0..) |tgt, ti| {
        const st = compile_stats[ti];
        const comma: []const u8 = if (ti + 1 < targets.len) "," else "";
        try w.print(
            \\    {{ "target": "{s}", "obj_bytes": {d}, "min_ns": {d}, "median_ns": {d}, "max_ns": {d} }}{s}
            \\
        ,
            .{ tgt.canonical_triple, obj_sizes[ti], st.min_ns, st.median_ns, st.max_ns, comma },
        );
    }

    try w.writeAll("  ],\n  \"native_opt_levels\": [\n");
    for (level_results, 0..) |lr, li| {
        const comma: []const u8 = if (li + 1 < level_results.len) "," else "";
        if (lr.native_exec_ns) |es| {
            try w.print(
                \\    {{ "opt_level": "{s}", "obj_bytes": {d}, "compile_median_ns": {d}, "exec_min_ns": {d}, "exec_median_ns": {d}, "exec_max_ns": {d} }}{s}
                \\
            ,
                .{ lr.level.label(), lr.obj_bytes, lr.compile_ns.median_ns, es.min_ns, es.median_ns, es.max_ns, comma },
            );
        } else {
            try w.print(
                \\    {{ "opt_level": "{s}", "obj_bytes": {d}, "compile_median_ns": {d}, "exec_median_ns": null }}{s}
                \\
            ,
                .{ lr.level.label(), lr.obj_bytes, lr.compile_ns.median_ns, comma },
            );
        }
    }
    try w.writeAll("  ]\n}\n");
    try w.flush();
}
