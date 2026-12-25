//! M05P/P1.4 `bench-reference`: runs the P1.3 runtime suite through optional external reference
//! compilers next to Hadron, on the same host, inputs, driver and C reference:
//!   - Hadron O0-Oz (in-process compile, plus the `hadron build -O2` CLI as a process),
//!   - the C reference at `clang -O2/-Os/-Oz` (compile time and object size only),
//!   - LLVM: exported LLVM IR compiled by `clang -O2 -c` (full O2 middle end + codegen) and by
//!     `llc -O2` (backend only; Reference B of the P6 contract),
//!   - Cranelift: exported CLIF compiled by `benchmarks/cranelift_ref` (opt_level=speed),
//!   - QBE: exported QBE IL compiled by `qbe`, assembled by the host C compiler.
//! External tools are development-only references found through environment variables; an
//! unset or missing tool is reported as unavailable, never required. Every exported kernel is
//! checked against the C reference before timing (the driver fails on any mismatch); kernels a
//! backend cannot express are listed with the reason and skipped for that backend only.
//!
//! External compile times are process times. `startup_ms_median` is the same command on an empty
//! input; subtract it before comparing with Hadron's in-process time, or process start-up would
//! count against the external tool.
//!
//! `--module FILE` compiles that HIR module instead of a suite and links/runs nothing (compile
//! ratios on the corpus and on generated large modules; compare only modules without omissions).
//!
//! Usage: `zig build bench-reference -Doptimize=ReleaseFast -- [--runs N] [--compile-runs N]
//! [--suite dev|heldout|coverage | --module FILE] [--out FILE] [--keep DIR]`. Environment: `HADRON_BENCH_CC`
//! (default clang on Linux, /usr/bin/cc elsewhere), `HADRON_BENCH_CPU` (Hadron CPU profile and the
//! same CPU for clang and llc; Cranelift and QBE stay at their baseline), `HADRON_BENCH_LLVM_CLANG`,
//! `HADRON_BENCH_LLVM_LLC`, `HADRON_BENCH_CRANELIFT`, `HADRON_BENCH_QBE`, `HADRON_BENCH_HADRON` (CLI
//! path, default zig-out/bin/hadron). Executes on macOS and Linux hosts.

const std = @import("std");
const builtin = @import("builtin");
const hadron = @import("hadron");
const rexport = @import("reference_export.zig");
const bench_env = @import("bench_env");

const OptLevel = hadron.opt.pipeline.OptLevel;

const suites_mod = @import("suites.zig");
const suite_driver_c = @embedFile("runtime_suite_driver.c");

const Timed = struct { out: []u8, ns: u64 };

fn runTimed(allocator: std.mem.Allocator, io: std.Io, dir: std.Io.Dir, argv: []const []const u8) !Timed {
    const t0 = std.Io.Clock.awake.now(io);
    const res = try std.process.run(allocator, io, .{ .argv = argv, .cwd = .{ .dir = dir } });
    const ns: u64 = @intCast(t0.durationTo(std.Io.Clock.awake.now(io)).toNanoseconds());
    defer allocator.free(res.stderr);
    if (res.term != .exited or res.term.exited != 0) {
        std.debug.print("bench-reference: command failed ({any}):", .{res.term});
        for (argv) |a| std.debug.print(" {s}", .{a});
        std.debug.print("\n{s}\n", .{res.stderr});
        allocator.free(res.stdout);
        return error.BenchmarkCommandFailed;
    }
    return .{ .out = res.stdout, .ns = ns };
}

fn medianU(xs: []u64) u64 {
    std.mem.sort(u64, xs, {}, std.sort.asc(u64));
    return xs[xs.len / 2];
}

fn medianF(xs: []f64) f64 {
    std.mem.sort(f64, xs, {}, std.sort.asc(f64));
    const n = xs.len;
    return if (n % 2 == 1) xs[n / 2] else (xs[n / 2 - 1] + xs[n / 2]) / 2;
}

const CaseResult = struct { name: []const u8, group: []const u8, ns: f64, ref_ns: f64 };

