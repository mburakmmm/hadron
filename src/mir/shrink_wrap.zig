//! P6.R3 early returns without a frame: `if (n < 2) return n;` in front of the part that calls.
//!
//! Recursive functions return at once in about half of their calls. When the way there touches no
//! callee-saved register and no stack, the prologue moves behind it, to one block every other path
//! passes. Two steps: before register allocation `split` gives the values that pass this block a new
//! name there, so that the early part keeps its values in the argument registers; afterwards `check`
//! finds out whether the early part really needs no frame.
const std = @import("std");
const abi = @import("../targets/aarch64/abi.zig");
const mir = @import("mir.zig");

/// Blocks in front of the prologue, early returns not counted.
const max_chain = 6;
/// Size of a return block that is copied for the early way out.
const max_return_insts = 6;

const Preds = []u32;

/// Where a register gets its value in front of the prologue.
const Def = union(enum) { none, param, inst: mir.MInstId };

fn lastInst(mf: *const mir.MFunction, b: mir.MBlockId) mir.MInst {
    const items = mf.blocks.items[b.toIndex().?].insts.items;
    return mf.insts.items[items[items.len - 1].toIndex().?];
}

fn hasCall(mf: *const mir.MFunction, b: mir.MBlockId) bool {
    for (mf.blocks.items[b.toIndex().?].insts.items) |iid| if (mf.insts.items[iid.toIndex().?].is_call) return true;
    return false;
}

fn returns(mf: *const mir.MFunction, b: mir.MBlockId) bool {
    return lastInst(mf, b).op == .ret and !hasCall(mf, b);
}

/// The successor of `b` that returns, when `b` ends in a two-way branch and the other one goes on.
fn earlyExit(mf: *const mir.MFunction, b: mir.MBlockId, preds: Preds) ?usize {
    const succs = mf.blocks.items[b.toIndex().?].succ_edges.items;
    const op = lastInst(mf, b).op;
    if (succs.len != 2 or (op != .branch_cond and op != .cmp_branch) or hasCall(mf, b)) return null;
    if (mir.MBlockId.eql(succs[0].target, succs[1].target)) return null;
    for (succs, 0..) |e, k| {
        if (!returns(mf, e.target) or returns(mf, succs[1 - k].target)) continue;
        const own = preds[e.target.toIndex().?] == 1;
        if (own or mf.blocks.items[e.target.toIndex().?].insts.items.len <= max_return_insts) return k;
    }
    return null;
}

fn retarget(mf: *mir.MFunction, b: mir.MBlockId, k: usize, to: mir.MBlockId) void {
    const blk = &mf.blocks.items[b.toIndex().?];
    const old = blk.succ_edges.items[k].target;
    blk.succ_edges.items[k].target = to;
    const term = mf.insts.items[blk.insts.items[blk.insts.items.len - 1].toIndex().?];
    for (mf.operand_pool.items[term.operands.start..][0..term.operands.len]) |*o| {
        if (o.kind == .block and mir.MBlockId.eql(o.kind.block, old)) o.kind = .{ .block = to };
    }
}

fn regOperand(v: mir.VReg, role: mir.OperandRole, class: mir.RegClass) mir.MOperand {
    return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = role, .constraint = .{ .any_in_class = class } };
}

/// Copies return block `src` with new registers for everything it defines.
fn cloneReturn(allocator: std.mem.Allocator, mf: *mir.MFunction, src: mir.MBlockId) !mir.MBlockId {
    const dst = try mf.createBlock();
    var map: std.AutoHashMapUnmanaged(mir.VReg, mir.VReg) = .empty;
    defer map.deinit(allocator);
    for (0..mf.blocks.items[src.toIndex().?].params.items.len) |k| {
        const p = mf.blocks.items[src.toIndex().?].params.items[k];
        try map.put(allocator, p, try mf.addBlockParam(dst, mf.vregs.items[p.toIndex().?]));
    }
    var ops: std.ArrayList(mir.MOperand) = .empty;
    defer ops.deinit(allocator);
    for (0..mf.blocks.items[src.toIndex().?].insts.items.len) |k| {
        const iid = mf.blocks.items[src.toIndex().?].insts.items[k];
        ops.clearRetainingCapacity();
        try ops.appendSlice(allocator, mf.instOperands(iid));
        for (ops.items) |*o| {
            if (o.kind != .reg or o.kind.reg != .vreg) continue;
            const v = o.kind.reg.vreg;
            if ((o.role == .def or o.role == .early_clobber_def) and !map.contains(v)) try map.put(allocator, v, try mf.newVReg(mf.vregs.items[v.toIndex().?]));
            if (map.get(v)) |n| o.kind.reg = .{ .vreg = n };
        }
        mf.madeFor(iid);
        _ = try mf.appendInst(dst, mf.insts.items[iid.toIndex().?], ops.items);
    }
    return dst;
}

