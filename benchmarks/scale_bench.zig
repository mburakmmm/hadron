//! M05P/P6.0b second tier + P5.4 `bench-scale`: compile-time, peak-heap, object-size and
//! determinism scaling of structured generated modules (`module_gen.zig`) at 100 / 1 k / 10 k
//! functions for every optimization level on the host target, plus cross-level differential
//! execution: every level's object is linked with the same C driver and run; all outputs must equal
//! the O0 output. Compile time and correctness only, never a runtime-performance target.
//!
//! Each compile is cold (fresh context: parse, verify, optimize, select, allocate, encode, write the
//! object). Reported time is the median over `--samples` timed compiles; peak heap comes from a
//! separate untimed pass through a counting allocator, which also compiles twice and requires
//! byte-identical objects. Exit status 1 on nondeterminism or an output mismatch.
//!
//! Usage: `zig build bench-scale -Doptimize=ReleaseFast -- [--sizes 100,1000,10000]
//! [--levels o0,o1,...] [--samples N] [--seed S] [--out FILE] [--no-run] [--dump DIR]`
//! (`--dump` writes the generated modules as `scale_<N>.hir` for `bench-reference --module` and exits). Environment
//! (development-only): `HADRON_BENCH_CC` (linker for the differential run; default `cc`).
//! Execution runs on macOS and Linux hosts; elsewhere it is reported as skipped.

const std = @import("std");
const builtin = @import("builtin");
const hadron = @import("hadron");
const bench_env = @import("bench_env");
const module_gen = @import("module_gen.zig");

const OptLevel = hadron.opt.pipeline.OptLevel;

fn compileOnce(allocator: std.mem.Allocator, t: hadron.target.descriptor.Target, lvl: OptLevel, src: []const u8) ![]u8 {
    var ctx = hadron.context.Context.init(allocator, .{});
    defer ctx.deinit() catch {};
    var diags = hadron.diag.DiagnosticBag.init(allocator, 64);
    defer diags.deinit();
    var mod = try hadron.hir.parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try hadron.hir.verifier.verify(&mod, &diags, .{});
    const feats = hadron.target.features.TargetFeatures.baselineFor(t);
    _ = try hadron.opt.pipeline.runWithFeatures(allocator, &mod, t, feats, lvl, null);
    return hadron.codegen.aot.compileModuleToObjectWithOptions(allocator, t, feats, &mod, .{ .opt_level = @backingInt(lvl) });
}

fn median(xs: []u64) u64 {
    std.mem.sort(u64, xs, {}, std.sort.asc(u64));
    const n = xs.len;
    return if (n % 2 == 1) xs[n / 2] else (xs[n / 2 - 1] + xs[n / 2]) / 2;
}

