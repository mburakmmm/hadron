//! M05P/P3.1 compare/branch fusion (target-independent driver).
//!
//! A block ending in `branch_cond %c` where `%c` is the boolean result of a target compare-and-set
//! instruction in the same block, used nowhere else, becomes one `cmp_branch` terminator that
//! carries the compare's operands: the backend then emits `cmp; b.cond` (or `cbz`/`test; jcc`)
//! instead of materializing `%c` with `cset`/`setcc` and testing it again. Semantics are unchanged
//! because the compare is pure and its inputs are not redefined before the terminator (checked).
const std = @import("std");
const mir = @import("mir.zig");

/// `policy.fusable(target_opcode) bool` says which target ops are compare-and-set instructions
/// whose operand 0 is the boolean def and whose remaining operands describe the compare.
/// Returns the number of fused branches.
/// Also folds such a compare into a select (`policy.selectFused(op) ?u16` gives the fused target
/// op for a select whose operands are `[def, use cond, ...]`; the fused instruction's operands are
/// `[def, <select operands after cond>, imm compare op, <compare operands>]`; the optional
/// `policy.selectTakes(compare_op)` excludes compares that only a branch can test).
pub fn run(allocator: std.mem.Allocator, mfunc: *mir.MFunction, policy: anytype) !u32 {
    const n = mfunc.vregs.items.len;
    if (n == 0) return 0;
    const uses = try allocator.alloc(u32, n);
    defer allocator.free(uses);
    @memset(uses, 0);
    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        for (blk.insts.items) |iid| {
            for (mfunc.instOperands(iid)) |op| {
                if (op.kind != .reg or op.kind.reg != .vreg) continue;
                if (op.role == .use or op.role == .tied_def_use) uses[op.kind.reg.vreg.toIndex().?] += 1;
            }
        }
        for (blk.succ_edges.items) |edge| {
            for (mfunc.edgeArgs(edge)) |ev| uses[ev.toIndex().?] += 1;
        }
    }

    var fused: u32 = try fuseSelects(allocator, mfunc, policy, uses);
    var buf: std.ArrayList(mir.MOperand) = .empty;
    defer buf.deinit(allocator);
    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        const len = blk.insts.items.len;
        if (len < 2) continue;
        const term_id = blk.insts.items[len - 1];
        const term = mfunc.insts.items[term_id.toIndex().?];
        if (term.op != .branch_cond) continue;
        const tops = mfunc.instOperands(term_id);
        if (tops.len != 3 or tops[0].kind != .reg or tops[0].kind.reg != .vreg) continue;
        const cond = tops[0].kind.reg.vreg;
        if (uses[cond.toIndex().?] != 1) continue;

        const dp = findCompare(mfunc, blk, len - 1, cond, policy) orelse continue;
        const def_id = blk.insts.items[dp];
        const def = mfunc.insts.items[def_id.toIndex().?];
        const dops = mfunc.instOperands(def_id);

        buf.clearRetainingCapacity();
        try buf.appendSlice(allocator, tops[1..3]);
        try buf.appendSlice(allocator, dops[1..]);
        mfunc.madeFor(blk.insts.items[len - 1]);
        const new_id = try mfunc.createInst(.{
            .op = .cmp_branch,
            .target_opcode = def.target_opcode,
            .is_terminator = true,
            .clobbers_flags = true,
        }, buf.items);
        blk.insts.items[len - 1] = new_id;
        _ = blk.insts.orderedRemove(dp);
        uses[cond.toIndex().?] = 0;
        fused += 1;
    }
    return fused;
}

/// Position of the fusable compare defining `cond` before `pos` in `blk`, when its inputs are not
/// redefined between it and `pos`.
fn findCompare(mfunc: *const mir.MFunction, blk: *const mir.MBlock, pos: usize, cond: mir.VReg, policy: anytype) ?usize {
    var di: usize = pos;
    const dp: usize = while (di > 0) {
        di -= 1;
        if (definesVReg(mfunc.instOperands(blk.insts.items[di]), cond)) break di;
    } else return null;
    const def_id = blk.insts.items[dp];
    const def = mfunc.insts.items[def_id.toIndex().?];
    if (def.op != .target_op or !policy.fusable(def.target_opcode)) return null;
    if (def.has_side_effects or def.clobber_gpr_mask != 0 or def.clobber_fp_mask != 0) return null;
    const dops = mfunc.instOperands(def_id);
    if (dops.len < 2 or dops[0].role != .def or dops[0].constraint != .any_in_class) return null;
    for (dops[1..]) |o| {
        if (o.role != .use) return null;
        if (o.kind == .reg and o.kind.reg == .preg) return null;
    }
    for (blk.insts.items[dp + 1 .. pos]) |mid| {
        for (dops[1..]) |o| {
            if (o.kind == .reg and definesVReg(mfunc.instOperands(mid), o.kind.reg.vreg)) return null;
        }
    }
    return dp;
}