const Config = struct {
    label: []const u8,
    tool: []const u8 = "",
    compile_scope: []const u8 = "",
    compile_ns: u64 = 0, // median wall time
    startup_ns: u64 = 0, // median wall time of the same command on an empty input (processes only)
    obj_bytes: usize = 0,
    runnable: bool = true, // false: compile time and size only
    available: bool = true,
    unavailable_reason: []const u8 = "",
    omitted: []const rexport.Omitted = &.{},
    cases: []CaseResult = &.{},
};

/// Median wall time of `n` runs of `argv` after one untimed warm-up.
fn medianRun(gpa: std.mem.Allocator, arena: std.mem.Allocator, io: std.Io, dir: std.Io.Dir, argv: []const []const u8, n: usize) !u64 {
    gpa.free((try runTimed(gpa, io, dir, argv)).out);
    const times = try arena.alloc(u64, n);
    for (times) |*t| {
        const r = try runTimed(gpa, io, dir, argv);
        gpa.free(r.out);
        t.* = r.ns;
    }
    return medianU(times);
}

/// `argv` with every element equal to `from` replaced by `to`.
fn withArg(arena: std.mem.Allocator, argv: []const []const u8, from: []const u8, to: []const u8) ![]const []const u8 {
    const out = try arena.dupe([]const u8, argv);
    for (out) |*a| if (std.mem.eql(u8, a.*, from)) {
        a.* = to;
    };
    return out;
}

