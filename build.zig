const std = @import("std");
const builtin = @import("builtin");

comptime {
    const v = builtin.zig_version;
    if (v.major != 0 or v.minor != 17 or v.patch != 1 or v.pre != null) {
        @compileError("Hadron requires exact Zig version 0.17.1 (run `zvm use 0.17.1`).");
    }
}

fn createCApiModule(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    hadron_mod: *std.Build.Module,
) *std.Build.Module {
    return b.createModule(.{
        .root_source_file = b.path("src/api/c_api.zig"),
        .target = target,
        .optimize = optimize,
        .pic = true,
        .imports = &.{
            .{ .name = "hadron", .module = hadron_mod },
        },
    });
}

fn createCSmokeTest(
    b: *std.Build,
    name: []const u8,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    lib: *std.Build.Step.Compile,
) *std.Build.Step.Compile {
    const smoke_mod = b.createModule(.{
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    smoke_mod.addIncludePath(b.path("include"));
    smoke_mod.addCSourceFile(.{
        .file = b.path("tests/c_abi_smoke.c"),
        .flags = &.{ "-std=c11", "-Wall", "-Wextra", "-Werror" },
    });
    smoke_mod.linkLibrary(lib);

    return b.addExecutable(.{
        .name = name,
        .root_module = smoke_mod,
    });
}

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const gen_opcodes_exe = b.addExecutable(.{
        .name = "gen_opcodes",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/gen_opcodes.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
        }),
    });
    const gen_opcodes_run = b.addRunArtifact(gen_opcodes_exe);
    gen_opcodes_run.addFileArg(b.path("schemas/hir_opcodes.json"));
    const opcodes_gen_file = gen_opcodes_run.addOutputFileArg("opcodes_gen.zig");

    const opcodes_gen_mod = b.createModule(.{
        .root_source_file = opcodes_gen_file,
        .target = target,
        .optimize = optimize,
    });

    const hadron_mod = b.addModule("hadron", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "opcodes_gen", .module = opcodes_gen_mod },
        },
    });

    const c_api_static_mod = createCApiModule(b, target, optimize, hadron_mod);
    const lib_static = b.addLibrary(.{
        .name = "hadron",
        .linkage = .static,
        .root_module = c_api_static_mod,
    });
    b.installArtifact(lib_static);

    const c_api_shared_mod = createCApiModule(b, target, optimize, hadron_mod);
    const lib_shared = b.addLibrary(.{
        .name = "hadron",
        .linkage = .dynamic,
        .root_module = c_api_shared_mod,
        .version = .{ .major = 0, .minor = 1, .patch = 0 },
    });
    b.installArtifact(lib_shared);

    b.installFile("include/hadron.h", "include/hadron.h");
    b.installFile("schemas/hir_opcodes.json", "share/hadron/schemas/hir_opcodes.json");
    b.installFile("schemas/capabilities.json", "share/hadron/schemas/capabilities.json");

    const exe_mod = b.createModule(.{
        .root_source_file = b.path("src/cli/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "hadron", .module = hadron_mod },
        },
    });
    const exe = b.addExecutable(.{
        .name = "hadron",
        .root_module = exe_mod,
    });
    b.installArtifact(exe);

    const run_step = b.step("run", "Run the hadron CLI");
    const run_cmd = b.addRunArtifact(exe);
    run_step.dependOn(&run_cmd.step);
    run_cmd.step.dependOn(b.getInstallStep());
    run_cmd.addPassthruArgs();

    const fmt_paths: []const std.Build.LazyPath = &.{
        b.path("build.zig"),
        b.path("build.zig.zon"),
        b.path("tools"),
        b.path("src"),
        b.path("fuzz"),
        b.path("benchmarks"),
    };
    const fmt_step = b.step("fmt", "Format Zig source files");
    fmt_step.dependOn(&b.addFmt(.{
        .paths = fmt_paths,
        .check = false,
    }).step);

    const fmt_check_step = b.step("fmt-check", "Check Zig source formatting");
    fmt_check_step.dependOn(&b.addFmt(.{
        .paths = fmt_paths,
        .check = true,
    }).step);

    const test_step = b.step("test", "Run unit tests and C ABI smoke tests");

    const mod_tests = b.addTest(.{
        .root_module = hadron_mod,
    });
    test_step.dependOn(&b.addRunArtifact(mod_tests).step);

    const c_api_tests = b.addTest(.{
        .root_module = createCApiModule(b, target, optimize, hadron_mod),
    });
    test_step.dependOn(&b.addRunArtifact(c_api_tests).step);

    const exe_tests = b.addTest(.{
        .root_module = exe.root_module,
    });
    test_step.dependOn(&b.addRunArtifact(exe_tests).step);

    const c_smoke_static = createCSmokeTest(b, "c-abi-smoke-static", target, optimize, lib_static);
    test_step.dependOn(&b.addRunArtifact(c_smoke_static).step);

    const c_smoke_shared = createCSmokeTest(b, "c-abi-smoke-shared", target, optimize, lib_shared);
    test_step.dependOn(&b.addRunArtifact(c_smoke_shared).step);

    const fuzz_mod = b.createModule(.{
        .root_source_file = b.path("fuzz/hir_fuzz.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "hadron", .module = hadron_mod },
        },
    });
    const fuzz_tests = b.addTest(.{
        .root_module = fuzz_mod,
    });
    test_step.dependOn(&b.addRunArtifact(fuzz_tests).step);

    const bench_exe = b.addExecutable(.{
        .name = "m01-bench",
        .root_module = b.createModule(.{
            .root_source_file = b.path("benchmarks/m01_bench.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "hadron", .module = hadron_mod },
            },
        }),
    });
    const bench_step = b.step("bench", "Run M01 parse/verify/print/interpreter benchmark");
    bench_step.dependOn(&b.addRunArtifact(bench_exe).step);

    const bench_native_exe = b.addExecutable(.{
        .name = "native-o0-bench",
        .root_module = b.createModule(.{
            .root_source_file = b.path("benchmarks/native_o0_bench.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "hadron", .module = hadron_mod },
            },
        }),
    });
    const bench_native_step = b.step("bench-native", "Run native O0 AOT compile and execution baseline benchmark");
    bench_native_step.dependOn(&b.addRunArtifact(bench_native_exe).step);

    const xcheck_exe = b.addExecutable(.{
        .name = "xcheck",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/xcheck.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "hadron", .module = hadron_mod },
            },
        }),
    });
    const xcheck_run = b.addRunArtifact(xcheck_exe);
    xcheck_run.addPassthruArgs();
    const xcheck_step = b.step("xcheck", "Write M05 fixture objects for all P0 targets/levels + C drivers for cross-host execution (args: [out-dir])");
    xcheck_step.dependOn(&xcheck_run.step);

    const bench_vec_exe = b.addExecutable(.{
        .name = "vec-bench",
        .root_module = b.createModule(.{
            .root_source_file = b.path("benchmarks/vec_bench.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "hadron", .module = hadron_mod },
            },
        }),
    });
    const bench_vec_step = b.step("bench-vec", "Run M05 SIMD kernel suite: Hadron O0..Oz vs host LLVM-based cc -O2 (optional reference)");
    bench_vec_step.dependOn(&b.addRunArtifact(bench_vec_exe).step);

    // H08: install the timed benchmarks without running them, so they can be cross-compiled
    // (`-Dtarget=x86_64-linux-gnu`) and executed on a host that has no Zig toolchain.
    const bench_install_step = b.step("bench-install", "Install bench-vec and bench-native executables without running them (cross-host benchmarking)");
    bench_install_step.dependOn(&b.addInstallArtifact(bench_vec_exe, .{}).step);
    bench_install_step.dependOn(&b.addInstallArtifact(bench_native_exe, .{}).step);
}
