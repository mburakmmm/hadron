//! M05P/P5.2 performance regression gate (development and CI tool, never a product dependency).
//!
//!     perf-gate --policy FILE --profile NAME --runtime BASE.json:CUR.json [--runtime ...]
//!               [--compile BASE.json:CUR.json [--compile ...]] [--report-only]
//!
//! Compares `bench-runtime` and `bench-compile` reports of a base build (normally the previous
//! commit) with the current build and fails when a slowdown exceeds the thresholds recorded in the
//! policy file (`benchmarks/perf_gate_policy.json`, measured per host class). Each `--runtime` pair
//! is one interleaved round; a runtime regression counts only when every round shows it, so a
//! single noisy round can neither fail nor pass the gate on its own.
//!
//! Runtime (per level in `runtime_levels`):
//!   * geomean: `1 - cur/base` of `overall_geomean` above `geomean_drop` in every round -> FAIL;
//!   * kernel: `cur_ns/base_ns - 1` above `max(kernel_slowdown (or its override), spread_factor *
//!     max(base, cur) hadron_spread)` in every round -> FAIL, unless both reports of every round
//!     carry the same non-empty `code_hash` (identical machine code, only its address moved):
//!     then it is reported as LAYOUT and does not fail (the geomean check still applies).
//! Compile (per target in the report):
//!   * time, levels in `compile_levels`: `e2e_median_ns` change above `max(compile_slowdown,
//!     compile_spread_factor * max relative min..max spread)` in every `--compile` round -> FAIL;
//!     above `compile_warn` in every round -> WARN;
//!   * peak heap, every level: growth above `heap_growth` -> FAIL (exact counter, first round);
//!   * code bytes, levels listed in `size_growth`: growth above the listed fraction -> FAIL (first
//!     round).
//! Reports with different `suite_version`/`corpus_version`, target, CPU profile or build mode are
//! refused (exit 2), as are non-`ReleaseFast` reports. Exit status: 0 pass, 1 regression, 2 error.
const std = @import("std");

pub const Policy = struct {
    runtime_levels: []const []const u8,
    geomean_drop: f64,
    kernel_slowdown: f64,
    kernel_spread_factor: f64,
    kernel_overrides: []const Override = &.{},
    compile_levels: []const []const u8,
    compile_slowdown: f64,
    /// Compile-time growth above this (but within `compile_slowdown`) is reported as `warn`: the
    /// owner rule asks for a phase profile beyond 3 % even when the gate passes.
    compile_warn: f64 = 0,
    compile_spread_factor: f64,
    heap_growth: f64,
    size_growth: []const LevelLimit = &.{},
    min_rounds: u32 = 1,
    /// P6.0a: a target is declared met only on a checkpoint of at least this many rounds.
    checkpoint_rounds: u32 = 3,

    pub const Override = struct { level: []const u8, kernel: []const u8, slowdown: f64 };
    pub const LevelLimit = struct { level: []const u8, growth: f64 };

    fn kernelThreshold(self: Policy, level: []const u8, kernel: []const u8) f64 {
        for (self.kernel_overrides) |o| {
            if (std.mem.eql(u8, o.level, level) and std.mem.eql(u8, o.kernel, kernel)) return o.slowdown;
        }
        return self.kernel_slowdown;
    }

    fn sizeLimit(self: Policy, level: []const u8) ?f64 {
        for (self.size_growth) |l| if (std.mem.eql(u8, l.level, level)) return l.growth;
        return null;
    }
};

pub const Verdict = enum { pass, faster, warn, layout, fail };

pub const Finding = struct {
    verdict: Verdict,
    what: []const u8, // "geomean", "kernel", "compile-time", "heap", "code-size"
    scope: []const u8, // level or target/level
    name: []const u8, // kernel name or ""
    change: f64, // worst (smallest in magnitude) change over rounds, as a fraction
    threshold: f64,
};

pub const Error = error{ Refused, OutOfMemory };

pub const Result = struct {
    findings: std.ArrayList(Finding) = .empty,
    failed: bool = false,
    refusal: ?[]const u8 = null,
};

const Json = std.json.Value;

fn field(v: Json, name: []const u8) ?Json {
    return switch (v) {
        .object => |o| o.get(name),
        else => null,
    };
}

fn num(v: Json, name: []const u8) ?f64 {
    const f = field(v, name) orelse return null;
    return switch (f) {
        .float => |x| x,
        .integer => |x| @floatFromInt(x),
        .number_string => |s| std.fmt.parseFloat(f64, s) catch null,
        else => null,
    };
}

fn str(v: Json, name: []const u8) ?[]const u8 {
    const f = field(v, name) orelse return null;
    return switch (f) {
        .string => |s| s,
        else => null,
    };
}

fn arr(v: Json, name: []const u8) ?[]Json {
    const f = field(v, name) orelse return null;
    return switch (f) {
        .array => |a| a.items,
        else => null,
    };
}

fn contains(list: []const []const u8, s: []const u8) bool {
    for (list) |x| if (std.mem.eql(u8, x, s)) return true;
    return false;
}

fn findBy(items: []Json, key: []const u8, value: []const u8) ?Json {
    for (items) |it| if (str(it, key)) |s| if (std.mem.eql(u8, s, value)) return it;
    return null;
}

fn refuse(res: *Result, why: []const u8) Error {
    res.refusal = why;
    return error.Refused;
}

