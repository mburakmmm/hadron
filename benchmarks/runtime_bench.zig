//! M05P/P1.3 `bench-runtime`: native runtime of the 37-case suite (`runtime_suite.hir`, groups
//! scalar/bitwise, branch, call, memory, loop, FP/SIMD, application-like) compiled by Hadron at
//! each level, against the semantically identical C reference (`runtime_suite_ref.c`) compiled by
//! the host C compiler. The driver checks every case's result and output bytes before timing
//! (a mismatch fails the run). Reported ratios are reference time / Hadron time (throughput ratio,
//! higher is better, roadmap §5), median over process runs, with per-group and overall geometric
//! means.
//!
//! Usage: `zig build bench-runtime -Doptimize=ReleaseFast -- [--runs N] [--levels o1,o2,...]
//! [--out FILE] [--baseline FILE]`. Environment (development-only): `HADRON_BENCH_CC` (default
//! `/usr/bin/cc`) and `HADRON_BENCH_CPU` (Hadron CPU profile and the reference's `-march=`).
//! Executes on macOS and Linux hosts.

const std = @import("std");
const builtin = @import("builtin");
const hadron = @import("hadron");

const OptLevel = hadron.opt.pipeline.OptLevel;

const suite_hir = @embedFile("runtime_suite.hir");
const suite_ref_c = @embedFile("runtime_suite_ref.c");
const suite_driver_c = @embedFile("runtime_suite_driver.c");

/// Suite membership version: bump when cases change (baselines are refused across versions).
const suite_version = 1;
const groups = [_][]const u8{ "scalar", "branch", "call", "memory", "loop", "fp_simd", "app" };

const CaseRun = struct {
    name: []const u8,
    group: []const u8,
    h_ns: std.ArrayList(f64) = .empty, // ns per repetition, one entry per process run
    r_ns: std.ArrayList(f64) = .empty,
};

fn parseLevel(name: []const u8) ?OptLevel {
    for ([_]OptLevel{ .o0, .o1, .o2, .o3, .os, .oz }) |l| {
        if (std.ascii.eqlIgnoreCase(l.label(), name)) return l;
    }
    return null;
}

fn medianF(xs: []f64) f64 {
    std.mem.sort(f64, xs, {}, std.sort.asc(f64));
    const n = xs.len;
    return if (n % 2 == 1) xs[n / 2] else (xs[n / 2 - 1] + xs[n / 2]) / 2;
}

fn spread(xs: []const f64) f64 {
    var lo: f64 = std.math.inf(f64);
    var hi: f64 = 0;
    for (xs) |x| {
        lo = @min(lo, x);
        hi = @max(hi, x);
    }
    return if (lo > 0) (hi - lo) / lo else 0;
}

