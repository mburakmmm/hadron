//! M05P/P6.R4: after register allocation, blocks that only jump are skipped.
//!
//! Splitting a critical edge gives its copies a block of their own. When allocation turned all of
//! them into no-ops only the jump is left; branches then go straight to its target and the block
//! leaves the layout.
const std = @import("std");
const mir = @import("mir.zig");

/// Target of a block without any effect but a jump; null for every other block.
fn onlyJumpsTo(mf: *const mir.MFunction, b: u32) ?u32 {
    var target: ?u32 = null;
    for (mf.blocks.items[b].insts.items) |iid| {
        const inst = mf.insts.items[iid.toIndex().?];
        switch (inst.op) {
            .nop => {},
            .copy => {
                const ops = mf.instOperands(iid);
                if (ops.len != 2 or ops[0].kind != .reg or ops[1].kind != .reg or !mir.Reg.eql(ops[0].kind.reg, ops[1].kind.reg)) return null;
            },
            .jump => target = @intCast(mf.instOperands(iid)[0].kind.block.toIndex().?),
            else => return null,
        }
    }
    return target;
}

/// Returns the number of blocks removed from the layout. Requires lowered block parameters.
pub fn run(allocator: std.mem.Allocator, mf: *mir.MFunction) error{OutOfMemory}!u32 {
    if (mf.block_order.items.len < 2) return 0;
    const none = std.math.maxInt(u32);
    const to = try allocator.alloc(u32, mf.blocks.items.len);
    defer allocator.free(to);
    @memset(to, none);
    var any = false;
    for (mf.block_order.items[1..]) |bid| { // the entry block stays: nothing branches to it
        const b: u32 = @intCast(bid.toIndex().?);
        const t = onlyJumpsTo(mf, b) orelse continue;
        if (t == b) continue;
        to[b] = t;
        any = true;
    }
    if (!any) return 0;
    // Follow chains; a cycle of empty blocks is an endless loop and shrinks to one block.
    for (to, 0..) |first, b| {
        if (first == none) continue;
        var t = first;
        var steps: usize = 0;
        while (to[t] != none and steps <= to.len) : (steps += 1) t = to[t];
        to[b] = if (steps > to.len) none else t;
    }

    for (mf.block_order.items) |bid| {
        const blk = &mf.blocks.items[bid.toIndex().?];
        for (blk.succ_edges.items) |*e| {
            const t = to[e.target.toIndex().?];
            if (t != none) e.target = @fromBackingInt(t);
        }
        for (blk.insts.items) |iid| {
            const span = mf.insts.items[iid.toIndex().?].operands;
            for (mf.operand_pool.items[span.start..][0..span.len]) |*op| {
                if (op.kind != .block) continue;
                const t = to[op.kind.block.toIndex().?];
                if (t != none) op.kind = .{ .block = @fromBackingInt(t) };
            }
        }
    }
    var keep: usize = 0;
    var removed: u32 = 0;
    for (mf.block_order.items, 0..) |bid, k| {
        if (k > 0 and to[bid.toIndex().?] != none) {
            removed += 1;
            continue;
        }
        mf.block_order.items[keep] = bid;
        keep += 1;
    }
    mf.block_order.shrinkRetainingCapacity(keep);
    return removed;
}

test "P6.R4 jump_thread: empty edge blocks are skipped; copies, chains, cycles and the entry are respected" {
    const abi = @import("../targets/aarch64/abi.zig");
    const alloc = std.testing.allocator;
    var mf = mir.MFunction.init(alloc, .invalid);
    defer mf.deinit();
    var b: [8]mir.MBlockId = undefined;
    for (&b) |*x| x.* = try mf.createBlock();
    const Op = struct {
        fn blk(t: mir.MBlockId) mir.MOperand {
            return .{ .kind = .{ .block = t }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
        }
        fn reg(i: u8, role: mir.OperandRole) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(i) } }, .role = role, .constraint = .{ .any_in_class = .gpr64 } };
        }
    };
    // b0 (only a jump, but the entry) -> b1; b1 -> b2 | b3; b2 -> b4 (empty); b3 = copy, jump b5;
    // b4 = self copy, jump b5; b5 returns; b6 <-> b7 jump to each other.
    const jump: mir.MInst = .{ .op = .jump, .is_terminator = true };
    _ = try mf.appendInst(b[0], jump, &.{Op.blk(b[1])});
    _ = try mf.appendInst(b[1], .{ .op = .branch_cond, .is_terminator = true }, &.{ Op.reg(0, .use), Op.blk(b[2]), Op.blk(b[3]) });
    _ = try mf.appendInst(b[2], jump, &.{Op.blk(b[4])});
    _ = try mf.appendInst(b[3], .{ .op = .copy }, &.{ Op.reg(1, .def), Op.reg(2, .use) });
    _ = try mf.appendInst(b[3], jump, &.{Op.blk(b[5])});
    _ = try mf.appendInst(b[4], .{ .op = .copy }, &.{ Op.reg(1, .def), Op.reg(1, .use) });
    _ = try mf.appendInst(b[4], jump, &.{Op.blk(b[5])});
    _ = try mf.appendInst(b[5], .{ .op = .ret, .is_terminator = true }, &.{});
    _ = try mf.appendInst(b[6], jump, &.{Op.blk(b[7])});
    _ = try mf.appendInst(b[7], jump, &.{Op.blk(b[6])});
    for ([_][2]usize{ .{ 0, 1 }, .{ 1, 2 }, .{ 1, 3 }, .{ 2, 4 }, .{ 3, 5 }, .{ 4, 5 }, .{ 6, 7 }, .{ 7, 6 } }) |e| try mf.addEdge(b[e[0]], b[e[1]], &.{});

    try std.testing.expectEqual(@as(u32, 3), try run(alloc, &mf));
    try std.testing.expectEqualSlices(mir.MBlockId, &.{ b[0], b[1], b[3], b[5], b[6] }, mf.block_order.items);
    const br = mf.instOperands(mf.blocks.items[1].insts.items[0]);
    try std.testing.expect(mir.MBlockId.eql(br[1].kind.block, b[5]) and mir.MBlockId.eql(br[2].kind.block, b[3]));
    try std.testing.expect(mir.MBlockId.eql(mf.blocks.items[1].succ_edges.items[0].target, b[5]));
    try std.testing.expect(mir.MBlockId.eql(mf.instOperands(mf.blocks.items[6].insts.items[0])[0].kind.block, b[6])); // still endless
    try mir.verifyMir(&mf, .{});
    try std.testing.expectEqual(@as(u32, 0), try run(alloc, &mf));
}
