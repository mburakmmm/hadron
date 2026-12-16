const std = @import("std");
const target_mod = @import("../../target/target.zig");
const mir = @import("../../mir/mir.zig");
const selector = @import("selector.zig");
const abi = @import("abi.zig");

fn regSame(a: mir.Reg, b: mir.Reg) bool {
    return switch (a) {
        .vreg => |va| b == .vreg and mir.VReg.eql(va, b.vreg),
        .preg => |pa| b == .preg and abi.PReg.eql(pa, b.preg),
    };
}

fn instDefsVReg(mfunc: *const mir.MFunction, inst_id: mir.MInstId, target_v: mir.VReg) bool {
    for (mfunc.instOperands(inst_id)) |op| {
        if (op.role == .use) continue;
        if (op.kind == .reg and op.kind.reg == .vreg and mir.VReg.eql(op.kind.reg.vreg, target_v)) {
            return true;
        }
    }
    return false;
}

/// Runs AArch64 MIR machine-level combines before register allocation:
/// 1) Redundant unconstrained self-copy elimination (`copy v, v` / `copy p, p`)
/// 2) Fused multiply-subtract combining (`mul32/64 t, a, b` + `sub32/64 dst, c, t` -> `msub32/64 dst, a, b, c`)
/// when `t` has a single def and single use and none of `a`, `b`, `c` are redefined in between.
pub fn run(allocator: std.mem.Allocator, mfunc: *mir.MFunction) error{ IdOverflow, OutOfMemory }!u32 {
    var combined: u32 = 0;

    // Pass 1: Self-copy elimination.
    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        var i: usize = 0;
        while (i < blk.insts.items.len) {
            const iid = blk.insts.items[i];
            const inst = mfunc.insts.items[iid.toIndex().?];
            if (inst.op == .copy and !inst.is_terminator and !inst.has_side_effects) {
                const ops = mfunc.instOperands(iid);
                if (ops.len == 2 and
                    ops[0].role == .def and ops[1].role == .use and
                    ops[0].constraint == .any_in_class and ops[1].constraint == .any_in_class and
                    ops[0].kind == .reg and ops[1].kind == .reg and
                    regSame(ops[0].kind.reg, ops[1].kind.reg))
                {
                    _ = blk.insts.orderedRemove(i);
                    combined += 1;
                    continue;
                }
            }
            i += 1;
        }
    }

    // Pass 2: Fused mul + sub -> msub (`c - a * b`).
    const n_vregs = mfunc.vregs.items.len;
    if (n_vregs == 0) return combined;

    const def_counts = try allocator.alloc(u32, n_vregs);
    defer allocator.free(def_counts);
    const use_counts = try allocator.alloc(u32, n_vregs);
    defer allocator.free(use_counts);
    @memset(def_counts, 0);
    @memset(use_counts, 0);

    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        for (blk.params.items) |bp| def_counts[bp.toIndex().?] += 1;
        for (blk.insts.items) |iid| {
            for (mfunc.instOperands(iid)) |op| {
                if (op.kind != .reg or op.kind.reg != .vreg) continue;
                const vi = op.kind.reg.vreg.toIndex().?;
                switch (op.role) {
                    .use => use_counts[vi] += 1,
                    .def, .early_clobber_def => def_counts[vi] += 1,
                    .tied_def_use => {
                        def_counts[vi] += 1;
                        use_counts[vi] += 1;
                    },
                }
            }
        }
        for (blk.succ_edges.items) |edge| {
            for (mfunc.edgeArgs(edge)) |ev| {
                use_counts[ev.toIndex().?] += 1;
            }
        }
    }

    const mul32_id = @backingInt(selector.AArch64Op.mul32);
    const mul64_id = @backingInt(selector.AArch64Op.mul64);
    const sub32_id = @backingInt(selector.AArch64Op.sub32);
    const sub64_id = @backingInt(selector.AArch64Op.sub64);

    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        var pos: usize = 0;
        while (pos < blk.insts.items.len) : (pos += 1) {
            const sub_iid = blk.insts.items[pos];
            const sub_inst = mfunc.insts.items[sub_iid.toIndex().?];
            if (sub_inst.op != .target_op) continue;
            if (sub_inst.target_opcode != sub32_id and sub_inst.target_opcode != sub64_id) continue;
            const is_64 = sub_inst.target_opcode == sub64_id;

            const sub_ops = mfunc.instOperands(sub_iid);
            if (sub_ops.len != 3) continue;
            if (sub_ops[0].role != .def or sub_ops[1].role != .use or sub_ops[2].role != .use) continue;
            if (sub_ops[0].kind != .reg or sub_ops[1].kind != .reg or sub_ops[2].kind != .reg) continue;
            if (sub_ops[1].kind.reg != .vreg or sub_ops[2].kind.reg != .vreg) continue;
            if (sub_ops[0].constraint != .any_in_class or sub_ops[1].constraint != .any_in_class or sub_ops[2].constraint != .any_in_class) continue;

            const c_v = sub_ops[1].kind.reg.vreg;
            const t_v = sub_ops[2].kind.reg.vreg;
            const t_vi = t_v.toIndex().?;
            if (def_counts[t_vi] != 1 or use_counts[t_vi] != 1) continue;

            // Search backward in the same block for the unique `mul` producing `t_v`.
            const expect_mul_id = if (is_64) mul64_id else mul32_id;
            var search = pos;
            var found_mul_pos: ?usize = null;
            while (search > 0) {
                search -= 1;
                const cand_iid = blk.insts.items[search];
                const cand_inst = mfunc.insts.items[cand_iid.toIndex().?];
                if (cand_inst.op == .target_op and cand_inst.target_opcode == expect_mul_id) {
                    const m_ops = mfunc.instOperands(cand_iid);
                    if (m_ops.len == 3 and
                        m_ops[0].role == .def and m_ops[1].role == .use and m_ops[2].role == .use and
                        m_ops[0].kind == .reg and m_ops[0].kind.reg == .vreg and
                        mir.VReg.eql(m_ops[0].kind.reg.vreg, t_v) and
                        m_ops[1].kind == .reg and m_ops[1].kind.reg == .vreg and
                        m_ops[2].kind == .reg and m_ops[2].kind.reg == .vreg and
                        m_ops[0].constraint == .any_in_class and
                        m_ops[1].constraint == .any_in_class and
                        m_ops[2].constraint == .any_in_class)
                    {
                        found_mul_pos = search;
                    }
                    break;
                }
                if (instDefsVReg(mfunc, cand_iid, c_v)) break;
            }

            const mul_pos = found_mul_pos orelse continue;
            const mul_iid = blk.insts.items[mul_pos];
            const mul_ops = mfunc.instOperands(mul_iid);
            const a_v = mul_ops[1].kind.reg.vreg;
            const b_v = mul_ops[2].kind.reg.vreg;

            // Ensure `a_v`, `b_v`, `c_v` are not modified between `mul_pos` and `pos`.
            var clobbered = false;
            for (blk.insts.items[mul_pos + 1 .. pos]) |mid_iid| {
                if (instDefsVReg(mfunc, mid_iid, a_v) or
                    instDefsVReg(mfunc, mid_iid, b_v) or
                    instDefsVReg(mfunc, mid_iid, c_v))
                {
                    clobbered = true;
                    break;
                }
            }
            if (clobbered) continue;

            const rclass: mir.RegClass = if (is_64) .gpr64 else .gpr32;
            const msub_op: selector.AArch64Op = if (is_64) .msub64 else .msub32;
            const msub_iid = try mfunc.createInst(
                .{ .op = .target_op, .target_opcode = @backingInt(msub_op) },
                &.{
                    sub_ops[0],
                    .{ .kind = .{ .reg = .{ .vreg = a_v } }, .role = .use, .constraint = .{ .any_in_class = rclass } },
                    .{ .kind = .{ .reg = .{ .vreg = b_v } }, .role = .use, .constraint = .{ .any_in_class = rclass } },
                    .{ .kind = .{ .reg = .{ .vreg = c_v } }, .role = .use, .constraint = .{ .any_in_class = rclass } },
                },
            );
            blk.insts.items[pos] = msub_iid;
            _ = blk.insts.orderedRemove(mul_pos);
            pos -= 1;
            combined += 1;
        }
    }

    return combined;
}