/// Both reports of a pair must describe the same experiment.
fn checkSame(res: *Result, base: Json, cur: Json, keys: []const []const u8) Error!void {
    for (keys) |k| {
        const a = field(base, k) orelse return refuse(res, "report field missing");
        const b = field(cur, k) orelse return refuse(res, "report field missing");
        const same = switch (a) {
            .string => |s| b == .string and std.mem.eql(u8, s, b.string),
            .integer => |x| b == .integer and x == b.integer,
            else => false,
        };
        if (!same) return refuse(res, "base and current reports differ in suite/corpus version, target, CPU or build mode");
    }
    // P6.0a: reports that carry an environment block must come from the same machine state.
    if (field(base, "environment")) |be| if (field(cur, "environment")) |ce| {
        for ([_][]const u8{ "cpu_model", "os", "pinning" }) |k| {
            const x = str(be, k) orelse return refuse(res, "environment field missing");
            const y = str(ce, k) orelse return refuse(res, "environment field missing");
            if (!std.mem.eql(u8, x, y)) return refuse(res, "base and current reports come from different hosts, OSes or CPU pinning");
        }
    };
    // P6.0b: dev and held-out kernel sets are never compared (reports before P6.0b are dev).
    const ks_base = str(base, "kernel_set") orelse "dev";
    const ks_cur = str(cur, "kernel_set") orelse "dev";
    if (!std.mem.eql(u8, ks_base, ks_cur)) return refuse(res, "base and current reports measure different kernel sets (dev vs heldout)");
    const mode = str(base, "hadron_build_mode") orelse return refuse(res, "report field missing");
    // `@tagName(builtin.mode)` is "fast" in Zig 0.17 ("ReleaseFast" in older releases).
    if (!std.mem.eql(u8, mode, "fast") and !std.mem.eql(u8, mode, "ReleaseFast")) return refuse(res, "reports must come from ReleaseFast builds");
}

/// Runtime rounds: each element is a (base, current) pair of parsed `bench-runtime` reports.
pub fn evaluateRuntime(gpa: std.mem.Allocator, policy: Policy, rounds: []const [2]Json, res: *Result) Error!void {
    if (rounds.len == 0) return;
    if (rounds.len < policy.min_rounds) return refuse(res, "fewer runtime rounds than the policy's min_rounds");
    for (rounds) |r| try checkSame(res, r[0], r[1], &.{ "suite_version", "target", "cpu", "hadron_build_mode" });
    // Rounds must also agree with each other on the experiment.
    for (rounds[1..]) |r| try checkSame(res, rounds[0][0], r[0], &.{ "suite_version", "target", "cpu" });

    for (policy.runtime_levels) |lvl| {
        var levels: std.ArrayList([2]Json) = .empty;
        defer levels.deinit(gpa);
        for (rounds) |r| {
            const bl = findBy(arr(r[0], "levels") orelse return refuse(res, "report has no levels"), "opt_level", lvl) orelse return refuse(res, "a gated level is missing from a report");
            const cl = findBy(arr(r[1], "levels") orelse return refuse(res, "report has no levels"), "opt_level", lvl) orelse return refuse(res, "a gated level is missing from a report");
            try levels.append(gpa, .{ bl, cl });
        }

        // Geomean (higher is better): a drop in every round.
        var geo_all = true;
        var geo_min: f64 = std.math.inf(f64);
        for (levels.items) |p| {
            const b = num(p[0], "overall_geomean") orelse return refuse(res, "level without overall_geomean");
            const c = num(p[1], "overall_geomean") orelse return refuse(res, "level without overall_geomean");
            const drop = 1.0 - c / b;
            geo_min = @min(geo_min, drop);
            if (!(drop > policy.geomean_drop)) geo_all = false;
        }
        if (geo_all) {
            try res.findings.append(gpa, .{ .verdict = .fail, .what = "geomean", .scope = lvl, .name = "", .change = -geo_min, .threshold = policy.geomean_drop });
            res.failed = true;
        }

        // Kernels of the first round's current report; every round must have them.
        const kernels = arr(levels.items[0][1], "cases") orelse return refuse(res, "level without cases");
        for (kernels) |k0| {
            const name = str(k0, "name") orelse return refuse(res, "case without name");
            var slower_all = true;
            var faster_all = true;
            var same_code = true;
            var worst_slow: f64 = std.math.inf(f64);
            var worst_fast: f64 = -std.math.inf(f64);
            var thr_used: f64 = 0;
            for (levels.items) |p| {
                const bk = findBy(arr(p[0], "cases") orelse return refuse(res, "level without cases"), "name", name) orelse return refuse(res, "kernel sets differ between reports");
                const ck = findBy(arr(p[1], "cases") orelse return refuse(res, "level without cases"), "name", name) orelse return refuse(res, "kernel sets differ between reports");
                const bt = num(bk, "hadron_ns") orelse return refuse(res, "case without hadron_ns");
                const ct = num(ck, "hadron_ns") orelse return refuse(res, "case without hadron_ns");
                if (!(bt > 0) or !(ct > 0)) return refuse(res, "non-positive kernel time");
                const spread = @max(num(bk, "hadron_spread") orelse 0, num(ck, "hadron_spread") orelse 0);
                const thr = @max(policy.kernelThreshold(lvl, name), policy.kernel_spread_factor * spread);
                thr_used = @max(thr_used, thr);
                const dt = ct / bt - 1.0;
                if (!(dt > thr)) slower_all = false;
                if (!(dt < -thr)) faster_all = false;
                worst_slow = @min(worst_slow, dt);
                worst_fast = @max(worst_fast, dt);
                const bh = str(bk, "code_hash") orelse "";
                const ch = str(ck, "code_hash") orelse "";
                if (bh.len == 0 or !std.mem.eql(u8, bh, ch)) same_code = false;
            }
            if (slower_all) {
                const v: Verdict = if (same_code) .layout else .fail;
                try res.findings.append(gpa, .{ .verdict = v, .what = "kernel", .scope = lvl, .name = name, .change = worst_slow, .threshold = thr_used });
                if (v == .fail) res.failed = true;
            } else if (faster_all) {
                try res.findings.append(gpa, .{ .verdict = .faster, .what = "kernel", .scope = lvl, .name = name, .change = worst_fast, .threshold = thr_used });
            }
        }
    }
}

fn relSpread(r: Json) f64 {
    const mx = num(r, "e2e_max_ns") orelse return 0;
    const mn = num(r, "e2e_min_ns") orelse return 0;
    return if (mn > 0) mx / mn - 1.0 else 0;
}

fn findResult(report: Json, target: []const u8, level: []const u8) ?Json {
    for (arr(report, "results") orelse return null) |x| {
        if (std.mem.eql(u8, str(x, "target") orelse "", target) and std.mem.eql(u8, str(x, "opt_level") orelse "", level)) return x;
    }
    return null;
}

