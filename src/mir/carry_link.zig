//! P6.R14: additions and subtractions of one chain pass their carry in the flags.
//!
//! The selectors write every link as `[def sum, early_clobber_def carry | imm 0, use a, use b | imm,
//! use carry in | imm 0, imm mode]`. On its own a link copies its carry in from a register to the
//! flags and its carry out back. This pass runs last, on the final order and registers. Where the
//! register that carries over is still untouched and every instruction in between is known to leave
//! the flags alone, the second link takes them as they are (`from_flags`); when nobody else reads the
//! register, the first one stops writing it (`!to_reg`).
const std = @import("std");
const mir = @import("mir.zig");

/// The last operand of a link.
pub const Mode = packed struct(u64) {
    sub: bool = false,
    /// The carry out is read once.
    once: bool = false,
    from_flags: bool = false,
    to_reg: bool = true,
    _: u60 = 0,

    pub fn of(ops: []const mir.MOperand) Mode {
        return @bitCast(ops[5].kind.imm_u64);
    }
};

fn sameReg(a: mir.MOperand, b: mir.MOperand) bool {
    return a.kind == .reg and b.kind == .reg and a.kind.reg == .preg and b.kind.reg == .preg and std.meta.eql(a.kind.reg.preg, b.kind.reg.preg);
}

/// `policy.isLink(inst)` names the links, `policy.keepsFlags(inst, operands)` the instructions whose
/// emitted code never writes a flag. Returns the number of carries that stay in the flags.
pub fn run(mf: *mir.MFunction, policy: anytype) u32 {
    if (!mf.has_carry_links) return 0;
    var linked: u32 = 0;
    for (mf.block_order.items) |bid| {
        const insts = mf.blocks.items[bid.toIndex().?].insts.items;
        // The last link, while its carry is in the flags and in its register.
        var last: ?[]mir.MOperand = null;
        var read = false;
        for (insts) |iid| {
            const inst = mf.insts.items[iid.toIndex().?];
            const ops = inst.operands.slice(mir.MOperand, mf.operand_pool.items);
            if (policy.isLink(inst)) {
                const own = @constCast(ops);
                if (last) |p| {
                    const from = Mode.of(p);
                    var to = Mode.of(own);
                    if (sameReg(p[1], own[4]) and from.sub == to.sub) {
                        to.from_flags = true;
                        own[5].kind.imm_u64 = @bitCast(to);
                        linked += 1;
                        if (from.once and !read) {
                            var m = from;
                            m.to_reg = false;
                            p[5].kind.imm_u64 = @bitCast(m);
                        }
                    }
                }
                last = if (own[1].kind == .reg) own else null;
                read = false;
                continue;
            }
            const p = last orelse continue;
            if (!policy.keepsFlags(inst, ops) or inst.clobbers_flags or inst.clobber_gpr_mask != 0) {
                last = null;
                continue;
            }
            for (ops) |o| if (sameReg(o, p[1])) {
                if (o.role == .use) read = true else last = null;
            };
        }
    }
    return linked;
}

test "P6.R14 carry_link: only an untouched carry stays in the flags" {
    const gpa = std.testing.allocator;
    const Policy = struct {
        pub fn isLink(_: @This(), i: mir.MInst) bool {
            return i.op == .target_op and i.target_opcode == 1;
        }
        pub fn keepsFlags(_: @This(), i: mir.MInst, _: []const mir.MOperand) bool {
            return i.op == .copy;
        }
    };
    const R = struct {
        fn reg(i: u8, role: mir.OperandRole) mir.MOperand {
            const p = @import("../targets/aarch64/abi.zig").PReg.gpr(@intCast(i));
            return .{ .kind = .{ .reg = .{ .preg = p } }, .role = role, .constraint = .{ .any_in_class = .gpr64 } };
        }
        fn imm(v: u64) mir.MOperand {
            return .{ .kind = .{ .imm_u64 = v }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
        }
    };
    const Between = enum { nothing, copy, reads, overwrites, flags, other_kind };
    for ([_]Between{ .nothing, .copy, .reads, .overwrites, .flags, .other_kind }) |b| {
        var mf = mir.MFunction.init(gpa, .invalid);
        defer mf.deinit();
        mf.has_carry_links = true;
        const blk = try mf.createBlock();
        const once: u64 = @bitCast(Mode{ .once = true });
        const first = try mf.appendInst(blk, .{ .op = .target_op, .target_opcode = 1, .clobbers_flags = true }, &.{ R.reg(1, .def), R.reg(2, .early_clobber_def), R.reg(3, .use), R.reg(4, .use), R.imm(0), R.imm(once) });
        switch (b) {
            .nothing, .other_kind => {},
            .copy => _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ R.reg(5, .def), R.reg(6, .use) }),
            .reads => _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ R.reg(5, .def), R.reg(2, .use) }),
            .overwrites => _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ R.reg(2, .def), R.reg(6, .use) }),
            .flags => _ = try mf.appendInst(blk, .{ .op = .target_op, .target_opcode = 2 }, &.{ R.reg(5, .def), R.reg(6, .use) }),
        }
        const second = try mf.appendInst(blk, .{ .op = .target_op, .target_opcode = 1, .clobbers_flags = true }, &.{ R.reg(1, .def), R.imm(0), R.reg(3, .use), R.reg(4, .use), R.reg(2, .use), R.imm(@bitCast(Mode{ .sub = b == .other_kind })) });
        const want = b == .nothing or b == .copy or b == .reads;
        try std.testing.expectEqual(@as(u32, @intFromBool(want)), run(&mf, Policy{}));
        try std.testing.expectEqual(want, Mode.of(mf.instOperands(second)).from_flags);
        try std.testing.expectEqual(!want or b == .reads, Mode.of(mf.instOperands(first)).to_reg);
    }
}
