//! M05P/P6.0b second tier + P5.4 `bench-scale`: compile-time, peak-heap, object-size and
//! determinism scaling of structured generated modules (`module_gen.zig`) at 100 / 1 k / 10 k
//! functions, and of one huge function of 10 k / 50 k / 100 k instructions (what a language that puts all
//! top-level statements into one function gives a backend), for every optimization level on the host
//! target, plus cross-level differential
//! execution: every level's object is linked with the same C driver and run; all outputs must equal
//! the O0 output. Compile time and correctness only, never a runtime-performance target.
//!
//! Each compile is cold (fresh context: parse, verify, optimize, select, allocate, encode, write the
//! object). Reported time is the median over `--samples` timed compiles; peak heap comes from a
//! separate untimed pass through a counting allocator, which also compiles twice and requires
//! byte-identical objects. Exit status 1 on nondeterminism or an output mismatch.
//!
//! Usage: `zig build bench-scale -Doptimize=ReleaseFast -- [--sizes 100,1000,10000] [--single 10000,50000,100000]
//! [--levels o0,o1,...] [--samples N] [--seed S] [--out FILE] [--no-run] [--dump DIR]`
//! (one of `--sizes` and `--single` alone leaves the other axis out;
//! `--dump` writes the generated modules as `scale_<N>.hir` and `single_<N>.hir` for `bench-reference --module` and exits). Environment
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

const Axis = enum {
    functions,
    instructions,

    fn generate(self: Axis, allocator: std.mem.Allocator, seed: u64, n: u32) ![]u8 {
        return switch (self) {
            .functions => module_gen.generate(allocator, .{ .seed = seed, .funcs = n }),
            .instructions => module_gen.generateSingle(allocator, seed, n),
        };
    }

    /// One of what the sizes count.
    fn unit(self: Axis) []const u8 {
        return if (self == .functions) "function" else "instruction";
    }
};

const Case = struct { axis: Axis, n: u32 };