fn run(allocator: std.mem.Allocator, io: std.Io, dir: std.Io.Dir, argv: []const []const u8) ![]u8 {
    const res = try std.process.run(allocator, io, .{ .argv = argv, .cwd = .{ .dir = dir } });
    defer allocator.free(res.stderr);
    if (res.term != .exited or res.term.exited != 0) {
        std.debug.print("bench-runtime: command failed ({any}): {s}\n{s}\n", .{ res.term, argv[0], res.stderr });
        allocator.free(res.stdout);
        return error.BenchmarkCommandFailed;
    }
    return res.stdout;
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);

    if (!(builtin.os.tag == .macos or builtin.os.tag == .linux)) {
        std.debug.print("bench-runtime: native execution is implemented for macOS and Linux hosts only\n", .{});
        return error.UnsupportedHost;
    }

    var runs: usize = 5;
    var out_path: ?[]const u8 = null;
    var baseline_path: ?[]const u8 = null;
    var levels: std.ArrayList(OptLevel) = .empty;
    var ai: usize = 1;
    while (ai < args.len) : (ai += 2) {
        if (ai + 1 >= args.len) return error.InvalidArgument;
        const a = args[ai];
        const v = args[ai + 1];
        if (std.mem.eql(u8, a, "--runs")) {
            runs = try std.fmt.parseInt(usize, v, 10);
            if (runs == 0 or runs > 100) return error.InvalidArgument;
        } else if (std.mem.eql(u8, a, "--levels")) {
            var it = std.mem.splitScalar(u8, v, ',');
            while (it.next()) |name| try levels.append(arena, parseLevel(name) orelse return error.InvalidArgument);
        } else if (std.mem.eql(u8, a, "--out")) {
            out_path = v;
        } else if (std.mem.eql(u8, a, "--baseline")) {
            baseline_path = v;
        } else {
            std.debug.print("bench-runtime: unknown argument {s}\n", .{a});
            return error.InvalidArgument;
        }
    }
    if (levels.items.len == 0) try levels.appendSlice(arena, &.{ .o0, .o1, .o2, .o3, .os, .oz });

    const tgt = try hadron.target.descriptor.Target.native();
    const cpu_env = init.environ_map.get("HADRON_BENCH_CPU");
    const tf = if (cpu_env) |cpu|
        try hadron.target.features.parseCpuAndFeatures(tgt, cpu, null)
    else
        hadron.target.features.TargetFeatures.baselineFor(tgt);
    const cc = init.environ_map.get("HADRON_BENCH_CC") orelse "/usr/bin/cc";
    const march: ?[]const u8 = if (cpu_env) |cpu| try std.fmt.allocPrint(arena, "-march={s}", .{cpu}) else null;

    const tmp_rel = ".zig-cache/bench_runtime_tmp";
    const cwd = std.Io.Dir.cwd();
    cwd.deleteTree(io, tmp_rel) catch {};
    var d = try cwd.createDirPathOpen(io, tmp_rel, .{});
    defer {
        d.close(io);
        cwd.deleteTree(io, tmp_rel) catch {};
    }
    try d.writeFile(io, .{ .sub_path = "ref.c", .data = suite_ref_c });
    try d.writeFile(io, .{ .sub_path = "driver.c", .data = suite_driver_c });

    var ref_argv: std.ArrayList([]const u8) = .empty;
    try ref_argv.appendSlice(arena, &.{ cc, "-O2", "-ffp-contract=off" });
    if (march) |m| try ref_argv.append(arena, m);
    try ref_argv.appendSlice(arena, &.{ "-c", "ref.c", "-o", "ref.o" });
    gpa.free(try run(gpa, io, d, ref_argv.items));
    const ver_out = try run(gpa, io, d, &.{ cc, "--version" });
    defer gpa.free(ver_out);
    const cc_version = std.mem.trim(u8, ver_out[0 .. std.mem.indexOfScalar(u8, ver_out, '\n') orelse ver_out.len], " \t\r");

    var json: std.Io.Writer.Allocating = .init(arena);
    const w = &json.writer;
    try w.print(
        \\{{
        \\  "suite": "bench-runtime",
        \\  "suite_version": {d},
        \\  "zig_version": "{s}",
        \\  "hadron_build_mode": "{s}",
        \\  "target": "{s}",
        \\  "cpu": "{s}",
        \\  "reference_compiler": "{s}",
        \\  "reference_path": "{s}",
        \\  "reference_flags": "-O2 -ffp-contract=off{s}{s}",
        \\  "runs": {d},
        \\  "scope": "per case: results and output bytes checked vs reference, then each side timed separately for ~20 ms (calibrated repetitions); ns per repetition, median over process runs; ratio = reference / hadron",
        \\  "levels": [
        \\
    , .{ suite_version, builtin.zig_version_string, @tagName(builtin.mode), tgt.canonical_triple, cpu_env orelse "baseline", cc_version, cc, if (march != null) " " else "", march orelse "", runs });

    for (levels.items, 0..) |lvl, li| {
        // Compile the suite at this level.
        var ctx = hadron.context.Context.init(gpa, .{});
        defer ctx.deinit() catch {};
        var diags = hadron.diag.DiagnosticBag.init(gpa, 64);
        defer diags.deinit();
        var mod = try hadron.hir.parser.parse(&ctx, suite_hir, &diags);
        defer mod.deinit();
        try hadron.hir.verifier.verify(&mod, &diags, .{});
        _ = try hadron.opt.pipeline.runWithFeatures(gpa, &mod, tgt, tf, lvl, null);
        const obj = try hadron.codegen.aot.compileModuleToObjectWithOptions(gpa, tgt, tf, &mod, .{ .opt_level = @backingInt(lvl) });
        defer gpa.free(obj);
        try d.writeFile(io, .{ .sub_path = "suite.o", .data = obj });
        gpa.free(try run(gpa, io, d, &.{ cc, "-O2", "driver.c", "suite.o", "ref.o", "-o", "suite_bin" }));

        var cases: std.ArrayList(CaseRun) = .empty;
        for (0..runs) |_| {
            const out = try run(gpa, io, d, &.{"./suite_bin"});
            defer gpa.free(out);
            var lines = std.mem.splitScalar(u8, out, '\n');
            var ci: usize = 0;
            while (lines.next()) |line| {
                if (!std.mem.startsWith(u8, line, "case ")) continue;
                var f = std.mem.tokenizeScalar(u8, line, ' ');
                _ = f.next();
                const name = f.next() orelse return error.BadDriverOutput;
                const group = f.next() orelse return error.BadDriverOutput;
                const hr = try std.fmt.parseFloat(f64, f.next() orelse return error.BadDriverOutput);
                const ht = try std.fmt.parseFloat(f64, f.next() orelse return error.BadDriverOutput);
                const rr = try std.fmt.parseFloat(f64, f.next() orelse return error.BadDriverOutput);
                const rt = try std.fmt.parseFloat(f64, f.next() orelse return error.BadDriverOutput);
                if (ci == cases.items.len) try cases.append(arena, .{ .name = try arena.dupe(u8, name), .group = try arena.dupe(u8, group) });
                if (!std.mem.eql(u8, cases.items[ci].name, name)) return error.BadDriverOutput;
                try cases.items[ci].h_ns.append(arena, ht / hr);
                try cases.items[ci].r_ns.append(arena, rt / rr);
                ci += 1;
            }
            if (ci != cases.items.len or ci == 0) return error.BadDriverOutput;
        }

        // Per-case medians, group and overall geometric means of the throughput ratio.
        var group_log: [groups.len]f64 = @splat(0);
        var group_n: [groups.len]u32 = @splat(0);
        var all_log: f64 = 0;
        try w.print("    {{ \"opt_level\": \"{s}\", \"obj_bytes\": {d}, \"cases\": [\n", .{ lvl.label(), obj.len });
        for (cases.items, 0..) |*c, ci| {
            const sh = spread(c.h_ns.items);
            const hm = medianF(c.h_ns.items);
            const rm = medianF(c.r_ns.items);
            const ratio = rm / hm;
            for (groups, 0..) |g, gi| {
                if (std.mem.eql(u8, g, c.group)) {
                    group_log[gi] += @log(ratio);
                    group_n[gi] += 1;
                }
            }
            all_log += @log(ratio);
            try w.print("      {{ \"name\": \"{s}\", \"group\": \"{s}\", \"hadron_ns\": {d:.1}, \"reference_ns\": {d:.1}, \"ratio\": {d:.4}, \"hadron_spread\": {d:.4} }}{s}\n", .{ c.name, c.group, hm, rm, ratio, sh, if (ci + 1 < cases.items.len) "," else "" });
        }
        try w.writeAll("    ], \"group_geomean\": {");
        for (groups, 0..) |g, gi| {
            const gm = if (group_n[gi] > 0) @exp(group_log[gi] / @as(f64, @floatFromInt(group_n[gi]))) else 0;
            try w.print("{s}\"{s}\": {d:.4}", .{ if (gi == 0) " " else ", ", g, gm });
        }
        const overall = @exp(all_log / @as(f64, @floatFromInt(cases.items.len)));
        try w.print(" }}, \"overall_geomean\": {d:.4} }}{s}\n", .{ overall, if (li + 1 < levels.items.len) "," else "" });
        std.debug.print("bench-runtime: {s}: {d} cases checked, overall geomean ratio {d:.3}\n", .{ lvl.label(), cases.items.len, overall });
    }
    try w.writeAll("  ]\n}\n");
    const report = json.written();
    if (out_path) |p| {
        try cwd.writeFile(io, .{ .sub_path = p, .data = report });
    } else {
        var buf: [4096]u8 = undefined;
        var fw: std.Io.File.Writer = .init(.stdout(), io, &buf);
        try fw.interface.writeAll(report);
        try fw.interface.flush();
    }
    if (baseline_path) |bp| try compareBaseline(arena, io, bp, report);
}

fn num(v: std.json.Value, key: []const u8) f64 {
    const x = v.object.get(key) orelse return 0;
    return switch (x) {
        .integer => |i| @floatFromInt(i),
        .float => |f| f,
        else => 0,
    };
}

/// Per level and case: Hadron time change against `baseline_path` (previous commit). A change is
/// significant beyond the larger of 5% and the Hadron min..max spread of either run.
fn compareBaseline(arena: std.mem.Allocator, io: std.Io, baseline_path: []const u8, current: []const u8) !void {
    const base_src = try std.Io.Dir.cwd().readFileAlloc(io, baseline_path, arena, .limited(64 << 20));
    const base = try std.json.parseFromSliceLeaky(std.json.Value, arena, base_src, .{});
    const cur = try std.json.parseFromSliceLeaky(std.json.Value, arena, current, .{});
    if (num(base, "suite_version") != num(cur, "suite_version")) {
        std.debug.print("bench-runtime: baseline suite_version differs; comparison refused\n", .{});
        return error.BaselineMismatch;
    }
    std.debug.print("\nbench-runtime vs baseline {s} (Hadron ns per repetition; significant beyond max(5%, spread))\n", .{baseline_path});
    for (cur.object.get("levels").?.array.items) |cl| {
        const lname = cl.object.get("opt_level").?.string;
        for (base.object.get("levels").?.array.items) |bl| {
            if (!std.mem.eql(u8, bl.object.get("opt_level").?.string, lname)) continue;
            std.debug.print("{s}: overall geomean ratio {d:.3} -> {d:.3}\n", .{ lname, num(bl, "overall_geomean"), num(cl, "overall_geomean") });
            for (cl.object.get("cases").?.array.items) |cc| {
                const name = cc.object.get("name").?.string;
                for (bl.object.get("cases").?.array.items) |bc| {
                    if (!std.mem.eql(u8, bc.object.get("name").?.string, name)) continue;
                    const dt = (num(cc, "hadron_ns") - num(bc, "hadron_ns")) / num(bc, "hadron_ns");
                    const noise = @max(0.05, @max(num(cc, "hadron_spread"), num(bc, "hadron_spread")));
                    if (@abs(dt) > noise) std.debug.print("  {s:<12} {d:>7.1}% {s}\n", .{ name, dt * 100, if (dt < 0) "FASTER" else "SLOWER" });
                }
            }
        }
    }
}