fn fuseSelects(allocator: std.mem.Allocator, mfunc: *mir.MFunction, policy: anytype, uses: []u32) !u32 {
    if (!@hasDecl(@TypeOf(policy), "selectFused")) return 0;
    // A target that compares once for neighbours asking the same thing can fuse more of them.
    const max_users: u32 = if (@hasDecl(@TypeOf(policy), "max_select_users")) @TypeOf(policy).max_select_users else 2;
    var fused: u32 = 0;
    var buf: std.ArrayList(mir.MOperand) = .empty;
    defer buf.deinit(allocator);
    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        var i: usize = 0;
        while (i < blk.insts.items.len) : (i += 1) {
            const sid = blk.insts.items[i];
            const sel = mfunc.insts.items[sid.toIndex().?];
            if (sel.op != .target_op) continue;
            const fused_op: u16 = policy.selectFused(sel.target_opcode) orelse continue;
            const sops = mfunc.instOperands(sid);
            if (sops.len < 2 or sops[1].role != .use or sops[1].kind != .reg or sops[1].kind.reg != .vreg) continue;
            const cond = sops[1].kind.reg.vreg;
            // A select without its compare tests the boolean instead: one compare either way. The
            // last user takes the compare itself.
            const n_uses = uses[cond.toIndex().?];
            if (n_uses == 0 or n_uses > max_users) continue;
            const dp = findCompare(mfunc, blk, i, cond, policy) orelse continue;
            const def_id = blk.insts.items[dp];
            if (@hasDecl(@TypeOf(policy), "selectTakes") and !policy.selectTakes(mfunc.insts.items[def_id.toIndex().?].target_opcode)) continue;
            const dops = mfunc.instOperands(def_id);
            buf.clearRetainingCapacity();
            try buf.append(allocator, sops[0]);
            try buf.appendSlice(allocator, sops[2..]);
            try buf.append(allocator, .{ .kind = .{ .imm_u64 = mfunc.insts.items[def_id.toIndex().?].target_opcode }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } });
            try buf.appendSlice(allocator, dops[1..]);
            const n_cmp = dops.len - 1; // `createInst` may move the operands
            var ni = sel;
            ni.target_opcode = fused_op;
            ni.clobbers_flags = true;
            mfunc.madeFor(blk.insts.items[i]);
            const new_id = try mfunc.createInst(ni, buf.items);
            blk.insts.items[i] = new_id;
            uses[cond.toIndex().?] -= 1;
            if (n_uses == 1) {
                _ = blk.insts.orderedRemove(dp);
                i -= 1; // the select moved one slot up
            } else for (buf.items[buf.items.len - n_cmp ..]) |o| {
                if (o.kind == .reg) uses[o.kind.reg.vreg.toIndex().?] += 1;
            }
            fused += 1;
        }
    }
    return fused;
}

fn definesVReg(ops: []const mir.MOperand, v: mir.VReg) bool {
    for (ops) |o| {
        if (o.kind != .reg or o.kind.reg != .vreg) continue;
        if ((o.role == .def or o.role == .early_clobber_def or o.role == .tied_def_use) and o.kind.reg.vreg.toIndex() == v.toIndex()) return true;
    }
    return false;
}

const TestPolicy = struct {
    pub fn fusable(_: TestPolicy, op: u16) bool {
        return op == 7;
    }
    pub fn selectFused(_: TestPolicy, op: u16) ?u16 {
        return if (op == 9) 10 else null;
    }
};

