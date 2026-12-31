//! `zig build xcheck -- [out-dir] [fuzz-seed]`: writes native objects of the shared M05 fixtures for every P0
//! target and optimization level, plus the C drivers, so they can be linked and executed on real
//! hosts (x86-64 Linux/Windows, AArch64 Linux) that are not the build machine.
//!
//! Outputs: `vec_driver.c` (interpreter-derived expectations), `nan_canon_driver.c`,
//! `addr_imm_driver.c`, `cmp_branch_driver.c`, `minmax_red_driver.c`, `shift_imm_driver.c`, `rot_mul_imm_driver.c`, `nan_cold_driver.c`, `nan_cold_wide_driver.c`, `tail_rec_driver.c`, `loop_rot_driver.c`, `div_facts_driver.c`, `vec_shift_driver.c`, `vec_sat_driver.c`, `wide_sum_driver.c`, `atomics_ops_driver.c`, `vec_perm_driver.c`, `if_conv_driver.c`, `iv_data_driver.c`, `narrow_abi_driver.c`, `atomics_litmus_driver.c` (pthread) and `avx2_vec_driver.c` (copied oracles; AVX2 objects only for `x86-64-v3`), and `<fixture>-<triple>-<cpu>-<level>.{o,obj}` for each combination.
//! `fuzz*` are seeded random modules (`hadron.codegen.fuzz_gen`, H02) whose drivers hold
//! interpreter results, all with the full operation profile: `fuzz` for AArch64, `fuzz_x86` and
//! `fuzz_x86_sse2` (no FP rounding, so the SSE2 baseline runs too) for x86-64. The modules are also
//! written as `<name>.hir` for reproduction.
//! `manifest.tsv` lists `object<TAB>driver<TAB>triple<TAB>cpu<TAB>bundle` for `tools/xcheck_run.sh`.
//! Objects of one bundle share target, CPU and level and define no function name twice, so the
//! runner can link them, with their drivers, into one executable.
//!
//! Every combination must compile, except the entries of `expected_unsupported`, which must be
//! rejected with exactly the listed error. Any other outcome makes the tool exit non-zero.
const std = @import("std");
const hadron = @import("hadron");

const Cpu = struct { name: []const u8, cpu: ?[]const u8 };

const ExpectedUnsupported = struct {
    fixture: []const u8,
    arch: hadron.target.descriptor.Arch,
    cpu: []const u8,
    err: anyerror,
    reason: []const u8,
};

/// Combinations rejected by design (at every optimization level); none since P6.T2. Keep this list exact: an entry
/// that starts compiling fails the run just like an unexpected rejection does.
const expected_unsupported = [_]ExpectedUnsupported{};

fn expectedFor(fixture: []const u8, arch: hadron.target.descriptor.Arch, cpu: []const u8) ?ExpectedUnsupported {
    for (expected_unsupported) |e| {
        if (e.arch == arch and std.mem.eql(u8, e.fixture, fixture) and std.mem.eql(u8, e.cpu, cpu)) return e;
    }
    return null;
}

/// Fixtures `NAME.hir` with `NAME_driver.c`. P6.T1: together with the others, `op_*` execute every
/// opcode with a native lowering. P6.R5: `mixed_fp`.
const opcode_fixtures = [_][]const u8{ "op_scalar", "op_round", "op_vec", "op_vec256", "op_a64", "mixed_fp" };

