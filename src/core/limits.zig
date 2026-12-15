const std = @import("std");

pub const LimitError = error{ResourceLimitExceeded};

/// Configurable per-context safety budgets for parsing, IR growth, diagnostics, and execution.
pub const ResourceLimits = struct {
    max_input_bytes: u64 = 16 * 1024 * 1024,
    max_nesting_depth: u32 = 128,
    max_types: u32 = 65_536,
    max_symbols: u32 = 65_536,
    max_functions: u32 = 65_536,
    max_blocks_per_func: u32 = 65_536,
    max_insts_per_func: u32 = 1_048_576,
    max_values_per_func: u32 = 1_048_576,
    max_vector_lanes: u32 = 1024,
    max_aggregate_fields: u32 = 4096,
    max_diagnostics: u32 = 256,
    max_interp_steps: u64 = 10_000_000,

    pub fn checkCount(current: usize, limit: u32) LimitError!void {
        if (current >= @as(usize, limit)) return error.ResourceLimitExceeded;
    }

    pub fn checkCountU64(current: u64, limit: u64) LimitError!void {
        if (current >= limit) return error.ResourceLimitExceeded;
    }

    pub fn checkedAddU64(a: u64, b: u64, limit: u64) LimitError!u64 {
        const sum = std.math.add(u64, a, b) catch return error.ResourceLimitExceeded;
        if (sum > limit) return error.ResourceLimitExceeded;
        return sum;
    }
};

test "resource limit checks and checked arithmetic" {
    try ResourceLimits.checkCount(0, 1);
    try ResourceLimits.checkCount(3, 4);
    try std.testing.expectError(error.ResourceLimitExceeded, ResourceLimits.checkCount(4, 4));
    try std.testing.expectError(error.ResourceLimitExceeded, ResourceLimits.checkCount(5, 4));
    try std.testing.expectError(error.ResourceLimitExceeded, ResourceLimits.checkCount(0, 0));

    try ResourceLimits.checkCountU64(9, 10);
    try std.testing.expectError(error.ResourceLimitExceeded, ResourceLimits.checkCountU64(10, 10));

    try std.testing.expectEqual(@as(u64, 10), try ResourceLimits.checkedAddU64(4, 6, 10));
    try std.testing.expectError(error.ResourceLimitExceeded, ResourceLimits.checkedAddU64(5, 6, 10));
    try std.testing.expectError(
        error.ResourceLimitExceeded,
        ResourceLimits.checkedAddU64(std.math.maxInt(u64), 1, std.math.maxInt(u64)),
    );
}