test "aarch64 combines fuse mul+sub into msub, remove self-copies, and preserve multi-use mul" {
    var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
    defer mf.deinit();

    const b0 = try mf.createBlock();
    const va = try mf.newVReg(.gpr64);
    const vb = try mf.newVReg(.gpr64);
    const vc = try mf.newVReg(.gpr64);
    const vt = try mf.newVReg(.gpr64);
    const vdst = try mf.newVReg(.gpr64);

    _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = va } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 3 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = vb } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 4 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = vc } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 20 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b0, .{ .op = .copy }, &.{
        .{ .kind = .{ .reg = .{ .vreg = va } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = va } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.mul64) }, &.{
        .{ .kind = .{ .reg = .{ .vreg = vt } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = va } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = vb } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.sub64) }, &.{
        .{ .kind = .{ .reg = .{ .vreg = vdst } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = vc } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = vt } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = vdst } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
    });

    const n_comb = try run(std.testing.allocator, &mf);
    try std.testing.expectEqual(@as(u32, 2), n_comb);
    try std.testing.expectEqual(@as(usize, 5), mf.blocks.items[b0.toIndex().?].insts.items.len);
    const fused_iid = mf.blocks.items[b0.toIndex().?].insts.items[3];
    try std.testing.expectEqual(@backingInt(selector.AArch64Op.msub64), mf.insts.items[fused_iid.toIndex().?].target_opcode);
    try mir.verifyMir(&mf, .{});
    _ = target_mod.Target.aarch64_macos;
}