test "P6.0c bench-reference: the start-up command replaces exactly the named arguments" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const base = [_][]const u8{ "llc", "-O2", "in.ll", "-o", "out.o" };
    const got = try withArg(arena_state.allocator(), &base, "in.ll", "empty.ll");
    try std.testing.expectEqualStrings("empty.ll", got[2]);
    try std.testing.expectEqualStrings("out.o", got[4]);
    try std.testing.expectEqualStrings("in.ll", base[2]);
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    if (!(builtin.os.tag == .macos or builtin.os.tag == .linux)) {
        std.debug.print("bench-reference: native execution is implemented for macOS and Linux hosts only\n", .{});
        return error.UnsupportedHost;
    }
    var runs: usize = 5;
    var compile_runs: usize = 5;
    var out_path: ?[]const u8 = null;
    var keep_dir: ?[]const u8 = null;
    var suite: *const suites_mod.Suite = &suites_mod.suites[0];
    var module_path: ?[]const u8 = null;
    var ai: usize = 1;
    while (ai < args.len) : (ai += 2) {
        if (ai + 1 >= args.len) return error.InvalidArgument;
        const a = args[ai];
        const v = args[ai + 1];
        if (std.mem.eql(u8, a, "--runs")) {
            runs = try std.fmt.parseInt(usize, v, 10);
        } else if (std.mem.eql(u8, a, "--compile-runs")) {
            compile_runs = try std.fmt.parseInt(usize, v, 10);
        } else if (std.mem.eql(u8, a, "--out")) {
            out_path = v;
        } else if (std.mem.eql(u8, a, "--suite")) {
            suite = suites_mod.find(v) orelse {
                std.debug.print("bench-reference: unknown suite {s} (dev, heldout, coverage, everyday, field, fieldcheck)\n", .{v});
                return error.InvalidArgument;
            };
        } else if (std.mem.eql(u8, a, "--module")) {
            module_path = v;
        } else if (std.mem.eql(u8, a, "--keep")) {
            keep_dir = v;
        } else {
            std.debug.print("bench-reference: unknown argument {s}\n", .{a});
            return error.InvalidArgument;
        }
    }
    if (runs == 0 or runs > 100 or compile_runs == 0 or compile_runs > 100) return error.InvalidArgument;

    const env = init.environ_map;
    const cc = env.get("HADRON_BENCH_CC") orelse if (builtin.os.tag == .linux) "clang" else "/usr/bin/cc";
    const cpu_env = env.get("HADRON_BENCH_CPU");
    const tgt = try hadron.target.descriptor.Target.native();
    const tf = if (cpu_env) |cpu|
        try hadron.target.features.parseCpuAndFeatures(tgt, cpu, null)
    else
        hadron.target.features.TargetFeatures.baselineFor(tgt);
    const march: []const []const u8 = if (cpu_env) |cpu| try arena.dupe([]const u8, &.{try std.fmt.allocPrint(arena, "-march={s}", .{cpu})}) else &.{};
    // clang targets apple-m1 on arm64 macOS by default; llc would fall back to `generic`.
    const llc_cpu: ?[]const u8 = cpu_env orelse if (tgt.os == .macos and tgt.arch == .aarch64) "apple-m1" else null;

    const cwd = std.Io.Dir.cwd();
    const src: []const u8 = if (module_path) |mp| try cwd.readFileAlloc(io, mp, arena, .limited(1 << 30)) else suite.hir;
    const tmp_rel = keep_dir orelse ".zig-cache/bench_reference_tmp";
    cwd.deleteTree(io, tmp_rel) catch {};
    var d = try cwd.createDirPathOpen(io, tmp_rel, .{});
    defer {
        d.close(io);
        if (keep_dir == null) cwd.deleteTree(io, tmp_rel) catch {};
    }
    try d.writeFile(io, .{ .sub_path = "ref.c", .data = suite.ref_c });
    try d.writeFile(io, .{ .sub_path = "driver.c", .data = suite_driver_c });
    try d.writeFile(io, .{ .sub_path = "cases.h", .data = suite.cases_h });
    try d.writeFile(io, .{ .sub_path = "suite.hir", .data = src });
    for ([_][]const u8{ "empty.ll", "empty.clif", "empty.ssa", "empty.manifest", "empty.c" }) |e| try d.writeFile(io, .{ .sub_path = e, .data = "" });
    const c_ref_argv = try std.mem.concat(arena, []const u8, &.{ &.{ cc, "-O2", "-ffp-contract=off" }, march, &.{ "-c", "ref.c", "-o", "ref.o" } });
    gpa.free((try runTimed(gpa, io, d, c_ref_argv)).out);
    gpa.free((try runTimed(gpa, io, d, &.{ cc, "-O2", "-c", "driver.c", "-o", "driver.o" })).out);

    // Verified, unoptimized HIR for the exporters (external compilers run their own optimizers).
    var ctx = hadron.context.Context.init(gpa, .{});
    defer ctx.deinit() catch {};
    var diags = hadron.diag.DiagnosticBag.init(gpa, 64);
    defer diags.deinit();
    var mod = try hadron.hir.parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try hadron.hir.verifier.verify(&mod, &diags, .{});

    var configs: std.ArrayList(Config) = .empty;

    for ([_]OptLevel{ .o0, .o1, .o2, .o3, .os, .oz }) |lvl| {
        var times = try arena.alloc(u64, compile_runs);
        var obj: []u8 = &.{};
        for (0..compile_runs) |k| {
            const t0 = std.Io.Clock.awake.now(io);
            // One pool per compilation, like the CLI and the C API (P6.C1).
            var pool = hadron.pool.Pool.init(gpa);
            defer pool.deinit();
            const ca = pool.allocator();
            var c2 = hadron.context.Context.init(ca, .{});
            defer c2.deinit() catch {};
            var d2 = hadron.diag.DiagnosticBag.init(ca, 64);
            defer d2.deinit();
            var m2 = try hadron.hir.parser.parse(&c2, src, &d2);
            defer m2.deinit();
            try hadron.hir.verifier.verify(&m2, &d2, .{});
            _ = try hadron.opt.pipeline.runWithFeatures(ca, &m2, tgt, tf, lvl, null);
            const o = try hadron.codegen.aot.compileModuleToObjectWithOptions(ca, tgt, tf, &m2, .{ .opt_level = @backingInt(lvl) });
            times[k] = @intCast(t0.durationTo(std.Io.Clock.awake.now(io)).toNanoseconds());
            if (k == 0) obj = try arena.dupe(u8, o);
            ca.free(o);
        }
        const name = try std.fmt.allocPrint(arena, "hadron_{s}", .{lvl.label()});
        const objname = try std.fmt.allocPrint(arena, "{s}.o", .{name});
        try d.writeFile(io, .{ .sub_path = objname, .data = obj });
        try configs.append(arena, .{
            .label = name,
            .tool = "libhadron (in-process)",
            .compile_scope = "parse + verify + optimize + codegen + object, in-process, pool allocator",
            .compile_ns = medianU(times),
            .obj_bytes = obj.len,
        });
    }
    // Hadron CLI as a process (comparable scope to the external tools: text in, object out).
    const hadron_cli = env.get("HADRON_BENCH_HADRON") orelse "zig-out/bin/hadron";
    const cli_abs: ?[]const u8 = cwd.realPathFileAlloc(io, hadron_cli, arena) catch null;
    var cli_ns: ?u64 = null;
    if (cli_abs) |cli| {
        var times = try arena.alloc(u64, compile_runs);
        // Untimed warm-up: the first launch of a new executable pays one-time OS checks.
        gpa.free((try runTimed(gpa, io, d, &.{ cli, "build", "-O2", "-o", "hadron_cli_o2.o", "suite.hir" })).out);
        for (0..compile_runs) |k| {
            const t = try runTimed(gpa, io, d, &.{ cli, "build", "-O2", "-o", "hadron_cli_o2.o", "suite.hir" });
            gpa.free(t.out);
            times[k] = t.ns;
        }
        cli_ns = medianU(times);
    }

    // The C reference itself: compile time and object size.
    if (module_path == null) for ([_]struct { label: []const u8, o: []const u8 }{
        .{ .label = "c_clang_O2", .o = "-O2" },
        .{ .label = "c_clang_Os", .o = "-Os" },
        .{ .label = "c_clang_Oz", .o = "-Oz" },
    }) |cr| {
        const obj_name = try std.fmt.allocPrint(arena, "{s}.o", .{cr.label});
        const argv = try std.mem.concat(arena, []const u8, &.{ &.{ cc, cr.o, "-ffp-contract=off" }, march, &.{ "-c", "ref.c", "-o", obj_name } });
        const empty = try withArg(arena, try withArg(arena, argv, "ref.c", "empty.c"), obj_name, "empty.o");
        const ns = try medianRun(gpa, arena, io, d, argv, compile_runs);
        try configs.append(arena, .{
            .label = cr.label,
            .tool = cc,
            .compile_scope = "C source to object (process)",
            .compile_ns = ns,
            .startup_ns = try medianRun(gpa, arena, io, d, empty, compile_runs),
            .obj_bytes = (try d.readFileAlloc(io, obj_name, arena, .limited(64 << 20))).len,
            .runnable = false,
        });
    };

    // External references.
    const Mode = enum { clang_o2, clang_o0, llc_o2, clif, qbe };
    const Ext = struct { label: []const u8, be: rexport.Backend, env: []const u8, mode: Mode };
    for ([_]Ext{
        .{ .label = "llvm_clang_O2", .be = .llvm, .env = "HADRON_BENCH_LLVM_CLANG", .mode = .clang_o2 },
        .{ .label = "llvm_clang_O0", .be = .llvm, .env = "HADRON_BENCH_LLVM_CLANG", .mode = .clang_o0 },
        .{ .label = "llvm_llc_O2", .be = .llvm, .env = "HADRON_BENCH_LLVM_LLC", .mode = .llc_o2 },
        .{ .label = "cranelift_speed", .be = .clif, .env = "HADRON_BENCH_CRANELIFT", .mode = .clif },
        .{ .label = "qbe", .be = .qbe, .env = "HADRON_BENCH_QBE", .mode = .qbe },
    }) |ext| {
        const tool_rel = env.get(ext.env) orelse {
            try configs.append(arena, .{ .label = ext.label, .available = false, .unavailable_reason = try std.fmt.allocPrint(arena, "{s} not set", .{ext.env}) });
            continue;
        };
        const tool = cwd.realPathFileAlloc(io, tool_rel, arena) catch {
            try configs.append(arena, .{ .label = ext.label, .available = false, .unavailable_reason = try std.fmt.allocPrint(arena, "{s}={s} not found", .{ ext.env, tool_rel }) });
            continue;
        };
        const ex = try rexport.exportModule(arena, &mod, tgt, ext.be);
        const src_name = try std.fmt.allocPrint(arena, "{s}.{s}", .{ ext.label, switch (ext.be) {
            .llvm => "ll",
            .clif => "clif",
            .qbe => "ssa",
        } });
        const obj_name = try std.fmt.allocPrint(arena, "{s}.o", .{ext.label});
        try d.writeFile(io, .{ .sub_path = src_name, .data = ex.text });
        if (ext.be == .clif) try d.writeFile(io, .{ .sub_path = "cranelift.manifest", .data = ex.manifest });
        var argv: std.ArrayList([]const u8) = .empty;
        var scope: []const u8 = undefined;
        var version: []const u8 = "";
        switch (ext.mode) {
            .clang_o2, .clang_o0, .llc_o2 => {
                switch (ext.mode) {
                    .clang_o2 => {
                        try argv.appendSlice(arena, &.{ tool, "-O2" });
                        try argv.appendSlice(arena, march);
                        try argv.appendSlice(arena, &.{ "-c", src_name, "-o", obj_name });
                        scope = "clang -O2 -c on exported LLVM IR: middle end + codegen (process)";
                    },
                    .clang_o0 => {
                        try argv.appendSlice(arena, &.{ tool, "-O0", "-c", src_name, "-o", obj_name });
                        scope = "clang -O0 -c on exported LLVM IR (process)";
                    },
                    else => {
                        try argv.appendSlice(arena, &.{ tool, "-O2" });
                        if (llc_cpu) |c| try argv.append(arena, try std.fmt.allocPrint(arena, "-mcpu={s}", .{c}));
                        try argv.appendSlice(arena, &.{ "-relocation-model=pic", "-filetype=obj", src_name, "-o", obj_name });
                        scope = "llc -O2 -relocation-model=pic on exported, unoptimized LLVM IR: backend only, no middle end (process)";
                    },
                }
                const v = try runTimed(gpa, io, d, &.{ tool, "--version" });
                var vl = std.mem.splitScalar(u8, v.out, '\n');
                version = "";
                while (vl.next()) |line| if (std.mem.indexOf(u8, line, "version") != null) {
                    version = try arena.dupe(u8, std.mem.trim(u8, line, " \r"));
                    break;
                };
                gpa.free(v.out);
            },
            .clif => {
                try argv.appendSlice(arena, &.{ tool, tgt.canonical_triple, src_name, "cranelift.manifest", obj_name });
                scope = "cranelift 0.138.1 opt_level=speed: CLIF parse + verify + compile + object (process)";
                version = "cranelift-codegen 0.138.1";
            },
            .qbe => {
                const qt: []const u8 = switch (tgt.arch) {
                    .aarch64 => if (tgt.os == .macos) "arm64_apple" else "arm64",
                    else => "amd64_sysv",
                };
                try argv.appendSlice(arena, &.{ tool, "-t", qt, "-o", "qbe.s", src_name });
                scope = "qbe IL to assembly (process; the host assembler step is not included)";
                version = "qbe";
            },
        }
        const compile_ns = try medianRun(gpa, arena, io, d, argv.items, compile_runs);
        const empty_src = try std.fmt.allocPrint(arena, "empty.{s}", .{src_name[std.mem.lastIndexOfScalar(u8, src_name, '.').? + 1 ..]});
        var empty_argv = try withArg(arena, argv.items, src_name, empty_src);
        empty_argv = try withArg(arena, empty_argv, "cranelift.manifest", "empty.manifest");
        empty_argv = try withArg(arena, empty_argv, obj_name, "empty.o");
        empty_argv = try withArg(arena, empty_argv, "qbe.s", "empty.s");
        const startup_ns = try medianRun(gpa, arena, io, d, empty_argv, compile_runs);
        if (ext.be == .qbe) gpa.free((try runTimed(gpa, io, d, &.{ cc, "-c", "qbe.s", "-o", obj_name })).out);
        const obj = try d.readFileAlloc(io, obj_name, arena, .limited(64 << 20));
        try configs.append(arena, .{
            .label = ext.label,
            .tool = version,
            .compile_scope = scope,
            .compile_ns = compile_ns,
            .startup_ns = startup_ns,
            .obj_bytes = obj.len,
            .omitted = ex.omitted,
        });
    }

    // Link and run every available configuration.
    for (configs.items) |*cfg| {
        if (!cfg.available or !cfg.runnable or module_path != null) continue;
        var skip: std.ArrayList([]const u8) = .empty;
        var omit_c: std.Io.Writer.Allocating = .init(arena);
        try omit_c.writer.writeAll("#include <stdint.h>\n#include <stdlib.h>\n/* Placeholders for kernels this backend cannot express: the driver skips them. */\n");
        for (cfg.omitted) |o| {
            if (!std.mem.startsWith(u8, o.name, "h_")) continue;
            try skip.append(arena, o.name[2..]);
            try omit_c.writer.print("uint64_t {s}(const void *a, void *b, intptr_t n) {{ (void)a; (void)b; (void)n; abort(); }}\n", .{o.name});
        }
        try d.writeFile(io, .{ .sub_path = "omit.c", .data = omit_c.written() });
        const obj_name = try std.fmt.allocPrint(arena, "{s}.o", .{cfg.label});
        const bin = try std.fmt.allocPrint(arena, "./bin_{s}", .{cfg.label});
        const libm: []const []const u8 = if (builtin.os.tag == .linux) &.{"-lm"} else &.{};
        gpa.free((try runTimed(gpa, io, d, try std.mem.concat(arena, []const u8, &.{ &.{ cc, "-O2", "ref.o", obj_name, "omit.c", "driver.o", "-o", bin[2..] }, libm }))).out);
        var run_argv: std.ArrayList([]const u8) = .empty;
        try run_argv.append(arena, bin);
        try run_argv.appendSlice(arena, skip.items);

        var names: std.ArrayList([]const u8) = .empty;
        var groups: std.ArrayList([]const u8) = .empty;
        var hs: std.ArrayList(std.ArrayList(f64)) = .empty;
        var rs: std.ArrayList(std.ArrayList(f64)) = .empty;
        for (0..runs) |_| {
            const t = try runTimed(gpa, io, d, run_argv.items);
            defer gpa.free(t.out);
            var lines = std.mem.splitScalar(u8, t.out, '\n');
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
                if (ci == names.items.len) {
                    try names.append(arena, try arena.dupe(u8, name));
                    try groups.append(arena, try arena.dupe(u8, group));
                    try hs.append(arena, .empty);
                    try rs.append(arena, .empty);
                }
                try hs.items[ci].append(arena, ht / hr);
                try rs.items[ci].append(arena, rt / rr);
                ci += 1;
            }
        }
        cfg.cases = try arena.alloc(CaseResult, names.items.len);
        for (cfg.cases, 0..) |*cr, i| cr.* = .{ .name = names.items[i], .group = groups.items[i], .ns = medianF(hs.items[i].items), .ref_ns = medianF(rs.items[i].items) };
        std.debug.print("bench-reference: {s}: {d} cases checked and timed, {d} skipped\n", .{ cfg.label, cfg.cases.len, skip.items.len });
    }

    const run_env = bench_env.collect(arena, io, env, &.{cc});
    try report(arena, io, suite, module_path, src.len, run_env, cpu_env orelse "baseline", configs.items, tgt, cc, cli_ns, out_path);
}

