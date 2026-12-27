//! M05P/P3.7 code alignment policy shared by the native emitters and the object writer.
//!
//! Functions start on `function_align` bytes. Where enabled, the first block of every layout loop
//! (a block entered by an edge from itself or a later block in `block_order`) starts on
//! `loop_align` bytes, provided that takes at most `loop_max_pad` bytes of padding; the padding is
//! executable NOPs because the previous block may fall through into the header. The decision
//! depends only on the target, the optimization level and the MIR layout, so output stays
//! deterministic. Loops that contain a call are not padded (P6.R3).
//!
//! Policy (measured, see ROADMAP P3.7): x86-64 aligns functions and loop headers to 64 bytes (one
//! instruction-fetch / decoded-icache line) at O0-O3 — on an i5-12450H this lifted the runtime-
//! suite geomean at every speed level, while 16 and 32 bytes only reshuffled which kernels won.
//! AArch64 keeps 4-byte functions and no loop padding: on Apple M4 none of 16/32/64 changed the
//! geomean, they only moved individual kernels both ways. Os/Oz never pad,
//! between functions either (P5.3: 4 % of the text; clang does the same).
//!
//! P6.R16c, Apple M: a compare and the select behind it (`fcmp`+`fcsel`, 32-bit `cmp`+`csel`) execute
//! as one operation, but not when the select starts a new 64-byte line. Measured on an M4 with the
//! pair at every position of a line: 6.5 cycles a trip at 15 of them, 12.1 at the last; a loop of
//! `wild` ran 1.7 times as long there. In loops one NOP moves such a pair to the next line, and a
//! function that has one starts on a line.
const std = @import("std");
const mir = @import("../mir/mir.zig");
const target_mod = @import("target.zig");
const features_mod = @import("features.zig");

pub const CodeAlign = struct {
    /// Function start alignment in bytes (power of two, >= the instruction alignment).
    function_align: u32,
    /// Loop-header alignment in bytes; 0 disables loop alignment.
    loop_align: u32 = 0,
    /// Largest padding inserted before one loop header, in bytes.
    loop_max_pad: u32 = 0,
    /// P6.S2: x86-64 branches take the 8-bit form where the target is near. At the speed levels this
    /// changes no geomean and moves single kernels up to 14 % both ways, so only Os/Oz do it.
    short_branches: bool = false,
    /// P5.3, Oz on x86-64: small constants go through the stack.
    min_size: bool = false,
    /// Line that a compare and its select in a loop must not straddle; 0 leaves them alone.
    pair_line: u32 = 0,

    /// Bytes of padding needed so `offset` (relative to a `function_align`-aligned start) reaches
    /// the loop alignment, or 0 when loop alignment is off or the budget would be exceeded.
    pub fn loopPadding(self: CodeAlign, offset: u32) u32 {
        if (self.loop_align <= 1) return 0;
        const mis = offset & (self.loop_align - 1);
        if (mis == 0) return 0;
        const pad = self.loop_align - mis;
        return if (pad <= self.loop_max_pad) pad else 0;
    }
};

/// Default policy for `target` at `opt_level` (`pipeline.OptLevel` backing value: 0..3 = O0..O3,
/// 4 = Os, 5 = Oz).
pub fn forTune(target: target_mod.Target, tune: features_mod.Tune, opt_level: u8) CodeAlign {
    var a = forTarget(target, opt_level);
    if (tune == .apple_m and opt_level >= 1 and opt_level <= 3) a.pair_line = 64;
    return a;
}

pub fn forTarget(target: target_mod.Target, opt_level: u8) CodeAlign {
    const speed = opt_level <= 3;
    return switch (target.arch) {
        .x86_64 => if (speed)
            .{ .function_align = 64, .loop_align = 64, .loop_max_pad = 63 }
        else
            .{ .function_align = 1, .short_branches = true, .min_size = opt_level == 5 },
        .aarch64 => .{ .function_align = 4, .min_size = opt_level == 5 },
    };
}

/// Marks the blocks between a branch to an earlier or the same block and its target, in layout order.
/// Indexed by block index; caller frees.
pub fn loopBlocks(allocator: std.mem.Allocator, mf: *const mir.MFunction) ![]bool {
    const order = mf.block_order.items;
    const inside = try allocator.alloc(bool, mf.blocks.items.len);
    errdefer allocator.free(inside);
    @memset(inside, false);
    const pos = try allocator.alloc(u32, mf.blocks.items.len);
    defer allocator.free(pos);
    for (order, 0..) |b, i| pos[b.toIndex().?] = @intCast(i);
    var i = order.len;
    var first: usize = std.math.maxInt(usize); // the earliest target of a branch back from here or later
    while (i > 0) {
        i -= 1;
        for (mf.blocks.items[order[i].toIndex().?].succ_edges.items) |e| {
            const t = pos[e.target.toIndex().?];
            if (t <= i) first = @min(first, t);
        }
        inside[order[i].toIndex().?] = first <= i;
    }
    return inside;
}