/// Before register allocation. Sets `mf.prologue_at` when there is an early way out.
pub fn split(allocator: std.mem.Allocator, mf: *mir.MFunction) error{ OutOfMemory, IdOverflow }!void {
    if (!mf.has_calls) return;
    const preds = try allocator.alloc(u32, mf.blocks.items.len);
    defer allocator.free(preds);
    @memset(preds, 0);
    for (mf.block_order.items) |b| {
        for (mf.blocks.items[b.toIndex().?].succ_edges.items) |e| preds[e.target.toIndex().?] += 1;
    }
    var chain: [max_chain]mir.MBlockId = undefined;
    // The successor that returns; null where the only successor goes on.
    var exits: [max_chain]?usize = undefined;
    var n: usize = 0;
    var cur = mf.block_order.items[0];
    if (preds[cur.toIndex().?] != 0) return;
    var used: usize = 0; // up to the last early return
    while (n < max_chain) {
        const succs = mf.blocks.items[cur.toIndex().?].succ_edges.items;
        exits[n] = earlyExit(mf, cur, preds);
        if (exits[n] == null and (succs.len != 1 or hasCall(mf, cur) or preds[succs[0].target.toIndex().?] != 1)) break;
        chain[n] = cur;
        n += 1;
        if (exits[n - 1] != null) used = n;
        cur = succs[if (exits[n - 1]) |k| 1 - k else 0].target;
        if (preds[cur.toIndex().?] != 1) break;
    }
    n = used;
    if (n == 0) return;
    cur = mf.blocks.items[chain[n - 1].toIndex().?].succ_edges.items[1 - exits[n - 1].?].target;

    // Values made in front of `cur` and needed behind it.
    const n_vregs = mf.vregs.items.len;
    const early_def = try allocator.alloc(Def, n_vregs);
    defer allocator.free(early_def);
    @memset(early_def, .none);
    for (chain[0..n]) |t| {
        const blk = &mf.blocks.items[t.toIndex().?];
        for (blk.params.items) |p| early_def[p.toIndex().?] = .param;
        for (blk.insts.items) |iid| for (mf.instOperands(iid)) |o| {
            if (o.kind == .reg and o.kind.reg == .vreg and o.role != .use) early_def[o.kind.reg.vreg.toIndex().?] = .{ .inst = iid };
        };
    }
    const early = try allocator.alloc(bool, mf.blocks.items.len);
    defer allocator.free(early);
    @memset(early, false);
    for (chain[0..n], exits[0..n]) |t, k| {
        early[t.toIndex().?] = true;
        const e = mf.blocks.items[t.toIndex().?].succ_edges.items[k orelse continue].target;
        if (preds[e.toIndex().?] == 1) early[e.toIndex().?] = true;
    }
    const renamed = try allocator.alloc(mir.VReg, n_vregs);
    defer allocator.free(renamed);
    @memset(renamed, .invalid);
    var moved: std.ArrayList(mir.VReg) = .empty;
    defer moved.deinit(allocator);
    for (mf.block_order.items) |b| {
        if (early[b.toIndex().?]) continue;
        const blk = &mf.blocks.items[b.toIndex().?];
        for (blk.insts.items) |iid| for (mf.instOperands(iid)) |o| {
            if (o.kind == .reg and o.kind.reg == .vreg) try note(allocator, mf, o.kind.reg.vreg, early_def, renamed, &moved);
        };
        for (blk.succ_edges.items) |e| for (0..e.args.len) |k| {
            try note(allocator, mf, mf.edgeArgs(e)[k], early_def, renamed, &moved);
        };
    }
    for (moved.items) |v| if (mf.vregs.items[v.toIndex().?] == .flags) return;

    for (chain[0..n], exits[0..n]) |t, k| {
        var e = mf.blocks.items[t.toIndex().?].succ_edges.items[k orelse continue].target;
        if (preds[e.toIndex().?] != 1) {
            moveBehind(mf, e, null); // often between a loop and its latch
            e = try cloneReturn(allocator, mf, e);
            retarget(mf, t, k.?, e);
        }
        try noteEarly(mf, e);
        // In front of every call, or the allocator takes its values to live across them.
        moveBehind(mf, e, t);
    }
    for (chain[0..n]) |t| try noteEarly(mf, t);
    const last = chain[n - 1];
    const on = 1 - exits[n - 1].?;
    var body: std.ArrayList(mir.MInstId) = .empty;
    defer body.deinit(allocator);
    mf.cur_loc = 0;
    for (moved.items) |v| {
        const def = early_def[v.toIndex().?];
        const class = mf.vregs.items[v.toIndex().?];
        const to = renamed[v.toIndex().?];
        if (def == .inst and mf.insts.items[def.inst.toIndex().?].op == .const_int) {
            const imm = mf.instOperands(def.inst)[1];
            try body.append(allocator, try mf.createInst(mf.insts.items[def.inst.toIndex().?], &.{ regOperand(to, .def, class), imm }));
        } else try body.append(allocator, try mf.createInst(.{ .op = .copy }, &.{ regOperand(to, .def, class), regOperand(v, .use, class) }));
    }
    // Renames behind the new prologue, clones and all: the early blocks are the only exception.
    for (mf.block_order.items) |b| {
        const bi = b.toIndex().?;
        if (bi >= early.len or early[bi]) continue;
        for (mf.blocks.items[bi].insts.items) |iid| {
            const span = mf.insts.items[iid.toIndex().?].operands;
            for (mf.operand_pool.items[span.start..][0..span.len]) |*o| {
                if (o.kind == .reg and o.kind.reg == .vreg) o.kind.reg = .{ .vreg = newName(renamed, o.kind.reg.vreg) };
            }
        }
        for (mf.blocks.items[bi].succ_edges.items) |e| {
            for (mf.edge_arg_pool.items[e.args.start..][0..e.args.len]) |*a| a.* = newName(renamed, a.*);
        }
    }
    if (preds[cur.toIndex().?] == 1) {
        const old = &mf.blocks.items[cur.toIndex().?].insts;
        try body.appendSlice(allocator, old.items);
        old.clearRetainingCapacity();
        try old.appendSlice(mf.allocator, body.items);
        mf.prologue_at = cur;
        return;
    }
    // The other way is also reached from elsewhere (a loop): it gets a block in front.
    const pre = try mf.createBlock();
    moveBehind(mf, pre, mf.blocks.items[last.toIndex().?].succ_edges.items[1 - on].target);
    const args = mf.blocks.items[last.toIndex().?].succ_edges.items[on].args;
    retarget(mf, last, on, pre);
    mf.blocks.items[last.toIndex().?].succ_edges.items[on].args = .empty;
    try mf.blocks.items[pre.toIndex().?].insts.appendSlice(mf.allocator, body.items);
    _ = try mf.appendInst(pre, .{ .op = .jump, .is_terminator = true }, &.{.{ .kind = .{ .block = cur }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } }});
    try mf.blocks.items[pre.toIndex().?].succ_edges.append(mf.allocator, .{ .target = cur, .args = args });
    mf.prologue_at = pre;
}