/// Compile rounds: each element is a (base, current) pair of parsed `bench-compile` reports.
pub fn evaluateCompile(gpa: std.mem.Allocator, policy: Policy, rounds: []const [2]Json, res: *Result) Error!void {
    if (rounds.len == 0) return;
    const keys = [_][]const u8{ "corpus_version", "host_arch", "host_os", "hadron_build_mode" };
    for (rounds) |p| try checkSame(res, p[0], p[1], &keys);
    for (rounds[1..]) |p| try checkSame(res, rounds[0][0], p[0], &keys);
    const crs = arr(rounds[0][1], "results") orelse return refuse(res, "compile report without results");
    for (crs) |cr| {
        const tname = str(cr, "target") orelse return refuse(res, "result without target");
        const lname = str(cr, "opt_level") orelse return refuse(res, "result without opt_level");
        const b = findResult(rounds[0][0], tname, lname) orelse return refuse(res, "compile configurations differ between reports");
        const scope = try std.fmt.allocPrint(gpa, "{s}/{s}", .{ tname, lname });

        if (contains(policy.compile_levels, lname)) {
            var slower_all = true;
            var warn_all = policy.compile_warn > 0;
            var faster_all = true;
            var least_slow: f64 = std.math.inf(f64);
            var least_fast: f64 = -std.math.inf(f64);
            var thr_used: f64 = 0;
            for (rounds) |p| {
                const rb = findResult(p[0], tname, lname) orelse return refuse(res, "compile configurations differ between reports");
                const rc = findResult(p[1], tname, lname) orelse return refuse(res, "compile configurations differ between reports");
                const bm = num(rb, "e2e_median_ns") orelse return refuse(res, "result without e2e_median_ns");
                const cm = num(rc, "e2e_median_ns") orelse return refuse(res, "result without e2e_median_ns");
                const thr = @max(policy.compile_slowdown, policy.compile_spread_factor * @max(relSpread(rb), relSpread(rc)));
                thr_used = @max(thr_used, thr);
                const dt = cm / bm - 1.0;
                if (!(dt > thr)) slower_all = false;
                if (!(dt > policy.compile_warn)) warn_all = false;
                if (!(dt < -thr)) faster_all = false;
                least_slow = @min(least_slow, dt);
                least_fast = @max(least_fast, dt);
            }
            if (slower_all) {
                try res.findings.append(gpa, .{ .verdict = .fail, .what = "compile-time", .scope = scope, .name = "", .change = least_slow, .threshold = thr_used });
                res.failed = true;
            } else if (warn_all) {
                try res.findings.append(gpa, .{ .verdict = .warn, .what = "compile-time", .scope = scope, .name = "", .change = least_slow, .threshold = policy.compile_warn });
            } else if (faster_all) {
                try res.findings.append(gpa, .{ .verdict = .faster, .what = "compile-time", .scope = scope, .name = "", .change = least_fast, .threshold = thr_used });
            }
        }
        const bh = num(b, "peak_heap_bytes") orelse return refuse(res, "result without peak_heap_bytes");
        const chp = num(cr, "peak_heap_bytes") orelse return refuse(res, "result without peak_heap_bytes");
        const dh = chp / bh - 1.0;
        if (dh > policy.heap_growth) {
            try res.findings.append(gpa, .{ .verdict = .fail, .what = "heap", .scope = scope, .name = "", .change = dh, .threshold = policy.heap_growth });
            res.failed = true;
        }
        if (policy.sizeLimit(lname)) |lim| {
            const bc = num(b, "code_bytes") orelse return refuse(res, "result without code_bytes");
            const cc = num(cr, "code_bytes") orelse return refuse(res, "result without code_bytes");
            const ds = cc / bc - 1.0;
            if (ds > lim) {
                try res.findings.append(gpa, .{ .verdict = .fail, .what = "code-size", .scope = scope, .name = "", .change = ds, .threshold = lim });
                res.failed = true;
            }
        }
    }
}

/// P6.0a contract: a difference counts only beyond `max(3 %, 2 x self-vs-self noise)`.
pub const noise_floor: f64 = 0.03;

fn ceilPct(x: f64) f64 {
    return @ceil(x * 100.0 - 1e-9) / 100.0;
}

