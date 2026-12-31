//! P6.S2 branch relaxation: turns the `rel32` branches of a finished function into `rel8` ones
//! where the target is near enough. For code without loop padding (Os/Oz).
//!
//! Every branch starts short; one whose displacement does not fit becomes long and never short
//! again, so the search ends. The result depends only on the function.
const std = @import("std");
const encoder = @import("encoder.zig");

/// One 32-bit entry of a jump table in the code: `at` holds the distance from `table` to `block`, and
/// `lea` is the displacement of the instruction that loads the address of the table.
pub const TableEntry = struct { at: u32, table: u32, lea: u32, block: u32 };

const Item = struct {
    /// First byte of the branch and its size, in the input.
    at: u32,
    old_len: u32,
    kind: enum { jmp, jcc },
    target: u32,
    /// Items that move the target.
    before_target: u32 = 0,
    new_len: u32,

    fn less(_: void, a: Item, b: Item) bool {
        return a.at < b.at;
    }
};

/// Rounds after which every remaining branch becomes long (each round visits every branch once).
const max_rounds = 32;

/// Moves `block_offsets`, symbol fixups and `tables` with the code. Needs `xb.track_local`; only branches
/// to blocks may still be unpatched.
pub fn run(xb: *encoder.X64Buffer, block_offsets: []u32, tables: []TableEntry) !void {
    const gpa = xb.allocator;
    const n = xb.branch_fixups.items.len + xb.local_branches.items.len;
    if (n == 0) return;
    const items = try gpa.alloc(Item, n);
    defer gpa.free(items);
    const bytes = xb.bytes.items;
    var k: usize = 0;
    for (xb.branch_fixups.items) |f| {
        items[k] = branch(bytes, f.disp_offset, block_offsets[f.target_block]);
        k += 1;
    }
    for (xb.local_branches.items) |at| {
        const disp = std.mem.readInt(i32, bytes[at..][0..4], .little);
        items[k] = branch(bytes, at, @intCast(@as(i64, at) + 4 + disp));
        k += 1;
    }
    std.mem.sort(Item, items, {}, Item.less);
    for (items) |*it| it.before_target = countBefore(items, it.target);

    // shift[i]: how far the bytes behind the first i items move.
    const shift = try gpa.alloc(i64, items.len + 1);
    defer gpa.free(shift);
    shift[0] = 0;
    var round: u32 = 0;
    while (true) : (round += 1) {
        for (items, 0..) |*it, i| {
            shift[i + 1] = shift[i] + it.new_len - it.old_len;
        }
        var grew = false;
        for (items, 0..) |*it, i| {
            if (it.new_len == it.old_len) continue;
            const disp = it.target + shift[it.before_target] - (it.at + shift[i] + it.new_len);
            if (round < max_rounds and disp >= std.math.minInt(i8) and disp <= std.math.maxInt(i8)) continue;
            it.new_len = it.old_len;
            grew = true;
        }
        if (!grew) break;
    }

    var out: encoder.X64Buffer = .init(gpa);
    errdefer out.deinit();
    try out.bytes.ensureTotalCapacity(gpa, @intCast(bytes.len + @max(0, shift[items.len])));
    var from: usize = 0;
    for (items, 0..) |it, i| {
        out.bytes.appendSliceAssumeCapacity(bytes[from..it.at]);
        from = it.at + it.old_len;
        std.debug.assert(out.bytes.items.len == it.at + shift[i]);
        const disp: i32 = @intCast(it.target + shift[it.before_target] - (it.at + shift[i] + it.new_len));
        const op = bytes[it.at..][0..it.old_len];
        if (it.new_len == it.old_len) {
            out.bytes.appendSliceAssumeCapacity(op[0 .. op.len - 4]);
            var d: [4]u8 = undefined;
            std.mem.writeInt(i32, &d, disp, .little);
            out.bytes.appendSliceAssumeCapacity(&d);
        } else {
            const short: u8 = if (it.kind == .jmp) 0xeb else 0x70 | (op[1] & 0xf);
            out.bytes.appendSliceAssumeCapacity(&.{ short, @bitCast(@as(i8, @intCast(disp))) });
        }
    }
    try out.bytes.appendSlice(gpa, bytes[from..]);

    for (block_offsets) |*o| o.* = @intCast(o.* + shift[countBefore(items, o.*)]);
    for (xb.sym_fixups.items) |*f| f.offset = @intCast(f.offset + shift[countBefore(items, f.offset)]);
    if (xb.unwind) |u| {
        u.prologue_at = @intCast(u.prologue_at + shift[countBefore(items, u.prologue_at)]);
        for (u.rows.items) |*r| r.at = @intCast(r.at + shift[countBefore(items, r.at)]);
    }
    if (xb.stack_map) |m| {
        for (m.points.items) |*p| p.at = @intCast(p.at + shift[countBefore(items, p.at)]);
    }
    if (xb.lines) |l| {
        l.body = @intCast(l.body + shift[countBefore(items, l.body)]);
        for (l.rows.items) |*r| r.at = @intCast(r.at + shift[countBefore(items, r.at)]);
    }
    for (tables) |*t| {
        t.at = @intCast(t.at + shift[countBefore(items, t.at)]);
        t.table = @intCast(t.table + shift[countBefore(items, t.table)]);
        t.lea = @intCast(t.lea + shift[countBefore(items, t.lea)]);
    }
    std.mem.swap(std.ArrayList(u8), &xb.bytes, &out.bytes);
    out.deinit();
    xb.branch_fixups.clearRetainingCapacity();
    xb.local_branches.clearRetainingCapacity();
}

