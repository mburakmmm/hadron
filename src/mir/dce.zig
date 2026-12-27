//! Target-independent MIR dead-definition removal (M05P/P3.2).
const std = @import("std");
const mir = @import("mir.zig");

/// Removes `const_int`, `const_fp` and unconstrained vreg `copy` instructions whose only definition is a vreg
/// with no uses, and unused instances of the target operations `pure_ops` (M05P/P3.2: constants folded into immediates or addressing modes leave their
/// materialization unused). Repeats until no more instructions die. Returns the number removed.
pub fn removeDeadConstDefs(allocator: std.mem.Allocator, mfunc: *mir.MFunction, pure_ops: []const u16) error{OutOfMemory}!u32 {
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
    var removed: u32 = 0;
    var changed = true;
    while (changed) {
        changed = false;
        for (mfunc.block_order.items) |bid| {
            const blk = &mfunc.blocks.items[bid.toIndex().?];
            var i: usize = blk.insts.items.len;
            while (i > 0) {
                i -= 1;
                const iid = blk.insts.items[i];
                const inst = mfunc.insts.items[iid.toIndex().?];
                if (inst.is_terminator or inst.has_side_effects) continue;
                const ops = mfunc.instOperands(iid);
                // The address of a frame slot is as pure as a constant.
                const slot_addr = inst.op == .target_op and ops.len == 2 and ops[1].kind == .frame_slot;
                const pure = slot_addr or (inst.op == .target_op and std.mem.indexOfScalar(u16, pure_ops, inst.target_opcode) != null);
                if (inst.op != .const_int and inst.op != .const_fp and inst.op != .copy and !pure) continue;
                if (ops.len == 0 or ops[0].role != .def or ops[0].kind != .reg or ops[0].kind.reg != .vreg) continue;
                if (ops[0].constraint != .any_in_class) continue;
                var dead = uses[ops[0].kind.reg.vreg.toIndex().?] == 0;
                for (ops[1..]) |o| {
                    if (o.role != .use) dead = false;
                    if (o.kind == .reg and (o.kind.reg != .vreg or o.constraint != .any_in_class)) dead = false;
                }
                if (!dead) continue;
                for (ops[1..]) |o| {
                    if (o.kind == .reg) uses[o.kind.reg.vreg.toIndex().?] -= 1;
                }
                _ = blk.insts.orderedRemove(i);
                removed += 1;
                changed = true;
            }
        }
    }
    return removed;
}

test "removeDeadConstDefs drops unused constant chains and keeps used or constrained ones" {
    var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
    defer mf.deinit();
    const b0 = try mf.createBlock();
    const k = try mf.newVReg(.gpr64);
    const kc = try mf.newVReg(.gpr64);
    const live = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = k } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 7 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b0, .{ .op = .copy }, &.{
        .{ .kind = .{ .reg = .{ .vreg = kc } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = k } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = live } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 9 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = live } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    // `kc` is unused, which makes `k` unused: both go; `live` stays.
    try std.testing.expectEqual(@as(u32, 2), try removeDeadConstDefs(std.testing.allocator, &mf, &.{}));
    try std.testing.expectEqual(@as(usize, 2), mf.blocks.items[b0.toIndex().?].insts.items.len);
}
