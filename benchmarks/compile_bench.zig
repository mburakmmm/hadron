//! M05P/P1.2 `bench-compile`: cold compile-time, per-phase profile, peak heap and output size of a
//! frozen HIR corpus for every P0 target and optimization level O0–Oz.
//!
//! Each sample compiles every corpus module from scratch (fresh context: parse, verify, optimize,
//! select, allocate, encode, write the object); the reported numbers are medians over samples of
//! the per-sample corpus totals. Peak heap is measured in a separate untimed pass through a counting
//! allocator (largest single-module compile). Modules a target/level rejects as unsupported are
//! listed, not silently dropped.
//!
//! Usage: `zig build bench-compile -Doptimize=ReleaseFast -- [--samples N] [--fixtures DIR]
//! [--out FILE] [--baseline FILE] [--dump-corpus DIR]`. With `--baseline`, every target/level is compared with an
//! earlier result (previous commit) and changes beyond the measured noise are reported on stderr.

const std = @import("std");
const bench_env = @import("bench_env");
const builtin = @import("builtin");
const hadron = @import("hadron");

const Target = hadron.target.descriptor.Target;
const OptLevel = hadron.opt.pipeline.OptLevel;
const Phase = hadron.profile.Phase;
const CompileProfile = hadron.profile.CompileProfile;

/// Frozen corpus membership (P1.2). Changing it invalidates baselines: bump `corpus_version`.
const corpus_version = 1;
const fixture_names = [_][]const u8{ "sum", "int_edge", "conv_edge", "fp_rules", "memory_struct", "nan_canon", "atomics_litmus", "wide_ops", "avx2_vec" };
const Generated = struct { name: []const u8, opts: hadron.codegen.fuzz_gen.Options };
const generated = [_]Generated{
    .{ .name = "gen_s1_f48", .opts = .{ .seed = 1, .funcs = 48, .rounding = false } },
    .{ .name = "gen_s2_f48", .opts = .{ .seed = 2, .funcs = 48, .rounding = false } },
    .{ .name = "gen_s3_f48_scalar", .opts = .{ .seed = 3, .funcs = 48, .rounding = false, .vectors = false } },
    // Compile-heavy: one large module.
    .{ .name = "gen_s7_f400", .opts = .{ .seed = 7, .funcs = 400, .rounding = false } },
};

const targets = [_]Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux, .x86_64_windows };
const levels = [_]OptLevel{ .o0, .o1, .o2, .o3, .os, .oz };

const Module = struct { name: []const u8, src: []const u8 };

const Result = struct {
    target: Target,
    level: OptLevel,
    compiled: u32 = 0,
    skipped: std.ArrayList([]const u8) = .empty,
    e2e: []u64,
    phases: [Phase.count][]u64,
    peak_heap: usize = 0,
    frontend_peak_heap: usize = 0,
    object_bytes: u64 = 0,
    code_bytes: u64 = 0,
    mir_insts: u64 = 0,
    spill_stores: u64 = 0,
    spill_reloads: u64 = 0,
    moves_coalesced: u64 = 0,
    moves_left: u64 = 0,
    functions: u32 = 0,
};

fn median(xs: []u64) u64 {
    std.mem.sort(u64, xs, {}, std.sort.asc(u64));
    const n = xs.len;
    return if (n % 2 == 1) xs[n / 2] else (xs[n / 2 - 1] + xs[n / 2]) / 2;
}

fn minOf(xs: []const u64) u64 {
    var m: u64 = std.math.maxInt(u64);
    for (xs) |x| m = @min(m, x);
    return m;
}

fn maxOf(xs: []const u64) u64 {
    var m: u64 = 0;
    for (xs) |x| m = @max(m, x);
    return m;
}