fn vdef(v: mir.VReg, rc: mir.RegClass) mir.MOperand {
    return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .def, .constraint = .{ .any_in_class = rc } };
}
fn vuse(v: mir.VReg, rc: mir.RegClass) mir.MOperand {
    return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .use, .constraint = .{ .any_in_class = rc } };
}
fn blkop(b: mir.MBlockId) mir.MOperand {
    return .{ .kind = .{ .block = b }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
}

test "branch_fuse: fuses a single-use same-block compare and keeps every other shape" {
    const alloc = std.testing.allocator;
    var mf = mir.MFunction.init(alloc, @fromBackingInt(@intCast(0)));
    defer mf.deinit();
    const b_fuse = try mf.createBlock();
    const b_twice = try mf.createBlock();
    const b_redef = try mf.createBlock();
    const b_other = try mf.createBlock();
    const b_t = try mf.createBlock();
    const b_e = try mf.createBlock();
    const x = try mf.newVReg(.gpr64);
    const y = try mf.newVReg(.gpr64);

    // 1. Fusable: c = cmp x, y; branch c.
    const c1 = try mf.newVReg(.gpr32);
    _ = try mf.appendInst(b_fuse, .{ .op = .target_op, .target_opcode = 7, .clobbers_flags = true }, &.{ vdef(c1, .gpr32), vuse(x, .gpr64), vuse(y, .gpr64), .{ .kind = .{ .imm_u64 = 3 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } } });
    _ = try mf.appendInst(b_fuse, .{ .op = .branch_cond, .is_terminator = true }, &.{ vuse(c1, .gpr32), blkop(b_t), blkop(b_e) });
    // 2. Result also passed on an edge: not fused.
    const c2 = try mf.newVReg(.gpr32);
    _ = try mf.appendInst(b_twice, .{ .op = .target_op, .target_opcode = 7, .clobbers_flags = true }, &.{ vdef(c2, .gpr32), vuse(x, .gpr64), vuse(y, .gpr64) });
    _ = try mf.appendInst(b_twice, .{ .op = .branch_cond, .is_terminator = true }, &.{ vuse(c2, .gpr32), blkop(b_t), blkop(b_e) });
    try mf.addEdge(b_twice, b_t, &.{c2});
    // 3. Compare input redefined before the branch: not fused.
    const c3 = try mf.newVReg(.gpr32);
    const z = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b_redef, .{ .op = .target_op, .target_opcode = 7, .clobbers_flags = true }, &.{ vdef(c3, .gpr32), vuse(z, .gpr64), vuse(y, .gpr64) });
    _ = try mf.appendInst(b_redef, .{ .op = .const_int }, &.{ vdef(z, .gpr64), .{ .kind = .{ .imm_i64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } } });
    _ = try mf.appendInst(b_redef, .{ .op = .branch_cond, .is_terminator = true }, &.{ vuse(c3, .gpr32), blkop(b_t), blkop(b_e) });
    // 4. Condition from a non-compare op: not fused.
    const c4 = try mf.newVReg(.gpr32);
    _ = try mf.appendInst(b_other, .{ .op = .target_op, .target_opcode = 8 }, &.{ vdef(c4, .gpr32), vuse(x, .gpr64) });
    _ = try mf.appendInst(b_other, .{ .op = .branch_cond, .is_terminator = true }, &.{ vuse(c4, .gpr32), blkop(b_t), blkop(b_e) });
    _ = try mf.appendInst(b_t, .{ .op = .ret, .is_terminator = true }, &.{});
    _ = try mf.appendInst(b_e, .{ .op = .ret, .is_terminator = true }, &.{});

    try std.testing.expectEqual(@as(u32, 1), try run(alloc, &mf, TestPolicy{}));
    const fb = mf.blocks.items[b_fuse.toIndex().?].insts.items;
    try std.testing.expectEqual(@as(usize, 1), fb.len);
    const t = mf.insts.items[fb[0].toIndex().?];
    try std.testing.expectEqual(mir.MOp.cmp_branch, t.op);
    try std.testing.expectEqual(@as(u16, 7), t.target_opcode);
    try std.testing.expect(t.is_terminator and t.clobbers_flags);
    const ops = mf.instOperands(fb[0]);
    try std.testing.expectEqual(@as(usize, 5), ops.len);
    try std.testing.expect(ops[0].kind.block.toIndex() == b_t.toIndex() and ops[1].kind.block.toIndex() == b_e.toIndex());
    try std.testing.expect(ops[2].kind.reg.vreg.toIndex() == x.toIndex() and ops[3].kind.reg.vreg.toIndex() == y.toIndex());
    try std.testing.expectEqual(@as(u64, 3), ops[4].kind.imm_u64);
    for ([_]mir.MBlockId{ b_twice, b_redef, b_other }) |b| {
        const items = mf.blocks.items[b.toIndex().?].insts.items;
        try std.testing.expectEqual(mir.MOp.branch_cond, mf.insts.items[items[items.len - 1].toIndex().?].op);
    }
}

