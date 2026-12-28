//! M05P/P1.3 `bench-runtime`: native runtime of the 37-case suite (`runtime_suite.hir`, groups
//! scalar/bitwise, branch, call, memory, loop, FP/SIMD, application-like) compiled by Hadron at
//! each level, against the semantically identical C reference (`runtime_suite_ref.c`) compiled by
//! the host C compiler. The driver checks every case's result and output bytes before timing
//! (a mismatch fails the run). Reported ratios are reference time / Hadron time (throughput ratio,
//! higher is better, roadmap §5), median over process runs, with per-group and overall geometric
//! means.
//!
//! Usage: `zig build bench-runtime -Doptimize=ReleaseFast -- [--runs N] [--levels o1,o2,...]
//! [--suite dev|heldout|coverage|everyday|field|fieldcheck|wild|blind] [--out FILE] [--baseline FILE]`. `--suite heldout` measures the sealed
//! P6.0b set (checkpoints only; never tune against it). Environment (development-only): `HADRON_BENCH_CC` (default
//! `/usr/bin/cc`) and `HADRON_BENCH_CPU` (Hadron CPU profile and the reference's `-march=`).
//! Executes on macOS and Linux hosts.

const std = @import("std");
const bench_env = @import("bench_env");
const builtin = @import("builtin");
const hadron = @import("hadron");
const suites_mod = @import("suites.zig");

const OptLevel = hadron.opt.pipeline.OptLevel;

const suite_driver_c = @embedFile("runtime_suite_driver.c");

const Suite = suites_mod.Suite;
const suites = suites_mod.suites;
const max_groups = suites_mod.max_groups;
const Robust = suites_mod.Robust;
const medianF = suites_mod.medianF;

const CaseRun = struct {
    name: []const u8,
    group: []const u8,
    /// The kernel changes its own input; the driver restored it before every timed call.
    refreshed: bool,
    h_ns: std.ArrayList(f64) = .empty, // ns per repetition, one entry per process run
    r_ns: std.ArrayList(f64) = .empty,
};

