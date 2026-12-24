//! M05P/P6.0b kernel sets shared by `bench-runtime` and `bench-reference`: the tuned `dev` runtime
//! suite, the sealed `heldout` set, the `coverage` set (P6.0d) and the `everyday` programs (P6.T3). Each set is a HIR module, its C reference and the driver's
//! cases file (declarations, deterministic inputs, case table) that `runtime_suite_driver.c`
//! includes as `cases.h`.

const std = @import("std");

/// A kernel set: HIR module, C reference, and the driver's cases file (declarations, inputs, case
/// table). `dev` is tuned against; `heldout` (P6.0b) is sealed: measured only at checkpoints, its
/// files pinned by `heldout_sha256` (see the seal test below). `coverage` times operations and small
/// applications the other two lack; it is reported separately, so adding kernels to it never moves
/// the dev geomean, and it is open for tuning. `everyday` (P6.T3): whole small programs of several
/// functions, reported separately and open for tuning too.
pub const Suite = struct {
    name: []const u8,
    hir: []const u8,
    ref_c: []const u8,
    cases_h: []const u8,
    /// Version: bump when cases or the measurement harness change (comparisons are refused across
    /// versions). dev 2 (P6.0b): data layout pinned in one object, kernel objects linked first.
    /// heldout 2: + `mul128`, `bigmul` (native i128 mul/shifts). heldout 3 (P6.0d): the driver gives
    /// the 14 kernels that change their own input a fresh one before every timed call; the files are
    /// unchanged. No dev kernel does that, so dev stays at 2.
    version: u32,
    groups: []const []const u8,
};

pub const suites = [_]Suite{
    .{ .name = "dev", .hir = @embedFile("runtime_suite.hir"), .ref_c = @embedFile("runtime_suite_ref.c"), .cases_h = @embedFile("runtime_suite_cases.h"), .version = 2, .groups = &.{ "scalar", "branch", "call", "memory", "loop", "fp_simd", "app" } },
    .{ .name = "heldout", .hir = @embedFile("heldout/suite.hir"), .ref_c = @embedFile("heldout/ref.c"), .cases_h = @embedFile("heldout/cases.h"), .version = 3, .groups = &.{ "hash", "parse", "dispatch", "sort", "struct", "fp", "simd_int", "multiword", "sparse", "call", "narrow" } },
    .{ .name = "coverage", .hir = @embedFile("coverage/suite.hir"), .ref_c = @embedFile("coverage/ref.c"), .cases_h = @embedFile("coverage/cases.h"), .version = 1, .groups = &.{ "checked", "convert", "simd", "atomic", "memop", "pressure", "app" } },
    .{ .name = "everyday", .hir = @embedFile("everyday/suite.hir"), .ref_c = @embedFile("everyday/ref.c"), .cases_h = @embedFile("everyday/cases.h"), .version = 1, .groups = &.{ "text", "data", "number", "picture" } },
};
pub const max_groups = 16;

pub fn find(name: []const u8) ?*const Suite {
    for (&suites) |*s| if (std.mem.eql(u8, s.name, name)) return s;
    return null;
}

/// SHA-256 (hex) of every held-out file, frozen at sealing (ROADMAP P6.0b). The seal test in
/// `reference_export.zig` fails when any file changes without a deliberate manifest update.
pub const heldout_files = [_][]const u8{ "heldout/suite.hir", "heldout/ref.c", "heldout/cases.h" };
/// SHA-256 of `heldout_files` at the current held-out `version`, in the same order (also recorded
/// in ROADMAP P6.0b). Changing a held-out file is a deliberate act: bump the suite version, update
/// this manifest and the ROADMAP record, and discard held-out baselines.
pub const heldout_sha256 = [_][]const u8{
    "f744efea00f786ad00085334a397c10d0af8aaad94cd2a33a827c4c88e096c0f",
    "804ca35c39e4d11a2eefbada92b7ace7bcbd3c41b0285d79e2130257c54e2e23",
    "c3d2a2b19e7ad18c421eddc9c94ddf6bd0a76508d5796ab9eb00bf31ea94ff46",
};