test "branch_fuse: folds a compare into its one or two selects and keeps one with more" {
    const alloc = std.testing.allocator;
    var mf = mir.MFunction.init(alloc, @fromBackingInt(@intCast(0)));
    defer mf.deinit();
    const b0 = try mf.createBlock();
    const x = try mf.newVReg(.gpr64);
    const y = try mf.newVReg(.gpr64);
    const c1 = try mf.newVReg(.gpr32);
    const c2 = try mf.newVReg(.gpr32);
    const r1 = try mf.newVReg(.gpr64);
    const r2 = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 7, .clobbers_flags = true }, &.{ vdef(c1, .gpr32), vuse(x, .gpr64), vuse(y, .gpr64) });
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 7, .clobbers_flags = true }, &.{ vdef(c2, .gpr32), vuse(y, .gpr64), vuse(x, .gpr64) });
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 9 }, &.{ vdef(r1, .gpr64), vuse(c1, .gpr32), vuse(x, .gpr64), vuse(y, .gpr64) });
    // c2 feeds three selects: kept as a boolean. c3 feeds two: each gets its own copy.
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 9 }, &.{ vdef(r2, .gpr64), vuse(c2, .gpr32), vuse(r1, .gpr64), vuse(y, .gpr64) });
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 9 }, &.{ vdef(r2, .gpr64), vuse(c2, .gpr32), vuse(r2, .gpr64), vuse(x, .gpr64) });
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 9 }, &.{ vdef(r2, .gpr64), vuse(c2, .gpr32), vuse(x, .gpr64), vuse(r2, .gpr64) });
    const c3 = try mf.newVReg(.gpr32);
    const r3 = try mf.newVReg(.gpr64);
    const r4 = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 7, .clobbers_flags = true }, &.{ vdef(c3, .gpr32), vuse(r2, .gpr64), vuse(y, .gpr64) });
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 9 }, &.{ vdef(r3, .gpr64), vuse(c3, .gpr32), vuse(r1, .gpr64), vuse(y, .gpr64) });
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 9 }, &.{ vdef(r4, .gpr64), vuse(c3, .gpr32), vuse(r3, .gpr64), vuse(x, .gpr64) });
    _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{vuse(r4, .gpr64)});

    try std.testing.expectEqual(@as(u32, 3), try run(alloc, &mf, TestPolicy{}));
    const items = mf.blocks.items[b0.toIndex().?].insts.items;
    try std.testing.expectEqual(@as(usize, 8), items.len);
    for (2..5, 5..) |k, f| {
        try std.testing.expectEqual(@as(u16, 9), mf.insts.items[items[k].toIndex().?].target_opcode);
        if (f < 7) try std.testing.expectEqual(@as(u16, 10), mf.insts.items[items[f].toIndex().?].target_opcode);
    }
    const fsel = mf.insts.items[items[1].toIndex().?];
    try std.testing.expectEqual(@as(u16, 10), fsel.target_opcode);
    try std.testing.expect(fsel.clobbers_flags);
    const ops = mf.instOperands(items[1]);
    // [def r1, x, y, imm 7, x, y]
    try std.testing.expectEqual(@as(usize, 6), ops.len);
    try std.testing.expect(ops[0].kind.reg.vreg.toIndex() == r1.toIndex());
    try std.testing.expectEqual(@as(u64, 7), ops[3].kind.imm_u64);
    try std.testing.expect(ops[4].kind.reg.vreg.toIndex() == x.toIndex() and ops[5].kind.reg.vreg.toIndex() == y.toIndex());
    try std.testing.expectEqual(@as(u16, 7), mf.insts.items[items[0].toIndex().?].target_opcode);
}
