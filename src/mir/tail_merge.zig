//! M05P/P5.3: at the size levels, blocks that end alike share their end.
//!
//!     A: a; x; y; jump T        A: a; (falls into S)
//!     B: b; x; y; jump T   =>   S: x; y; jump T
//!                               B: b; jump S
//!
//! Runs after register allocation, so equal instructions name equal registers and slots. A jump costs
//! as many jumps as before; a shared return costs one more and saves the code that restores the
//! registers.
const std = @import("std");
const mir = @import("mir.zig");

/// Blocks compared with each other per function; the rest stays as it is.
const max_ends = 64;

const End = struct { block: u32, pos: u32, to: ?u32 };

/// Returns how many blocks now end in a jump to a shared end.
pub fn run(allocator: std.mem.Allocator, mf: *mir.MFunction) error{ OutOfMemory, IdOverflow }!u32 {
    var merged: u32 = 0;
    while (merged < max_ends and try mergeOne(allocator, mf)) merged += 1;
    return merged;
}

fn mergeOne(allocator: std.mem.Allocator, mf: *mir.MFunction) error{ OutOfMemory, IdOverflow }!bool {
    const early = try withoutFrame(allocator, mf);
    defer allocator.free(early);
    var buf: [max_ends]End = undefined;
    var n: usize = 0;
    for (mf.block_order.items, 0..) |bid, i| {
        const b: u32 = @intCast(bid.toIndex().?);
        if (early[b] or n == max_ends) continue;
        const insts = mf.blocks.items[b].insts.items;
        if (insts.len == 0) continue;
        const last = insts[insts.len - 1];
        const to: ?u32 = switch (mf.insts.items[last.toIndex().?].op) {
            .ret => null,
            .jump => @intCast(mf.instOperands(last)[0].kind.block.toIndex().?),
            else => continue,
        };
        if (to == b) continue;
        buf[n] = .{ .block = b, .pos = @intCast(i), .to = to };
        n += 1;
    }
    var best: struct { gain: i64 = 0, keep: End = undefined, cut: End = undefined, len: usize = 0 } = .{};
    for (buf[0..n], 0..) |x, i| for (buf[i + 1 .. n]) |y| {
        if (x.to != y.to) continue;
        const same = common(mf, x.block, y.block);
        // The jump that falls through is free and stays so.
        const y_falls = y.to != null and fallsTo(mf, y.pos, y.to.?);
        const x_falls = x.to != null and fallsTo(mf, x.pos, x.to.?);
        if (x_falls and y_falls) continue;
        const keep, const cut = if (y_falls or (x.to == null and wholeBlock(mf, y.block, same))) .{ y, x } else .{ x, y };
        // Restoring the frame takes three instructions or more.
        const gain: i64 = @as(i64, @intCast(real(mf, x.block, same))) + @as(i64, if (x.to == null and hasFrame(mf)) 3 else 0);
        if (gain > best.gain) best = .{ .gain = gain, .keep = keep, .cut = cut, .len = same };
    };
    if (best.gain == 0) return false;
    if (mf.has_locs) {
        // What came from two places has none.
        const a = mf.blocks.items[best.keep.block].insts.items;
        const b = mf.blocks.items[best.cut.block].insts.items;
        for (a[a.len - best.len - 1 ..], b[b.len - best.len - 1 ..]) |x, y| {
            if (mf.locOf(x) != mf.locOf(y)) mf.locs.items[x.toIndex().?] = 0;
        }
    }

    // The end of `keep` becomes a block of its own behind it unless it is all of it.
    var shared: mir.MBlockId = mf.block_order.items[best.keep.pos];
    if (!wholeBlock(mf, best.keep.block, best.len) or best.keep.pos == 0) {
        const s = try mf.createBlock();
        // `createBlock` puts it last.
        _ = mf.block_order.pop();
        try mf.block_order.insert(mf.allocator, best.keep.pos + 1, s);
        const from = &mf.blocks.items[best.keep.block];
        const to = &mf.blocks.items[s.toIndex().?];
        const at = from.insts.items.len - best.len - 1;
        try to.insts.appendSlice(mf.allocator, from.insts.items[at..]);
        from.insts.items.len = at;
        std.mem.swap(std.ArrayList(mir.MEdge), &from.succ_edges, &to.succ_edges);
        try jumpTo(mf, best.keep.block, s);
        shared = s;
    }
    const cut = &mf.blocks.items[best.cut.block];
    cut.insts.items.len -= best.len + 1;
    cut.succ_edges.clearRetainingCapacity();
    try jumpTo(mf, best.cut.block, shared);
    return true;
}