fn note(allocator: std.mem.Allocator, mf: *mir.MFunction, v: mir.VReg, early_def: []const Def, renamed: []mir.VReg, moved: *std.ArrayList(mir.VReg)) !void {
    const i = v.toIndex().?;
    if (i >= early_def.len or early_def[i] == .none or renamed[i].toIndex() != null) return;
    renamed[i] = try mf.newVReg(mf.vregs.items[i]);
    try moved.append(allocator, v);
}

fn noteEarly(mf: *mir.MFunction, b: mir.MBlockId) error{OutOfMemory}!void {
    const blk = &mf.blocks.items[b.toIndex().?];
    try mf.early_vregs.appendSlice(mf.allocator, blk.params.items);
    for (blk.insts.items) |iid| for (mf.instOperands(iid)) |o| {
        if (o.kind == .reg and o.kind.reg == .vreg) try mf.early_vregs.append(mf.allocator, o.kind.reg.vreg);
    };
}

/// Moves `b` in the layout: behind `after`, or to the end.
fn moveBehind(mf: *mir.MFunction, b: mir.MBlockId, after: ?mir.MBlockId) void {
    const order = &mf.block_order;
    _ = order.orderedRemove(position(mf, b));
    order.insertAssumeCapacity(if (after) |a| position(mf, a) + 1 else order.items.len, b);
}