fn branch(bytes: []const u8, disp_offset: u32, target: u32) Item {
    const jmp = bytes[disp_offset - 1] == 0xe9;
    std.debug.assert(jmp or (bytes[disp_offset - 2] == 0x0f and bytes[disp_offset - 1] & 0xf0 == 0x80));
    const op_len: u32 = if (jmp) 1 else 2;
    return .{ .at = disp_offset - op_len, .old_len = op_len + 4, .kind = if (jmp) .jmp else .jcc, .target = target, .new_len = 2 };
}

/// Items in front of `off`.
fn countBefore(items: []const Item, off: u32) u32 {
    var lo: usize = 0;
    var hi: usize = items.len;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (items[mid].at < off) lo = mid + 1 else hi = mid;
    }
    return @intCast(lo);
}

/// Decodes the test functions below: 0x90 is filler, 0xc3 ends a block.
fn follow(code: []const u8, at: usize) ?struct { target: i64, len: usize } {
    return switch (code[at]) {
        0xeb, 0x70...0x7f => .{ .target = @as(i64, @intCast(at)) + 2 + @as(i8, @bitCast(code[at + 1])), .len = 2 },
        0xe9 => .{ .target = @as(i64, @intCast(at)) + 5 + std.mem.readInt(i32, code[at + 1 ..][0..4], .little), .len = 5 },
        0x0f => .{ .target = @as(i64, @intCast(at)) + 6 + std.mem.readInt(i32, code[at + 2 ..][0..4], .little), .len = 6 },
        else => null,
    };
}

test "P6.S2 relaxation: rel8 exactly up to its limits, both directions" {
    const gpa = std.testing.allocator;
    // Forward: `jcc b1; <gap>; b1:`; backward: `b0: <gap>; jmp b0`.
    for ([_]struct { gap: u32, back: bool, len: usize }{
        .{ .gap = 0, .back = false, .len = 2 },
        .{ .gap = 127, .back = false, .len = 2 },
        .{ .gap = 128, .back = false, .len = 6 },
        .{ .gap = 126, .back = true, .len = 2 },
        .{ .gap = 127, .back = true, .len = 5 },
    }) |c| {
        var xb: encoder.X64Buffer = .init(gpa);
        xb.track_local = true;
        defer xb.deinit();
        var off = [_]u32{ 0, 0 };
        if (!c.back) try xb.jccRel32(.ne, 1);
        for (0..c.gap) |_| try xb.bytes.append(gpa, 0x90);
        if (c.back) try xb.jmpRel32(0);
        off[1] = xb.currentOffset();
        try xb.ret();
        try run(&xb, &off, &.{});
        try std.testing.expectEqual(c.gap + c.len + 1, xb.bytes.items.len);
        const b = follow(xb.bytes.items, if (c.back) c.gap else 0).?;
        try std.testing.expectEqual(c.len, b.len);
        try std.testing.expectEqual(@as(i64, off[if (c.back) 0 else 1]), b.target);
        try std.testing.expectEqual(@as(u8, 0xc3), xb.bytes.items[off[1]]);
    }
}

