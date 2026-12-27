//! P5.3: a copy between two virtual registers that are each written once is the same value under
//! another name. Every use of the copy reads the original instead and the copy goes away. Without this
//! both stay live and the allocator needs two registers and a move whenever the original is read
//! after the copy.
//!
//! The use is dominated by the copy and the copy by the original, so no path writes the original
//! again between them without passing the copy again.
const std = @import("std");
const mir = @import("mir.zig");

/// Returns the number of copies removed.
pub fn run(allocator: std.mem.Allocator, mfunc: *mir.MFunction) error{OutOfMemory}!u32 {
    const n = mfunc.vregs.items.len;
    const any = for (mfunc.block_order.items) |bid| {
        const found = for (mfunc.blocks.items[bid.toIndex().?].insts.items) |iid| {
            if (candidate(mfunc, iid) != null) break true;
        } else false;
        if (found) break true;
    } else false;
    if (!any) return 0;

    const defs = try allocator.alloc(u8, n);
    defer allocator.free(defs);
    @memset(defs, 0);
    // The register to read instead; itself where nothing changes.
    const source = try allocator.alloc(mir.VReg, n);
    defer allocator.free(source);
    for (source, 0..) |*s, i| s.* = @fromBackingInt(@intCast(i));
    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        for (blk.params.items) |p| defs[p.toIndex().?] +|= 1;
        for (blk.insts.items) |iid| for (mfunc.instOperands(iid)) |o| {
            if (o.kind == .reg and o.kind.reg == .vreg and o.role != .use) defs[o.kind.reg.vreg.toIndex().?] +|= 1;
        };
    }
    var removed: u32 = 0;
    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        var kept: usize = 0;
        for (blk.insts.items) |iid| {
            if (candidate(mfunc, iid)) |c| if (defs[c.dst.toIndex().?] == 1 and defs[c.src.toIndex().?] == 1) {
                source[c.dst.toIndex().?] = c.src;
                removed += 1;
                continue;
            };
            blk.insts.items[kept] = iid;
            kept += 1;
        }
        blk.insts.shrinkRetainingCapacity(kept);
    }
    if (removed == 0) return 0;
    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        for (blk.insts.items) |iid| {
            const span = mfunc.insts.items[iid.toIndex().?].operands;
            for (mfunc.operand_pool.items[span.start..][0..span.len]) |*o| {
                if (o.kind == .reg and o.kind.reg == .vreg and o.role == .use) o.kind.reg.vreg = root(source, o.kind.reg.vreg);
            }
        }
        for (blk.succ_edges.items) |e| {
            for (mfunc.edge_arg_pool.items[e.args.start..][0..e.args.len]) |*v| v.* = root(source, v.*);
        }
    }
    return removed;
}

const Copy = struct { dst: mir.VReg, src: mir.VReg };

/// A plain copy between virtual registers of one class.
fn candidate(mfunc: *const mir.MFunction, iid: mir.MInstId) ?Copy {
    const inst = mfunc.insts.items[iid.toIndex().?];
    if (inst.op != .copy or inst.is_terminator or inst.has_side_effects) return null;
    const ops = mfunc.instOperands(iid);
    if (ops.len != 2 or ops[0].role != .def or ops[1].role != .use) return null;
    for (ops) |o| if (o.kind != .reg or o.kind.reg != .vreg or o.constraint != .any_in_class) return null;
    const c: Copy = .{ .dst = ops[0].kind.reg.vreg, .src = ops[1].kind.reg.vreg };
    if (mfunc.vregs.items[c.dst.toIndex().?] != mfunc.vregs.items[c.src.toIndex().?]) return null;
    if (ops[0].constraint.any_in_class != ops[1].constraint.any_in_class) return null;
    return if (mir.VReg.eql(c.dst, c.src)) null else c;
}

/// Copies of copies: the sources never form a cycle, as each is defined before its copy.
fn root(source: []mir.VReg, v: mir.VReg) mir.VReg {
    var r = v;
    while (!mir.VReg.eql(source[r.toIndex().?], r)) r = source[r.toIndex().?];
    source[v.toIndex().?] = r;
    return r;
}

test "copies of single-definition registers disappear, chains included; others stay" {
    const alloc = std.testing.allocator;
    var mf = mir.MFunction.init(alloc, @fromBackingInt(@intCast(0)));
    defer mf.deinit();
    const b0 = try mf.createBlock();
    const reg = struct {
        fn f(v: mir.VReg, role: mir.OperandRole, rc: mir.RegClass) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = role, .constraint = .{ .any_in_class = rc } };
        }
    }.f;
    const a = try mf.newVReg(.gpr64);
    const b = try mf.newVReg(.gpr64);
    const c = try mf.newVReg(.gpr64);
    const twice = try mf.newVReg(.gpr64);
    const narrow = try mf.newVReg(.gpr32);
    _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{ reg(a, .def, .gpr64), .{ .kind = .{ .imm_i64 = 7 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } } });
    _ = try mf.appendInst(b0, .{ .op = .copy }, &.{ reg(b, .def, .gpr64), reg(a, .use, .gpr64) });
    _ = try mf.appendInst(b0, .{ .op = .copy }, &.{ reg(c, .def, .gpr64), reg(b, .use, .gpr64) });
    _ = try mf.appendInst(b0, .{ .op = .copy }, &.{ reg(twice, .def, .gpr64), reg(c, .use, .gpr64) });
    _ = try mf.appendInst(b0, .{ .op = .copy }, &.{ reg(twice, .def, .gpr64), reg(a, .use, .gpr64) });
    _ = try mf.appendInst(b0, .{ .op = .copy }, &.{ reg(narrow, .def, .gpr32), reg(c, .use, .gpr32) });
    const last = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{ reg(c, .use, .gpr64), reg(twice, .use, .gpr64), reg(narrow, .use, .gpr32) });
    try std.testing.expectEqual(@as(u32, 2), try run(alloc, &mf));
    try std.testing.expectEqual(@as(usize, 5), mf.blocks.items[0].insts.items.len);
    try std.testing.expect(mir.VReg.eql(a, mf.instOperands(last)[0].kind.reg.vreg));
    try std.testing.expect(mir.VReg.eql(twice, mf.instOperands(last)[1].kind.reg.vreg));
    try std.testing.expectEqual(@as(u32, 0), try run(alloc, &mf));
}