/// Derives a host profile from self-vs-self reports (the same build measured against itself):
/// noise = the largest change any round shows; thresholds = max(3 %, 2 x noise), rounded up to a
/// whole percent; the kernel default covers the 90th percentile of kernels, the rest get overrides.
pub fn calibrate(gpa: std.mem.Allocator, rounds: []const [2]Json, compile: ?[2]Json, w: *std.Io.Writer) !void {
    if (rounds.len < 3) return error.NeedThreeRounds;
    // The levels the rounds measured; O2 and O3 always, O1 since the owner decision of 2026-12-25.
    var lvls: std.ArrayList([]const u8) = .empty;
    defer lvls.deinit(gpa);
    for (arr(rounds[0][0], "levels") orelse return error.BadReport) |l| try lvls.append(gpa, str(l, "opt_level") orelse return error.BadReport);
    for ([_][]const u8{ "o2", "o3" }) |need| {
        for (lvls.items) |l| {
            if (std.mem.eql(u8, l, need)) break;
        } else return error.BadReport;
    }
    var geo_noise: f64 = 0;
    var knoise: std.ArrayList(struct { lvl: []const u8, name: []const u8, n: f64 }) = .empty;
    defer knoise.deinit(gpa);
    for (lvls.items) |lvl| {
        for (rounds, 0..) |r, ri| {
            const bl = findBy(arr(r[0], "levels") orelse return error.BadReport, "opt_level", lvl) orelse return error.BadReport;
            const cl = findBy(arr(r[1], "levels") orelse return error.BadReport, "opt_level", lvl) orelse return error.BadReport;
            geo_noise = @max(geo_noise, @abs((num(cl, "overall_geomean") orelse return error.BadReport) / (num(bl, "overall_geomean") orelse return error.BadReport) - 1.0));
            for (arr(bl, "cases") orelse return error.BadReport) |bk| {
                const name = str(bk, "name") orelse return error.BadReport;
                const ck = findBy(arr(cl, "cases") orelse return error.BadReport, "name", name) orelse return error.BadReport;
                const d = @abs((num(ck, "hadron_ns") orelse return error.BadReport) / (num(bk, "hadron_ns") orelse return error.BadReport) - 1.0);
                if (ri == 0) {
                    try knoise.append(gpa, .{ .lvl = lvl, .name = name, .n = d });
                } else {
                    const idx = blk: {
                        for (knoise.items, 0..) |kn, j| if (std.mem.eql(u8, kn.lvl, lvl) and std.mem.eql(u8, kn.name, name)) break :blk j;
                        return error.BadReport; // kernel sets differ between rounds
                    };
                    knoise.items[idx].n = @max(knoise.items[idx].n, d);
                }
            }
        }
    }
    var sorted = try gpa.alloc(f64, knoise.items.len);
    defer gpa.free(sorted);
    for (knoise.items, 0..) |kn, i| sorted[i] = kn.n;
    std.mem.sort(f64, sorted, {}, std.sort.asc(f64));
    const p90 = sorted[(sorted.len * 9) / 10 -| 1];
    const kdef = ceilPct(@max(noise_floor, 2 * p90));
    var cnoise: f64 = 0;
    if (compile) |c| {
        for (arr(c[1], "results") orelse return error.BadReport) |cr| {
            for (arr(c[0], "results") orelse return error.BadReport) |br| {
                if (std.mem.eql(u8, str(br, "target") orelse "", str(cr, "target") orelse "") and std.mem.eql(u8, str(br, "opt_level") orelse "", str(cr, "opt_level") orelse ""))
                    cnoise = @max(cnoise, @abs((num(cr, "e2e_median_ns") orelse return error.BadReport) / (num(br, "e2e_median_ns") orelse return error.BadReport) - 1.0));
            }
        }
    }
    const env = field(rounds[0][1], "environment");
    try w.print("{{\n \"calibration\": \"perf-gate --calibrate: {d} self-vs-self rounds on {s} ({s}, {s}); noise: geomean {d:.2}%, kernel p90 {d:.2}% max {d:.2}%, compile {d:.2}%\",\n", .{
        rounds.len,
        if (env) |e| str(e, "cpu_model") orelse "?" else "?",
        if (env) |e| str(e, "os") orelse "?" else "?",
        if (env) |e| str(e, "pinning") orelse "?" else "?",
        geo_noise * 100,
        p90 * 100,
        sorted[sorted.len - 1] * 100,
        cnoise * 100,
    });
    try w.writeAll(" \"runtime_levels\": [");
    for (lvls.items, 0..) |l, i| try w.print("{s}\"{s}\"", .{ if (i == 0) "" else ", ", l });
    try w.print("], \"geomean_drop\": {d:.2}, \"kernel_slowdown\": {d:.2}, \"kernel_spread_factor\": 0.0,\n \"kernel_overrides\": [", .{ ceilPct(@max(noise_floor, 2 * geo_noise)), kdef });
    var first = true;
    for (knoise.items) |kn| {
        const t = ceilPct(@max(noise_floor, 2 * kn.n));
        if (t <= kdef) continue;
        try w.print("{s}\n  {{\"level\": \"{s}\", \"kernel\": \"{s}\", \"slowdown\": {d:.2}}}", .{ if (first) "" else ",", kn.lvl, kn.name, t });
        first = false;
    }
    try w.print("],\n \"compile_levels\": [\"o1\", \"o2\", \"o3\"], \"compile_slowdown\": {d:.2}, \"compile_warn\": 0.03, \"compile_spread_factor\": 0.5,\n \"heap_growth\": 0.01, \"size_growth\": [{{\"level\": \"os\", \"growth\": 0.005}}, {{\"level\": \"oz\", \"growth\": 0.005}}], \"min_rounds\": 2, \"checkpoint_rounds\": 3\n}}\n", .{ceilPct(@max(noise_floor, 2 * cnoise))});
}

fn readJson(arena: std.mem.Allocator, io: std.Io, path: []const u8) !Json {
    const src = try std.Io.Dir.cwd().readFileAlloc(io, path, arena, .limited(64 << 20));
    return std.json.parseFromSliceLeaky(Json, arena, src, .{});
}

fn splitPair(s: []const u8) ?[2][]const u8 {
    const i = std.mem.lastIndexOfScalar(u8, s, ':') orelse return null;
    if (i == 0 or i + 1 == s.len) return null;
    return .{ s[0..i], s[i + 1 ..] };
}