const Row = struct {
    funcs: u32,
    level: OptLevel,
    ns: u64,
    peak_heap: usize,
    obj_bytes: usize,
    deterministic: bool,
    output: []const u8,
};

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    _ = try bench_env.applyWindowsAffinity(arena, init.environ_map);

    var sizes: std.ArrayList(u32) = .empty;
    var levels: std.ArrayList(OptLevel) = .empty;
    var samples: usize = 3;
    var seed: u64 = 1;
    var out_path: ?[]const u8 = null;
    var dump_dir: ?[]const u8 = null;
    var run = builtin.os.tag == .macos or builtin.os.tag == .linux;
    var ai: usize = 1;
    while (ai < args.len) : (ai += 1) {
        const a = args[ai];
        if (std.mem.eql(u8, a, "--no-run")) {
            run = false;
            continue;
        }
        if (ai + 1 >= args.len) return error.InvalidArgument;
        const v = args[ai + 1];
        ai += 1;
        if (std.mem.eql(u8, a, "--sizes")) {
            var it = std.mem.tokenizeScalar(u8, v, ',');
            while (it.next()) |s| try sizes.append(arena, try std.fmt.parseInt(u32, s, 10));
        } else if (std.mem.eql(u8, a, "--levels")) {
            var it = std.mem.tokenizeScalar(u8, v, ',');
            while (it.next()) |s| try levels.append(arena, std.meta.stringToEnum(OptLevel, s) orelse return error.InvalidArgument);
        } else if (std.mem.eql(u8, a, "--samples")) {
            samples = try std.fmt.parseInt(usize, v, 10);
        } else if (std.mem.eql(u8, a, "--seed")) {
            seed = try std.fmt.parseInt(u64, v, 0);
        } else if (std.mem.eql(u8, a, "--dump")) {
            dump_dir = v;
        } else if (std.mem.eql(u8, a, "--out")) {
            out_path = v;
        } else {
            std.debug.print("bench-scale: unknown argument {s}\n", .{a});
            return error.InvalidArgument;
        }
    }
    if (sizes.items.len == 0) try sizes.appendSlice(arena, &.{ 100, 1000, 10000 });
    if (levels.items.len == 0) try levels.appendSlice(arena, &.{ .o0, .o1, .o2, .o3, .os, .oz });
    if (samples == 0 or samples > 50) return error.InvalidArgument;
    for (sizes.items) |n| if (n == 0 or n > 100_000) return error.InvalidArgument;

    const tgt = try hadron.target.descriptor.Target.native();
    const cc = init.environ_map.get("HADRON_BENCH_CC") orelse "cc";
    const cwd = std.Io.Dir.cwd();
    if (dump_dir) |dd| {
        var out = try cwd.createDirPathOpen(io, dd, .{});
        defer out.close(io);
        for (sizes.items) |n| try out.writeFile(io, .{ .sub_path = try std.fmt.allocPrint(arena, "scale_{d}.hir", .{n}), .data = try module_gen.generate(arena, .{ .seed = seed, .funcs = n }) });
        return;
    }
    const tmp_rel = ".zig-cache/bench_scale_tmp";
    cwd.deleteTree(io, tmp_rel) catch {};
    var d = try cwd.createDirPathOpen(io, tmp_rel, .{});
    defer {
        d.close(io);
        cwd.deleteTree(io, tmp_rel) catch {};
    }
    if (run) try d.writeFile(io, .{ .sub_path = "driver.c", .data = module_gen.driver_c });

    var rows: std.ArrayList(Row) = .empty;
    var bad = false;
    for (sizes.items) |n| {
        const src = try module_gen.generate(arena, .{ .seed = seed, .funcs = n });
        var o0_out: ?[]const u8 = null;
        for (levels.items) |lvl| {
            // Untimed pass: peak heap and determinism (two compiles, identical bytes).
            var ca = hadron.profile.CountingAllocator.init(gpa);
            const obj = try compileOnce(ca.allocator(), tgt, lvl, src);
            const peak = ca.peak;
            const obj2 = try compileOnce(gpa, tgt, lvl, src);
            defer gpa.free(obj2);
            const det = std.mem.eql(u8, obj, obj2);
            const obj_len = obj.len;
            // Differential execution.
            var output: []const u8 = "skipped";
            if (run) {
                try d.writeFile(io, .{ .sub_path = "m.o", .data = obj });
                const link = try std.process.run(arena, io, .{ .argv = &.{ cc, "-O0", "driver.c", "m.o", "-o", "m.bin" }, .cwd = .{ .dir = d } });
                if (link.term != .exited or link.term.exited != 0) {
                    std.debug.print("bench-scale: link failed for {d} functions at {s}:\n{s}\n", .{ n, lvl.label(), link.stderr });
                    return error.LinkFailed;
                }
                const res = try std.process.run(arena, io, .{ .argv = &.{"./m.bin"}, .cwd = .{ .dir = d } });
                if (res.term != .exited or res.term.exited != 0) {
                    std.debug.print("bench-scale: run failed for {d} functions at {s}: {any}\n", .{ n, lvl.label(), res.term });
                    return error.RunFailed;
                }
                output = std.mem.trimEnd(u8, res.stdout, "\r\n");
                if (o0_out) |ref| {
                    if (!std.mem.eql(u8, ref, output)) {
                        std.debug.print("MISMATCH bench-scale {d} functions {s}: {s} vs first level {s}\n", .{ n, lvl.label(), output, ref });
                        bad = true;
                    }
                } else o0_out = output;
            }
            ca.allocator().free(obj);
            if (!det) {
                std.debug.print("NONDETERMINISTIC bench-scale {d} functions {s}\n", .{ n, lvl.label() });
                bad = true;
            }
            // Timed cold compiles.
            const ts = try arena.alloc(u64, samples);
            for (ts) |*t| {
                const t0 = std.Io.Clock.awake.now(io);
                const o = try compileOnce(gpa, tgt, lvl, src);
                t.* = @intCast(t0.durationTo(std.Io.Clock.awake.now(io)).toNanoseconds());
                gpa.free(o);
            }
            const ns = median(ts);
            try rows.append(arena, .{ .funcs = n, .level = lvl, .ns = ns, .peak_heap = peak, .obj_bytes = obj_len, .deterministic = det, .output = output });
            std.debug.print("bench-scale: {d:>6} functions {s}: {d:>9.2} ms ({d:.2} us/function), peak heap {d} KiB, object {d} B, deterministic={}, run={s}\n", .{ n, lvl.label(), @as(f64, @floatFromInt(ns)) / 1e6, @as(f64, @floatFromInt(ns)) / 1e3 / @as(f64, @floatFromInt(n)), peak / 1024, obj_len, det, output });
        }
    }

    // Growth: per-function time and heap at the largest size relative to the smallest.
    const lo = std.mem.min(u32, sizes.items);
    const hi = std.mem.max(u32, sizes.items);
    var json: std.Io.Writer.Allocating = .init(arena);
    const w = &json.writer;
    try w.writeAll("{\n");
    try bench_env.writeJson(w, bench_env.collect(arena, io, init.environ_map, &.{cc}), "  ");
    try w.print(",\n  \"suite\": \"bench-scale\",\n  \"generator\": \"module_gen\",\n  \"seed\": {d},\n  \"target\": \"{s}\",\n  \"samples\": {d},\n  \"executed\": {},\n  \"results\": [\n", .{ seed, tgt.canonical_triple, samples, run });
    for (rows.items, 0..) |r, i| {
        try w.print("    {{ \"functions\": {d}, \"opt_level\": \"{s}\", \"compile_ns\": {d}, \"ns_per_function\": {d:.1}, \"peak_heap\": {d}, \"object_bytes\": {d}, \"deterministic\": {}, \"run_output\": \"{s}\" }}{s}\n", .{ r.funcs, r.level.label(), r.ns, @as(f64, @floatFromInt(r.ns)) / @as(f64, @floatFromInt(r.funcs)), r.peak_heap, r.obj_bytes, r.deterministic, r.output, if (i + 1 < rows.items.len) "," else "" });
    }
    try w.writeAll("  ],\n  \"growth\": [\n");
    for (levels.items, 0..) |lvl, li| {
        var small: ?Row = null;
        var large: ?Row = null;
        for (rows.items) |r| if (r.level == lvl) {
            if (r.funcs == lo) small = r;
            if (r.funcs == hi) large = r;
        };
        const s = small.?;
        const l = large.?;
        const tpf = (@as(f64, @floatFromInt(l.ns)) / @as(f64, @floatFromInt(l.funcs))) / (@as(f64, @floatFromInt(s.ns)) / @as(f64, @floatFromInt(s.funcs)));
        const hpf = (@as(f64, @floatFromInt(l.peak_heap)) / @as(f64, @floatFromInt(l.funcs))) / (@as(f64, @floatFromInt(s.peak_heap)) / @as(f64, @floatFromInt(s.funcs)));
        try w.print("    {{ \"opt_level\": \"{s}\", \"from\": {d}, \"to\": {d}, \"time_per_function_ratio\": {d:.3}, \"heap_per_function_ratio\": {d:.3} }}{s}\n", .{ lvl.label(), lo, hi, tpf, hpf, if (li + 1 < levels.items.len) "," else "" });
        std.debug.print("bench-scale: {s} growth {d} -> {d} functions: time/function x{d:.2}, heap/function x{d:.2}\n", .{ lvl.label(), lo, hi, tpf, hpf });
    }
    try w.writeAll("  ]\n}\n");
    if (out_path) |p| try cwd.writeFile(io, .{ .sub_path = p, .data = json.written() });
    if (bad) std.process.exit(1);
}
