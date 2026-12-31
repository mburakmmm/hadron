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

/// Unit-test binaries: `zig build test` runs them; `test-build` only installs them (`tests/<name>`)
/// for a runner that spreads the same tests over several processes.
const UnitTests = struct {
    b: *std.Build,
    test_step: *std.Build.Step,
    build_step: *std.Build.Step,
    filters: []const []const u8,
    runner: ?std.Build.Step.Compile.TestRunner,

    fn add(t: UnitTests, name: []const u8, module: *std.Build.Module) void {
        const bin = t.b.addTest(.{ .filters = t.filters, .root_module = module, .test_runner = t.runner });
        t.test_step.dependOn(&t.b.addRunArtifact(bin).step);
        t.build_step.dependOn(&t.b.addInstallArtifact(bin, .{
            .dest_dir = .{ .override = .{ .custom = "tests" } },
            .dest_sub_path = name,
        }).step);
    }
};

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
    b.installFile("include/hadron_gcmap.h", "include/hadron_gcmap.h");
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
    // Development aid (e.g. mutation runs): only run tests whose name contains one of these
    // strings. Unset, every test runs, as the gates require.
    const test_filters = b.option([]const []const u8, "test-filter", "Run only tests whose name contains this string (repeatable; development use)") orelse &.{};
    const test_runner = b.option([]const u8, "test-runner", "Test runner source to use instead of the toolchain's (server protocol; development use)");
    const unit_tests: UnitTests = .{
        .b = b,
        .test_step = test_step,
        .build_step = b.step("test-build", "Install the unit-test binaries under tests/ without running them"),
        .filters = test_filters,
        .runner = if (test_runner) |path| .{ .path = .{ .cwd_relative = path }, .mode = .server } else null,
    };
    const c_smoke_step = b.step("test-c-abi", "Run only the C ABI smoke tests");
    test_step.dependOn(c_smoke_step);

    unit_tests.add("hadron", hadron_mod);

    unit_tests.add("c_api", createCApiModule(b, target, optimize, hadron_mod));

    unit_tests.add("cli", exe.root_module);

    const c_smoke_static = createCSmokeTest(b, "c-abi-smoke-static", target, optimize, lib_static);
    c_smoke_step.dependOn(&b.addRunArtifact(c_smoke_static).step);

    const c_smoke_shared = createCSmokeTest(b, "c-abi-smoke-shared", target, optimize, lib_shared);
    c_smoke_step.dependOn(&b.addRunArtifact(c_smoke_shared).step);

    const fuzz_mod = b.createModule(.{
        .root_source_file = b.path("fuzz/hir_fuzz.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "hadron", .module = hadron_mod },
        },
    });
    unit_tests.add("hir_fuzz", fuzz_mod);

    // M05P/P1.4: the reference exporter (LLVM IR / CLIF / QBE) used by bench-reference.
    unit_tests.add("reference_export", b.createModule(.{
        .root_source_file = b.path("benchmarks/reference_export.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "hadron", .module = hadron_mod }},
    }));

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

    const matrix_exe = b.addExecutable(.{
        .name = "xcheck-matrix",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/xcheck_matrix.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "hadron", .module = hadron_mod },
            },
        }),
    });
    const matrix_run = b.addRunArtifact(matrix_exe);
    matrix_run.addPassthruArgs();
    const matrix_step = b.step("xcheck-matrix", "Write objects of every opcode with every operand type for all P0 targets + C drivers (args: [out-dir] [filter])");
    matrix_step.dependOn(&matrix_run.step);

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

    // M05P/P6.0a: the `environment` block of every benchmark report (schemas/bench_report.json).
    const bench_env_mod = b.createModule(.{
        .root_source_file = b.path("benchmarks/bench_env.zig"),
        .target = target,
        .optimize = optimize,
    });
    unit_tests.add("bench_env", bench_env_mod);

    // M05P/P1.2: cold compile-time / per-phase / peak-heap / size benchmark over a frozen corpus.
    const bench_compile_exe = b.addExecutable(.{
        .name = "compile-bench",
        .root_module = b.createModule(.{
            .root_source_file = b.path("benchmarks/compile_bench.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{ .{ .name = "hadron", .module = hadron_mod }, .{ .name = "bench_env", .module = bench_env_mod } },
        }),
    });
    const bench_compile_run = b.addRunArtifact(bench_compile_exe);
    bench_compile_run.addPassthruArgs();
    const bench_compile_step = b.step("bench-compile", "Run the M05P compile-time benchmark: per-phase time, peak heap and size for all P0 targets and O0..Oz (args: [--samples N] [--fixtures DIR] [--out FILE] [--baseline FILE])");
    bench_compile_step.dependOn(&bench_compile_run.step);

    // M05P/P6.0b second tier + P5.4: large-module scaling (100 / 1 k / 10 k functions), determinism
    // and cross-level differential execution of generated modules.
    const scale_mod = b.createModule(.{
        .root_source_file = b.path("benchmarks/scale_bench.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{ .{ .name = "hadron", .module = hadron_mod }, .{ .name = "bench_env", .module = bench_env_mod } },
    });
    const bench_scale_exe = b.addExecutable(.{ .name = "scale-bench", .root_module = scale_mod });
    const bench_scale_run = b.addRunArtifact(bench_scale_exe);
    bench_scale_run.addPassthruArgs();
    const bench_scale_step = b.step("bench-scale", "Run the P6.0b/P5.4 large-module benchmark: compile time, peak heap, determinism and cross-level differential execution at 100/1k/10k generated functions (args: [--sizes LIST] [--levels LIST] [--samples N] [--seed S] [--out FILE] [--no-run])");
    bench_scale_step.dependOn(&bench_scale_run.step);
    unit_tests.add("module_gen", b.createModule(.{
        .root_source_file = b.path("benchmarks/module_gen.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "hadron", .module = hadron_mod }},
    }));

    // M05P/P5.2: performance regression gate over bench-runtime / bench-compile reports.
    const perf_gate_mod = b.createModule(.{
        .root_source_file = b.path("benchmarks/perf_gate.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "bench_env", .module = bench_env_mod }},
    });
    const perf_gate_exe = b.addExecutable(.{ .name = "perf-gate", .root_module = perf_gate_mod });
    const perf_gate_run = b.addRunArtifact(perf_gate_exe);
    perf_gate_run.addPassthruArgs();
    const perf_gate_step = b.step("perf-gate", "Compare bench-runtime/bench-compile reports with a base build and fail on regressions beyond benchmarks/perf_gate_policy.json (args: --policy FILE --profile NAME --runtime BASE:CUR ... [--compile BASE:CUR] [--report-only])");
    perf_gate_step.dependOn(&perf_gate_run.step);
    unit_tests.add("perf_gate", perf_gate_mod);

    // M05P/P1.3: native runtime suite vs the host C reference (37 checked cases, 7 groups).
    const bench_runtime_exe = b.addExecutable(.{
        .name = "runtime-bench",
        .root_module = b.createModule(.{
            .root_source_file = b.path("benchmarks/runtime_bench.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{ .{ .name = "hadron", .module = hadron_mod }, .{ .name = "bench_env", .module = bench_env_mod } },
        }),
    });
    const bench_runtime_run = b.addRunArtifact(bench_runtime_exe);
    bench_runtime_run.addPassthruArgs();
    const bench_runtime_step = b.step("bench-runtime", "Run the M05P runtime suite: Hadron per level vs host C reference, results checked (args: [--runs N] [--levels o1,o2] [--suite dev|coverage|everyday|field|fieldcheck|heldout] [--out FILE] [--baseline FILE])");
    bench_runtime_step.dependOn(&bench_runtime_run.step);

    // M05P/P1.4: the runtime suite through optional external references (LLVM/Cranelift/QBE).
    const bench_reference_exe = b.addExecutable(.{
        .name = "reference-bench",
        .root_module = b.createModule(.{
            .root_source_file = b.path("benchmarks/reference_bench.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{ .{ .name = "hadron", .module = hadron_mod }, .{ .name = "bench_env", .module = bench_env_mod } },
        }),
    });
    unit_tests.add("reference_bench", bench_reference_exe.root_module);
    const bench_reference_run = b.addRunArtifact(bench_reference_exe);
    bench_reference_run.addPassthruArgs();
    const bench_reference_step = b.step("bench-reference", "Run the M05P runtime suite through Hadron and optional external references (env: HADRON_BENCH_LLVM_CLANG, HADRON_BENCH_CRANELIFT, HADRON_BENCH_QBE; args: [--runs N] [--compile-runs N] [--suite dev|coverage|heldout | --module FILE] [--out FILE] [--keep DIR])");
    bench_reference_step.dependOn(&bench_reference_run.step);

    // H08: install the timed benchmarks without running them, so they can be cross-compiled
    // (`-Dtarget=x86_64-linux-gnu`) and executed on a host that has no Zig toolchain.
    // Every one of them is a full compiler build, so `-Dbench=NAME[,NAME]` installs only those.
    const bench_install_step = b.step("bench-install", "Install the benchmark executables without running them, for cross-host benchmarking (-Dbench=NAME[,NAME]: only these)");
    const bench_only = b.option([]const u8, "bench", "bench-install: comma-separated executables to install (default: all), e.g. runtime-bench,compile-bench");
    const bench_exes = [_]*std.Build.Step.Compile{ bench_vec_exe, bench_native_exe, bench_compile_exe, bench_runtime_exe, bench_reference_exe, perf_gate_exe, bench_scale_exe };
    if (bench_only) |list| {
        var names = std.mem.splitScalar(u8, list, ',');
        while (names.next()) |name| {
            const exe_step = for (bench_exes) |e| {
                if (std.mem.eql(u8, e.name, name)) break e;
            } else std.debug.panic("-Dbench: unknown benchmark executable '{s}'", .{name});
            bench_install_step.dependOn(&b.addInstallArtifact(exe_step, .{}).step);
        }
    } else for (bench_exes) |e| bench_install_step.dependOn(&b.addInstallArtifact(e, .{}).step);
}