pub fn main(init: std.process.Init) !u8 {
    const arena = init.arena.allocator();
    const io = init.io;
    const args = try init.minimal.args.toSlice(arena);
    var policy_path: ?[]const u8 = null;
    var profile: ?[]const u8 = null;
    var report_only = false;
    var calibrate_mode = false;
    var checkpoint = false;
    var rt_pairs: std.ArrayList([2][]const u8) = .empty;
    var ct_pairs: std.ArrayList([2][]const u8) = .empty;
    var ai: usize = 1;
    while (ai < args.len) : (ai += 1) {
        const a = args[ai];
        if (std.mem.eql(u8, a, "--report-only")) {
            report_only = true;
            continue;
        }
        if (std.mem.eql(u8, a, "--calibrate")) {
            calibrate_mode = true;
            continue;
        }
        if (std.mem.eql(u8, a, "--checkpoint")) {
            checkpoint = true;
            continue;
        }
        if (ai + 1 >= args.len) return usage();
        const v = args[ai + 1];
        ai += 1;
        if (std.mem.eql(u8, a, "--policy")) {
            policy_path = v;
        } else if (std.mem.eql(u8, a, "--profile")) {
            profile = v;
        } else if (std.mem.eql(u8, a, "--runtime")) {
            try rt_pairs.append(arena, splitPair(v) orelse return usage());
        } else if (std.mem.eql(u8, a, "--compile")) {
            try ct_pairs.append(arena, splitPair(v) orelse return usage());
        } else return usage();
    }
    if (calibrate_mode) {
        var rounds: std.ArrayList([2]Json) = .empty;
        for (rt_pairs.items) |p| try rounds.append(arena, .{ try readJson(arena, io, p[0]), try readJson(arena, io, p[1]) });
        const cp: ?[2]Json = if (ct_pairs.items.len > 0) .{ try readJson(arena, io, ct_pairs.items[0][0]), try readJson(arena, io, ct_pairs.items[0][1]) } else null;
        var buf: [4096]u8 = undefined;
        var fw: std.Io.File.Writer = .init(.stdout(), io, &buf);
        calibrate(arena, rounds.items, cp, &fw.interface) catch |e| {
            std.debug.print("perf-gate --calibrate: {s} (needs >= 3 self-vs-self --runtime rounds with o2 and o3)\n", .{@errorName(e)});
            return 2;
        };
        try fw.interface.flush();
        return 0;
    }
    const pp = policy_path orelse return usage();
    const pname = profile orelse return usage();
    if (rt_pairs.items.len == 0 and ct_pairs.items.len == 0) return usage();

    const pdoc = try readJson(arena, io, pp);
    const profiles = field(pdoc, "profiles") orelse {
        std.debug.print("perf-gate: policy has no profiles\n", .{});
        return 2;
    };
    const pv = field(profiles, pname) orelse {
        std.debug.print("perf-gate: unknown profile '{s}'\n", .{pname});
        return 2;
    };
    const policy = std.json.parseFromValueLeaky(Policy, arena, pv, .{ .ignore_unknown_fields = true }) catch |e| {
        std.debug.print("perf-gate: invalid profile '{s}': {s}\n", .{ pname, @errorName(e) });
        return 2;
    };

    if (checkpoint and rt_pairs.items.len < policy.checkpoint_rounds) {
        std.debug.print("perf-gate: a checkpoint needs {d} runtime rounds, got {d}\n", .{ policy.checkpoint_rounds, rt_pairs.items.len });
        return 2;
    }
    var res: Result = .{};
    var rounds: std.ArrayList([2]Json) = .empty;
    for (rt_pairs.items) |p| try rounds.append(arena, .{ try readJson(arena, io, p[0]), try readJson(arena, io, p[1]) });
    evaluateRuntime(arena, policy, rounds.items, &res) catch |e| switch (e) {
        error.Refused => {
            std.debug.print("perf-gate: runtime comparison refused: {s}\n", .{res.refusal.?});
            return 2;
        },
        else => return e,
    };
    var compile_rounds: std.ArrayList([2]Json) = .empty;
    for (ct_pairs.items) |p| try compile_rounds.append(arena, .{ try readJson(arena, io, p[0]), try readJson(arena, io, p[1]) });
    evaluateCompile(arena, policy, compile_rounds.items, &res) catch |e| switch (e) {
        error.Refused => {
            std.debug.print("perf-gate: compile comparison refused: {s}\n", .{res.refusal.?});
            return 2;
        },
        else => return e,
    };

    std.debug.print("perf-gate ({s}, {d} runtime round(s), {d} compile round(s))\n", .{ pname, rounds.items.len, ct_pairs.items.len });
    for (res.findings.items) |f| {
        std.debug.print("  {s:<7} {s:<12} {s:<34} {s:<12} {s}{d:>6.1}%  (threshold {d:.1}%)\n", .{ @tagName(f.verdict), f.what, f.scope, f.name, if (f.change < 0) "-" else "+", @abs(f.change) * 100, f.threshold * 100 });
    }
    std.debug.print("perf-gate: {s}\n", .{if (res.failed) "FAIL" else "PASS"});
    return if (res.failed and !report_only) 1 else 0;
}

fn usage() u8 {
    std.debug.print("usage: perf-gate --policy FILE --profile NAME --runtime BASE:CUR [--runtime ...] [--compile BASE:CUR ...] [--report-only] [--checkpoint]\n       perf-gate --calibrate --runtime BASE:CUR (x3 or more, self-vs-self) [--compile BASE:CUR]\n", .{});
    return 2;
}

// ---------------------------------------------------------------------------------------------
// Tests: synthetic reports exercise every rule, both directions and every refusal.

const testing = std.testing;

const test_policy: Policy = .{
    .runtime_levels = &.{ "o2", "o3" },
    .geomean_drop = 0.02,
    .kernel_slowdown = 0.10,
    .kernel_spread_factor = 2.0,
    .kernel_overrides = &.{.{ .level = "o3", .kernel = "noisy", .slowdown = 0.30 }},
    .compile_levels = &.{ "o1", "o2" },
    .compile_slowdown = 0.03,
    .compile_warn = 0.015,
    .compile_spread_factor = 0.5,
    .heap_growth = 0.01,
    .size_growth = &.{.{ .level = "oz", .growth = 0.005 }},
    .min_rounds = 2,
};

const K = struct { name: []const u8, ns: f64, spread: f64 = 0.01, hash: []const u8 = "" };

fn rtReport(a: std.mem.Allocator, geo2: f64, geo3: f64, ks2: []const K, ks3: []const K, mode: []const u8) !Json {
    return rtReportV(a, 1, "c", geo2, geo3, ks2, ks3, mode);
}

fn rtReportV(a: std.mem.Allocator, ver: u32, cpu: []const u8, geo2: f64, geo3: f64, ks2: []const K, ks3: []const K, mode: []const u8) !Json {
    var aw: std.Io.Writer.Allocating = .init(a);
    const w = &aw.writer;
    try w.print("{{\"suite_version\":{d},\"target\":\"t\",\"cpu\":\"{s}\",\"hadron_build_mode\":\"{s}\",\"levels\":[", .{ ver, cpu, mode });
    for ([_][]const K{ ks2, ks3 }, [_]f64{ geo2, geo3 }, [_][]const u8{ "o2", "o3" }, 0..) |ks, g, l, li| {
        try w.print("{s}{{\"opt_level\":\"{s}\",\"overall_geomean\":{d},\"cases\":[", .{ if (li > 0) "," else "", l, g });
        for (ks, 0..) |k, ki| try w.print("{s}{{\"name\":\"{s}\",\"hadron_ns\":{d},\"hadron_spread\":{d},\"code_hash\":\"{s}\"}}", .{ if (ki > 0) "," else "", k.name, k.ns, k.spread, k.hash });
        try w.writeAll("]}");
    }
    try w.writeAll("]}");
    return std.json.parseFromSliceLeaky(Json, a, aw.written(), .{});
}

