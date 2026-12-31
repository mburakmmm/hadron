const std = @import("std");

pub const LimitError = error{ResourceLimitExceeded};

/// The name of a limit, for the diagnostic of what exceeds it. The structure that refuses to grow
/// keeps it in `limit_hit`.
pub const Limit = std.meta.FieldEnum(ResourceLimits);

/// Configurable per-context safety budgets for parsing, IR growth, diagnostics, and execution.
pub const ResourceLimits = struct {
    max_input_bytes: u64 = 16 * 1024 * 1024,
    max_nesting_depth: u32 = 128,
    max_types: u32 = 65_536,
    /// Every distinct name of a value, block, function or global is one. Longer than a text of
    /// `max_input_bytes` needs: that limit bounds the memory.
    max_symbols: u32 = 4_194_304,
    max_functions: u32 = 65_536,
    max_blocks_per_func: u32 = 65_536,
    max_insts_per_func: u32 = 1_048_576,
    max_values_per_func: u32 = 1_048_576,
    max_vector_lanes: u32 = 1024,
    max_aggregate_fields: u32 = 4096,
    max_diagnostics: u32 = 256,
    max_interp_steps: u64 = 10_000_000,

    /// Parsing and verification recurse this deep: more would endanger the stack.
    pub const nesting_ceiling: u32 = 1024;

    pub fn get(self: ResourceLimits, limit: Limit) u64 {
        return switch (limit) {
            inline else => |l| @field(self, @tagName(l)),
        };
    }

    /// False if the value is 0 or too large for the limit.
    pub fn set(self: *ResourceLimits, limit: Limit, value: u64) bool {
        if (value == 0 or (limit == .max_nesting_depth and value > nesting_ceiling)) return false;
        switch (limit) {
            inline else => |l| {
                const T = @FieldType(ResourceLimits, @tagName(l));
                @field(self, @tagName(l)) = std.math.cast(T, value) orelse return false;
            },
        }
        return true;
    }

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