/// Marks blocks that start a loop in layout order: some block at the same or a later position in
/// `block_order` has an edge to it. Loops that contain a call are left out (P6.R3): fetching their
/// first line is a small part of a trip, while a tail-recursive function runs the padding on every
/// activation, most of which never repeat the loop (`tak` on an i5-12450H: 359 -> 270 us). The result is indexed by block index; caller frees.
pub fn loopHeaders(allocator: std.mem.Allocator, mf: *const mir.MFunction) ![]bool {
    const n = mf.blocks.items.len;
    const heads = try allocator.alloc(bool, n);
    errdefer allocator.free(heads);
    @memset(heads, false);
    const pos = try allocator.alloc(u32, n);
    defer allocator.free(pos);
    @memset(pos, std.math.maxInt(u32));
    // calls_before[i] = calls in the blocks before layout position i.
    const calls_before = try allocator.alloc(u32, mf.block_order.items.len + 1);
    defer allocator.free(calls_before);
    calls_before[0] = 0;
    for (mf.block_order.items, 0..) |bid, i| {
        pos[bid.toIndex().?] = @intCast(i);
        var calls: u32 = 0;
        for (mf.blocks.items[bid.toIndex().?].insts.items) |iid| {
            if (mf.insts.items[iid.toIndex().?].op == .call) calls += 1;
        }
        calls_before[i + 1] = calls_before[i] + calls;
    }
    for (mf.block_order.items, 0..) |bid, i| {
        if (mf.blocks.items[bid.toIndex().?].forward_split) continue;
        for (mf.blocks.items[bid.toIndex().?].succ_edges.items) |edge| {
            const t = edge.target.toIndex().?;
            if (pos[t] <= i and calls_before[i + 1] == calls_before[pos[t]]) heads[t] = true;
        }
    }
    // The entry block cannot be padded usefully (the prologue precedes it and is part of the
    // function start), so it is never marked.
    if (mf.block_order.items.len > 0) heads[mf.block_order.items[0].toIndex().?] = false;
    return heads;
}

test "code_align: policy per level, padding budget and layout loop headers" {
    const T = target_mod.Target;
    for ([_]u8{ 0, 1, 2, 3 }) |lvl| {
        const x = forTarget(T.x86_64_linux, lvl);
        try std.testing.expectEqual(@as(u32, 64), x.function_align);
        try std.testing.expect(x.function_align >= x.loop_align);
        try std.testing.expectEqual(@as(u32, 0), x.loopPadding(64));
        try std.testing.expectEqual(@as(u32, 63), x.loopPadding(65));
        try std.testing.expectEqual(@as(u32, 1), x.loopPadding(127));
        try std.testing.expectEqual(x, forTarget(T.x86_64_windows, lvl));
        try std.testing.expectEqual(@as(u32, 0), forTarget(T.aarch64_macos, lvl).loopPadding(4));
    }
    for ([_]u8{ 4, 5 }) |lvl| {
        try std.testing.expectEqual(@as(u32, 1), forTarget(T.x86_64_linux, lvl).function_align);
        try std.testing.expectEqual(@as(u32, 0), forTarget(T.x86_64_linux, lvl).loopPadding(33));
    }
    try std.testing.expectEqual(@as(u32, 4), forTarget(T.aarch64_linux, 2).function_align);
    // A budget smaller than the gap leaves the header unaligned.
    const tight: CodeAlign = .{ .function_align = 64, .loop_align = 64, .loop_max_pad = 8 };
    try std.testing.expectEqual(@as(u32, 0), tight.loopPadding(1));
    try std.testing.expectEqual(@as(u32, 8), tight.loopPadding(56));
    const a16: CodeAlign = .{ .function_align = 16, .loop_align = 16, .loop_max_pad = 12 };
    try std.testing.expectEqual(@as(u32, 12), a16.loopPadding(4));

    // b0 -> b1; b1 -> b2 | b3; b2 -> b1 (back edge); b3 -> b3 (self loop).
    var mf = mir.MFunction.init(std.testing.allocator, .invalid);
    defer mf.deinit();
    const b0 = try mf.createBlock();
    const b1 = try mf.createBlock();
    const b2 = try mf.createBlock();
    const b3 = try mf.createBlock();
    try mf.addEdge(b0, b1, &.{});
    try mf.addEdge(b1, b2, &.{});
    try mf.addEdge(b1, b3, &.{});
    try mf.addEdge(b2, b1, &.{});
    try mf.addEdge(b3, b3, &.{});
    try mf.addEdge(b3, b0, &.{}); // edge back to the entry: never marked
    const heads = try loopHeaders(std.testing.allocator, &mf);
    defer std.testing.allocator.free(heads);
    try std.testing.expectEqualSlices(bool, &.{ false, true, false, true }, heads);

    // P6.R3: a call in b2 takes the loop b1..b2 out; the self loop b3 keeps its alignment.
    _ = try mf.appendInst(b2, .{ .op = .call }, &.{});
    const with_call = try loopHeaders(std.testing.allocator, &mf);
    defer std.testing.allocator.free(with_call);
    try std.testing.expectEqualSlices(bool, &.{ false, false, false, true }, with_call);

    // P6.R4: b5 stands behind b4 and holds the copies of a forward edge into it: no loop.
    const b4 = try mf.createBlock();
    const b5 = try mf.createBlock();
    try mf.addEdge(b5, b4, &.{});
    mf.blocks.items[5].forward_split = true;
    const split = try loopHeaders(std.testing.allocator, &mf);
    defer std.testing.allocator.free(split);
    try std.testing.expectEqualSlices(bool, &.{ false, false, false, true, false, false }, split);
}
