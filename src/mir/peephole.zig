//! M05P/P3.1 shared post-allocation MIR peephole pass.
//!
//! Runs per block on physically-allocated MIR (zero heap allocations):
//! 1. Removes self-copies (`copy r, r`).
//! 2. Removes duplicate (`A -> B; A -> B`) and ping-pong (`A -> B; B -> A`) copies when the
//!    operand register class matches and neither register has been modified or clobbered.
//! 3. Removes dead copies overwritten before being read, before a call/terminator/side-effect.
//! 4. Removes pure flag-producing instructions whose flags are overwritten or dead at block end.
const std = @import("std");
const abi = @import("../targets/aarch64/abi.zig");
const mir = @import("mir.zig");

pub const PeepholeStats = struct {
    self_moves_removed: u32 = 0,
    redundant_moves_removed: u32 = 0,
    dead_copies_removed: u32 = 0,
    dead_flags_removed: u32 = 0,
};

pub const DefaultPolicy = struct {
    pub fn isPureFlagProducer(_: DefaultPolicy, _: u16) bool {
        return false;
    }

    pub fn usesFlags(_: DefaultPolicy, inst: mir.MInst) bool {
        return inst.op == .cmp_branch;
    }
};

const CopyEntry = struct {
    src: u8 = 0,
    class: mir.RegClass = .gpr64,
};

fn bankIdx(bank: abi.RegBank) ?usize {
    return switch (bank) {
        .gpr => 0,
        .fp => 1,
        .flags => null,
    };
}

fn invalidateReg(bank_holds: *[32]CopyEntry, dst_mask: *u32, src_mask: *u32, r: u8) void {
    const bit = @as(u32, 1) << @intCast(r);
    dst_mask.* &= ~bit;
    if ((src_mask.* & bit) != 0) {
        var m = dst_mask.*;
        while (m != 0) {
            const k: u5 = @intCast(@ctz(m));
            m &= m - 1;
            if (bank_holds[k].src == r) dst_mask.* &= ~(@as(u32, 1) << k);
        }
        src_mask.* &= ~bit;
    }
    if (dst_mask.* == 0) src_mask.* = 0;
}

fn readsFlagsClass(ops: []const mir.MOperand) bool {
    for (ops) |op| {
        if (op.role != .use and op.role != .tied_def_use) continue;
        if (op.constraint == .any_in_class and op.constraint.any_in_class == .flags) return true;
        if (op.kind == .reg and op.kind.reg == .preg and op.kind.reg.preg.bank == .flags) return true;
    }
    return false;
}

fn isGenericPureFlagDef(ops: []const mir.MOperand) bool {
    var has_def = false;
    for (ops) |op| {
        if (op.role != .def and op.role != .early_clobber_def and op.role != .tied_def_use) continue;
        has_def = true;
        const is_flag = (op.constraint == .any_in_class and op.constraint.any_in_class == .flags) or
            (op.kind == .reg and op.kind.reg == .preg and op.kind.reg.preg.bank == .flags);
        if (!is_flag) return false;
    }
    return has_def;
}

