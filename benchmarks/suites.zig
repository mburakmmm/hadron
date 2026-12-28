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

/// P6.M1: 48 programs, six per group, split three and three by a hash of the name before the first
/// measurement. Both are open for tuning: `fieldcheck`, which showed whether an improvement carries
/// over to programs nobody looked at, since P6.Y (2026-12-28). `blind`, written before it was opened,
/// has that task now: only its geometric means are read.
const field_groups = [_][]const u8{ "fp", "hash", "parse", "dispatch", "struct", "multiword", "call", "narrow" };

pub const suites = [_]Suite{
    .{ .name = "dev", .hir = @embedFile("runtime_suite.hir"), .ref_c = @embedFile("runtime_suite_ref.c"), .cases_h = @embedFile("runtime_suite_cases.h"), .version = 2, .groups = &.{ "scalar", "branch", "call", "memory", "loop", "fp_simd", "app" } },
    .{ .name = "heldout", .hir = @embedFile("heldout/suite.hir"), .ref_c = @embedFile("heldout/ref.c"), .cases_h = @embedFile("heldout/cases.h"), .version = 3, .groups = &.{ "hash", "parse", "dispatch", "sort", "struct", "fp", "simd_int", "multiword", "sparse", "call", "narrow" } },
    .{ .name = "coverage", .hir = @embedFile("coverage/suite.hir"), .ref_c = @embedFile("coverage/ref.c"), .cases_h = @embedFile("coverage/cases.h"), .version = 1, .groups = &.{ "checked", "convert", "simd", "atomic", "memop", "pressure", "app" } },
    .{ .name = "everyday", .hir = @embedFile("everyday/suite.hir"), .ref_c = @embedFile("everyday/ref.c"), .cases_h = @embedFile("everyday/cases.h"), .version = 1, .groups = &.{ "text", "data", "number", "picture" } },
    .{ .name = "field", .hir = @embedFile("field/suite.hir"), .ref_c = @embedFile("field/ref.c"), .cases_h = @embedFile("field/cases.h"), .version = 1, .groups = &field_groups },
    .{ .name = "fieldcheck", .hir = @embedFile("fieldcheck/suite.hir"), .ref_c = @embedFile("fieldcheck/ref.c"), .cases_h = @embedFile("fieldcheck/cases.h"), .version = 1, .groups = &field_groups },
    .{ .name = "blind", .hir = @embedFile("blind/suite.hir"), .ref_c = @embedFile("blind/ref.c"), .cases_h = @embedFile("blind/cases.h"), .version = 1, .groups = &field_groups },
    // Ordinary programs written after `field` was tuned, to find causes that are not its own (P6.R16c). Open for tuning.
    .{ .name = "wild", .hir = @embedFile("wild/suite.hir"), .ref_c = @embedFile("wild/ref.c"), .cases_h = @embedFile("wild/cases.h"), .version = 1, .groups = &.{ "fp", "hash", "parse", "dispatch", "struct", "table", "call", "narrow", "multiword" } },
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

/// Sorts `xs` and returns its median.
pub fn medianF(xs: []f64) f64 {
    std.mem.sort(f64, xs, {}, std.sort.asc(f64));
    const n = xs.len;
    return if (n % 2 == 1) xs[n / 2] else (xs[n / 2 - 1] + xs[n / 2]) / 2;
}

/// P6.M2: figures that a few very fast kernels cannot lift, next to the plain geometric mean.
pub const Robust = struct {
    /// Geometric mean with every ratio capped at `cap`.
    capped: f64,
    median: f64,
    /// Share of the kernels below `floor`.
    below: f64,

    const cap = 1.25;
    const floor = 0.80;

    /// Sorts `ratios`; at least one.
    pub fn of(ratios: []f64) Robust {
        var log_sum: f64 = 0;
        var slow: f64 = 0;
        for (ratios) |r| {
            log_sum += @log(@min(r, cap));
            if (r < floor) slow += 1;
        }
        const n: f64 = @floatFromInt(ratios.len);
        return .{ .capped = @exp(log_sum / n), .median = medianF(ratios), .below = slow / n };
    }
};

test "P6.M2 one very fast kernel lifts the geometric mean but not the robust figures" {
    var xs = [_]f64{ 0.5, 16.0, 1.0, 0.8 };
    const r = Robust.of(&xs);
    try std.testing.expectApproxEqAbs(@as(f64, @exp(@log(0.5 * 1.25 * 1.0 * 0.8) / 4.0)), r.capped, 1e-12);
    try std.testing.expectApproxEqAbs(@as(f64, 0.9), r.median, 1e-12);
    try std.testing.expectApproxEqAbs(@as(f64, 0.25), r.below, 1e-12);
}
