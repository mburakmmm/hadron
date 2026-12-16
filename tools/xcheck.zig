//! `zig build xcheck -- <out-dir>`: writes native objects of the shared M05 fixtures for every P0
//! target and optimization level, plus the C drivers, so they can be linked and executed on real
//! hosts (x86-64 Linux/Windows, AArch64 Linux) that are not the build machine.
//!
//! Outputs: `vec_driver.c` (interpreter-derived expectations), `nan_canon_driver.c`,
//! `atomics_litmus_driver.c` (pthread) and `avx2_vec_driver.c` (copied oracles; AVX2 objects only for `x86-64-v3`), and `<fixture>-<triple>-<cpu>-<level>.{o,obj}` for each combination.
const std = @import("std");
const hadron = @import("hadron");

const Cpu = struct { name: []const u8, cpu: ?[]const u8 };

pub fn main(init: std.process.Init) !void {
    const allocator = init.gpa;
    const io = init.io;
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    const out_path = if (args.len > 1) args[1] else "zig-out/xcheck";

    const cwd = std.Io.Dir.cwd();
    var out = try cwd.createDirPathOpen(io, out_path, .{});
    defer out.close(io);

    const limits: hadron.limits.ResourceLimits = .{};
    const nan_src = try cwd.readFileAlloc(io, "tests/fixtures/nan_canon.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(nan_src);
    const nan_driver = try cwd.readFileAlloc(io, "tests/fixtures/nan_canon_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(nan_driver);
    try out.writeFile(io, .{ .sub_path = "nan_canon_driver.c", .data = nan_driver });
    const avx2_src = try cwd.readFileAlloc(io, "tests/fixtures/avx2_vec.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(avx2_src);
    const avx2_driver = try cwd.readFileAlloc(io, "tests/fixtures/avx2_vec_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(avx2_driver);
    try out.writeFile(io, .{ .sub_path = "avx2_vec_driver.c", .data = avx2_driver });
    const atomics_src = try cwd.readFileAlloc(io, "tests/fixtures/atomics_litmus.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(atomics_src);
    const atomics_driver = try cwd.readFileAlloc(io, "tests/fixtures/atomics_litmus_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(atomics_driver);
    try out.writeFile(io, .{ .sub_path = "atomics_litmus_driver.c", .data = atomics_driver });

    const Target = hadron.target.descriptor.Target;
    const targets = [_]Target{ Target.x86_64_linux, Target.x86_64_windows, Target.aarch64_linux, Target.aarch64_macos };
    const levels = [_]hadron.opt.pipeline.OptLevel{ .o0, .o1, .o2, .o3, .os, .oz };

    // Expectations depend only on the target data layout, identical across these 64-bit targets.
    const vec_driver = try hadron.codegen.xcheck.vectorFixtureDriverC(allocator, Target.x86_64_linux);
    defer allocator.free(vec_driver);
    try out.writeFile(io, .{ .sub_path = "vec_driver.c", .data = vec_driver });

    var count: usize = 0;
    for (targets) |tgt| {
        const cpus: []const Cpu = if (tgt.arch == .x86_64)
            &.{ .{ .name = "baseline", .cpu = null }, .{ .name = "v2", .cpu = "x86-64-v2" }, .{ .name = "v3", .cpu = "x86-64-v3" } }
        else
            &.{.{ .name = "baseline", .cpu = null }};
        const ext: []const u8 = if (tgt.object_format == .coff) "obj" else "o";
        for (cpus) |c| {
            const feats = try hadron.target.features.parseCpuAndFeatures(tgt, c.cpu, null);
            for (levels) |lvl| {
                const Fixture = struct { name: []const u8, src: []const u8 };
                const all = [_]Fixture{
                    .{ .name = "vec", .src = hadron.opt.vectorize.fixture_src },
                    .{ .name = "nan_canon", .src = nan_src },
                    .{ .name = "atomics_litmus", .src = atomics_src },
                    .{ .name = "avx2_vec", .src = avx2_src },
                };
                // 256-bit HIR vectors are emitted only where the CPU profile enables AVX2.
                const with_avx2 = tgt.arch == .x86_64 and c.cpu != null and std.mem.eql(u8, c.cpu.?, "x86-64-v3");
                const fixtures: []const Fixture = if (with_avx2) &all else all[0..3];
                for (fixtures) |fx| {
                    var ctx = hadron.context.Context.init(allocator, limits);
                    defer ctx.deinit() catch {};
                    var diags = hadron.diag.DiagnosticBag.init(allocator, 32);
                    defer diags.deinit();
                    var mod = try hadron.hir.parser.parse(&ctx, fx.src, &diags);
                    defer mod.deinit();
                    try hadron.hir.verifier.verify(&mod, &diags, .{});
                    _ = try hadron.opt.pipeline.runWithFeatures(allocator, &mod, tgt, feats, lvl, null);
                    const obj = hadron.codegen.aot.compileModuleToObjectWithOptions(allocator, tgt, feats, &mod, .{ .opt_level = @backingInt(lvl) }) catch |err| {
                        // Structured rejection (e.g. ffloor without SSE4.1) is recorded, not hidden.
                        std.debug.print("skip {s} {s} {s} {s}: {s}\n", .{ fx.name, tgt.canonical_triple, c.name, lvl.label(), @errorName(err) });
                        continue;
                    };
                    defer allocator.free(obj);
                    const name = try std.fmt.allocPrint(allocator, "{s}-{s}-{s}-{s}.{s}", .{ fx.name, tgt.canonical_triple, c.name, lvl.label(), ext });
                    defer allocator.free(name);
                    try out.writeFile(io, .{ .sub_path = name, .data = obj });
                    count += 1;
                }
            }
        }
    }
    std.debug.print("xcheck: wrote {d} objects + drivers to {s}\n", .{ count, out_path });
}