pub fn run(mfunc: *mir.MFunction, policy: anytype) PeepholeStats {
    var stats: PeepholeStats = .{};

    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        const insts = blk.insts.items;
        if (insts.len == 0) continue;

        var holds: [2][32]CopyEntry = undefined;
        var holds_dst_mask: [2]u32 = .{ 0, 0 };
        var holds_src_mask: [2]u32 = .{ 0, 0 };
        var last_copy_out: [2][32]usize = undefined;
        var copy_out_mask: [2]u32 = .{ 0, 0 };
        var pending_flag_out: ?usize = null;
        var block_changed = false;

        for (insts, 0..) |iid, idx| {
            const inst = mfunc.insts.items[iid.toIndex().?];
            const ops = mfunc.instOperands(iid);

            if (inst.op == .copy and ops.len == 2 and
                ops[0].kind == .reg and ops[0].kind.reg == .preg and
                ops[1].kind == .reg and ops[1].kind.reg == .preg)
            {
                const dst = ops[0].kind.reg.preg;
                const src = ops[1].kind.reg.preg;
                const rc = if (ops[0].constraint == .any_in_class) ops[0].constraint.any_in_class else mir.RegClass.gpr64;
                if (bankIdx(dst.bank)) |dbi| {
                    if (bankIdx(src.bank)) |sbi| {
                        if (dbi == sbi and dst.index == src.index) {
                            insts[idx] = .invalid;
                            stats.self_moves_removed += 1;
                            block_changed = true;
                            continue;
                        }
                        if (dbi == sbi and dst.index < 32 and src.index < 32) {
                            const d_idx: u8 = dst.index;
                            const src_idx: u8 = src.index;
                            const d_bit = @as(u32, 1) << @intCast(d_idx);
                            const s_bit = @as(u32, 1) << @intCast(src_idx);
                            if ((holds_dst_mask[dbi] & d_bit) != 0) {
                                const he = holds[dbi][d_idx];
                                if (he.src == src_idx and he.class == rc) {
                                    insts[idx] = .invalid;
                                    stats.redundant_moves_removed += 1;
                                    block_changed = true;
                                    continue;
                                }
                            }
                            if ((holds_dst_mask[dbi] & s_bit) != 0) {
                                const hr = holds[dbi][src_idx];
                                if (hr.src == d_idx and hr.class == rc) {
                                    insts[idx] = .invalid;
                                    stats.redundant_moves_removed += 1;
                                    block_changed = true;
                                    continue;
                                }
                            }
                            copy_out_mask[dbi] &= ~s_bit;
                            if ((copy_out_mask[dbi] & d_bit) != 0) {
                                insts[last_copy_out[dbi][d_idx]] = .invalid;
                                stats.dead_copies_removed += 1;
                                block_changed = true;
                            }
                            invalidateReg(&holds[dbi], &holds_dst_mask[dbi], &holds_src_mask[dbi], d_idx);
                            holds[dbi][d_idx] = .{ .src = src_idx, .class = rc };
                            holds_dst_mask[dbi] |= d_bit;
                            holds_src_mask[dbi] |= s_bit;
                            last_copy_out[dbi][d_idx] = idx;
                            copy_out_mask[dbi] |= d_bit;
                            continue;
                        }
                    }
                }
            }

            // Flag liveness tracking (block-local).
            if (pending_flag_out != null) {
                if (policy.usesFlags(inst) or inst.is_call or inst.has_side_effects or readsFlagsClass(ops)) {
                    pending_flag_out = null;
                } else if (inst.clobbers_flags) {
                    insts[pending_flag_out.?] = .invalid;
                    stats.dead_flags_removed += 1;
                    block_changed = true;
                    pending_flag_out = null;
                }
            }
            if (inst.op == .target_op and !inst.has_side_effects and !inst.is_call and !inst.is_terminator) {
                if (policy.isPureFlagProducer(inst.target_opcode) or isGenericPureFlagDef(ops)) {
                    if (pending_flag_out) |pidx| {
                        insts[pidx] = .invalid;
                        stats.dead_flags_removed += 1;
                        block_changed = true;
                    }
                    pending_flag_out = idx;
                }
            }

            if ((holds_dst_mask[0] | holds_dst_mask[1] | copy_out_mask[0] | copy_out_mask[1]) == 0) continue;

            // Read uses first so an inst reading & overwriting the same reg preserves the prior copy.
            if ((copy_out_mask[0] | copy_out_mask[1]) != 0) {
                for (ops) |op| {
                    if (op.role != .use and op.role != .tied_def_use) continue;
                    if (op.kind != .reg or op.kind.reg != .preg) continue;
                    const r = op.kind.reg.preg;
                    if (r.index >= 32) continue;
                    const bi = bankIdx(r.bank) orelse continue;
                    copy_out_mask[bi] &= ~(@as(u32, 1) << @intCast(r.index));
                }
            }

            if (inst.is_call or inst.is_terminator or inst.has_side_effects or inst.op == .ret or inst.op == .trap) {
                copy_out_mask = .{ 0, 0 };
            }

            const pure_def = !inst.is_call and !inst.is_terminator and !inst.has_side_effects;
            for (ops) |op| {
                if (op.role != .def and op.role != .early_clobber_def and op.role != .tied_def_use) continue;
                if (op.kind != .reg or op.kind.reg != .preg) continue;
                const r = op.kind.reg.preg;
                if (r.index >= 32) continue;
                const bi = bankIdx(r.bank) orelse continue;
                const bit = @as(u32, 1) << @intCast(r.index);
                if (op.role == .def and pure_def and (copy_out_mask[bi] & bit) != 0) {
                    insts[last_copy_out[bi][r.index]] = .invalid;
                    stats.dead_copies_removed += 1;
                    block_changed = true;
                }
                invalidateReg(&holds[bi], &holds_dst_mask[bi], &holds_src_mask[bi], r.index);
                copy_out_mask[bi] &= ~bit;
            }

            const clobs = [2]u32{ inst.clobber_gpr_mask, inst.clobber_fp_mask };
            for (clobs, 0..) |clob_mask, bi| {
                if (clob_mask == 0) continue;
                copy_out_mask[bi] &= ~clob_mask;
                holds_dst_mask[bi] &= ~clob_mask;
                var sm = holds_src_mask[bi] & clob_mask;
                if (sm != 0) {
                    while (sm != 0) {
                        const r: u5 = @intCast(@ctz(sm));
                        sm &= sm - 1;
                        invalidateReg(&holds[bi], &holds_dst_mask[bi], &holds_src_mask[bi], r);
                    }
                } else if (holds_dst_mask[bi] == 0) {
                    holds_src_mask[bi] = 0;
                }
            }
        }

        if (pending_flag_out) |pidx| {
            insts[pidx] = .invalid;
            stats.dead_flags_removed += 1;
            block_changed = true;
        }

        if (block_changed) {
            var w: usize = 0;
            for (insts) |iid| {
                if (!mir.MInstId.eql(iid, .invalid)) {
                    insts[w] = iid;
                    w += 1;
                }
            }
            blk.insts.items.len = w;
        }
    }

    return stats;
}