const Row = struct {
    case: Case,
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

    var cases: std.ArrayList(Case) = .empty;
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
        if (std.mem.eql(u8, a, "--sizes") or std.mem.eql(u8, a, "--single")) {
            const axis: Axis = if (std.mem.eql(u8, a, "--sizes")) .functions else .instructions;
            var it = std.mem.tokenizeScalar(u8, v, ',');
            while (it.next()) |s| try cases.append(arena, .{ .axis = axis, .n = try std.fmt.parseInt(u32, s, 10) });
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
    if (cases.items.len == 0) {
        for ([_]u32{ 100, 1000, 10000 }) |n| try cases.append(arena, .{ .axis = .functions, .n = n });
        for ([_]u32{ 10_000, 50_000, 100_000 }) |n| try cases.append(arena, .{ .axis = .instructions, .n = n });
    }
    if (levels.items.len == 0) try levels.appendSlice(arena, &.{ .o0, .o1, .o2, .o3, .os, .oz });
    if (samples == 0 or samples > 50) return error.InvalidArgument;
    for (cases.items) |c| if (c.n == 0 or c.n > 100_000) return error.InvalidArgument;

    const tgt = try hadron.target.descriptor.Target.native();
    const cc = init.environ_map.get("HADRON_BENCH_CC") orelse "cc";
    const cwd = std.Io.Dir.cwd();
    if (dump_dir) |dd| {
        var out = try cwd.createDirPathOpen(io, dd, .{});
        defer out.close(io);
        for (cases.items) |c| try out.writeFile(io, .{
            .sub_path = try std.fmt.allocPrint(arena, "{s}_{d}.hir", .{ if (c.axis == .functions) "scale" else "single", c.n }),
            .data = try c.axis.generate(arena, seed, c.n),
        });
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
    for (cases.items) |case| {
        const n = case.n;
        const unit = case.axis.unit();
        const src = try case.axis.generate(arena, seed, n);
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
                    std.debug.print("bench-scale: link failed for {d} {s}s at {s}:\n{s}\n", .{ n, unit, lvl.label(), link.stderr });
                    return error.LinkFailed;
                }
                const res = try std.process.run(arena, io, .{ .argv = &.{"./m.bin"}, .cwd = .{ .dir = d } });
                if (res.term != .exited or res.term.exited != 0) {
                    std.debug.print("bench-scale: run failed for {d} {s}s at {s}: {any}\n", .{ n, unit, lvl.label(), res.term });
                    return error.RunFailed;
                }
                output = std.mem.trimEnd(u8, res.stdout, "\r\n");
                if (o0_out) |ref| {
                    if (!std.mem.eql(u8, ref, output)) {
                        std.debug.print("MISMATCH bench-scale {d} {s}s {s}: {s} vs first level {s}\n", .{ n, unit, lvl.label(), output, ref });
                        bad = true;
                    }
                } else o0_out = output;
            }
            ca.allocator().free(obj);
            if (!det) {
                std.debug.print("NONDETERMINISTIC bench-scale {d} {s}s {s}\n", .{ n, unit, lvl.label() });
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
            try rows.append(arena, .{ .case = case, .level = lvl, .ns = ns, .peak_heap = peak, .obj_bytes = obj_len, .deterministic = det, .output = output });
            std.debug.print("bench-scale: {d:>6} {s}s {s}: {d:>9.2} ms ({d:.2} us/{s}), peak heap {d} KiB, object {d} B, deterministic={}, run={s}\n", .{ n, unit, lvl.label(), @as(f64, @floatFromInt(ns)) / 1e6, @as(f64, @floatFromInt(ns)) / 1e3 / @as(f64, @floatFromInt(n)), unit, peak / 1024, obj_len, det, output });
        }
    }

    // Growth on each axis: time and heap per unit at the largest size relative to the smallest.
    var json: std.Io.Writer.Allocating = .init(arena);
    const w = &json.writer;
    try w.writeAll("{\n");
    try bench_env.writeJson(w, bench_env.collect(arena, io, init.environ_map, &.{cc}), "  ");
    try w.print(",\n  \"suite\": \"bench-scale\",\n  \"generator\": \"module_gen\",\n  \"seed\": {d},\n  \"target\": \"{s}\",\n  \"samples\": {d},\n  \"executed\": {},\n  \"results\": [\n", .{ seed, tgt.canonical_triple, samples, run });
    for (rows.items, 0..) |r, i| {
        try w.print("    {{ \"{s}s\": {d}, \"opt_level\": \"{s}\", \"compile_ns\": {d}, \"ns_per_{s}\": {d:.1}, \"peak_heap\": {d}, \"object_bytes\": {d}, \"deterministic\": {}, \"run_output\": \"{s}\" }}{s}\n", .{ r.case.axis.unit(), r.case.n, r.level.label(), r.ns, r.case.axis.unit(), @as(f64, @floatFromInt(r.ns)) / @as(f64, @floatFromInt(r.case.n)), r.peak_heap, r.obj_bytes, r.deterministic, r.output, if (i + 1 < rows.items.len) "," else "" });
    }
    try w.writeAll("  ],\n  \"growth\": [\n");
    var first = true;
    for (std.enums.values(Axis)) |axis| for (levels.items) |lvl| {
        var small: ?Row = null;
        var large: ?Row = null;
        for (rows.items) |r| if (r.level == lvl and r.case.axis == axis) {
            if (small == null or r.case.n < small.?.case.n) small = r;
            if (large == null or r.case.n > large.?.case.n) large = r;
        };
        const s = small orelse continue;
        const l = large.?;
        const units = @as(f64, @floatFromInt(l.case.n)) / @as(f64, @floatFromInt(s.case.n));
        const time = @as(f64, @floatFromInt(l.ns)) / @as(f64, @floatFromInt(s.ns)) / units;
        const heap = @as(f64, @floatFromInt(l.peak_heap)) / @as(f64, @floatFromInt(s.peak_heap)) / units;
        const unit = axis.unit();
        try w.print("{s}    {{ \"opt_level\": \"{s}\", \"from\": {d}, \"to\": {d}, \"time_per_{s}_ratio\": {d:.3}, \"heap_per_{s}_ratio\": {d:.3} }}", .{ if (first) "" else ",\n", lvl.label(), s.case.n, l.case.n, unit, time, unit, heap });
        first = false;
        std.debug.print("bench-scale: {s} growth {d} -> {d} {s}s: time/{s} x{d:.2}, heap/{s} x{d:.2}\n", .{ lvl.label(), s.case.n, l.case.n, unit, unit, time, unit, heap });
    };
    try w.writeAll("\n");
    try w.writeAll("  ]\n}\n");
    if (out_path) |p| try cwd.writeFile(io, .{ .sub_path = p, .data = json.written() });
    if (bad) std.process.exit(1);
}