fn evalRt(a: std.mem.Allocator, rounds: []const [2]Json) !Result {
    var res: Result = .{};
    try evaluateRuntime(a, test_policy, rounds, &res);
    return res;
}

fn has(res: Result, v: Verdict, what: []const u8, scope: []const u8, name: []const u8) bool {
    for (res.findings.items) |f| {
        if (f.verdict == v and std.mem.eql(u8, f.what, what) and std.mem.eql(u8, f.scope, scope) and std.mem.eql(u8, f.name, name)) return true;
    }
    return false;
}

test "P5.2 perf-gate runtime: consistent kernel slowdown fails, one noisy round does not, identical code is layout, faster is reported" {
    var ar = std.heap.ArenaAllocator.init(testing.allocator);
    defer ar.deinit();
    const a = ar.allocator();
    const base = [_]K{ .{ .name = "k1", .ns = 100 }, .{ .name = "k2", .ns = 100, .hash = "aa" }, .{ .name = "k3", .ns = 100 }, .{ .name = "noisy", .ns = 100 } };
    // k1: +15% in both rounds (fail); k2: +15% both rounds, same code (layout); k3: -20% (faster);
    // noisy: +25% at o3 is inside its 30% override, +25% at o2 fails.
    const cur = [_]K{ .{ .name = "k1", .ns = 115 }, .{ .name = "k2", .ns = 115, .hash = "aa" }, .{ .name = "k3", .ns = 80 }, .{ .name = "noisy", .ns = 125 } };
    const b = try rtReport(a, 1.0, 1.0, &base, &base, "fast");
    const c = try rtReport(a, 0.995, 0.995, &cur, &cur, "fast");
    var res = try evalRt(a, &.{ .{ b, c }, .{ b, c } });
    try testing.expect(res.failed);
    try testing.expect(has(res, .fail, "kernel", "o2", "k1"));
    try testing.expect(has(res, .fail, "kernel", "o3", "k1"));
    try testing.expect(has(res, .layout, "kernel", "o2", "k2"));
    try testing.expect(has(res, .faster, "kernel", "o2", "k3"));
    try testing.expect(has(res, .fail, "kernel", "o2", "noisy"));
    try testing.expect(!has(res, .fail, "kernel", "o3", "noisy"));
    try testing.expect(!has(res, .fail, "geomean", "o2", ""));

    // The same slowdown in only one of two rounds passes.
    const c_ok = try rtReport(a, 1.0, 1.0, &base, &base, "fast");
    res = try evalRt(a, &.{ .{ b, c }, .{ b, c_ok } });
    try testing.expect(!res.failed);
    // ... and so is a speed-up seen in one round only.
    try testing.expect(!has(res, .faster, "kernel", "o2", "k3"));

    // Equal hashes in one round only are not proof of identical code.
    const cur_h = [_]K{ .{ .name = "k1", .ns = 100 }, .{ .name = "k2", .ns = 115, .hash = "bb" }, .{ .name = "k3", .ns = 100 }, .{ .name = "noisy", .ns = 100 } };
    const c_h = try rtReport(a, 1.0, 1.0, &cur_h, &cur_h, "fast");
    res = try evalRt(a, &.{ .{ b, c }, .{ b, c_h } });
    try testing.expect(has(res, .fail, "kernel", "o2", "k2"));

    // A wide spread raises the threshold: +15% with 10% spread (x2 = 20%) is noise.
    const base_s = [_]K{ .{ .name = "k1", .ns = 100, .spread = 0.10 }, .{ .name = "k2", .ns = 100 }, .{ .name = "k3", .ns = 100 }, .{ .name = "noisy", .ns = 100 } };
    const b_s = try rtReport(a, 1.0, 1.0, &base_s, &base_s, "fast");
    res = try evalRt(a, &.{ .{ b_s, c }, .{ b_s, c } });
    try testing.expect(!has(res, .fail, "kernel", "o2", "k1"));
}

test "P5.2 perf-gate runtime: geomean drop in every round fails, also when only layout moved; refusals" {
    var ar = std.heap.ArenaAllocator.init(testing.allocator);
    defer ar.deinit();
    const a = ar.allocator();
    const ks = [_]K{.{ .name = "k1", .ns = 100, .hash = "aa" }};
    const b = try rtReport(a, 1.00, 1.00, &ks, &ks, "ReleaseFast");
    const c_drop = try rtReport(a, 0.97, 1.00, &ks, &ks, "ReleaseFast");
    const c_edge = try rtReport(a, 0.985, 1.00, &ks, &ks, "ReleaseFast");
    var res = try evalRt(a, &.{ .{ b, c_drop }, .{ b, c_drop } });
    try testing.expect(res.failed and has(res, .fail, "geomean", "o2", ""));
    res = try evalRt(a, &.{ .{ b, c_drop }, .{ b, c_edge } });
    try testing.expect(!res.failed);

    // Refusals: fewer rounds than min_rounds, Debug build, mismatched versions, missing level.
    var r2: Result = .{};
    try testing.expectError(error.Refused, evaluateRuntime(a, test_policy, &.{.{ b, c_drop }}, &r2));
    const dbg = try rtReport(a, 1.0, 1.0, &ks, &ks, "debug");
    r2 = .{};
    try testing.expectError(error.Refused, evaluateRuntime(a, test_policy, &.{ .{ dbg, dbg }, .{ dbg, dbg } }, &r2));
    // Otherwise valid reports (all levels and kernels present) with another suite version or CPU.
    const other = try rtReportV(a, 2, "c", 0.5, 0.5, &ks, &ks, "ReleaseFast");
    r2 = .{};
    try testing.expectError(error.Refused, evaluateRuntime(a, test_policy, &.{ .{ b, other }, .{ b, other } }, &r2));
    const other_cpu = try rtReportV(a, 1, "x86-64-v3", 0.5, 0.5, &ks, &ks, "ReleaseFast");
    r2 = .{};
    try testing.expectError(error.Refused, evaluateRuntime(a, test_policy, &.{ .{ b, other_cpu }, .{ b, other_cpu } }, &r2));
    // Rounds must agree with each other too.
    r2 = .{};
    try testing.expectError(error.Refused, evaluateRuntime(a, test_policy, &.{ .{ b, b }, .{ other_cpu, other_cpu } }, &r2));
    const no_lvl = try std.json.parseFromSliceLeaky(Json, a, "{\"suite_version\":1,\"target\":\"t\",\"cpu\":\"c\",\"hadron_build_mode\":\"ReleaseFast\",\"levels\":[]}", .{});
    r2 = .{};
    try testing.expectError(error.Refused, evaluateRuntime(a, test_policy, &.{ .{ b, no_lvl }, .{ b, no_lvl } }, &r2));
}

