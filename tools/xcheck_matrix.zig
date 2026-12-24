//! `zig build xcheck-matrix -- <out-dir> [filter]` (P6.T2): native objects of every opcode with every
//! operand type (`hadron.codegen.type_matrix`) for all P0 targets, at O0 and O2, with C drivers that
//! hold the interpreter's results. `tools/xcheck_run.sh` links and runs them on each host.
//! Any case that does not compile fails the run: there are no expected rejections.
const std = @import("std");
const hadron = @import("hadron");
const matrix = hadron.codegen.type_matrix;
const Target = hadron.target.descriptor.Target;
const OptLevel = hadron.opt.pipeline.OptLevel;

const per_module = 116;
const Config = struct { target: Target, name: []const u8, cpu: ?[]const u8 };
const configs = [_]Config{
    .{ .target = .x86_64_linux, .name = "baseline", .cpu = null },
    .{ .target = .x86_64_linux, .name = "v3", .cpu = "x86-64-v3" },
    .{ .target = .x86_64_windows, .name = "baseline", .cpu = null },
    .{ .target = .x86_64_windows, .name = "v3", .cpu = "x86-64-v3" },
    .{ .target = .aarch64_linux, .name = "baseline", .cpu = null },
    .{ .target = .aarch64_macos, .name = "baseline", .cpu = null },
};
const levels = [_]OptLevel{ .o0, .o2 };

const Work = struct {
    io: std.Io,
    out: std.Io.Dir,
    cases: []const matrix.Case,
    modules: usize,
    next: std.atomic.Value(usize) = .init(0),
    failures: std.atomic.Value(usize) = .init(0),

    /// Job `k` is a driver for `k < modules`, else one object.
    fn run(w: *Work) void {
        while (true) {
            const k = w.next.fetchAdd(1, .monotonic);
            if (k >= w.modules * (1 + configs.len * levels.len)) return;
            w.job(k) catch |e| {
                std.debug.print("FAIL job {d}: {t}\n", .{ k, e });
                _ = w.failures.fetchAdd(1, .monotonic);
            };
        }
    }

    fn list(w: *const Work, m: usize) []const matrix.Case {
        return w.cases[m * per_module .. @min((m + 1) * per_module, w.cases.len)];
    }

    fn job(w: *Work, k: usize) !void {
        const gpa = std.heap.smp_allocator;
        const m = k % w.modules;
        const first = m * per_module;
        var name: [160]u8 = undefined;
        if (k < w.modules) {
            const c = try matrix.driverC(gpa, w.list(m), first, &matrix.selections);
            defer gpa.free(c);
            return w.out.writeFile(w.io, .{ .sub_path = try std.fmt.bufPrint(&name, "matrix{d}_driver.c", .{m}), .data = c });
        }
        const variant = k / w.modules - 1;
        const cfg = configs[variant / levels.len];
        const lvl = levels[variant % levels.len];
        const obj = compile(gpa, cfg, lvl, w.list(m), first) catch |e| {
            // Name the cases that do not compile.
            for (w.list(m), first..) |*c, i| {
                const one = compile(gpa, cfg, lvl, c[0..1], i) catch |e1| {
                    std.debug.print("FAIL {s} {s} {s} {s}: {t}\n", .{ c.name, cfg.target.canonical_triple, cfg.name, lvl.label(), e1 });
                    continue;
                };
                gpa.free(one);
            }
            return e;
        };
        defer gpa.free(obj);
        try w.out.writeFile(w.io, .{ .sub_path = try objectName(&name, m, cfg, lvl), .data = obj });
    }
};

fn objectName(buf: []u8, m: usize, cfg: Config, lvl: OptLevel) ![]const u8 {
    const ext = if (cfg.target.object_format == .coff) "obj" else "o";
    return std.fmt.bufPrint(buf, "matrix{d}-{s}-{s}-{s}.{s}", .{ m, cfg.target.canonical_triple, cfg.name, lvl.label(), ext });
}

fn compile(gpa: std.mem.Allocator, cfg: Config, lvl: OptLevel, cases: []const matrix.Case, first: usize) ![]u8 {
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const src = try matrix.module(arena.allocator(), cases, first);
    var ctx = hadron.context.Context.init(gpa, .{});
    defer ctx.deinit() catch unreachable;
    var diags = hadron.diag.DiagnosticBag.init(gpa, 8);
    defer diags.deinit();
    var mod = try hadron.hir.parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try hadron.hir.verifier.verify(&mod, &diags, .{});
    const feats = try hadron.target.features.parseCpuAndFeatures(cfg.target, cfg.cpu, null);
    _ = try hadron.opt.pipeline.runWithFeatures(gpa, &mod, cfg.target, feats, lvl, null);
    return hadron.codegen.aot.compileModuleToObjectWithOptions(gpa, cfg.target, feats, &mod, .{ .opt_level = @backingInt(lvl) });
}

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    const args = try init.minimal.args.toSlice(a);
    const path = if (args.len > 1) args[1] else "zig-out/xcheck-matrix";
    var out = try std.Io.Dir.cwd().createDirPathOpen(init.io, path, .{});
    defer out.close(init.io);
    var picked: std.ArrayList(matrix.Case) = .empty;
    for (try matrix.cases(a)) |c| {
        if (args.len < 3 or std.mem.indexOf(u8, c.name, args[2]) != null) try picked.append(a, c);
    }
    if (picked.items.len == 0) return error.NoCaseMatches;
    var w: Work = .{ .io = init.io, .out = out, .cases = picked.items, .modules = std.math.divCeil(usize, picked.items.len, per_module) catch unreachable };
    const threads = try a.alloc(std.Thread, @min(8, std.Thread.getCpuCount() catch 4));
    for (threads) |*t| t.* = try std.Thread.spawn(.{ .stack_size = 64 << 20 }, Work.run, .{&w});
    for (threads) |t| t.join();

    var manifest: std.ArrayList(u8) = .empty;
    var name: [160]u8 = undefined;
    for (configs, 0..) |cfg, ci| for (levels, 0..) |lvl, li| for (0..w.modules) |m| {
        // Six bundles per variant keep the links parallel.
        const bundle = (ci * levels.len + li) * 6 + m % 6;
        try manifest.print(a, "{s}\tmatrix{d}_driver.c\t{s}\t{s}\t{d}\n", .{ try objectName(&name, m, cfg, lvl), m, cfg.target.canonical_triple, cfg.name, bundle });
    };
    try out.writeFile(init.io, .{ .sub_path = "manifest.tsv", .data = manifest.items });
    const failures = w.failures.load(.monotonic);
    std.debug.print("xcheck-matrix: {d} cases x {d} rows, {d} objects in {s}; {d} failures\n", .{ picked.items.len, matrix.selections.len, w.modules * configs.len * levels.len, path, failures });
    if (failures != 0) std.process.exit(1);
}
