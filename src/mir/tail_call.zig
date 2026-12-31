//! P6.R3 sibling calls: a call whose result is returned at once becomes a jump. The frame of the
//! caller is gone before the callee starts, so a chain of such calls runs in constant stack.
//!
//! Runs after register allocation, where "at once" means that nothing but no-op copies stands
//! between the call and the return: arguments and results are already in the registers both ABIs
//! name. The selectors mark the calls that allow it (`MInst.may_tail`: no stack arguments) and the
//! callers that never do (`MFunction.frame_exposed`: the callee might have an address of the frame).
const std = @import("std");
const mir = @import("mir.zig");

/// Turns every such call into a terminator (`MInst.is_terminator`); the emitters then tear the frame
/// down and jump. `stable_gprs` are the registers an epilogue does not change: an indirect callee
/// must be in one of them. Returns the number of calls changed.
pub fn run(allocator: std.mem.Allocator, mf: *mir.MFunction, stable_gprs: u32) error{OutOfMemory}!u32 {
    if (!mf.has_calls or (mf.frame_exposed and !mf.has_tail_calls)) return 0;
    var changed: u32 = 0;
    var others = false;
    for (mf.block_order.items) |bid| {
        const blk = &mf.blocks.items[bid.toIndex().?];
        for (blk.insts.items, 0..) |iid, i| {
            const inst = &mf.insts.items[iid.toIndex().?];
            if (!inst.is_call) continue;
            if ((inst.must_tail or (inst.may_tail and !mf.frame_exposed)) and calleeStays(mf, iid, stable_gprs, inst.must_tail) and returnsFrom(mf, bid, i + 1)) {
                inst.is_terminator = true;
                blk.insts.shrinkRetainingCapacity(i + 1);
                blk.succ_edges.clearRetainingCapacity();
                changed += 1;
                break;
            }
            others = true;
        }
    }
    // Without another call the function is a leaf: its return address never leaves its register.
    if (changed > 0) {
        mf.has_calls = others;
        if (!others) mf.outgoing_arg_bytes = 0;
        try dropUnreached(allocator, mf);
    }
    return changed;
}

/// Whether a `must_tail` call is still a call after `run`.
pub fn missed(mf: *const mir.MFunction) bool {
    if (!mf.has_tail_calls) return false;
    for (mf.block_order.items) |bid| for (mf.blocks.items[bid.toIndex().?].insts.items) |iid| {
        const inst = mf.insts.items[iid.toIndex().?];
        if (inst.must_tail and !inst.is_terminator) return true;
    };
    return false;
}

/// Takes the blocks that no edge enters any more (the shared return) out of the layout.
fn dropUnreached(allocator: std.mem.Allocator, mf: *mir.MFunction) error{OutOfMemory}!void {
    const entered = try allocator.alloc(bool, mf.blocks.items.len);
    defer allocator.free(entered);
    while (true) {
        @memset(entered, false);
        entered[mf.block_order.items[0].toIndex().?] = true;
        for (mf.block_order.items) |bid| {
            for (mf.blocks.items[bid.toIndex().?].succ_edges.items) |e| entered[e.target.toIndex().?] = true;
        }
        var n: usize = 0;
        for (mf.block_order.items) |bid| {
            if (!entered[bid.toIndex().?]) continue;
            mf.block_order.items[n] = bid;
            n += 1;
        }
        if (n == mf.block_order.items.len) return;
        mf.block_order.shrinkRetainingCapacity(n);
    }
}

/// The allocator puts the callee of a `must_tail` call where the epilogue leaves it.
fn calleeStays(mf: *const mir.MFunction, iid: mir.MInstId, stable_gprs: u32, must: bool) bool {
    return switch (mf.instOperands(iid)[0].kind) {
        .symbol => true,
        .reg => |r| r == .preg and (must or stable_gprs >> @intCast(r.preg.index) & 1 != 0),
        else => false,
    };
}

/// Whether execution from instruction `first` of `block` reaches a return and does nothing else.
fn returnsFrom(mf: *const mir.MFunction, block: mir.MBlockId, first: usize) bool {
    var bid = block;
    var from = first;
    // A longer chain of empty blocks has been threaded already.
    next: for (0..4) |_| {
        for (mf.blocks.items[bid.toIndex().?].insts.items[from..]) |iid| {
            const ops = mf.instOperands(iid);
            switch (mf.insts.items[iid.toIndex().?].op) {
                .nop => {},
                .copy => if (ops.len != 2 or ops[0].kind != .reg or ops[1].kind != .reg or !mir.Reg.eql(ops[0].kind.reg, ops[1].kind.reg)) return false,
                .ret => return true,
                .jump => {
                    bid = ops[0].kind.block;
                    from = 0;
                    continue :next;
                },
                else => return false,
            }
        }
        return false;
    }
    return false;
}