fn jumpTo(mf: *mir.MFunction, b: u32, target: mir.MBlockId) !void {
    mf.cur_loc = 0;
    _ = try mf.appendInst(@fromBackingInt(@intCast(b)), .{ .op = .jump, .is_terminator = true }, &.{
        .{ .kind = .{ .block = target }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    try mf.blocks.items[b].succ_edges.append(mf.allocator, .{ .target = target });
}

fn hasFrame(mf: *const mir.MFunction) bool {
    return mf.has_calls or mf.frame_slots.items.len > 0;
}

fn fallsTo(mf: *const mir.MFunction, pos: u32, to: u32) bool {
    return pos + 1 < mf.block_order.items.len and mf.block_order.items[pos + 1].toIndex().? == to;
}

/// Whether the last `len` instructions and the terminator are all of the block.
fn wholeBlock(mf: *const mir.MFunction, b: u32, len: usize) bool {
    return mf.blocks.items[b].insts.items.len == len + 1;
}

/// How many instructions in front of the terminators of `a` and `b` are equal.
fn common(mf: *const mir.MFunction, a: u32, b: u32) usize {
    const x = mf.blocks.items[a].insts.items;
    const y = mf.blocks.items[b].insts.items;
    var n: usize = 0;
    while (n + 1 < x.len and n + 1 < y.len and equal(mf, x[x.len - 2 - n], y[y.len - 2 - n])) n += 1;
    return n;
}

/// How many of the last `len` instructions take space.
fn real(mf: *const mir.MFunction, b: u32, len: usize) usize {
    const insts = mf.blocks.items[b].insts.items;
    var n: usize = 0;
    for (insts[insts.len - 1 - len .. insts.len - 1]) |iid| {
        const ops = mf.instOperands(iid);
        n += switch (mf.insts.items[iid.toIndex().?].op) {
            .nop => 0,
            .copy => @intFromBool(ops.len != 2 or !std.meta.eql(ops[0].kind, ops[1].kind)),
            else => 1,
        };
    }
    return n;
}

fn equal(mf: *const mir.MFunction, a: mir.MInstId, b: mir.MInstId) bool {
    const x = mf.insts.items[a.toIndex().?];
    const y = mf.insts.items[b.toIndex().?];
    if (x.op != y.op or x.target_opcode != y.target_opcode or x.is_terminator or y.is_terminator) return false;
    if (x.folded or y.folded or x.late_src != y.late_src) return false;
    const p = mf.instOperands(a);
    const q = mf.instOperands(b);
    if (p.len != q.len) return false;
    for (p, q) |s, t| if (s.role != t.role or !std.meta.eql(s.kind, t.kind) or !std.meta.eql(s.constraint, t.constraint)) return false;
    return true;
}

/// The blocks that run in front of `prologue_at` (`shrink_wrap`): their returns restore nothing.
fn withoutFrame(allocator: std.mem.Allocator, mf: *const mir.MFunction) error{OutOfMemory}![]bool {
    const early = try allocator.alloc(bool, mf.blocks.items.len);
    errdefer allocator.free(early);
    @memset(early, false);
    const at = mf.prologue_at orelse return early;
    var work: std.ArrayList(mir.MBlockId) = .empty;
    defer work.deinit(allocator);
    const entry = mf.block_order.items[0];
    if (entry == at) return early;
    early[entry.toIndex().?] = true;
    try work.append(allocator, entry);
    while (work.pop()) |b| for (mf.blocks.items[b.toIndex().?].succ_edges.items) |e| {
        if (e.target == at or early[e.target.toIndex().?]) continue;
        early[e.target.toIndex().?] = true;
        try work.append(allocator, e.target);
    };
    return early;
}

test "blocks that end alike share their end; other registers, returns without a frame and single jumps do not" {
    const abi = @import("../targets/aarch64/abi.zig");
    const alloc = std.testing.allocator;
    const reg = struct {
        fn f(r: abi.PReg, role: mir.OperandRole, rc: mir.RegClass) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .preg = r } }, .role = role, .constraint = .{ .any_in_class = rc } };
        }
    }.f;
    const num = struct {
        fn f(v: u64) mir.MOperand {
            return .{ .kind = .{ .imm_u64 = v }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } };
        }
    }.f;
    const Case = struct { other: u8, late: u8 = 0, early: bool, calls: bool, merged: u32, blocks: usize };
    for ([_]Case{
        .{ .other = 1, .early = false, .calls = false, .merged = 1, .blocks = 4 },
        .{ .other = 2, .early = false, .calls = false, .merged = 0, .blocks = 3 },
        .{ .other = 1, .late = 1, .early = false, .calls = false, .merged = 0, .blocks = 3 },
        .{ .other = 2, .early = false, .calls = true, .merged = 1, .blocks = 4 }, // the return alone
        .{ .other = 1, .early = true, .calls = true, .merged = 0, .blocks = 3 },
    }) |c| {
        var mf = mir.MFunction.init(alloc, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        mf.has_calls = c.calls;
        const entry = try mf.createBlock();
        const a = try mf.createBlock();
        const b = try mf.createBlock();
        if (c.early) mf.prologue_at = b;
        _ = try mf.appendInst(entry, .{ .op = .cmp_branch, .is_terminator = true }, &.{});
        try mf.addEdge(entry, a, &.{});
        try mf.addEdge(entry, b, &.{});
        const x = abi.PReg.gpr(1);
        for ([_]mir.MBlockId{ a, b }, [_]u8{ 1, c.other }, 0..) |blk, src, k| {
            _ = try mf.appendInst(blk, .{ .op = .target_op, .target_opcode = @intCast(7 + k) }, &.{reg(x, .def, .gpr64)});
            _ = try mf.appendInst(blk, .{ .op = .target_op, .target_opcode = 9, .late_src = if (k == 1) c.late else 0 }, &.{ reg(abi.PReg.gpr(0), .def, .gpr64), reg(abi.PReg.gpr(src), .use, .gpr64), num(3) });
            _ = try mf.appendInst(blk, .{ .op = .ret, .is_terminator = true }, &.{});
        }
        try std.testing.expectEqual(c.merged, try run(alloc, &mf));
        try std.testing.expectEqual(c.blocks, mf.block_order.items.len);
        if (c.merged == 0) continue;
        // The shared end lies behind the block it was cut from, and both go there.
        const shared = mf.block_order.items[if (mf.block_order.items[2] == b) 3 else 2];
        for ([_]mir.MBlockId{ a, b }) |blk| {
            const succs = mf.blocks.items[blk.toIndex().?].succ_edges.items;
            try std.testing.expectEqual(1, succs.len);
            try std.testing.expectEqual(shared, succs[0].target);
        }
        const tail = mf.blocks.items[shared.toIndex().?].insts.items;
        try std.testing.expectEqual(@as(usize, if (c.other == 1) 2 else 1), tail.len);
        try std.testing.expectEqual(mir.MOp.ret, mf.insts.items[tail[tail.len - 1].toIndex().?].op);
    }
}