fn driverFor(fixture: []const u8) []const u8 {
    inline for (opcode_fixtures) |n| if (std.mem.eql(u8, fixture, n)) return n ++ "_driver.c";
    if (std.mem.eql(u8, fixture, "vec")) return "vec_driver.c";
    if (std.mem.eql(u8, fixture, "nan_canon")) return "nan_canon_driver.c";
    if (std.mem.eql(u8, fixture, "atomics_litmus")) return "atomics_litmus_driver.c";
    if (std.mem.eql(u8, fixture, "avx2_vec")) return "avx2_vec_driver.c";
    if (std.mem.eql(u8, fixture, "conv_edge")) return "conv_edge_driver.c";
    if (std.mem.eql(u8, fixture, "int_edge")) return "int_edge_driver.c";
    if (std.mem.eql(u8, fixture, "addr_imm")) return "addr_imm_driver.c";
    if (std.mem.eql(u8, fixture, "cmp_branch")) return "cmp_branch_driver.c";
    if (std.mem.eql(u8, fixture, "minmax_red")) return "minmax_red_driver.c";
    if (std.mem.eql(u8, fixture, "shift_imm")) return "shift_imm_driver.c";
    if (std.mem.eql(u8, fixture, "rot_mul_imm")) return "rot_mul_imm_driver.c";
    if (std.mem.eql(u8, fixture, "nan_cold")) return "nan_cold_driver.c";
    if (std.mem.eql(u8, fixture, "nan_cold_wide")) return "nan_cold_wide_driver.c";
    if (std.mem.eql(u8, fixture, "tail_rec")) return "tail_rec_driver.c";
    if (std.mem.eql(u8, fixture, "loop_rot")) return "loop_rot_driver.c";
    if (std.mem.eql(u8, fixture, "div_facts")) return "div_facts_driver.c";
    if (std.mem.eql(u8, fixture, "div_const")) return "div_const_driver.c";
    if (std.mem.eql(u8, fixture, "short_loops")) return "short_loops_driver.c";
    if (std.mem.eql(u8, fixture, "fcmp_use")) return "fcmp_use_driver.c";
    if (std.mem.eql(u8, fixture, "count_cmp")) return "count_cmp_driver.c";
    if (std.mem.eql(u8, fixture, "index_fold")) return "index_fold_driver.c";
    if (std.mem.eql(u8, fixture, "long_fp")) return "long_fp_driver.c";
    if (std.mem.eql(u8, fixture, "counter_branch")) return "counter_branch_driver.c";
    if (std.mem.eql(u8, fixture, "convert_loop")) return "convert_loop_driver.c";
    if (std.mem.eql(u8, fixture, "mask_tests")) return "mask_tests_driver.c";
    if (std.mem.eql(u8, fixture, "nan_pair")) return "nan_pair_driver.c";
    if (std.mem.eql(u8, fixture, "loop_costs")) return "loop_costs_driver.c";
    if (std.mem.eql(u8, fixture, "lane_consts")) return "lane_consts_driver.c";
    if (std.mem.eql(u8, fixture, "struct_abi")) return "struct_abi_driver.c";
    if (std.mem.eql(u8, fixture, "thread_local")) return "thread_local_driver.c";
    if (std.mem.eql(u8, fixture, "gc_roots")) return "gc_roots_driver.c";
    if (std.mem.eql(u8, fixture, "tail_call")) return "tail_call_driver.c";
    if (std.mem.eql(u8, fixture, "stack_slots")) return "stack_slots_driver.c";
    if (std.mem.eql(u8, fixture, "widen_spill")) return "widen_spill_driver.c";
    if (std.mem.eql(u8, fixture, "address_data")) return "address_data_driver.c";
    if (std.mem.eql(u8, fixture, "struct_abi_wide")) return "struct_abi_wide_driver.c";
    if (std.mem.eql(u8, fixture, "mixed_int")) return "mixed_int_driver.c";
    if (std.mem.eql(u8, fixture, "wide_carry")) return "wide_carry_driver.c";
    if (std.mem.eql(u8, fixture, "loop_forms")) return "loop_forms_driver.c";
    if (std.mem.eql(u8, fixture, "sibling_calls")) return "sibling_calls_driver.c";
    if (std.mem.eql(u8, fixture, "stencil")) return "stencil_driver.c";
    if (std.mem.eql(u8, fixture, "narrow_const")) return "narrow_const_driver.c";
    if (std.mem.eql(u8, fixture, "vec_select")) return "vec_select_driver.c";
    if (std.mem.eql(u8, fixture, "known_trip")) return "known_trip_driver.c";
    if (std.mem.eql(u8, fixture, "cond_red")) return "cond_red_driver.c";
    if (std.mem.eql(u8, fixture, "int_dsp")) return "int_dsp_driver.c";
    if (std.mem.eql(u8, fixture, "mixed_width")) return "mixed_width_driver.c";
    if (std.mem.eql(u8, fixture, "mask_tree")) return "mask_tree_driver.c";
    if (std.mem.eql(u8, fixture, "div_chain")) return "div_chain_driver.c";
    if (std.mem.eql(u8, fixture, "tests_last")) return "tests_last_driver.c";
    if (std.mem.eql(u8, fixture, "call_cycle")) return "call_cycle_driver.c";
    if (std.mem.eql(u8, fixture, "nan_mode")) return "nan_mode_driver.c";
    if (std.mem.eql(u8, fixture, "callback")) return "callback_driver.c";
    if (std.mem.eql(u8, fixture, "carry_chain")) return "carry_chain_driver.c";
    if (std.mem.eql(u8, fixture, "channels")) return "channels_driver.c";
    if (std.mem.eql(u8, fixture, "lane_shifts")) return "lane_shifts_driver.c";
    if (std.mem.eql(u8, fixture, "branch_select")) return "branch_select_driver.c";
    if (std.mem.eql(u8, fixture, "branch_shape")) return "branch_shape_driver.c";
    if (std.mem.eql(u8, fixture, "select_arms")) return "select_arms_driver.c";
    if (std.mem.eql(u8, fixture, "loop_chains")) return "loop_chains_driver.c";
    if (std.mem.eql(u8, fixture, "nan_chains")) return "nan_chains_driver.c";
    if (std.mem.eql(u8, fixture, "live_temps")) return "live_temps_driver.c";
    if (std.mem.eql(u8, fixture, "early_return")) return "early_return_driver.c";
    if (std.mem.eql(u8, fixture, "rotate_const")) return "rotate_const_driver.c";
    if (std.mem.eql(u8, fixture, "vec_shift")) return "vec_shift_driver.c";
    if (std.mem.eql(u8, fixture, "vec_sat")) return "vec_sat_driver.c";
    if (std.mem.eql(u8, fixture, "wide_sum")) return "wide_sum_driver.c";
    if (std.mem.eql(u8, fixture, "atomics_ops")) return "atomics_ops_driver.c";
    if (std.mem.eql(u8, fixture, "vec_perm")) return "vec_perm_driver.c";
    if (std.mem.eql(u8, fixture, "if_conv")) return "if_conv_driver.c";
    if (std.mem.eql(u8, fixture, "iv_data")) return "iv_data_driver.c";
    if (std.mem.eql(u8, fixture, "narrow_abi")) return "narrow_abi_driver.c";
    if (std.mem.eql(u8, fixture, "wide_ops")) return "wide_ops_driver.c";
    if (std.mem.eql(u8, fixture, "int128_mulshift")) return "int128_mulshift_driver.c";
    if (std.mem.eql(u8, fixture, "fuzz")) return "fuzz_driver.c";
    if (std.mem.eql(u8, fixture, "fuzz_x86")) return "fuzz_x86_driver.c";
    if (std.mem.eql(u8, fixture, "fuzz_x86_sse2")) return "fuzz_x86_sse2_driver.c";
    if (std.mem.eql(u8, fixture, "heldout")) return "heldout_driver.c";
    if (std.mem.eql(u8, fixture, "coverage")) return "coverage_driver.c";
    if (std.mem.eql(u8, fixture, "everyday")) return "everyday_driver.c";
    if (std.mem.eql(u8, fixture, "field")) return "field_driver.c";
    if (std.mem.eql(u8, fixture, "fieldcheck")) return "fieldcheck_driver.c";
    if (std.mem.eql(u8, fixture, "blind")) return "blind_driver.c";
    unreachable;
}