test "M05P/P3.1 self-move, duplicate, ping-pong, class mismatch, and invalidation" {
    const testing = std.testing;
    const mkCopy = struct {
        fn add(mf: *mir.MFunction, bb: mir.MBlockId, dst: abi.PReg, src: abi.PReg, rc: mir.RegClass) !void {
            _ = try mf.appendInst(bb, .{ .op = .copy }, &.{
                .{ .kind = .{ .reg = .{ .preg = dst } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                .{ .kind = .{ .reg = .{ .preg = src } }, .role = .use, .constraint = .{ .any_in_class = rc } },
            });
        }
    }.add;

    // 1. Self-move, duplicate copy, and ping-pong copy all removed.
    {
        var mf = mir.MFunction.init(testing.allocator, .invalid);
        defer mf.deinit();
        const bb = try mf.createBlock();
        try mkCopy(&mf, bb, abi.PReg.gpr(0), abi.PReg.gpr(0), .gpr64); // self
        try mkCopy(&mf, bb, abi.PReg.gpr(1), abi.PReg.gpr(2), .gpr64); // keep
        try mkCopy(&mf, bb, abi.PReg.gpr(1), abi.PReg.gpr(2), .gpr64); // duplicate
        try mkCopy(&mf, bb, abi.PReg.gpr(2), abi.PReg.gpr(1), .gpr64); // ping-pong
        _ = try mf.appendInst(bb, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        const st = run(&mf, DefaultPolicy{});
        try testing.expectEqual(@as(u32, 1), st.self_moves_removed);
        try testing.expectEqual(@as(u32, 2), st.redundant_moves_removed);
        try testing.expectEqual(@as(usize, 2), mf.blocks.items[0].insts.items.len);
    }

    // 2. Class mismatch (gpr64 vs gpr32) MUST NOT eliminate the second copy.
    {
        var mf = mir.MFunction.init(testing.allocator, .invalid);
        defer mf.deinit();
        const bb = try mf.createBlock();
        try mkCopy(&mf, bb, abi.PReg.gpr(1), abi.PReg.gpr(2), .gpr64);
        // Read x1 so the first copy is live (isolating the class-check from dead-copy removal).
        _ = try mf.appendInst(bb, .{ .op = .nop }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        try mkCopy(&mf, bb, abi.PReg.gpr(1), abi.PReg.gpr(2), .gpr32);
        _ = try mf.appendInst(bb, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        });
        const st = run(&mf, DefaultPolicy{});
        try testing.expectEqual(@as(u32, 0), st.redundant_moves_removed);
        try testing.expectEqual(@as(u32, 0), st.dead_copies_removed);
        try testing.expectEqual(@as(usize, 4), mf.blocks.items[0].insts.items.len);
    }

    // 3. Overwrite of source invalidates held copy; clobber_gpr_mask invalidates held copy.
    {
        var mf = mir.MFunction.init(testing.allocator, .invalid);
        defer mf.deinit();
        const bb = try mf.createBlock();
        try mkCopy(&mf, bb, abi.PReg.gpr(1), abi.PReg.gpr(2), .gpr64);
        _ = try mf.appendInst(bb, .{ .op = .nop }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(bb, .{ .op = .const_int }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(2) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_i64 = 7 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        try mkCopy(&mf, bb, abi.PReg.gpr(1), abi.PReg.gpr(2), .gpr64); // MUST keep (x2 changed!)
        _ = try mf.appendInst(bb, .{ .op = .nop }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(bb, .{ .op = .nop, .clobber_gpr_mask = (@as(u32, 1) << 1) }, &.{});
        try mkCopy(&mf, bb, abi.PReg.gpr(1), abi.PReg.gpr(2), .gpr64); // MUST keep (x1 clobbered!)
        _ = try mf.appendInst(bb, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        const st = run(&mf, DefaultPolicy{});
        try testing.expectEqual(@as(u32, 0), st.redundant_moves_removed);
        try testing.expectEqual(@as(u32, 0), st.dead_copies_removed);
    }
}

test "M05P/P3.1 dead overwritten copy and generic dead-flag producer removal" {
    const testing = std.testing;
    const TestPolicy = struct {
        pub fn isPureFlagProducer(_: @This(), op: u16) bool {
            return op == 99;
        }
        pub fn usesFlags(_: @This(), inst: mir.MInst) bool {
            return inst.op == .target_op and inst.target_opcode == 100;
        }
    };

    var mf = mir.MFunction.init(testing.allocator, .invalid);
    defer mf.deinit();
    const bb = try mf.createBlock();

    // Dead copy to x3 overwritten by const_int x3, 5 without read.
    _ = try mf.appendInst(bb, .{ .op = .copy }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(3) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(4) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(bb, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(3) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 5 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    // Live flag producer consumed by target_opcode 100 (MUST keep).
    _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 99, .clobbers_flags = true }, &.{});
    _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 100 }, &.{});
    // Dead flag producer overwritten by clobbers_flags (MUST remove).
    _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 99, .clobbers_flags = true }, &.{});
    _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 77, .clobbers_flags = true }, &.{});
    // Dead flag producer at block end (MUST remove).
    _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 99, .clobbers_flags = true }, &.{});

    const st = run(&mf, TestPolicy{});
    try testing.expectEqual(@as(u32, 1), st.dead_copies_removed);
    try testing.expectEqual(@as(u32, 2), st.dead_flags_removed);
    try testing.expectEqual(@as(usize, 4), mf.blocks.items[0].insts.items.len);
}