fn ctReport(a: std.mem.Allocator, rows: []const struct { []const u8, f64, f64, f64, f64, f64 }) !Json {
    var aw: std.Io.Writer.Allocating = .init(a);
    const w = &aw.writer;
    try w.writeAll("{\"corpus_version\":1,\"host_arch\":\"x\",\"host_os\":\"y\",\"hadron_build_mode\":\"ReleaseFast\",\"results\":[");
    for (rows, 0..) |r, i| try w.print("{s}{{\"target\":\"t\",\"opt_level\":\"{s}\",\"e2e_median_ns\":{d},\"e2e_min_ns\":{d},\"e2e_max_ns\":{d},\"peak_heap_bytes\":{d},\"code_bytes\":{d}}}", .{ if (i > 0) "," else "", r[0], r[1], r[2], r[3], r[4], r[5] });
    try w.writeAll("]}");
    return std.json.parseFromSliceLeaky(Json, a, aw.written(), .{});
}

test "P5.2 perf-gate compile: time on gated levels, heap everywhere, size where listed; spread widens the threshold" {
    var ar = std.heap.ArenaAllocator.init(testing.allocator);
    defer ar.deinit();
    const a = ar.allocator();
    const b = try ctReport(a, &.{
        .{ "o1", 1000, 990, 1010, 1000, 1000 },
        .{ "o2", 1000, 990, 1010, 1000, 1000 },
        .{ "o3", 1000, 990, 1010, 1000, 1000 },
        .{ "oz", 1000, 990, 1010, 1000, 1000 },
    });
    const c = try ctReport(a, &.{
        .{ "o1", 1040, 1030, 1050, 1000, 1000 }, // +4% time: fail
        .{ "o2", 1020, 1010, 1030, 1020, 1000 }, // +2% time: warn (above 1.5%); +2% heap: fail
        .{ "o3", 1200, 1190, 1210, 1000, 1100 }, // o3 time not gated; +10% code not gated
        .{ "oz", 1000, 990, 1010, 1000, 1010 }, // +1% code over 0.5%: fail
    });
    var res: Result = .{};
    try evaluateCompile(a, test_policy, &.{.{ b, c }}, &res);
    try testing.expect(res.failed);
    try testing.expect(has(res, .fail, "compile-time", "t/o1", ""));
    try testing.expect(!has(res, .fail, "compile-time", "t/o2", ""));
    try testing.expect(has(res, .warn, "compile-time", "t/o2", ""));
    try testing.expect(has(res, .fail, "heap", "t/o2", ""));
    try testing.expect(!has(res, .fail, "compile-time", "t/o3", ""));
    try testing.expect(!has(res, .fail, "code-size", "t/o3", ""));
    try testing.expect(has(res, .fail, "code-size", "t/oz", ""));

    // A 20% min..max spread gives 10% threshold: +4% is noise.
    const b_w = try ctReport(a, &.{ .{ "o1", 1000, 900, 1080, 1000, 1000 }, .{ "o2", 1000, 990, 1010, 1000, 1000 }, .{ "o3", 1000, 990, 1010, 1000, 1000 }, .{ "oz", 1000, 990, 1010, 1000, 1000 } });
    res = .{};
    try evaluateCompile(a, test_policy, &.{.{ b_w, c }}, &res);
    try testing.expect(!has(res, .fail, "compile-time", "t/o1", ""));

    // Two rounds: a slowdown counts only when both show it; heap and code size are exact counters.
    res = .{};
    try evaluateCompile(a, test_policy, &.{ .{ b, c }, .{ b, c } }, &res);
    try testing.expect(has(res, .fail, "compile-time", "t/o1", ""));
    res = .{};
    try evaluateCompile(a, test_policy, &.{ .{ b, c }, .{ b, b } }, &res);
    try testing.expect(!has(res, .fail, "compile-time", "t/o1", "") and !has(res, .warn, "compile-time", "t/o1", ""));
    try testing.expect(res.failed and has(res, .fail, "heap", "t/o2", "") and has(res, .fail, "code-size", "t/oz", ""));

    // Mismatched configuration sets are refused.
    const c_less = try ctReport(a, &.{.{ "o9", 1000, 990, 1010, 1000, 1000 }});
    res = .{};
    try testing.expectError(error.Refused, evaluateCompile(a, test_policy, &.{.{ b, c_less }}, &res));
}

test "P5.2 perf-gate: the CLI entry point compiles" {
    _ = &main;
}

test "P5.2 perf-gate: committed policy parses and gates O2/O3" {
    var ar = std.heap.ArenaAllocator.init(testing.allocator);
    defer ar.deinit();
    const a = ar.allocator();
    const doc = try std.json.parseFromSliceLeaky(Json, a, @embedFile("perf_gate_policy.json"), .{});
    const profiles = field(doc, "profiles").?;
    var it = profiles.object.iterator();
    var n: usize = 0;
    while (it.next()) |e| {
        const p = try std.json.parseFromValueLeaky(Policy, a, e.value_ptr.*, .{ .ignore_unknown_fields = true });
        try testing.expect(contains(p.runtime_levels, "o2") and contains(p.runtime_levels, "o3"));
        try testing.expect(p.geomean_drop > 0 and p.kernel_slowdown > 0 and p.compile_slowdown > 0 and p.heap_growth >= 0);
        try testing.expect(p.min_rounds >= 1);
        try testing.expect(p.checkpoint_rounds >= 3);
        try testing.expect(p.geomean_drop >= noise_floor and p.kernel_slowdown >= noise_floor and p.compile_slowdown >= noise_floor);
        n += 1;
    }
    try testing.expect(n >= 2);
}