/// One cold compile of `src`. Returns the object size, or null when the target/level rejects the
/// module as unsupported (any other error aborts the benchmark).
fn compileOnce(
    allocator: std.mem.Allocator,
    t: Target,
    lvl: OptLevel,
    src: []const u8,
    prof: ?*CompileProfile,
    err_name: *[]const u8,
    /// When set, receives the counting allocator's peak right after parse + verify.
    frontend_peak: ?struct { ca: *hadron.profile.CountingAllocator, out: *usize },
) !?usize {
    var ctx = hadron.context.Context.init(allocator, .{});
    defer ctx.deinit() catch {};
    var diags = hadron.diag.DiagnosticBag.init(allocator, 64);
    defer diags.deinit();
    const m_parse = hadron.profile.begin(prof);
    var mod = try hadron.hir.parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    m_parse.end(.parse);
    const m_ver = hadron.profile.begin(prof);
    try hadron.hir.verifier.verify(&mod, &diags, .{});
    m_ver.end(.verify);
    if (frontend_peak) |fp| fp.out.* = @max(fp.out.*, fp.ca.peak);
    const feats = hadron.target.features.TargetFeatures.baselineFor(t);
    _ = try hadron.opt.pipeline.runProfiled(allocator, &mod, t, feats, lvl, null, prof);
    const obj = hadron.codegen.aot.compileModuleToObjectWithOptions(allocator, t, feats, &mod, .{ .opt_level = @backingInt(lvl), .profile = prof }) catch |err| switch (err) {
        error.UnsupportedInstruction, error.UnsupportedTarget, error.UnsupportedAbiSignature => {
            err_name.* = @errorName(err);
            return null;
        },
        else => return err,
    };
    defer allocator.free(obj);
    return obj.len;
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    _ = try bench_env.applyWindowsAffinity(arena, init.environ_map);

    var samples: usize = 10;
    var fixtures_dir: []const u8 = "tests/fixtures";
    var out_path: ?[]const u8 = null;
    var baseline_path: ?[]const u8 = null;
    var dump_dir: ?[]const u8 = null;
    var ai: usize = 1;
    while (ai < args.len) : (ai += 1) {
        const a = args[ai];
        if (ai + 1 >= args.len) {
            std.debug.print("bench-compile: missing value after {s}\n", .{a});
            return error.InvalidArgument;
        }
        if (std.mem.eql(u8, a, "--samples")) {
            samples = try std.fmt.parseInt(usize, args[ai + 1], 10);
            if (samples == 0 or samples > 1000) return error.InvalidArgument;
        } else if (std.mem.eql(u8, a, "--fixtures")) {
            fixtures_dir = args[ai + 1];
        } else if (std.mem.eql(u8, a, "--out")) {
            out_path = args[ai + 1];
        } else if (std.mem.eql(u8, a, "--baseline")) {
            baseline_path = args[ai + 1];
        } else if (std.mem.eql(u8, a, "--dump-corpus")) {
            dump_dir = args[ai + 1];
        } else {
            std.debug.print("bench-compile: unknown argument {s}\n", .{a});
            return error.InvalidArgument;
        }
        ai += 1;
    }

    // Corpus.
    var corpus: std.ArrayList(Module) = .empty;
    const cwd = std.Io.Dir.cwd();
    var fdir = try cwd.openDir(io, fixtures_dir, .{});
    defer fdir.close(io);
    for (fixture_names) |n| {
        const path = try std.fmt.allocPrint(arena, "{s}.hir", .{n});
        const src = try fdir.readFileAlloc(io, path, arena, .limited(16 << 20));
        try corpus.append(arena, .{ .name = n, .src = src });
    }
    for (generated) |g| {
        const src = try hadron.codegen.fuzz_gen.generateModule(arena, g.opts);
        try corpus.append(arena, .{ .name = g.name, .src = src });
    }

    if (dump_dir) |dd| {
        // Writes the frozen corpus as `.hir` files (reproduction, external references) and exits.
        var d = try cwd.createDirPathOpen(io, dd, .{});
        defer d.close(io);
        for (corpus.items) |m| {
            const path = try std.fmt.allocPrint(arena, "{s}.hir", .{m.name});
            try d.writeFile(io, .{ .sub_path = path, .data = m.src });
        }
        std.debug.print("bench-compile: wrote {d} corpus modules to {s}\n", .{ corpus.items.len, dd });
        return;
    }

    var results: std.ArrayList(Result) = .empty;
    for (targets) |t| {
        for (levels) |lvl| {
            var r: Result = .{ .target = t, .level = lvl, .e2e = try arena.alloc(u64, samples), .phases = undefined };
            for (&r.phases) |*ph| ph.* = try arena.alloc(u64, samples);

            // Untimed pass: support, sizes, deterministic counters and peak heap.
            var ca = hadron.profile.CountingAllocator.init(gpa);
            var counters = CompileProfile.init(io);
            for (corpus.items) |m| {
                ca.resetPeak();
                var ename: []const u8 = "";
                const sz = try compileOnce(ca.allocator(), t, lvl, m.src, &counters, &ename, .{ .ca = &ca, .out = &r.frontend_peak_heap });
                if (sz) |bytes| {
                    r.compiled += 1;
                    r.object_bytes += bytes;
                    r.peak_heap = @max(r.peak_heap, ca.peak);
                } else {
                    try r.skipped.append(arena, try std.fmt.allocPrint(arena, "{s}:{s}", .{ m.name, ename }));
                }
            }
            r.code_bytes = counters.code_bytes;
            r.mir_insts = counters.mir_insts;
            r.spill_stores = counters.spill_stores;
            r.spill_reloads = counters.spill_reloads;
            r.moves_coalesced = counters.moves_coalesced;
            r.moves_left = counters.moves_left;
            r.functions = counters.functions;

            // Timed cold samples (supported modules only).
            for (0..samples) |si| {
                var p = CompileProfile.init(io);
                var e2e: u64 = 0;
                for (corpus.items) |m| {
                    var ename: []const u8 = "";
                    var mp = CompileProfile.init(io);
                    const t0 = std.Io.Clock.awake.now(io);
                    const sz = try compileOnce(gpa, t, lvl, m.src, &mp, &ename, null);
                    const t1 = std.Io.Clock.awake.now(io);
                    if (sz == null) continue;
                    e2e += @intCast(t0.durationTo(t1).toNanoseconds());
                    p.add(&mp);
                }
                r.e2e[si] = e2e;
                for (&r.phases, 0..) |ph, pi| ph[si] = p.ns[pi];
            }
            try results.append(arena, r);
            std.debug.print("bench-compile: {s} {s}: {d} modules, e2e median {d} us\n", .{ t.canonical_triple, lvl.label(), r.compiled, median(try arena.dupe(u64, r.e2e)) / 1000 });
        }
    }

    // JSON report.
    var json: std.Io.Writer.Allocating = .init(arena);
    const w = &json.writer;
    try w.writeAll("{\n");
    try bench_env.writeJson(w, bench_env.collect(arena, io, init.environ_map, &.{}), "  ");
    try w.print(
        \\,
        \\  "suite": "bench-compile",
        \\  "corpus_version": {d},
        \\  "zig_version": "{s}",
        \\  "hadron_build_mode": "{s}",
        \\  "host_arch": "{s}",
        \\  "host_os": "{s}",
        \\  "features": "baseline",
        \\  "samples": {d},
        \\  "scope": "cold per-module compile: parse+verify+optimize+isel+regalloc+encode+object write, no linking; times are per-sample corpus totals, median over samples",
        \\  "corpus": [
    , .{ corpus_version, builtin.zig_version_string, @tagName(builtin.mode), @tagName(builtin.cpu.arch), @tagName(builtin.os.tag), samples });
    for (corpus.items, 0..) |m, i| try w.print("{s}{{ \"name\": \"{s}\", \"bytes\": {d} }}", .{ if (i == 0) "" else ", ", m.name, m.src.len });
    try w.writeAll("],\n  \"results\": [\n");
    for (results.items, 0..) |*r, ri| {
        const e2e_sorted = try arena.dupe(u64, r.e2e);
        const e2e_med = median(e2e_sorted);
        var phase_sum: u64 = 0;
        var phase_meds: [Phase.count]u64 = undefined;
        for (r.phases, 0..) |ph, pi| {
            phase_meds[pi] = median(try arena.dupe(u64, ph));
            phase_sum += phase_meds[pi];
        }
        const coverage = if (e2e_med == 0) 0.0 else @as(f64, @floatFromInt(phase_sum)) / @as(f64, @floatFromInt(e2e_med));
        try w.print("    {{ \"target\": \"{s}\", \"opt_level\": \"{s}\", \"modules\": {d}, \"skipped\": [", .{ r.target.canonical_triple, r.level.label(), r.compiled });
        for (r.skipped.items, 0..) |s, si| try w.print("{s}\"{s}\"", .{ if (si == 0) "" else ", ", s });
        try w.print("], \"e2e_median_ns\": {d}, \"e2e_min_ns\": {d}, \"e2e_max_ns\": {d}, \"phase_coverage\": {d:.3}, \"phases_median_ns\": {{", .{ e2e_med, minOf(r.e2e), maxOf(r.e2e), coverage });
        for (phase_meds, 0..) |v, pi| try w.print("{s}\"{s}\": {d}", .{ if (pi == 0) " " else ", ", @tagName(@as(Phase, @fromBackingInt(@intCast(pi)))), v });
        try w.print(" }}, \"peak_heap_bytes\": {d}, \"frontend_peak_heap_bytes\": {d}, \"object_bytes\": {d}, \"code_bytes\": {d}, \"functions\": {d}, \"mir_insts\": {d}, \"spill_stores\": {d}, \"spill_reloads\": {d}, \"moves_coalesced\": {d}, \"moves_left\": {d} }}{s}\n", .{ r.peak_heap, r.frontend_peak_heap, r.object_bytes, r.code_bytes, r.functions, r.mir_insts, r.spill_stores, r.spill_reloads, r.moves_coalesced, r.moves_left, if (ri + 1 < results.items.len) "," else "" });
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

/// Relative change of `cur` over `base`, as a fraction.
fn rel(cur: f64, base: f64) f64 {
    return if (base == 0) 0 else (cur - base) / base;
}

fn getNum(v: std.json.Value, key: []const u8) f64 {
    const x = v.object.get(key) orelse return 0;
    return switch (x) {
        .integer => |i| @floatFromInt(i),
        .float => |f| f,
        else => 0,
    };
}

/// Prints, per target/level, the change in median compile time, peak heap and object/code bytes
/// against `baseline_path`. A time change is called significant only beyond the larger of 3% and
/// half the relative min..max spread of either run; sizes and counters are exact.
fn compareBaseline(arena: std.mem.Allocator, io: std.Io, baseline_path: []const u8, current: []const u8) !void {
    const base_src = try std.Io.Dir.cwd().readFileAlloc(io, baseline_path, arena, .limited(64 << 20));
    const base = try std.json.parseFromSliceLeaky(std.json.Value, arena, base_src, .{});
    const cur = try std.json.parseFromSliceLeaky(std.json.Value, arena, current, .{});
    if (getNum(base, "corpus_version") != getNum(cur, "corpus_version")) {
        std.debug.print("bench-compile: baseline corpus_version differs; comparison refused\n", .{});
        return error.BaselineMismatch;
    }
    std.debug.print("\nbench-compile vs baseline {s} (time: significant beyond max(3%, half spread))\n", .{baseline_path});
    std.debug.print("{s:<26} {s:<3} {s:>9} {s:>9} {s:>8} {s:>6} {s:>8} {s:>8}\n", .{ "target", "lvl", "base_us", "cur_us", "time", "sig", "heap", "code" });
    for (cur.object.get("results").?.array.items) |cr| {
        const tname = cr.object.get("target").?.string;
        const lname = cr.object.get("opt_level").?.string;
        for (base.object.get("results").?.array.items) |br| {
            if (!std.mem.eql(u8, br.object.get("target").?.string, tname) or !std.mem.eql(u8, br.object.get("opt_level").?.string, lname)) continue;
            const cm = getNum(cr, "e2e_median_ns");
            const bm = getNum(br, "e2e_median_ns");
            const spread_c = rel(getNum(cr, "e2e_max_ns"), getNum(cr, "e2e_min_ns"));
            const spread_b = rel(getNum(br, "e2e_max_ns"), getNum(br, "e2e_min_ns"));
            const noise = @max(0.03, @max(spread_c, spread_b) / 2);
            const dt = rel(cm, bm);
            const sig: []const u8 = if (@abs(dt) <= noise) "noise" else if (dt < 0) "FASTER" else "SLOWER";
            std.debug.print("{s:<26} {s:<3} {d:>9.0} {d:>9.0} {d:>7.1}% {s:>6} {d:>7.1}% {d:>7.1}%\n", .{ tname, lname, bm / 1000, cm / 1000, dt * 100, sig, rel(getNum(cr, "peak_heap_bytes"), getNum(br, "peak_heap_bytes")) * 100, rel(getNum(cr, "code_bytes"), getNum(br, "code_bytes")) * 100 });
        }
    }
}