fn position(mf: *const mir.MFunction, b: mir.MBlockId) usize {
    return for (mf.block_order.items, 0..) |x, i| {
        if (mir.MBlockId.eql(x, b)) break i;
    } else unreachable;
}

fn newName(renamed: []const mir.VReg, v: mir.VReg) mir.VReg {
    const i = v.toIndex().?;
    return if (i < renamed.len and renamed[i].toIndex() != null) renamed[i] else v;
}

/// After register allocation: the blocks that run without a frame, by block index, or null when the
/// prologue has to stay at the start. `stack_ops` are the target operations on stack arguments.
pub fn check(allocator: std.mem.Allocator, mf: *const mir.MFunction, saved_gprs: u32, saved_fps: u32, stack_ops: []const u16) error{OutOfMemory}!?[]bool {
    const at = mf.prologue_at orelse return null;
    const early = try allocator.alloc(bool, mf.blocks.items.len);
    var keep = false;
    defer if (!keep) allocator.free(early);
    @memset(early, false);
    var work: std.ArrayList(mir.MBlockId) = .empty;
    defer work.deinit(allocator);
    const entry = mf.block_order.items[0];
    if (mir.MBlockId.eql(entry, at)) return null;
    early[entry.toIndex().?] = true;
    try work.append(allocator, entry);
    var found = false;
    while (work.pop()) |b| {
        for (mf.blocks.items[b.toIndex().?].insts.items) |iid| {
            const inst = mf.insts.items[iid.toIndex().?];
            if (inst.is_call and !inst.is_terminator) return null;
            if (inst.op == .spill_store or inst.op == .spill_reload or inst.op == .jump_table) return null;
            if (inst.op == .target_op and std.mem.findScalar(u16, stack_ops, inst.target_opcode) != null) return null;
            for (mf.instOperands(iid)) |o| switch (o.kind) {
                .frame_slot => return null,
                .reg => |r| {
                    if (r != .preg) return null;
                    const mask = if (r.preg.bank == .gpr) saved_gprs else if (r.preg.bank == .fp) saved_fps else 0;
                    if (r.preg.index < 32 and mask >> @intCast(r.preg.index) & 1 != 0) return null;
                },
                else => {},
            };
        }
        for (mf.blocks.items[b.toIndex().?].succ_edges.items) |e| {
            if (mir.MBlockId.eql(e.target, at)) {
                found = true;
                continue;
            }
            if (early[e.target.toIndex().?]) continue;
            early[e.target.toIndex().?] = true;
            try work.append(allocator, e.target);
        }
    }
    if (!found) return null;
    // Nothing behind the prologue leads back in front of it, or to it again.
    for (mf.block_order.items) |b| {
        if (early[b.toIndex().?]) continue;
        for (mf.blocks.items[b.toIndex().?].succ_edges.items) |e| {
            if (early[e.target.toIndex().?] or mir.MBlockId.eql(e.target, at)) return null;
        }
    }
    keep = true;
    return early;
}