fn findCase(cfg: *const Config, name: []const u8) ?CaseResult {
    for (cfg.cases) |c| if (std.mem.eql(u8, c.name, name)) return c;
    return null;
}

fn report(arena: std.mem.Allocator, io: std.Io, suite: *const suites_mod.Suite, module_path: ?[]const u8, src_bytes: usize, run_env: bench_env.Env, cpu: []const u8, configs: []const Config, tgt: hadron.target.descriptor.Target, cc: []const u8, cli_ns: ?u64, out_path: ?[]const u8) !void {
    const h2 = for (configs) |*c| {
        if (std.mem.eql(u8, c.label, "hadron_o2")) break c;
    } else unreachable;
    var json: std.Io.Writer.Allocating = .init(arena);
    const w = &json.writer;
    try w.print(
        \\{{
        \\  "suite": "bench-reference",
        \\  "kernel_set": "{s}",
        \\  "source_bytes": {d},
        \\  "suite_version": {d},
        \\  "zig_version": "{s}",
        \\  "hadron_build_mode": "{s}",
        \\  "target": "{s}",
        \\  "cpu": "{s}",
        \\  "c_reference": "{s} -O2 -ffp-contract=off",
        \\  "scope": "ratio = C reference ns / config ns per case (higher is better); vs_hadron_o2 = config ns / hadron_o2 ns over the cases both ran (above 1: Hadron O2 faster); every timed case was checked against the C reference first",
        \\  "hadron_cli_o2_compile_ms": {d:.3},
        \\  "configs": [
        \\
    , .{ if (module_path) |mp| std.fs.path.stem(mp) else suite.name, src_bytes, suite.version, builtin.zig_version_string, @tagName(builtin.mode), tgt.canonical_triple, cpu, cc, if (cli_ns) |n| @as(f64, @floatFromInt(n)) / 1e6 else -1 });
    std.debug.print("\n{s:<16} {s:>11} {s:>9} {s:>7} {s:>9} {s:>12}\n", .{ "config", "compile_ms", "obj_B", "cases", "geo_ratio", "vs_hadronO2" });
    for (configs, 0..) |*cfg, ci| {
        const comma = if (ci + 1 < configs.len) "," else "";
        if (!cfg.available) {
            try w.print("    {{ \"label\": \"{s}\", \"available\": false, \"reason\": \"{s}\" }}{s}\n", .{ cfg.label, cfg.unavailable_reason, comma });
            std.debug.print("{s:<16} unavailable: {s}\n", .{ cfg.label, cfg.unavailable_reason });
            continue;
        }
        var lr: f64 = 0;
        var lh: f64 = 0;
        var nh: u32 = 0;
        try w.print("    {{ \"label\": \"{s}\", \"available\": true, \"tool\": \"{s}\", \"compile_scope\": \"{s}\", \"compile_ms_median\": {d:.3}, \"startup_ms_median\": {d:.3}, \"object_bytes\": {d},\n      \"omitted\": [", .{ cfg.label, cfg.tool, cfg.compile_scope, @as(f64, @floatFromInt(cfg.compile_ns)) / 1e6, @as(f64, @floatFromInt(cfg.startup_ns)) / 1e6, cfg.obj_bytes });
        var first = true;
        for (cfg.omitted) |o| {
            try w.print("{s}{{ \"function\": \"{s}\", \"reason\": \"{s}\" }}", .{ if (first) "" else ", ", o.name, o.reason });
            first = false;
        }
        try w.writeAll("],\n      \"cases\": [\n");
        for (cfg.cases, 0..) |c, i| {
            const ratio = c.ref_ns / c.ns;
            lr += @log(ratio);
            var vs: f64 = 0;
            if (findCase(h2, c.name)) |hc| {
                vs = c.ns / hc.ns;
                lh += @log(vs);
                nh += 1;
            }
            try w.print("        {{ \"name\": \"{s}\", \"group\": \"{s}\", \"ns\": {d:.1}, \"reference_ns\": {d:.1}, \"ratio\": {d:.4}, \"vs_hadron_o2\": {d:.4} }}{s}\n", .{ c.name, c.group, c.ns, c.ref_ns, ratio, vs, if (i + 1 < cfg.cases.len) "," else "" });
        }
        const geo = if (cfg.cases.len > 0) @exp(lr / @as(f64, @floatFromInt(cfg.cases.len))) else 0;
        const geo_h = if (nh > 0) @exp(lh / @as(f64, @floatFromInt(nh))) else 0;
        try w.print("      ], \"geomean_ratio\": {d:.4}, \"geomean_vs_hadron_o2\": {d:.4}, \"cases_compared_with_hadron_o2\": {d} }}{s}\n", .{ geo, geo_h, nh, comma });
        std.debug.print("{s:<16} {d:>11.2} {d:>9} {d:>7} {d:>9.3} {d:>12.3}\n", .{ cfg.label, @as(f64, @floatFromInt(cfg.compile_ns)) / 1e6, cfg.obj_bytes, cfg.cases.len, geo, geo_h });
    }
    try w.writeAll("  ],\n");
    try bench_env.writeJson(w, run_env, "  ");
    try w.writeAll("\n}\n");
    if (cli_ns) |n| std.debug.print("hadron CLI build -O2 (process): {d:.2} ms\n", .{@as(f64, @floatFromInt(n)) / 1e6});
    const out = json.written();
    if (out_path) |p| {
        try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = p, .data = out });
    } else {
        var buf: [4096]u8 = undefined;
        var fw: std.Io.File.Writer = .init(.stdout(), io, &buf);
        try fw.interface.writeAll(out);
        try fw.interface.flush();
    }
}