test "P6.S2 relaxation: random functions keep every target, symbol and table" {
    const gpa = std.testing.allocator;
    var prng = std.Random.DefaultPrng.init(0x5e1ec7);
    const r = prng.random();
    var shorter: usize = 0;
    for (0..400) |_| {
        var xb: encoder.X64Buffer = .init(gpa);
        xb.track_local = true;
        defer xb.deinit();
        var tables: std.ArrayList(TableEntry) = .empty;
        defer tables.deinit(gpa);
        const n = r.intRangeAtMost(u32, 2, 24);
        const off = try gpa.alloc(u32, n);
        defer gpa.free(off);
        // Each block: a tag naming it, filler, sometimes a local skip and a call, branches.
        const Want = struct { block: ?u32 };
        var want: std.ArrayList(Want) = .empty;
        defer want.deinit(gpa);
        for (0..n) |b| {
            off[b] = xb.currentOffset();
            try xb.bytes.appendSlice(gpa, &.{ 0xc3, @intCast(b) });
            for (0..r.uintLessThan(u32, if (r.boolean()) 12 else 140)) |_| try xb.bytes.append(gpa, 0x90);
            if (r.boolean()) {
                const j = try xb.jccRel32LocalPlaceholder(.p);
                try want.append(gpa, .{ .block = null });
                for (0..r.uintLessThan(u32, 200)) |_| try xb.bytes.append(gpa, 0x90);
                xb.patchRel32At(j, xb.currentOffset());
                try xb.bytes.appendSlice(gpa, &.{ 0xc3, 0xff });
            }
            if (r.boolean()) {
                // Stand-ins for the `lea` and one entry, each behind its own tag.
                try xb.bytes.appendSlice(gpa, &.{ 0xc3, 0xfe });
                const lea = xb.currentOffset();
                try xb.bytes.appendSlice(gpa, &.{ 0x90, 0x90, 0x90, 0x90, 0xc3, 0xfd });
                const at = xb.currentOffset();
                try xb.bytes.appendSlice(gpa, &.{ 0x90, 0x90, 0x90, 0x90 });
                try tables.append(gpa, .{ .at = at, .table = at, .lea = lea, .block = @intCast(b) });
            }
            if (r.boolean()) try xb.callRel32("f");
            const t = r.uintLessThan(u32, n);
            try xb.jccRel32(.l, t);
            try want.append(gpa, .{ .block = t });
            const e = r.uintLessThan(u32, n);
            try xb.jmpRel32(e);
            try want.append(gpa, .{ .block = e });
        }
        const before = xb.bytes.items.len;
        try run(&xb, off, tables.items);
        const code = xb.bytes.items;
        shorter += @intFromBool(code.len < before);
        for (0..n) |b| {
            try std.testing.expectEqualSlices(u8, &.{ 0xc3, @intCast(b) }, code[off[b]..][0..2]);
        }
        for (xb.sym_fixups.items) |f| try std.testing.expectEqual(@as(u8, 0xe8), code[f.offset - 1]);
        for (tables.items) |t| {
            try std.testing.expectEqualSlices(u8, &.{ 0xc3, 0xfd }, code[t.at - 2 ..][0..2]);
            try std.testing.expectEqual(t.at, t.table);
            try std.testing.expectEqualSlices(u8, &.{ 0xc3, 0xfe }, code[t.lea - 2 ..][0..2]);
        }
        // Walk the code: branches appear in emission order.
        var at: usize = 0;
        var w: usize = 0;
        while (at < code.len) {
            if (code[at] == 0xc3) {
                at += 2;
            } else if (code[at] == 0xe8) {
                at += 5;
            } else if (follow(code, at)) |b| {
                const t: usize = @intCast(b.target);
                try std.testing.expectEqualSlices(u8, &.{ 0xc3, @intCast(want.items[w].block orelse 0xff) }, code[t..][0..2]);
                const disp = b.target - @as(i64, @intCast(at + b.len));
                // A long branch that would fit by a wide margin means the search gave up early.
                if (b.len > 2) try std.testing.expect(disp > 0 or disp < -128 + 6);
                if (b.len > 2 and disp > 0) try std.testing.expect(disp > 64);
                w += 1;
                at += b.len;
            } else at += 1;
        }
        try std.testing.expectEqual(want.items.len, w);
    }
    try std.testing.expect(shorter > 380);
}
