//! M06/R02e: where the references of the calls with `roots` lie in the frames.
//!
//! The emitters record a `Table` per function; `Unit` writes the section that the collector reads
//! (`include/hadron_gcmap.h` is its description and a reader). Every object holds one chunk:
//!
//!     u32 magic, u32 size of the chunk in bytes, u32 version, u32 number of records
//!     per record: i32 distance from this field to the return address of the call,
//!                 u32 frame size, u32 offset of the frame's own return address,
//!                 u32 number of roots, u32 offset per root
//!
//! Offsets count from the stack pointer at the call. The frame size leads to the stack pointer of the
//! caller at its call, so the frames can be walked with nothing but this section.
const std = @import("std");

pub const magic: u32 = 0x4d434748; // "HGCM"
pub const version: u32 = 1;
pub const header_bytes = 16;

/// The call that returns to `at`; its roots are the next `n_roots` of `Table.offsets`.
pub const Point = struct { at: u32, n_roots: u32 };

pub const Table = struct {
    allocator: std.mem.Allocator,
    frame_size: u32 = 0,
    return_at: u32 = 0,
    points: std.ArrayList(Point) = .empty,
    offsets: std.ArrayList(u32) = .empty,

    pub fn deinit(self: *Table) void {
        self.points.deinit(self.allocator);
        self.offsets.deinit(self.allocator);
    }
};

/// The return address of the record at `offset` of the section is `symbol` + `addend`.
pub const Ref = struct { offset: u32, symbol: []const u8, addend: u32 };

fn put(out: *std.ArrayList(u8), gpa: std.mem.Allocator, v: u32) !void {
    var b: [4]u8 = undefined;
    std.mem.writeInt(u32, &b, v, .little);
    try out.appendSlice(gpa, &b);
}

/// Appends the records of the function `name`. `refs` gets what the linker fills in.
pub fn add(out: *std.ArrayList(u8), refs: *std.ArrayList(Ref), gpa: std.mem.Allocator, name: []const u8, t: *const Table) error{ OutOfMemory, LayoutOverflow }!void {
    if (out.items.len == 0) for ([_]u32{ magic, header_bytes, version, 0 }) |v| try put(out, gpa, v);
    var next: usize = 0;
    for (t.points.items) |p| {
        try refs.append(gpa, .{ .offset = std.math.cast(u32, out.items.len) orelse return error.LayoutOverflow, .symbol = name, .addend = p.at });
        for ([_]u32{ 0, t.frame_size, t.return_at, p.n_roots }) |v| try put(out, gpa, v);
        for (t.offsets.items[next..][0..p.n_roots]) |o| try put(out, gpa, o);
        next += p.n_roots;
    }
    std.mem.writeInt(u32, out.items[4..8], std.math.cast(u32, out.items.len) orelse return error.LayoutOverflow, .little);
    std.mem.writeInt(u32, out.items[12..16], std.mem.readInt(u32, out.items[12..16], .little) + @as(u32, @intCast(t.points.items.len)), .little);
}

test "a chunk counts its bytes and records" {
    const gpa = std.testing.allocator;
    var t: Table = .{ .allocator = gpa, .frame_size = 48, .return_at = 40 };
    defer t.deinit();
    try t.points.appendSlice(gpa, &.{ .{ .at = 12, .n_roots = 2 }, .{ .at = 32, .n_roots = 0 } });
    try t.offsets.appendSlice(gpa, &.{ 8, 16 });
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(gpa);
    var refs: std.ArrayList(Ref) = .empty;
    defer refs.deinit(gpa);
    try add(&out, &refs, gpa, "f", &t);
    try add(&out, &refs, gpa, "g", &t);
    const record = [_]u32{ 0, 48, 40, 2, 8, 16, 0, 48, 40, 0 };
    const want = [_]u32{ magic, 0, version, 4 } ++ record ++ record;
    try std.testing.expectEqual(4 * want.len, out.items.len);
    for (want, 0..) |w, i| try std.testing.expectEqual(if (i == 1) @as(u32, 4 * want.len) else w, std.mem.readInt(u32, out.items[4 * i ..][0..4], .little));
    try std.testing.expectEqual(@as(usize, 4), refs.items.len);
    try std.testing.expectEqual(@as(u32, 40), refs.items[1].offset);
    try std.testing.expectEqual(@as(u32, 32), refs.items[3].addend);
}
