const std = @import("std");

/// Creates a dense u32-backed typed index with a reserved invalid sentinel.
pub fn TypedId(comptime Tag: type) type {
    _ = Tag;
    return enum(u32) {
        invalid = invalid_raw,
        _,

        pub const invalid_raw: u32 = std.math.maxInt(u32);

        pub fn isValid(self: @This()) bool {
            return @backingInt(self) != invalid_raw;
        }

        pub fn raw(self: @This()) u32 {
            return @backingInt(self);
        }

        pub fn toIndex(self: @This()) ?usize {
            if (!self.isValid()) return null;
            return @intCast(@backingInt(self));
        }

        pub fn fromIndex(index: usize) error{IdOverflow}!@This() {
            if (index >= invalid_raw) return error.IdOverflow;
            return @fromBackingInt(@intCast(@as(u32, @intCast(index))));
        }

        pub fn eql(a: @This(), b: @This()) bool {
            return @backingInt(a) == @backingInt(b);
        }
    };
}

pub const TypeId = TypedId(struct {});
pub const FuncId = TypedId(struct {});
pub const BlockId = TypedId(struct {});
pub const InstId = TypedId(struct {});
pub const ValueId = TypedId(struct {});
pub const SymbolId = TypedId(struct {});
pub const GlobalId = TypedId(struct {});

/// Monotonic revision counter for module mutation and verification tracking.
pub const Revision = enum(u64) {
    initial = 0,
    _,

    pub fn next(self: Revision) Revision {
        return @fromBackingInt(@intCast(@backingInt(self) + 1));
    }

    pub fn raw(self: Revision) u64 {
        return @backingInt(self);
    }
};

/// Contiguous slice reference into an owner-managed indexed pool.
pub const IndexSpan = struct {
    start: u32 = 0,
    len: u32 = 0,

    pub const empty: IndexSpan = .{};

    pub fn end(self: IndexSpan) u64 {
        return @as(u64, self.start) + @as(u64, self.len);
    }

    pub fn slice(self: IndexSpan, comptime T: type, pool: []const T) []const T {
        if (self.len == 0) return &.{};
        const start_idx: usize = @intCast(self.start);
        const end_idx: usize = @intCast(self.end());
        return pool[start_idx..end_idx];
    }
};

test "typed id sentinel, conversion, and overflow" {
    try std.testing.expect(!TypeId.invalid.isValid());
    try std.testing.expectEqual(@as(?usize, null), TypeId.invalid.toIndex());
    try std.testing.expectEqual(TypeId.invalid_raw, TypeId.invalid.raw());

    const id0 = try TypeId.fromIndex(0);
    const id7 = try TypeId.fromIndex(7);
    try std.testing.expect(id0.isValid());
    try std.testing.expectEqual(@as(?usize, 0), id0.toIndex());
    try std.testing.expectEqual(@as(?usize, 7), id7.toIndex());
    try std.testing.expect(TypeId.eql(id0, try TypeId.fromIndex(0)));
    try std.testing.expect(!TypeId.eql(id0, id7));

    try std.testing.expectError(error.IdOverflow, TypeId.fromIndex(TypeId.invalid_raw));
    try std.testing.expectError(error.IdOverflow, FuncId.fromIndex(@as(usize, TypeId.invalid_raw) + 1));
}

test "revision progression" {
    const r0: Revision = .initial;
    const r1 = r0.next();
    const r2 = r1.next();
    try std.testing.expectEqual(@as(u64, 0), r0.raw());
    try std.testing.expectEqual(@as(u64, 1), r1.raw());
    try std.testing.expectEqual(@as(u64, 2), r2.raw());
}

test "index span slicing" {
    const data = [_]u32{ 10, 20, 30, 40 };
    try std.testing.expectEqualSlices(u32, &.{}, IndexSpan.empty.slice(u32, &data));
    const span: IndexSpan = .{ .start = 1, .len = 2 };
    try std.testing.expectEqual(@as(u64, 3), span.end());
    try std.testing.expectEqualSlices(u32, &.{ 20, 30 }, span.slice(u32, &data));
}
