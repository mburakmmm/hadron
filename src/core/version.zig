const std = @import("std");

/// Semantic version of the Hadron compiler package.
pub const compiler_version: [:0]const u8 = "0.6.0-dev.1";

/// Textual HIR format version supported by this build.
pub const hir_format_version: [:0]const u8 = "0.1";

/// Public C ABI major and minor version numbers.
pub const abi_major: u16 = 0;
pub const abi_minor: u16 = 6;

/// Packs the C ABI major version into the upper 16 bits and minor into the lower 16 bits.
pub fn packAbiVersion() u32 {
    return (@as(u32, abi_major) << 16) | @as(u32, abi_minor);
}

/// Fixed-width public status codes shared across core, CLI, and C ABI boundaries.
pub const Status = enum(i32) {
    ok = 0,
    invalid_argument = -1,
    invalid_input = -2,
    verification_failed = -3,
    unsupported = -4,
    out_of_memory = -5,
    resource_limit = -6,
    busy = -7,
    stale_handle = -8,
    io_error = -9,
    internal_error = -10,

    /// Returns the stable NUL-terminated status name for diagnostics and FFI.
    pub fn name(self: Status) [:0]const u8 {
        return switch (self) {
            .ok => "ok",
            .invalid_argument => "invalid_argument",
            .invalid_input => "invalid_input",
            .verification_failed => "verification_failed",
            .unsupported => "unsupported",
            .out_of_memory => "out_of_memory",
            .resource_limit => "resource_limit",
            .busy => "busy",
            .stale_handle => "stale_handle",
            .io_error => "io_error",
            .internal_error => "internal_error",
        };
    }

    /// Converts an arbitrary integer status code into a known `Status`, or `null` if unknown.
    pub fn fromInt(code: i32) ?Status {
        return switch (code) {
            0 => .ok,
            -1 => .invalid_argument,
            -2 => .invalid_input,
            -3 => .verification_failed,
            -4 => .unsupported,
            -5 => .out_of_memory,
            -6 => .resource_limit,
            -7 => .busy,
            -8 => .stale_handle,
            -9 => .io_error,
            -10 => .internal_error,
            else => null,
        };
    }
};

test "abi version packing" {
    const packed_ver = packAbiVersion();
    try std.testing.expectEqual(@as(u16, 0), @as(u16, @truncate(packed_ver >> 16)));
    try std.testing.expectEqual(@as(u16, 6), @as(u16, @truncate(packed_ver & 0xffff)));
}

test "status codes and names" {
    try std.testing.expectEqual(@as(i32, 0), @backingInt(Status.ok));
    try std.testing.expectEqualStrings("ok", Status.ok.name());
    try std.testing.expectEqual(Status.verification_failed, Status.fromInt(-3).?);
    try std.testing.expectEqualStrings("verification_failed", Status.verification_failed.name());
    try std.testing.expectEqual(@as(?Status, null), Status.fromInt(42));
    try std.testing.expectEqual(@as(?Status, null), Status.fromInt(-999));
}