fn parseLevel(name: []const u8) ?OptLevel {
    for ([_]OptLevel{ .o0, .o1, .o2, .o3, .os, .oz }) |l| {
        if (std.ascii.eqlIgnoreCase(l.label(), name)) return l;
    }
    return null;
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

    if (!(builtin.os.tag == .macos or builtin.os.tag == .linux or builtin.os.tag == .windows)) {
        std.debug.print("bench-runtime: native execution is implemented for macOS, Linux and Windows hosts only\n", .{});
        return error.UnsupportedHost;
    }

    var runs: usize = 5;
    var suite: *const Suite = &suites[0];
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
        } else if (std.mem.eql(u8, a, "--suite")) {
            suite = suites_mod.find(v) orelse {
                std.debug.print("bench-runtime: unknown suite {s} (dev, heldout, coverage, everyday, field, fieldcheck, wild, blind)\n", .{v});
                return error.InvalidArgument;
            };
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
    // Reference/link C compiler: a command prefix (`HADRON_BENCH_CC`, split on spaces). Windows has
    // no system `cc`; `zig cc` (clang, MinGW-w64 runtime) links Hadron's COFF object natively.
    // Reference A of the P6 contract is clang: macOS `/usr/bin/cc` is Apple clang; on Linux `cc` is
    // usually GCC (on the i5 it measured 26 % slower than clang 21 on this suite, inflating every
    // ratio), so Linux defaults to `clang` and fails clearly when it is missing.
    const cc_cmd = init.environ_map.get("HADRON_BENCH_CC") orelse switch (builtin.os.tag) {
        .windows => "zig cc",
        .linux => "clang",
        else => "/usr/bin/cc",
    };
    var cc_argv: std.ArrayList([]const u8) = .empty;
    var cc_it = std.mem.tokenizeScalar(u8, cc_cmd, ' ');
    while (cc_it.next()) |t| try cc_argv.append(arena, t);
    if (cc_argv.items.len == 0) return error.InvalidArgument;
    // `zig cc` without `-target` compiles for the host's native CPU; pin it to the baseline of the
    // object Hadron emits so the reference is not given extra ISA (HADRON_BENCH_CPU adds -march).
    if (std.mem.endsWith(u8, std.fs.path.stem(cc_argv.items[0]), "zig") and builtin.os.tag == .windows)
        try cc_argv.appendSlice(arena, &.{ "-target", "x86_64-windows-gnu" });
    const bin_name = if (builtin.os.tag == .windows) "suite_bin.exe" else "suite_bin";
    const march: ?[]const u8 = if (cpu_env) |cpu| try std.fmt.allocPrint(arena, "-march={s}", .{cpu}) else null;

    const tmp_rel = ".zig-cache/bench_runtime_tmp";
    const cwd = std.Io.Dir.cwd();
    cwd.deleteTree(io, tmp_rel) catch {};
    var d = try cwd.createDirPathOpen(io, tmp_rel, .{});
    defer {
        d.close(io);
        cwd.deleteTree(io, tmp_rel) catch {};
    }
    try d.writeFile(io, .{ .sub_path = "ref.c", .data = suite.ref_c });
    try d.writeFile(io, .{ .sub_path = "cases.h", .data = suite.cases_h });
    try d.writeFile(io, .{ .sub_path = "driver.c", .data = suite_driver_c });

    var ref_argv: std.ArrayList([]const u8) = .empty;
    try ref_argv.appendSlice(arena, cc_argv.items);
    try ref_argv.appendSlice(arena, &.{ "-O2", "-ffp-contract=off" });
    if (march) |m| try ref_argv.append(arena, m);
    try ref_argv.appendSlice(arena, &.{ "-c", "ref.c", "-o", "ref.o" });
    gpa.free(try run(gpa, io, d, ref_argv.items));
    _ = try bench_env.applyWindowsAffinity(arena, init.environ_map);
    const env = bench_env.collect(arena, io, init.environ_map, cc_argv.items);
    const cc_version = env.tool_cc;
    // Absolute path of the driver binary: Windows resolves a relative argv[0] against the parent's
    // directory, not the child's cwd.
    const bin_path = try std.fs.path.join(arena, &.{ try d.realPathFileAlloc(io, ".", arena), bin_name });
    var link_argv: std.ArrayList([]const u8) = .empty;
    try link_argv.appendSlice(arena, cc_argv.items);
    // P6.0b: kernel objects first (reference, then Hadron), driver last, so a change to the driver
    // never moves kernel code; the reference object is identical across levels and builds.
    try link_argv.appendSlice(arena, &.{ "-O2", "ref.o", "suite.o", "driver.c", "-o", bin_name });
    // The held-out references use libm (sqrt; cos/sin for the FFT twiddle table).
    if (builtin.os.tag == .linux) try link_argv.append(arena, "-lm");

    var json: std.Io.Writer.Allocating = .init(arena);
    const w = &json.writer;
    try w.print(
        \\{{
        \\
    , .{});
    try bench_env.writeJson(w, env, "  ");
    try w.print(
        \\,
        \\  "suite": "bench-runtime",
        \\  "kernel_set": "{s}",
        \\  "suite_version": {d},
        \\  "zig_version": "{s}",
        \\  "hadron_build_mode": "{s}",
        \\  "target": "{s}",
        \\  "cpu": "{s}",
        \\  "reference_compiler": "{s}",
        \\  "reference_path": "{s}",
        \\  "reference_flags": "-O2 -ffp-contract=off{s}{s}",
        \\  "runs": {d},
        \\  "scope": "per case: results and output bytes checked vs reference, then each side timed separately for ~20 ms (calibrated repetitions; a kernel that changes its own input gets a fresh one before every call, untimed: input = refreshed); ns per repetition, median over process runs; ratio = reference / hadron",
        \\  "levels": [
        \\
    , .{ suite.name, suite.version, builtin.zig_version_string, @tagName(builtin.mode), tgt.canonical_triple, cpu_env orelse "baseline", cc_version, cc_cmd, if (march != null) " " else "", march orelse "", runs });

    for (levels.items, 0..) |lvl, li| {
        // Compile the suite at this level.
        var ctx = hadron.context.Context.init(gpa, .{});
        defer ctx.deinit() catch {};
        var diags = hadron.diag.DiagnosticBag.init(gpa, 64);
        defer diags.deinit();
        var mod = try hadron.hir.parser.parse(&ctx, suite.hir, &diags);
        defer mod.deinit();
        try hadron.hir.verifier.verify(&mod, &diags, .{});
        _ = try hadron.opt.pipeline.runWithFeatures(gpa, &mod, tgt, tf, lvl, null);
        var img = try hadron.codegen.aot.compileModuleToImageWithOptions(gpa, tgt, tf, &mod, .{ .opt_level = @backingInt(lvl) });
        defer img.deinit();
        const obj = try hadron.codegen.aot.writeObjectFromImage(gpa, &img);
        defer gpa.free(obj);
        try d.writeFile(io, .{ .sub_path = "suite.o", .data = obj });
        gpa.free(try run(gpa, io, d, link_argv.items));

        var cases: std.ArrayList(CaseRun) = .empty;
        for (0..runs) |_| {
            const out = try run(gpa, io, d, &.{bin_path});
            defer gpa.free(out);
            var lines = std.mem.splitScalar(u8, out, '\n');
            var ci: usize = 0;
            while (lines.next()) |raw| {
                const line = std.mem.trimEnd(u8, raw, "\r"); // Windows text-mode stdout: CRLF
                if (!std.mem.startsWith(u8, line, "case ")) continue;
                var f = std.mem.tokenizeScalar(u8, line, ' ');
                _ = f.next();
                const name = f.next() orelse return error.BadDriverOutput;
                const group = f.next() orelse return error.BadDriverOutput;
                const hr = try std.fmt.parseFloat(f64, f.next() orelse return error.BadDriverOutput);
                const ht = try std.fmt.parseFloat(f64, f.next() orelse return error.BadDriverOutput);
                const rr = try std.fmt.parseFloat(f64, f.next() orelse return error.BadDriverOutput);
                const rt = try std.fmt.parseFloat(f64, f.next() orelse return error.BadDriverOutput);
                const refreshed = std.mem.eql(u8, f.next() orelse return error.BadDriverOutput, "refreshed");
                if (ci == cases.items.len) try cases.append(arena, .{ .name = try arena.dupe(u8, name), .group = try arena.dupe(u8, group), .refreshed = refreshed });
                if (!std.mem.eql(u8, cases.items[ci].name, name)) return error.BadDriverOutput;
                try cases.items[ci].h_ns.append(arena, ht / hr);
                try cases.items[ci].r_ns.append(arena, rt / rr);
                ci += 1;
            }
            if (ci != cases.items.len or ci == 0) return error.BadDriverOutput;
        }

        // Per-case medians, group and overall geometric means of the throughput ratio.
        const groups = suite.groups;
        if (groups.len > max_groups) return error.TooManyGroups;
        var group_log: [max_groups]f64 = @splat(0);
        var group_n: [max_groups]u32 = @splat(0);
        var all_log: f64 = 0;
        const ratios = try arena.alloc(f64, cases.items.len);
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
            ratios[ci] = ratio;
            // `code_hash`: the kernel's machine code plus everything it calls (P5.2 uses it to tell
            // a layout-only timing change from a code change); "" when the symbol is not found.
            var hbuf: [16]u8 = undefined;
            const hash_txt: []const u8 = if (try kernelCodeHash(arena, &img, c.name)) |h| try std.fmt.bufPrint(&hbuf, "{x:0>16}", .{h}) else "";
            try w.print("      {{ \"name\": \"{s}\", \"group\": \"{s}\", \"hadron_ns\": {d:.1}, \"reference_ns\": {d:.1}, \"ratio\": {d:.4}, \"hadron_spread\": {d:.4}, \"input\": \"{s}\", \"code_hash\": \"{s}\" }}{s}\n", .{ c.name, c.group, hm, rm, ratio, sh, if (c.refreshed) "refreshed" else "reused", hash_txt, if (ci + 1 < cases.items.len) "," else "" });
        }
        try w.writeAll("    ], \"group_geomean\": {");
        for (groups, 0..) |g, gi| {
            const gm = if (group_n[gi] > 0) @exp(group_log[gi] / @as(f64, @floatFromInt(group_n[gi]))) else 0;
            try w.print("{s}\"{s}\": {d:.4}", .{ if (gi == 0) " " else ", ", g, gm });
        }
        const overall = @exp(all_log / @as(f64, @floatFromInt(cases.items.len)));
        const robust = Robust.of(ratios);
        try w.print(" }}, \"overall_geomean\": {d:.4}, \"capped_geomean\": {d:.4}, \"median_ratio\": {d:.4}, \"share_below_080\": {d:.4} }}{s}\n", .{ overall, robust.capped, robust.median, robust.below, if (li + 1 < levels.items.len) "," else "" });
        std.debug.print("bench-runtime: {s}: {d} cases checked, overall geomean ratio {d:.3}, capped at 1.25 {d:.3}, median {d:.3}, below .80 {d:.0}% (", .{ lvl.label(), cases.items.len, overall, robust.capped, robust.median, robust.below * 100 });
        for (groups, 0..) |g, gi| {
            const gm = if (group_n[gi] > 0) @exp(group_log[gi] / @as(f64, @floatFromInt(group_n[gi]))) else 0;
            std.debug.print("{s}{s} {d:.2}", .{ if (gi == 0) "" else ", ", g, gm });
        }
        std.debug.print(")\n", .{});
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

/// Hash of the defined text symbol `h_<case>` and, transitively, of every defined text symbol its
/// fixups reach (calls, address loads): the bytes of each function plus its fixups (offset within
/// the function, kind, addend, target name), never absolute placement. Equal hashes mean the kernel
/// executes the same instructions; only its address can differ.
fn kernelCodeHash(arena: std.mem.Allocator, img: *const hadron.object.image.EncodedImage, case_name: []const u8) !?u64 {
    const want = try std.fmt.allocPrint(arena, "h_{s}", .{case_name});
    const root = findTextSymbol(img, want) orelse return null;
    const seen = try arena.alloc(bool, img.symbols.items.len);
    @memset(seen, false);
    var h = std.hash.Wyhash.init(0x5032_5f68_6173_6801);
    hashSymbol(img, root, seen, &h);
    return h.final();
}

fn findTextSymbol(img: *const hadron.object.image.EncodedImage, name: []const u8) ?u32 {
    for (img.symbols.items, 0..) |sym, i| {
        const si = sym.section_index orelse continue;
        if (img.sections.items[si].kind != .text) continue;
        if (std.mem.eql(u8, sym.name, name) or (sym.name.len == name.len + 1 and sym.name[0] == '_' and std.mem.eql(u8, sym.name[1..], name))) return @intCast(i);
    }
    return null;
}

fn hashSymbol(img: *const hadron.object.image.EncodedImage, si: u32, seen: []bool, h: *std.hash.Wyhash) void {
    if (seen[si]) return;
    seen[si] = true;
    const sym = img.symbols.items[si];
    const sec_i = sym.section_index.?;
    const bytes = img.sections.items[sec_i].bytes.items;
    const lo: usize = @intCast(sym.offset);
    const hi: usize = @intCast(@min(sym.offset + sym.size, bytes.len));
    h.update(sym.name);
    h.update(bytes[lo..hi]);
    for (img.fixups.items) |fx| {
        if (fx.section_index != sec_i or fx.offset < lo or fx.offset >= hi) continue;
        const rel_off: u64 = fx.offset - lo;
        h.update(std.mem.asBytes(&rel_off));
        h.update(@tagName(fx.kind));
        h.update(std.mem.asBytes(&fx.addend));
        const tgt = img.symbols.items[fx.target_symbol];
        h.update(tgt.name);
        if (tgt.section_index) |ts| {
            const tsec = img.sections.items[ts];
            if (tsec.kind == .text) {
                hashSymbol(img, fx.target_symbol, seen, h);
            } else if (tsec.kind != .bss and tgt.size > 0) {
                // Constant-pool / data contents the code reads.
                const dlo: usize = @intCast(@min(tgt.offset, tsec.bytes.items.len));
                const dhi: usize = @intCast(@min(tgt.offset + tgt.size, tsec.bytes.items.len));
                h.update(tsec.bytes.items[dlo..dhi]);
            }
        }
    }
}

/// Per level and case: Hadron time change against `baseline_path` (previous commit). A change is
/// significant beyond the larger of 5% and the Hadron min..max spread of either run.
fn compareBaseline(arena: std.mem.Allocator, io: std.Io, baseline_path: []const u8, current: []const u8) !void {
    const base_src = try std.Io.Dir.cwd().readFileAlloc(io, baseline_path, arena, .limited(64 << 20));
    const base = try std.json.parseFromSliceLeaky(std.json.Value, arena, base_src, .{});
    const cur = try std.json.parseFromSliceLeaky(std.json.Value, arena, current, .{});
    const ks_b = if (base.object.get("kernel_set")) |v| v.string else "dev";
    const ks_c = if (cur.object.get("kernel_set")) |v| v.string else "dev";
    if (!std.mem.eql(u8, ks_b, ks_c) or num(base, "suite_version") != num(cur, "suite_version")) {
        std.debug.print("bench-runtime: baseline kernel set or suite_version differs; comparison refused\n", .{});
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