pub fn main(init: std.process.Init) !void {
    const allocator = init.gpa;
    const io = init.io;
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    const out_path = if (args.len > 1) args[1] else "zig-out/xcheck";
    const fuzz_seed: u64 = if (args.len > 2) try std.fmt.parseInt(u64, args[2], 0) else 0x4844_524e_4832;
    // Optional third argument `x86-stack`: compile x86-64 with the stack-slot backend (H04 baseline).
    x86_stack_backend = args.len > 3 and std.mem.eql(u8, args[3], "x86-stack");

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
    const conv_src = try cwd.readFileAlloc(io, "tests/fixtures/conv_edge.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(conv_src);
    const conv_driver = try cwd.readFileAlloc(io, "tests/fixtures/conv_edge_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(conv_driver);
    try out.writeFile(io, .{ .sub_path = "conv_edge_driver.c", .data = conv_driver });
    const int_src = try cwd.readFileAlloc(io, "tests/fixtures/int_edge.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(int_src);
    const int_driver = try cwd.readFileAlloc(io, "tests/fixtures/int_edge_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(int_driver);
    try out.writeFile(io, .{ .sub_path = "int_edge_driver.c", .data = int_driver });
    const wide_src = try cwd.readFileAlloc(io, "tests/fixtures/wide_ops.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(wide_src);
    const wide_driver = try cwd.readFileAlloc(io, "tests/fixtures/wide_ops_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(wide_driver);
    try out.writeFile(io, .{ .sub_path = "wide_ops_driver.c", .data = wide_driver });
    const i128_src = try cwd.readFileAlloc(io, "tests/fixtures/int128_mulshift.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(i128_src);
    const i128_driver = try cwd.readFileAlloc(io, "tests/fixtures/int128_mulshift_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(i128_driver);
    try out.writeFile(io, .{ .sub_path = "int128_mulshift_driver.c", .data = i128_driver });
    const addr_src = try cwd.readFileAlloc(io, "tests/fixtures/addr_imm.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(addr_src);
    const addr_driver = try cwd.readFileAlloc(io, "tests/fixtures/addr_imm_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(addr_driver);
    try out.writeFile(io, .{ .sub_path = "addr_imm_driver.c", .data = addr_driver });
    const cmpbr_src = try cwd.readFileAlloc(io, "tests/fixtures/cmp_branch.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(cmpbr_src);
    const cmpbr_driver = try cwd.readFileAlloc(io, "tests/fixtures/cmp_branch_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(cmpbr_driver);
    try out.writeFile(io, .{ .sub_path = "cmp_branch_driver.c", .data = cmpbr_driver });
    const mmr_src = try cwd.readFileAlloc(io, "tests/fixtures/minmax_red.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(mmr_src);
    const mmr_driver = try cwd.readFileAlloc(io, "tests/fixtures/minmax_red_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(mmr_driver);
    try out.writeFile(io, .{ .sub_path = "minmax_red_driver.c", .data = mmr_driver });
    const shi_src = try cwd.readFileAlloc(io, "tests/fixtures/shift_imm.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(shi_src);
    const shi_driver = try cwd.readFileAlloc(io, "tests/fixtures/shift_imm_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(shi_driver);
    try out.writeFile(io, .{ .sub_path = "shift_imm_driver.c", .data = shi_driver });
    const rmi_src = try cwd.readFileAlloc(io, "tests/fixtures/rot_mul_imm.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(rmi_src);
    const rmi_driver = try cwd.readFileAlloc(io, "tests/fixtures/rot_mul_imm_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(rmi_driver);
    try out.writeFile(io, .{ .sub_path = "rot_mul_imm_driver.c", .data = rmi_driver });
    const nc_src = try cwd.readFileAlloc(io, "tests/fixtures/nan_cold.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(nc_src);
    const nc_driver = try cwd.readFileAlloc(io, "tests/fixtures/nan_cold_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(nc_driver);
    try out.writeFile(io, .{ .sub_path = "nan_cold_driver.c", .data = nc_driver });
    const ncw_src = try cwd.readFileAlloc(io, "tests/fixtures/nan_cold_wide.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(ncw_src);
    const ncw_driver = try cwd.readFileAlloc(io, "tests/fixtures/nan_cold_wide_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(ncw_driver);
    try out.writeFile(io, .{ .sub_path = "nan_cold_wide_driver.c", .data = ncw_driver });
    const tr_src = try cwd.readFileAlloc(io, "tests/fixtures/tail_rec.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(tr_src);
    const tr_driver = try cwd.readFileAlloc(io, "tests/fixtures/tail_rec_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(tr_driver);
    try out.writeFile(io, .{ .sub_path = "tail_rec_driver.c", .data = tr_driver });
    const lr_src = try cwd.readFileAlloc(io, "tests/fixtures/loop_rot.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(lr_src);
    const lr_driver = try cwd.readFileAlloc(io, "tests/fixtures/loop_rot_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(lr_driver);
    try out.writeFile(io, .{ .sub_path = "loop_rot_driver.c", .data = lr_driver });
    const df_src = try cwd.readFileAlloc(io, "tests/fixtures/div_facts.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(df_src);
    const df_driver = try cwd.readFileAlloc(io, "tests/fixtures/div_facts_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(df_driver);
    try out.writeFile(io, .{ .sub_path = "div_facts_driver.c", .data = df_driver });
    const dc_src = try cwd.readFileAlloc(io, "tests/fixtures/div_const.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(dc_src);
    const dc_driver = try cwd.readFileAlloc(io, "tests/fixtures/div_const_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(dc_driver);
    try out.writeFile(io, .{ .sub_path = "div_const_driver.c", .data = dc_driver });
    const sl_src = try cwd.readFileAlloc(io, "tests/fixtures/short_loops.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(sl_src);
    const sl_driver = try cwd.readFileAlloc(io, "tests/fixtures/short_loops_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(sl_driver);
    try out.writeFile(io, .{ .sub_path = "short_loops_driver.c", .data = sl_driver });
    const fu_src = try cwd.readFileAlloc(io, "tests/fixtures/fcmp_use.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(fu_src);
    const fu_driver = try cwd.readFileAlloc(io, "tests/fixtures/fcmp_use_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(fu_driver);
    try out.writeFile(io, .{ .sub_path = "fcmp_use_driver.c", .data = fu_driver });
    const cn_src = try cwd.readFileAlloc(io, "tests/fixtures/count_cmp.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(cn_src);
    const cn_driver = try cwd.readFileAlloc(io, "tests/fixtures/count_cmp_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(cn_driver);
    try out.writeFile(io, .{ .sub_path = "count_cmp_driver.c", .data = cn_driver });
    const ix_src = try cwd.readFileAlloc(io, "tests/fixtures/index_fold.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(ix_src);
    const ix_driver = try cwd.readFileAlloc(io, "tests/fixtures/index_fold_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(ix_driver);
    try out.writeFile(io, .{ .sub_path = "index_fold_driver.c", .data = ix_driver });
    const lfp_src = try cwd.readFileAlloc(io, "tests/fixtures/long_fp.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(lfp_src);
    const lfp_driver = try cwd.readFileAlloc(io, "tests/fixtures/long_fp_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(lfp_driver);
    try out.writeFile(io, .{ .sub_path = "long_fp_driver.c", .data = lfp_driver });
    const cbr_src = try cwd.readFileAlloc(io, "tests/fixtures/counter_branch.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(cbr_src);
    const cbr_driver = try cwd.readFileAlloc(io, "tests/fixtures/counter_branch_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(cbr_driver);
    try out.writeFile(io, .{ .sub_path = "counter_branch_driver.c", .data = cbr_driver });
    const cvl_src = try cwd.readFileAlloc(io, "tests/fixtures/convert_loop.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(cvl_src);
    const cvl_driver = try cwd.readFileAlloc(io, "tests/fixtures/convert_loop_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(cvl_driver);
    try out.writeFile(io, .{ .sub_path = "convert_loop_driver.c", .data = cvl_driver });
    const mkt_src = try cwd.readFileAlloc(io, "tests/fixtures/mask_tests.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(mkt_src);
    const mkt_driver = try cwd.readFileAlloc(io, "tests/fixtures/mask_tests_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(mkt_driver);
    try out.writeFile(io, .{ .sub_path = "mask_tests_driver.c", .data = mkt_driver });
    const npr_src = try cwd.readFileAlloc(io, "tests/fixtures/nan_pair.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(npr_src);
    const npr_driver = try cwd.readFileAlloc(io, "tests/fixtures/nan_pair_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(npr_driver);
    try out.writeFile(io, .{ .sub_path = "nan_pair_driver.c", .data = npr_driver });
    const lct_src = try cwd.readFileAlloc(io, "tests/fixtures/loop_costs.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(lct_src);
    const lct_driver = try cwd.readFileAlloc(io, "tests/fixtures/loop_costs_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(lct_driver);
    try out.writeFile(io, .{ .sub_path = "loop_costs_driver.c", .data = lct_driver });
    const lcn_src = try cwd.readFileAlloc(io, "tests/fixtures/lane_consts.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(lcn_src);
    const lcn_driver = try cwd.readFileAlloc(io, "tests/fixtures/lane_consts_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(lcn_driver);
    try out.writeFile(io, .{ .sub_path = "lane_consts_driver.c", .data = lcn_driver });
    const sab_src = try cwd.readFileAlloc(io, "tests/fixtures/struct_abi.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(sab_src);
    const sab_driver = try cwd.readFileAlloc(io, "tests/fixtures/struct_abi_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(sab_driver);
    try out.writeFile(io, .{ .sub_path = "struct_abi_driver.c", .data = sab_driver });
    const tls_src = try cwd.readFileAlloc(io, "tests/fixtures/thread_local.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(tls_src);
    const tls_driver = try cwd.readFileAlloc(io, "tests/fixtures/thread_local_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(tls_driver);
    try out.writeFile(io, .{ .sub_path = "thread_local_driver.c", .data = tls_driver });
    const gcr_src = try cwd.readFileAlloc(io, "tests/fixtures/gc_roots.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(gcr_src);
    const gcr_driver = try cwd.readFileAlloc(io, "tests/fixtures/gc_roots_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(gcr_driver);
    const gcmap_h = try cwd.readFileAlloc(io, "include/hadron_gcmap.h", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(gcmap_h);
    const gcr_whole = try std.mem.replaceOwned(u8, allocator, gcr_driver, "#include \"hadron_gcmap.h\"", gcmap_h);
    defer allocator.free(gcr_whole);
    if (gcr_whole.len == gcr_driver.len) return error.DriverIncludeMissing;
    try out.writeFile(io, .{ .sub_path = "gc_roots_driver.c", .data = gcr_whole });
    const ssl_src = try cwd.readFileAlloc(io, "tests/fixtures/stack_slots.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(ssl_src);
    const ssl_driver = try cwd.readFileAlloc(io, "tests/fixtures/stack_slots_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(ssl_driver);
    try out.writeFile(io, .{ .sub_path = "stack_slots_driver.c", .data = ssl_driver });
    const wsp_src = try cwd.readFileAlloc(io, "tests/fixtures/widen_spill.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(wsp_src);
    const wsp_driver = try cwd.readFileAlloc(io, "tests/fixtures/widen_spill_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(wsp_driver);
    try out.writeFile(io, .{ .sub_path = "widen_spill_driver.c", .data = wsp_driver });
    const adr_src = try cwd.readFileAlloc(io, "tests/fixtures/address_data.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(adr_src);
    const adr_driver = try cwd.readFileAlloc(io, "tests/fixtures/address_data_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(adr_driver);
    try out.writeFile(io, .{ .sub_path = "address_data_driver.c", .data = adr_driver });
    const tca_src = try cwd.readFileAlloc(io, "tests/fixtures/tail_call.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(tca_src);
    const tca_driver = try cwd.readFileAlloc(io, "tests/fixtures/tail_call_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(tca_driver);
    try out.writeFile(io, .{ .sub_path = "tail_call_driver.c", .data = tca_driver });
    const saw_src = try cwd.readFileAlloc(io, "tests/fixtures/struct_abi_wide.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(saw_src);
    const saw_driver = try cwd.readFileAlloc(io, "tests/fixtures/struct_abi_wide_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(saw_driver);
    try out.writeFile(io, .{ .sub_path = "struct_abi_wide_driver.c", .data = saw_driver });
    const mi_src = try cwd.readFileAlloc(io, "tests/fixtures/mixed_int.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(mi_src);
    const mi_driver = try cwd.readFileAlloc(io, "tests/fixtures/mixed_int_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(mi_driver);
    try out.writeFile(io, .{ .sub_path = "mixed_int_driver.c", .data = mi_driver });
    const wc_src = try cwd.readFileAlloc(io, "tests/fixtures/wide_carry.hir", allocator, .limited(limits.max_input_bytes));
    const lf_src = try cwd.readFileAlloc(io, "tests/fixtures/loop_forms.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(lf_src);
    const sc_src = try cwd.readFileAlloc(io, "tests/fixtures/sibling_calls.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(sc_src);
    const stn_src = try cwd.readFileAlloc(io, "tests/fixtures/stencil.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(stn_src);
    const nrw_src = try cwd.readFileAlloc(io, "tests/fixtures/narrow_const.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(nrw_src);
    const nrw_driver = try cwd.readFileAlloc(io, "tests/fixtures/narrow_const_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(nrw_driver);
    try out.writeFile(io, .{ .sub_path = "narrow_const_driver.c", .data = nrw_driver });
    const vs_src = try cwd.readFileAlloc(io, "tests/fixtures/vec_select.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(vs_src);
    const vs_driver = try cwd.readFileAlloc(io, "tests/fixtures/vec_select_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(vs_driver);
    try out.writeFile(io, .{ .sub_path = "vec_select_driver.c", .data = vs_driver });
    const kt_src = try cwd.readFileAlloc(io, "tests/fixtures/known_trip.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(kt_src);
    const kt_driver = try cwd.readFileAlloc(io, "tests/fixtures/known_trip_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(kt_driver);
    try out.writeFile(io, .{ .sub_path = "known_trip_driver.c", .data = kt_driver });
    const cr_src = try cwd.readFileAlloc(io, "tests/fixtures/cond_red.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(cr_src);
    const cr_driver = try cwd.readFileAlloc(io, "tests/fixtures/cond_red_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(cr_driver);
    try out.writeFile(io, .{ .sub_path = "cond_red_driver.c", .data = cr_driver });
    const id_src = try cwd.readFileAlloc(io, "tests/fixtures/int_dsp.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(id_src);
    const id_driver = try cwd.readFileAlloc(io, "tests/fixtures/int_dsp_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(id_driver);
    try out.writeFile(io, .{ .sub_path = "int_dsp_driver.c", .data = id_driver });
    const mw_src = try cwd.readFileAlloc(io, "tests/fixtures/mixed_width.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(mw_src);
    const mw_driver = try cwd.readFileAlloc(io, "tests/fixtures/mixed_width_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(mw_driver);
    try out.writeFile(io, .{ .sub_path = "mixed_width_driver.c", .data = mw_driver });
    const mt_src = try cwd.readFileAlloc(io, "tests/fixtures/mask_tree.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(mt_src);
    const mt_driver = try cwd.readFileAlloc(io, "tests/fixtures/mask_tree_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(mt_driver);
    try out.writeFile(io, .{ .sub_path = "mask_tree_driver.c", .data = mt_driver });
    const dvc_src = try cwd.readFileAlloc(io, "tests/fixtures/div_chain.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(dvc_src);
    const dvc_driver = try cwd.readFileAlloc(io, "tests/fixtures/div_chain_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(dvc_driver);
    try out.writeFile(io, .{ .sub_path = "div_chain_driver.c", .data = dvc_driver });
    const tl_src = try cwd.readFileAlloc(io, "tests/fixtures/tests_last.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(tl_src);
    const tl_driver = try cwd.readFileAlloc(io, "tests/fixtures/tests_last_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(tl_driver);
    try out.writeFile(io, .{ .sub_path = "tests_last_driver.c", .data = tl_driver });
    const cy_src = try cwd.readFileAlloc(io, "tests/fixtures/call_cycle.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(cy_src);
    const nm_src = try cwd.readFileAlloc(io, "tests/fixtures/nan_mode.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(nm_src);
    const cy_driver = try cwd.readFileAlloc(io, "tests/fixtures/call_cycle_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(cy_driver);
    try out.writeFile(io, .{ .sub_path = "call_cycle_driver.c", .data = cy_driver });
    const nm_driver = try cwd.readFileAlloc(io, "tests/fixtures/nan_mode_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(nm_driver);
    try out.writeFile(io, .{ .sub_path = "nan_mode_driver.c", .data = nm_driver });
    const ch_src = try cwd.readFileAlloc(io, "tests/fixtures/channels.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(ch_src);
    const ch_driver = try cwd.readFileAlloc(io, "tests/fixtures/channels_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(ch_driver);
    try out.writeFile(io, .{ .sub_path = "channels_driver.c", .data = ch_driver });
    const ls_src = try cwd.readFileAlloc(io, "tests/fixtures/lane_shifts.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(ls_src);
    const ls_driver = try cwd.readFileAlloc(io, "tests/fixtures/lane_shifts_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(ls_driver);
    try out.writeFile(io, .{ .sub_path = "lane_shifts_driver.c", .data = ls_driver });
    const cc_src = try cwd.readFileAlloc(io, "tests/fixtures/carry_chain.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(cc_src);
    const cc_driver = try cwd.readFileAlloc(io, "tests/fixtures/carry_chain_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(cc_driver);
    try out.writeFile(io, .{ .sub_path = "carry_chain_driver.c", .data = cc_driver });
    const cb_src = try cwd.readFileAlloc(io, "tests/fixtures/callback.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(cb_src);
    const cb_driver = try cwd.readFileAlloc(io, "tests/fixtures/callback_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(cb_driver);
    try out.writeFile(io, .{ .sub_path = "callback_driver.c", .data = cb_driver });
    const bs_src = try cwd.readFileAlloc(io, "tests/fixtures/branch_select.hir", allocator, .limited(limits.max_input_bytes));
    const bsh_src = try cwd.readFileAlloc(io, "tests/fixtures/branch_shape.hir", allocator, .limited(limits.max_input_bytes));
    const sar_src = try cwd.readFileAlloc(io, "tests/fixtures/select_arms.hir", allocator, .limited(limits.max_input_bytes));
    const lch_src = try cwd.readFileAlloc(io, "tests/fixtures/loop_chains.hir", allocator, .limited(limits.max_input_bytes));
    const nch_src = try cwd.readFileAlloc(io, "tests/fixtures/nan_chains.hir", allocator, .limited(limits.max_input_bytes));
    const ltm_src = try cwd.readFileAlloc(io, "tests/fixtures/live_temps.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(bs_src);
    defer allocator.free(bsh_src);
    defer allocator.free(sar_src);
    defer allocator.free(lch_src);
    defer allocator.free(nch_src);
    defer allocator.free(ltm_src);
    const er_src = try cwd.readFileAlloc(io, "tests/fixtures/early_return.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(er_src);
    defer allocator.free(wc_src);
    const wc_driver = try cwd.readFileAlloc(io, "tests/fixtures/wide_carry_driver.c", allocator, .limited(limits.max_input_bytes));
    const lf_driver = try cwd.readFileAlloc(io, "tests/fixtures/loop_forms_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(lf_driver);
    const sc_driver = try cwd.readFileAlloc(io, "tests/fixtures/sibling_calls_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(sc_driver);
    const stn_driver = try cwd.readFileAlloc(io, "tests/fixtures/stencil_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(stn_driver);
    const bs_driver = try cwd.readFileAlloc(io, "tests/fixtures/branch_select_driver.c", allocator, .limited(limits.max_input_bytes));
    const bsh_driver = try cwd.readFileAlloc(io, "tests/fixtures/branch_shape_driver.c", allocator, .limited(limits.max_input_bytes));
    const sar_driver = try cwd.readFileAlloc(io, "tests/fixtures/select_arms_driver.c", allocator, .limited(limits.max_input_bytes));
    const lch_driver = try cwd.readFileAlloc(io, "tests/fixtures/loop_chains_driver.c", allocator, .limited(limits.max_input_bytes));
    const nch_driver = try cwd.readFileAlloc(io, "tests/fixtures/nan_chains_driver.c", allocator, .limited(limits.max_input_bytes));
    const ltm_driver = try cwd.readFileAlloc(io, "tests/fixtures/live_temps_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(bs_driver);
    defer allocator.free(bsh_driver);
    defer allocator.free(sar_driver);
    defer allocator.free(lch_driver);
    defer allocator.free(nch_driver);
    defer allocator.free(ltm_driver);
    const er_driver = try cwd.readFileAlloc(io, "tests/fixtures/early_return_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(er_driver);
    defer allocator.free(wc_driver);
    try out.writeFile(io, .{ .sub_path = "wide_carry_driver.c", .data = wc_driver });
    try out.writeFile(io, .{ .sub_path = "loop_forms_driver.c", .data = lf_driver });
    try out.writeFile(io, .{ .sub_path = "sibling_calls_driver.c", .data = sc_driver });
    try out.writeFile(io, .{ .sub_path = "stencil_driver.c", .data = stn_driver });
    try out.writeFile(io, .{ .sub_path = "branch_select_driver.c", .data = bs_driver });
    try out.writeFile(io, .{ .sub_path = "branch_shape_driver.c", .data = bsh_driver });
    try out.writeFile(io, .{ .sub_path = "select_arms_driver.c", .data = sar_driver });
    try out.writeFile(io, .{ .sub_path = "loop_chains_driver.c", .data = lch_driver });
    try out.writeFile(io, .{ .sub_path = "nan_chains_driver.c", .data = nch_driver });
    try out.writeFile(io, .{ .sub_path = "live_temps_driver.c", .data = ltm_driver });
    try out.writeFile(io, .{ .sub_path = "early_return_driver.c", .data = er_driver });
    const rc_src = try cwd.readFileAlloc(io, "tests/fixtures/rotate_const.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(rc_src);
    const rc_driver = try cwd.readFileAlloc(io, "tests/fixtures/rotate_const_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(rc_driver);
    try out.writeFile(io, .{ .sub_path = "rotate_const_driver.c", .data = rc_driver });
    const vsh_src = try cwd.readFileAlloc(io, "tests/fixtures/vec_shift.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(vsh_src);
    const vsh_driver = try cwd.readFileAlloc(io, "tests/fixtures/vec_shift_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(vsh_driver);
    try out.writeFile(io, .{ .sub_path = "vec_shift_driver.c", .data = vsh_driver });
    const vsat_src = try cwd.readFileAlloc(io, "tests/fixtures/vec_sat.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(vsat_src);
    const vsat_driver = try cwd.readFileAlloc(io, "tests/fixtures/vec_sat_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(vsat_driver);
    try out.writeFile(io, .{ .sub_path = "vec_sat_driver.c", .data = vsat_driver });
    var op_srcs: [opcode_fixtures.len][]const u8 = undefined;
    inline for (opcode_fixtures, &op_srcs) |n, *src| {
        src.* = try cwd.readFileAlloc(io, "tests/fixtures/" ++ n ++ ".hir", init.arena.allocator(), .limited(limits.max_input_bytes));
        const drv = try cwd.readFileAlloc(io, "tests/fixtures/" ++ n ++ "_driver.c", init.arena.allocator(), .limited(limits.max_input_bytes));
        try out.writeFile(io, .{ .sub_path = n ++ "_driver.c", .data = drv });
    }
    const wsum_src = try cwd.readFileAlloc(io, "tests/fixtures/wide_sum.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(wsum_src);
    const wsum_driver = try cwd.readFileAlloc(io, "tests/fixtures/wide_sum_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(wsum_driver);
    try out.writeFile(io, .{ .sub_path = "wide_sum_driver.c", .data = wsum_driver });
    const aops_src = try cwd.readFileAlloc(io, "tests/fixtures/atomics_ops.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(aops_src);
    const aops_driver = try cwd.readFileAlloc(io, "tests/fixtures/atomics_ops_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(aops_driver);
    try out.writeFile(io, .{ .sub_path = "atomics_ops_driver.c", .data = aops_driver });
    const vperm_src = try cwd.readFileAlloc(io, "tests/fixtures/vec_perm.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(vperm_src);
    const vperm_driver = try cwd.readFileAlloc(io, "tests/fixtures/vec_perm_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(vperm_driver);
    try out.writeFile(io, .{ .sub_path = "vec_perm_driver.c", .data = vperm_driver });
    const ic_src = try cwd.readFileAlloc(io, "tests/fixtures/if_conv.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(ic_src);
    const ic_driver = try cwd.readFileAlloc(io, "tests/fixtures/if_conv_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(ic_driver);
    try out.writeFile(io, .{ .sub_path = "if_conv_driver.c", .data = ic_driver });
    const ivd_src = try cwd.readFileAlloc(io, "tests/fixtures/iv_data.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(ivd_src);
    const ivd_driver = try cwd.readFileAlloc(io, "tests/fixtures/iv_data_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(ivd_driver);
    try out.writeFile(io, .{ .sub_path = "iv_data_driver.c", .data = ivd_driver });
    const nabi_src = try cwd.readFileAlloc(io, "tests/fixtures/narrow_abi.hir", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(nabi_src);
    const nabi_driver = try cwd.readFileAlloc(io, "tests/fixtures/narrow_abi_driver.c", allocator, .limited(limits.max_input_bytes));
    defer allocator.free(nabi_driver);
    try out.writeFile(io, .{ .sub_path = "narrow_abi_driver.c", .data = nabi_driver });
    // P6.0b sealed held-out set and P6.0d coverage set, results and output bytes checked only.
    const ho_src = try writeSuiteDriver(allocator, io, out, "heldout");
    defer allocator.free(ho_src);
    const cov_src = try writeSuiteDriver(allocator, io, out, "coverage");
    defer allocator.free(cov_src);
    const day_src = try writeSuiteDriver(allocator, io, out, "everyday");
    defer allocator.free(day_src);
    const field_src = try writeSuiteDriver(allocator, io, out, "field");
    defer allocator.free(field_src);
    const fcheck_src = try writeSuiteDriver(allocator, io, out, "fieldcheck");
    defer allocator.free(fcheck_src);
    const blind_src = try writeSuiteDriver(allocator, io, out, "blind");
    defer allocator.free(blind_src);

    const Target = hadron.target.descriptor.Target;
    const targets = [_]Target{ Target.x86_64_linux, Target.x86_64_windows, Target.aarch64_linux, Target.aarch64_macos };
    const levels = [_]hadron.opt.pipeline.OptLevel{ .o0, .o1, .o2, .o3, .os, .oz };

    // Expectations depend only on the target data layout, identical across these 64-bit targets.
    const vec_driver = try hadron.codegen.xcheck.vectorFixtureDriverC(allocator, Target.x86_64_linux);
    defer allocator.free(vec_driver);
    try out.writeFile(io, .{ .sub_path = "vec_driver.c", .data = vec_driver });

    const FuzzVariant = struct { name: []const u8, opts: hadron.codegen.fuzz_gen.Options };
    const fuzz_variants = [_]FuzzVariant{
        .{ .name = "fuzz", .opts = .{ .seed = fuzz_seed, .rounding = true } },
        .{ .name = "fuzz_x86", .opts = .{ .seed = fuzz_seed, .rounding = true } },
        .{ .name = "fuzz_x86_sse2", .opts = .{ .seed = fuzz_seed, .rounding = false } },
    };
    var fuzz_srcs: [fuzz_variants.len][]u8 = undefined;
    for (fuzz_variants, &fuzz_srcs) |fv, *fs| {
        fs.* = try hadron.codegen.fuzz_gen.generateModule(allocator, fv.opts);
        const hir_name = try std.fmt.allocPrint(allocator, "{s}.hir", .{fv.name});
        defer allocator.free(hir_name);
        try out.writeFile(io, .{ .sub_path = hir_name, .data = fs.* });
        const drv = try hadron.codegen.fuzz_gen.driverC(allocator, fs.*, fv.opts, Target.x86_64_linux);
        defer allocator.free(drv);
        try out.writeFile(io, .{ .sub_path = driverFor(fv.name), .data = drv });
    }
    defer for (fuzz_srcs) |fs| allocator.free(fs);
    std.debug.print("xcheck: fuzz seed 0x{x}\n", .{fuzz_seed});

    var manifest: std.ArrayList(u8) = .empty;
    defer manifest.deinit(allocator);
    var count: usize = 0;
    var bundle_base: usize = 0;
    var expected_rejections: usize = 0;
    var failures: usize = 0;
    for (targets) |tgt| {
        const cpus: []const Cpu = if (tgt.arch == .x86_64)
            &.{ .{ .name = "baseline", .cpu = null }, .{ .name = "v2", .cpu = "x86-64-v2" }, .{ .name = "v3", .cpu = "x86-64-v3" } }
        else
            &.{.{ .name = "baseline", .cpu = null }};
        const ext: []const u8 = if (tgt.object_format == .coff) "obj" else "o";
        for (cpus) |c| {
            const feats = try hadron.target.features.parseCpuAndFeatures(tgt, c.cpu, null);
            for (levels) |lvl| {
                const Fixture = struct { name: []const u8, src: []const u8, arch: ?hadron.target.descriptor.Arch = null };
                const all = [_]Fixture{
                    .{ .name = "vec", .src = hadron.opt.vectorize.fixture_src },
                    .{ .name = "nan_canon", .src = nan_src },
                    .{ .name = "atomics_litmus", .src = atomics_src },
                    .{ .name = "conv_edge", .src = conv_src },
                    .{ .name = "int_edge", .src = int_src },
                    // M05P/P3.2 immediate operands and folded addressing modes.
                    .{ .name = "addr_imm", .src = addr_src },
                    // M05P/P3.1 compare/branch and compare/select fusion.
                    .{ .name = "cmp_branch", .src = cmpbr_src },
                    // M05P/P4.2 integer and fmin/fmax min/max reductions (vectorized at O2/O3).
                    .{ .name = "minmax_red", .src = mmr_src },
                    .{ .name = "shift_imm", .src = shi_src },
                    // M05P/P6.R1 constant rotates and products by constants.
                    .{ .name = "rot_mul_imm", .src = rmi_src },
                    // M05P/P6.R2 shared NaN tests; 256-bit values (ymm with AVX2, halves without).
                    .{ .name = "nan_cold", .src = nc_src },
                    .{ .name = "nan_cold_wide", .src = ncw_src, .arch = .x86_64 },
                    // M05P/P6.R3 tail recursion to loops, and the calls that must stay.
                    .{ .name = "tail_rec", .src = tr_src },
                    // M05P/P6.R4 loop tests at the bottom.
                    .{ .name = "loop_rot", .src = lr_src },
                    // M05P/P6.R6 divisions without checks, paired and narrowed.
                    .{ .name = "div_facts", .src = df_src },
                    // M05P/P6.R10 divisions by constants as multiplications and shifts.
                    .{ .name = "div_const", .src = dc_src },
                    // M05P/P6.R11 shift amounts in range, matrix rows, short loops.
                    .{ .name = "short_loops", .src = sl_src },
                    .{ .name = "fcmp_use", .src = fu_src },
                    .{ .name = "count_cmp", .src = cn_src },
                    .{ .name = "index_fold", .src = ix_src },
                    .{ .name = "long_fp", .src = lfp_src },
                    .{ .name = "counter_branch", .src = cbr_src },
                    .{ .name = "convert_loop", .src = cvl_src },
                    .{ .name = "mask_tests", .src = mkt_src },
                    .{ .name = "nan_pair", .src = npr_src },
                    .{ .name = "loop_costs", .src = lct_src },
                    .{ .name = "lane_consts", .src = lcn_src },
                    // M06/R01 structs by value: C calls HIR, HIR calls C (gen/structabi.py of the dev kit).
                    .{ .name = "struct_abi", .src = sab_src },
                    // M06/R01 `tailcall` to C and in loops a million deep (gen/tailabi.py of the dev kit).
                    .{ .name = "tail_call", .src = tca_src },
                    // M06/R02 thread-local variables in 9 threads (gen/tlsabi.py of the dev kit).
                    .{ .name = "thread_local", .src = tls_src },
                    // M06/R02 `roots` under a moving collector, reference counts (gen/gcroots.py of the dev kit).
                    .{ .name = "gc_roots", .src = gcr_src },
                    // M06/N01 variables in stack slots (gen/slots.py of the dev kit).
                    .{ .name = "stack_slots", .src = ssl_src },
                    // 32-bit values widened and spilled (gen/widen.py of the dev kit).
                    .{ .name = "widen_spill", .src = wsp_src },
                    // M06/N03 addresses with an offset in data, function addresses as numbers.
                    .{ .name = "address_data", .src = adr_src },
                    // P6.R11 integer loops with values of different widths, interleaved channels.
                    .{ .name = "mixed_int", .src = mi_src },
                    // P6.R11 double-width values, stored values read back by the next trip, stack arrays.
                    .{ .name = "wide_carry", .src = wc_src },
                    .{ .name = "loop_forms", .src = lf_src },
                    .{ .name = "sibling_calls", .src = sc_src },
                    .{ .name = "stencil", .src = stn_src },
                    .{ .name = "narrow_const", .src = nrw_src },
                    .{ .name = "vec_select", .src = vs_src },
                    .{ .name = "known_trip", .src = kt_src },
                    // P6.Y2 sample-processing loops: differences, dot products, clamps, narrowing, sums.
                    .{ .name = "int_dsp", .src = id_src },
                    // P6.Y3 counted conditions, conditional reductions, sums in program order.
                    .{ .name = "cond_red", .src = cr_src },
                    .{ .name = "mixed_width", .src = mw_src },
                    .{ .name = "mask_tree", .src = mt_src },
                    .{ .name = "div_chain", .src = dvc_src },
                    .{ .name = "tests_last", .src = tl_src },
                    .{ .name = "call_cycle", .src = cy_src },
                    .{ .name = "nan_mode", .src = nm_src },
                    // P6.R13 calls through known function pointers.
                    .{ .name = "callback", .src = cb_src },
                    .{ .name = "carry_chain", .src = cc_src },
                    .{ .name = "channels", .src = ch_src },
                    .{ .name = "lane_shifts", .src = ls_src },
                    .{ .name = "branch_select", .src = bs_src },
                    .{ .name = "branch_shape", .src = bsh_src },
                    .{ .name = "select_arms", .src = sar_src },
                    .{ .name = "loop_chains", .src = lch_src },
                    .{ .name = "nan_chains", .src = nch_src },
                    .{ .name = "live_temps", .src = ltm_src },
                    .{ .name = "early_return", .src = er_src },
                    // P6.R1a rotates by a constant.
                    .{ .name = "rotate_const", .src = rc_src },
                    // M05P/P4.4 loop-vectorized constant shifts (SSE2 / AVX2 / NEON immediates).
                    .{ .name = "vec_shift", .src = vsh_src },
                    // P6.R9 vector saturation, permutes, constant products; copysign; atomic values.
                    .{ .name = "vec_sat", .src = vsat_src },
                    .{ .name = "wide_sum", .src = wsum_src },
                    // P6.T1 the opcodes no other fixture executes.
                    .{ .name = "op_scalar", .src = op_srcs[0] },
                    .{ .name = "op_round", .src = op_srcs[1] },
                    .{ .name = "op_vec", .src = op_srcs[2] },
                    .{ .name = "op_vec256", .src = op_srcs[3], .arch = .x86_64 },
                    .{ .name = "op_a64", .src = op_srcs[4], .arch = .aarch64 },
                    // P6.R5 loops with f32<->f64 conversions.
                    .{ .name = "mixed_fp", .src = op_srcs[5] },
                    .{ .name = "atomics_ops", .src = aops_src },
                    .{ .name = "vec_perm", .src = vperm_src },
                    .{ .name = "if_conv", .src = ic_src },
                    .{ .name = "iv_data", .src = ivd_src },
                    .{ .name = "narrow_abi", .src = nabi_src },
                    .{ .name = "int128_mulshift", .src = i128_src },
                    .{ .name = "fuzz", .src = fuzz_srcs[0], .arch = .aarch64 },
                    .{ .name = "fuzz_x86", .src = fuzz_srcs[1], .arch = .x86_64 },
                    .{ .name = "fuzz_x86_sse2", .src = fuzz_srcs[2], .arch = .x86_64 },
                    // i128 pairs, f16/bf16 patterns and 256-bit vectors (SSE2 halves / AVX2 ymm).
                    .{ .name = "wide_ops", .src = wide_src, .arch = .x86_64 },
                    .{ .name = "heldout", .src = ho_src },
                    .{ .name = "coverage", .src = cov_src },
                    // P6.T3 whole programs.
                    .{ .name = "everyday", .src = day_src },
                    // P6.M1 field programs, tuning and checking half.
                    .{ .name = "field", .src = field_src },
                    .{ .name = "fieldcheck", .src = fcheck_src },
                    .{ .name = "blind", .src = blind_src },
                    // AVX2 only: the last two.
                    .{ .name = "struct_abi_wide", .src = saw_src },
                    .{ .name = "avx2_vec", .src = avx2_src },
                };
                // 256-bit HIR vectors are emitted only where the CPU profile enables AVX2.
                const with_avx2 = tgt.arch == .x86_64 and c.cpu != null and std.mem.eql(u8, c.cpu.?, "x86-64-v3");
                var bundles: std.ArrayList(std.StringHashMapUnmanaged(void)) = .empty;
                defer {
                    for (bundles.items) |*names| {
                        var it = names.keyIterator();
                        while (it.next()) |k| allocator.free(k.*);
                        names.deinit(allocator);
                    }
                    bundles.deinit(allocator);
                }
                const fixtures: []const Fixture = if (with_avx2) &all else all[0 .. all.len - 2];
                for (fixtures) |fx| {
                    if (fx.arch) |a| if (a != tgt.arch) continue;
                    var ctx = hadron.context.Context.init(allocator, limits);
                    defer ctx.deinit() catch {};
                    var diags = hadron.diag.DiagnosticBag.init(allocator, 32);
                    defer diags.deinit();
                    var mod = try hadron.hir.parser.parse(&ctx, fx.src, &diags);
                    defer mod.deinit();
                    try hadron.hir.verifier.verify(&mod, &diags, .{});
                    const expected = expectedFor(fx.name, tgt.arch, c.name);
                    const compiled = compile(allocator, tgt, feats, &mod, lvl);
                    if (expected) |e| {
                        if (compiled) |obj| {
                            allocator.free(obj);
                            std.debug.print("FAIL {s} {s} {s} {s}: expected {s} ({s}) but it compiled\n", .{ fx.name, tgt.canonical_triple, c.name, lvl.label(), @errorName(e.err), e.reason });
                            failures += 1;
                        } else |err| if (err == e.err) {
                            std.debug.print("expected-unsupported {s} {s} {s} {s}: {s} ({s})\n", .{ fx.name, tgt.canonical_triple, c.name, lvl.label(), @errorName(err), e.reason });
                            expected_rejections += 1;
                        } else {
                            std.debug.print("FAIL {s} {s} {s} {s}: expected {s}, got {s}\n", .{ fx.name, tgt.canonical_triple, c.name, lvl.label(), @errorName(e.err), @errorName(err) });
                            failures += 1;
                        }
                        continue;
                    }
                    const obj = compiled catch |err| {
                        std.debug.print("FAIL {s} {s} {s} {s}: {s}\n", .{ fx.name, tgt.canonical_triple, c.name, lvl.label(), @errorName(err) });
                        failures += 1;
                        continue;
                    };
                    defer allocator.free(obj);
                    const bundle = bundle_base + try joinBundle(allocator, &bundles, &mod);
                    const name = try std.fmt.allocPrint(allocator, "{s}-{s}-{s}-{s}.{s}", .{ fx.name, tgt.canonical_triple, c.name, lvl.label(), ext });
                    defer allocator.free(name);
                    try out.writeFile(io, .{ .sub_path = name, .data = obj });
                    try manifest.print(allocator, "{s}\t{s}\t{s}\t{s}\t{d}\n", .{ name, driverFor(fx.name), tgt.canonical_triple, c.name, bundle });
                    count += 1;
                }
                bundle_base += bundles.items.len;
            }
        }
    }
    try out.writeFile(io, .{ .sub_path = "manifest.tsv", .data = manifest.items });
    std.debug.print("xcheck: x86-64 functions via MIR regalloc={d} via stack-slot fallback={d}; spill stores={d} reloads={d}; compiled again with rbx reserved={d}\n", .{ x86_stats.mir_functions, x86_stats.stack_functions, x86_stats.spill_stores, x86_stats.spill_reloads, x86_stats.scratch_retries });
    std.debug.print("xcheck: wrote {d} objects + drivers to {s}; {d} expected rejections; {d} failures\n", .{ count, out_path, expected_rejections, failures });
    if (failures != 0) std.process.exit(1);
}

/// Writes `<suite>_driver.c`, one self-contained check-only driver: the runtime-suite harness with the
/// cases file inlined, then the C references. Returns the suite's HIR source.
fn writeSuiteDriver(allocator: std.mem.Allocator, io: std.Io, out: std.Io.Dir, comptime suite: []const u8) ![]u8 {
    const cwd = std.Io.Dir.cwd();
    const max: std.Io.Limit = .limited((hadron.limits.ResourceLimits{}).max_input_bytes);
    const harness = try cwd.readFileAlloc(io, "benchmarks/runtime_suite_driver.c", allocator, max);
    defer allocator.free(harness);
    const cases = try cwd.readFileAlloc(io, "benchmarks/" ++ suite ++ "/cases.h", allocator, max);
    defer allocator.free(cases);
    const ref = try cwd.readFileAlloc(io, "benchmarks/" ++ suite ++ "/ref.c", allocator, max);
    defer allocator.free(ref);
    const inlined = try std.mem.replaceOwned(u8, allocator, harness, "#include \"cases.h\"", cases);
    defer allocator.free(inlined);
    if (inlined.len == harness.len) return error.SuiteDriverIncludeMissing;
    const drv = try std.mem.concat(allocator, u8, &.{ "#define HB_CHECK_ONLY 1\n", inlined, "\n#undef C\n#undef DECL\n#undef N\n#undef OP\n", ref });
    defer allocator.free(drv);
    try out.writeFile(io, .{ .sub_path = suite ++ "_driver.c", .data = drv });
    return cwd.readFileAlloc(io, "benchmarks/" ++ suite ++ "/suite.hir", allocator, max);
}

/// Puts the module's definitions into the first bundle that has none of their names; returns its index.
fn joinBundle(allocator: std.mem.Allocator, bundles: *std.ArrayList(std.StringHashMapUnmanaged(void)), mod: *const hadron.hir.module.Module) !usize {
    var names: std.ArrayList([]const u8) = .empty;
    defer names.deinit(allocator);
    for (mod.functions.items) |f| {
        if (!f.is_declaration) try names.append(allocator, mod.symbols.resolve(f.name) orelse return error.InvalidSymbol);
    }
    for (mod.globals.items) |g| {
        if (!g.is_extern) try names.append(allocator, mod.symbols.resolve(g.name) orelse return error.InvalidSymbol);
    }
    const index = for (bundles.items, 0..) |*used, i| {
        for (names.items) |n| {
            if (used.contains(n)) break;
        } else break i;
    } else blk: {
        try bundles.append(allocator, .empty);
        break :blk bundles.items.len - 1;
    };
    for (names.items) |n| {
        const key = try allocator.dupe(u8, n);
        errdefer allocator.free(key);
        try bundles.items[index].putNoClobber(allocator, key, {});
    }
    return index;
}

/// x86-64 backend coverage across every compiled x86-64 object (H04 evidence).
var x86_stats: hadron.codegen.aot.X86MirStats = .{};
var x86_stack_backend = false;

fn compile(
    allocator: std.mem.Allocator,
    tgt: hadron.target.descriptor.Target,
    feats: hadron.target.features.TargetFeatures,
    mod: *hadron.hir.module.Module,
    lvl: hadron.opt.pipeline.OptLevel,
) ![]u8 {
    _ = try hadron.opt.pipeline.runWithFeatures(allocator, mod, tgt, feats, lvl, null);
    const stats: ?*hadron.codegen.aot.X86MirStats = if (tgt.arch == .x86_64) &x86_stats else null;
    return hadron.codegen.aot.compileModuleToObjectWithOptions(allocator, tgt, feats, mod, .{ .opt_level = @backingInt(lvl), .x86_stats = stats, .x86_stack_backend = x86_stack_backend });
}