fn withEnv(a: std.mem.Allocator, v: Json, cpu_model: []const u8, pinning: []const u8) !Json {
    var env: std.json.ObjectMap = .empty;
    try env.put(a, "cpu_model", .{ .string = cpu_model });
    try env.put(a, "os", .{ .string = "linux" });
    try env.put(a, "pinning", .{ .string = pinning });
    var out = v;
    try out.object.put(a, "environment", .{ .object = env });
    return out;
}

test "P6.0a perf-gate: reports from different hosts or pinning are refused" {
    var ar = std.heap.ArenaAllocator.init(testing.allocator);
    defer ar.deinit();
    const a = ar.allocator();
    const ks = [_]K{.{ .name = "k1", .ns = 100 }};
    const b = try withEnv(a, try rtReport(a, 1.0, 1.0, &ks, &ks, "fast"), "cpu A", "cpus 2");
    const same = try withEnv(a, try rtReport(a, 1.0, 1.0, &ks, &ks, "fast"), "cpu A", "cpus 2");
    const other_cpu = try withEnv(a, try rtReport(a, 1.0, 1.0, &ks, &ks, "fast"), "cpu B", "cpus 2");
    const other_pin = try withEnv(a, try rtReport(a, 1.0, 1.0, &ks, &ks, "fast"), "cpu A", "unpinned");
    var res: Result = .{};
    try evaluateRuntime(a, test_policy, &.{ .{ b, same }, .{ b, same } }, &res);
    try testing.expect(!res.failed);
    res = .{};
    try testing.expectError(error.Refused, evaluateRuntime(a, test_policy, &.{ .{ b, other_cpu }, .{ b, other_cpu } }, &res));
    res = .{};
    try testing.expectError(error.Refused, evaluateRuntime(a, test_policy, &.{ .{ b, other_pin }, .{ b, other_pin } }, &res));
}

test "P6.0b perf-gate: dev and held-out reports are never compared" {
    var ar = std.heap.ArenaAllocator.init(testing.allocator);
    defer ar.deinit();
    const a = ar.allocator();
    const ks = [_]K{.{ .name = "k1", .ns = 100 }};
    const dev_implicit = try rtReport(a, 1.0, 1.0, &ks, &ks, "fast");
    var dev_explicit = try rtReport(a, 1.0, 1.0, &ks, &ks, "fast");
    try dev_explicit.object.put(a, "kernel_set", .{ .string = "dev" });
    var held = try rtReport(a, 1.0, 1.0, &ks, &ks, "fast");
    try held.object.put(a, "kernel_set", .{ .string = "heldout" });
    var res: Result = .{};
    try evaluateRuntime(a, test_policy, &.{ .{ dev_implicit, dev_explicit }, .{ dev_implicit, dev_explicit } }, &res);
    try testing.expect(!res.failed);
    res = .{};
    try testing.expectError(error.Refused, evaluateRuntime(a, test_policy, &.{ .{ dev_explicit, held }, .{ dev_explicit, held } }, &res));
    res = .{};
    try evaluateRuntime(a, test_policy, &.{ .{ held, held }, .{ held, held } }, &res);
    try testing.expect(!res.failed);
}

test "P6.0a perf-gate --calibrate: thresholds are max(3 %, 2 x self-vs-self noise), rounded up" {
    var ar = std.heap.ArenaAllocator.init(testing.allocator);
    defer ar.deinit();
    const a = ar.allocator();
    var base: [11]K = undefined;
    var cur: [11]K = undefined;
    const names = [_][]const u8{ "k0", "k1", "k2", "k3", "k4", "k5", "k6", "k7", "k8", "k9", "noisy" };
    for (names, 0..) |n, i| {
        base[i] = .{ .name = n, .ns = 100 };
        cur[i] = .{ .name = n, .ns = if (i == 10) 120 else 102 }; // 2 % everywhere, 20 % on "noisy"
    }
    const b = try rtReport(a, 1.0, 1.0, &base, &base, "fast");
    const c = try rtReport(a, 1.02, 0.99, &cur, &cur, "fast");
    // Below the floor: 1 % noise everywhere still gives 3 % thresholds.
    var quiet: [11]K = undefined;
    for (names, 0..) |n, i| quiet[i] = .{ .name = n, .ns = 101 };
    const q = try rtReport(a, 1.01, 1.0, &quiet, &quiet, "fast");
    var qw: std.Io.Writer.Allocating = .init(a);
    try calibrate(a, &.{ .{ b, q }, .{ b, q }, .{ b, q } }, null, &qw.writer);
    const qp = try std.json.parseFromSliceLeaky(Policy, a, qw.written(), .{ .ignore_unknown_fields = true });
    try testing.expectEqual(@as(f64, 0.03), qp.geomean_drop);
    try testing.expectEqual(@as(f64, 0.03), qp.kernel_slowdown);
    try testing.expectEqual(@as(usize, 0), qp.kernel_overrides.len);

    var aw: std.Io.Writer.Allocating = .init(a);
    try testing.expectError(error.NeedThreeRounds, calibrate(a, &.{ .{ b, c }, .{ b, c } }, null, &aw.writer));
    try calibrate(a, &.{ .{ b, c }, .{ b, b }, .{ c, c } }, null, &aw.writer);
    const prof = try std.json.parseFromSliceLeaky(Policy, a, aw.written(), .{ .ignore_unknown_fields = true });
    try testing.expectEqual(@as(f64, 0.04), prof.geomean_drop); // 2 x 2 %
    try testing.expectEqual(@as(f64, 0.04), prof.kernel_slowdown); // 2 x the p90 kernel noise (2 %)
    try testing.expectEqual(@as(usize, 2), prof.kernel_overrides.len); // "noisy" at o2 and o3
    try testing.expectEqual(@as(f64, 0.40), prof.kernel_overrides[0].slowdown);
    try testing.expectEqual(@as(u32, 3), prof.checkpoint_rounds);
    // A calibrated profile passes its own self-vs-self data.
    var res: Result = .{};
    try evaluateRuntime(a, prof, &.{ .{ b, c }, .{ b, b }, .{ c, c } }, &res);
    try testing.expect(!res.failed);
}
