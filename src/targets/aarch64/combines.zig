const std = @import("std");
const target_mod = @import("../../target/target.zig");
const mir = @import("../../mir/mir.zig");
const mir_dce = @import("../../mir/dce.zig");
const encoder = @import("encoder.zig");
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
pub fn run(allocator: std.mem.Allocator, mfunc: *mir.MFunction, with_or: bool) error{ IdOverflow, OutOfMemory }!u32 {
    var combined: u32 = try dropUnreadExtensions(allocator, mfunc);
    combined += try dropKnownExtensions(allocator, mfunc, with_or);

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
    const add32_id = @backingInt(selector.AArch64Op.add32);
    const add64_id = @backingInt(selector.AArch64Op.add64);
    const sub32_id = @backingInt(selector.AArch64Op.sub32);
    const sub64_id = @backingInt(selector.AArch64Op.sub64);

    // Pass 2: Fused mul + add/sub -> madd/msub (`c + a * b` / `c - a * b`).
    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        var pos: usize = 0;
        while (pos < blk.insts.items.len) : (pos += 1) {
            const acc_iid = blk.insts.items[pos];
            const acc_inst = mfunc.insts.items[acc_iid.toIndex().?];
            if (acc_inst.op != .target_op) continue;
            const is_sub = acc_inst.target_opcode == sub32_id or acc_inst.target_opcode == sub64_id;
            const is_add = acc_inst.target_opcode == add32_id or acc_inst.target_opcode == add64_id;
            if (!is_sub and !is_add) continue;
            const is_64 = acc_inst.target_opcode == sub64_id or acc_inst.target_opcode == add64_id;

            const acc_ops = mfunc.instOperands(acc_iid);
            if (acc_ops.len != 3) continue;
            if (acc_ops[0].role != .def or acc_ops[1].role != .use or acc_ops[2].role != .use) continue;
            if (acc_ops[0].kind != .reg or acc_ops[1].kind != .reg or acc_ops[2].kind != .reg) continue;
            if (acc_ops[1].kind.reg != .vreg or acc_ops[2].kind.reg != .vreg) continue;
            if (acc_ops[0].constraint != .any_in_class or acc_ops[1].constraint != .any_in_class or acc_ops[2].constraint != .any_in_class) continue;

            const expect_mul_id = if (is_64) mul64_id else mul32_id;
            const Pair = struct { c_v: mir.VReg, t_v: mir.VReg };
            const cand_pairs: [2]Pair = if (is_add)
                .{ .{ .c_v = acc_ops[1].kind.reg.vreg, .t_v = acc_ops[2].kind.reg.vreg }, .{ .c_v = acc_ops[2].kind.reg.vreg, .t_v = acc_ops[1].kind.reg.vreg } }
            else
                .{ .{ .c_v = acc_ops[1].kind.reg.vreg, .t_v = acc_ops[2].kind.reg.vreg }, .{ .c_v = acc_ops[1].kind.reg.vreg, .t_v = acc_ops[2].kind.reg.vreg } };

            const pair_count: usize = if (is_add) 2 else 1;
            for (cand_pairs[0..pair_count]) |pair| {
                const c_v = pair.c_v;
                const t_v = pair.t_v;
                const t_vi = t_v.toIndex().?;
                if (def_counts[t_vi] != 1 or use_counts[t_vi] != 1) continue;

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
                            break;
                        }
                    }
                    if (instDefsVReg(mfunc, cand_iid, c_v)) break;
                }

                const mul_pos = found_mul_pos orelse continue;
                const mul_iid = blk.insts.items[mul_pos];
                const mul_ops = mfunc.instOperands(mul_iid);
                const a_v = mul_ops[1].kind.reg.vreg;
                const b_v = mul_ops[2].kind.reg.vreg;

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
                const fused_op: selector.AArch64Op = if (is_sub)
                    (if (is_64) .msub64 else .msub32)
                else
                    (if (is_64) .madd64 else .madd32);
                mfunc.madeFor(blk.insts.items[pos]);
                const fused_iid = try mfunc.createInst(
                    .{ .op = .target_op, .target_opcode = @backingInt(fused_op) },
                    &.{
                        acc_ops[0],
                        .{ .kind = .{ .reg = .{ .vreg = a_v } }, .role = .use, .constraint = .{ .any_in_class = rclass } },
                        .{ .kind = .{ .reg = .{ .vreg = b_v } }, .role = .use, .constraint = .{ .any_in_class = rclass } },
                        .{ .kind = .{ .reg = .{ .vreg = c_v } }, .role = .use, .constraint = .{ .any_in_class = rclass } },
                    },
                );
                blk.insts.items[pos] = fused_iid;
                _ = blk.insts.orderedRemove(mul_pos);
                pos -= 1;
                combined += 1;
                break;
            }
        }
    }

    combined += try fuseAluShift(mfunc, def_counts, use_counts);
    combined += try fuseVecMinMax(mfunc, def_counts, use_counts);
    combined += try cseSameBlockDiv(mfunc);
    combined += try fuseAddImmChain(mfunc, def_counts, use_counts);
    combined += try mir_dce.removeDeadConstDefs(allocator, mfunc, &.{@backingInt(selector.AArch64Op.shift_imm)});
    return combined;
}

/// P6.R16b: `uxtb`/`uxth` whose cleared bits nobody reads becomes a copy. The bits each value is asked
/// for flow backwards through operations whose low result bits depend on low operand bits only, so
/// a chain of 8-bit arithmetic is cut to its width once, at the end.
fn dropUnreadExtensions(allocator: std.mem.Allocator, mfunc: *mir.MFunction) error{OutOfMemory}!u32 {
    const Op = selector.AArch64Op;
    const op = struct {
        fn f(inst: mir.MInst) ?Op {
            return if (inst.op == .target_op) @fromBackingInt(@intCast(inst.target_opcode)) else null;
        }
    }.f;
    var extensions: u32 = 0;
    for (mfunc.block_order.items) |bid| for (mfunc.blocks.items[bid.toIndex().?].insts.items) |iid| {
        const o = op(mfunc.insts.items[iid.toIndex().?]) orelse continue;
        if (o == .uxtb32 or o == .uxth32) extensions += 1;
    };
    if (extensions == 0) return 0;

    const wanted = try allocator.alloc(u8, mfunc.vregs.items.len);
    defer allocator.free(wanted);
    @memset(wanted, 0);
    var changed = true;
    var round: u32 = 0;
    while (changed) : (round += 1) {
        if (round == 8) return 0; // the marks are only right once nothing changes
        changed = false;
        var bi = mfunc.block_order.items.len;
        while (bi > 0) {
            bi -= 1;
            const blk = &mfunc.blocks.items[mfunc.block_order.items[bi].toIndex().?];
            for (blk.succ_edges.items) |e| {
                const params = mfunc.blocks.items[e.target.toIndex().?].params.items;
                for (mfunc.edgeArgs(e), params) |v, q| changed = raise(wanted, v, wanted[q.toIndex().?]) or changed;
            }
            var i = blk.insts.items.len;
            while (i > 0) {
                i -= 1;
                const iid = blk.insts.items[i];
                const inst = mfunc.insts.items[iid.toIndex().?];
                const ops = mfunc.instOperands(iid);
                const first: u8 = if (ops.len > 0 and ops[0].role == .def and ops[0].kind == .reg and ops[0].kind.reg == .vreg) wanted[ops[0].kind.reg.vreg.toIndex().?] else 64;
                // What is asked of the operands from `from` on; those before are read in full.
                var from: usize = 1;
                var bits: u8 = 64;
                if (inst.op == .copy) bits = first else if (op(inst)) |o| switch (o) {
                    .add32, .sub32, .mul32, .neg32, .mvn32, .msub32, .and32, .orr32, .eor32, .add_imm32, .sub_imm32, .orr_imm32, .eor_imm32 => bits = first,
                    .and_imm32 => bits = @min(first, 64 - @clz(ops[2].kind.imm_u64)),
                    .csel32 => {
                        from = 2;
                        bits = first;
                    },
                    .uxtb32 => bits = @min(8, first),
                    .uxth32 => bits = @min(16, first),
                    .sxtb32, .sxtb64 => bits = 8,
                    .sxth32, .sxth64 => bits = 16,
                    else => {},
                };
                for (ops, 0..) |o, k| {
                    if (o.kind != .reg or o.kind.reg != .vreg or o.role == .def or o.role == .early_clobber_def) continue;
                    const store: ?u8 = if (k != 1) null else if (op(inst)) |x| switch (x) {
                        .str8 => 8,
                        .str16 => 16,
                        else => null,
                    } else null;
                    const w = store orelse if (k < from or o.role != .use or o.constraint != .any_in_class) 64 else bits;
                    changed = raise(wanted, o.kind.reg.vreg, w) or changed;
                }
            }
        }
    }
    var dropped: u32 = 0;
    for (mfunc.block_order.items) |bid| for (mfunc.blocks.items[bid.toIndex().?].insts.items) |iid| {
        const inst = &mfunc.insts.items[iid.toIndex().?];
        const w: u8 = switch (op(inst.*) orelse continue) {
            .uxtb32 => 8,
            .uxth32 => 16,
            else => continue,
        };
        const ops = mfunc.instOperands(iid);
        if (ops[0].kind.reg != .vreg or ops[1].kind.reg != .vreg or wanted[ops[0].kind.reg.vreg.toIndex().?] > w) continue;
        if (ops[0].constraint != .any_in_class or ops[1].constraint != .any_in_class) continue;
        inst.* = .{ .op = .copy, .operands = inst.operands };
        dropped += 1;
    };
    return dropped;
}

/// P5.3: extensions that change nothing: of a value that already is that narrow (`ldrb`, a shifted
/// byte), and in `x - '0' <u 10` with a byte `x`. There the 32-bit difference passes the test exactly
/// when the 8-bit one does, as long as no byte wraps into the range (`'0' + 10 <= 256`).
fn dropKnownExtensions(allocator: std.mem.Allocator, mfunc: *mir.MFunction, with_or: bool) error{OutOfMemory}!u32 {
    var has = false;
    for (mfunc.block_order.items) |bid| for (mfunc.blocks.items[bid.toIndex().?].insts.items) |iid| {
        has = has or extensionBits(mfunc, iid) != null;
    };
    if (!has) return 0;
    const n = mfunc.vregs.items.len;
    const buf = try allocator.alloc(u8, 2 * n);
    defer allocator.free(buf);
    const defs = buf[0..n];
    const uses = buf[n..];
    countUses(mfunc, defs, uses);
    const made = try allocator.alloc(mir.MInstId, n); // the only definition
    defer allocator.free(made);
    @memset(made, .invalid);
    for (mfunc.block_order.items) |bid| for (mfunc.blocks.items[bid.toIndex().?].insts.items) |iid| {
        const ops = mfunc.instOperands(iid);
        if (ops.len == 0 or ops[0].role == .use or ops[0].kind != .reg or ops[0].kind.reg != .vreg) continue;
        const v = ops[0].kind.reg.vreg.toIndex().?;
        if (defs[v] == 1 and ops[0].role != .tied_def_use) made[v] = iid;
    };
    const params = try allocator.alloc(u8, n);
    defer allocator.free(params);
    @memset(params, 64);
    if (with_or) try narrowParams(allocator, mfunc, made, params);
    var dropped: u32 = 0;
    for (mfunc.block_order.items) |bid| for (mfunc.blocks.items[bid.toIndex().?].insts.items) |iid| {
        const w = extensionBits(mfunc, iid) orelse continue;
        const src = mfunc.instOperands(iid)[1].kind.reg.vreg;
        if (knownBits(mfunc, made, params, src, 4, with_or) > w) continue;
        const inst = &mfunc.insts.items[iid.toIndex().?];
        inst.* = .{ .op = .copy, .operands = inst.operands };
        dropped += 1;
    };
    for (mfunc.block_order.items) |bid| for (mfunc.blocks.items[bid.toIndex().?].insts.items) |iid| {
        const inst = mfunc.insts.items[iid.toIndex().?];
        if (inst.op != .target_op or inst.target_opcode != @backingInt(selector.AArch64Op.cmp_set_imm32)) continue;
        const cmp = mfunc.instOperands(iid);
        if (cmp[1].kind != .reg or cmp[1].kind.reg != .vreg or cmp[3].kind.imm_u64 != 0 or cmp[4].kind.imm_u64 != 0) continue;
        const extra: u64 = switch (@as(encoder.Cond, @fromBackingInt(@intCast(@as(u4, @intCast(cmp[5].kind.imm_u64)))))) {
            .cc, .cs => 0,
            .ls, .hi => 1,
            else => continue,
        };
        const v = cmp[1].kind.reg.vreg.toIndex().?;
        const ext = made[v];
        if (uses[v] != 1 or !ext.isValid()) continue;
        const w = extensionBits(mfunc, ext) orelse continue;
        const sub = made[mfunc.instOperands(ext)[1].kind.reg.vreg.toIndex().?];
        if (!sub.isValid()) continue;
        const si = mfunc.insts.items[sub.toIndex().?];
        if (si.op != .target_op or si.target_opcode != @backingInt(selector.AArch64Op.sub_imm32)) continue;
        const s = mfunc.instOperands(sub);
        if (s.len > 3 and s[3].kind == .imm_u64 and s[3].kind.imm_u64 != 0) continue;
        if (s[1].kind != .reg or s[1].kind.reg != .vreg or knownBits(mfunc, made, params, s[1].kind.reg.vreg, 4, with_or) > w) continue;
        if (s[2].kind.imm_u64 + cmp[2].kind.imm_u64 + extra > @as(u64, 1) << @intCast(w)) continue;
        const inst_e = &mfunc.insts.items[ext.toIndex().?];
        inst_e.* = .{ .op = .copy, .operands = inst_e.operands };
        dropped += 1;
    };
    return dropped;
}

/// P6.V2: a block parameter is as narrow as the widest value any edge passes to it. Parameters passed
/// on to other parameters count as wide, so one look at every edge is enough.
fn narrowParams(allocator: std.mem.Allocator, mfunc: *const mir.MFunction, made: []const mir.MInstId, params: []u8) error{OutOfMemory}!void {
    const none = 0xff;
    const widest = try allocator.alloc(u8, params.len);
    defer allocator.free(widest);
    @memset(widest, none);
    for (mfunc.block_order.items) |bid| for (mfunc.blocks.items[bid.toIndex().?].succ_edges.items) |e| {
        for (mfunc.blocks.items[e.target.toIndex().?].params.items, mfunc.edgeArgs(e)) |p, v| {
            if (mir.VReg.eql(p, v)) continue;
            const bits = knownBits(mfunc, made, params, v, 4, true);
            const w = &widest[p.toIndex().?];
            w.* = if (w.* == none) bits else @max(w.*, bits);
        }
    };
    // The parameters of the function come from its caller.
    if (mfunc.block_order.items.len > 0) for (mfunc.blocks.items[mfunc.block_order.items[0].toIndex().?].params.items) |p| {
        widest[p.toIndex().?] = none;
    };
    for (widest, params) |w, *p| if (w != none) {
        p.* = w;
    };
}

/// The width (8 or 16) of `uxtb`/`uxth` between unconstrained virtual registers.
fn extensionBits(mfunc: *const mir.MFunction, iid: mir.MInstId) ?u8 {
    const inst = mfunc.insts.items[iid.toIndex().?];
    if (inst.op != .target_op) return null;
    const w: u8 = switch (@as(selector.AArch64Op, @fromBackingInt(@intCast(inst.target_opcode)))) {
        .uxtb32 => 8,
        .uxth32 => 16,
        else => return null,
    };
    for (mfunc.instOperands(iid)[0..2]) |o| if (o.kind != .reg or o.kind.reg != .vreg or o.constraint != .any_in_class) return null;
    return w;
}

/// How many low bits of `v` can be set, from the instructions that made it. `with_or`: also through
/// `x | 32` and `x ^ 1` (P6.V2, not at O1). `params`: the answer for registers without a definition of their own.
fn knownBits(mfunc: *const mir.MFunction, made: []const mir.MInstId, params: []const u8, v: mir.VReg, depth: u32, with_or: bool) u8 {
    const iid = made[v.toIndex().?];
    if (!iid.isValid()) return params[v.toIndex().?];
    if (depth == 0) return 64;
    const inst = mfunc.insts.items[iid.toIndex().?];
    const ops = mfunc.instOperands(iid);
    const of = struct {
        fn f(m: *const mir.MFunction, d: []const mir.MInstId, ps: []const u8, o: mir.MOperand, k: u32, w: bool) u8 {
            return if (o.kind == .reg and o.kind.reg == .vreg) knownBits(m, d, ps, o.kind.reg.vreg, k, w) else 64;
        }
    }.f;
    if (inst.op == .copy) return of(mfunc, made, params, ops[1], depth - 1, with_or);
    if (inst.op == .const_int and with_or and ops[1].kind == .imm_i64) {
        const c = ops[1].kind.imm_i64;
        return if (c < 0) 64 else @intCast(64 - @clz(@as(u64, @bitCast(c))));
    }
    if (inst.op != .target_op) return 64;
    return switch (@as(selector.AArch64Op, @fromBackingInt(@intCast(inst.target_opcode)))) {
        .ldr8, .uxtb32 => 8,
        .ldr16, .uxth32 => 16,
        .cmp_set32, .cmp_set64, .cmp_set_imm32, .cmp_set_imm64, .fcmp_set32, .fcmp_set64 => 1,
        .and32 => @min(of(mfunc, made, params, ops[1], depth - 1, with_or), of(mfunc, made, params, ops[2], depth - 1, with_or)),
        .orr32, .eor32 => @max(of(mfunc, made, params, ops[1], depth - 1, with_or), of(mfunc, made, params, ops[2], depth - 1, with_or)),
        .orr_imm32, .eor_imm32 => if (!with_or) 64 else @max(of(mfunc, made, params, ops[1], depth - 1, with_or), @as(u8, @intCast(64 - @clz(ops[2].kind.imm_u64)))),
        .and_imm32 => @intCast(64 - @clz(ops[2].kind.imm_u64)),
        .shift_imm => switch (@as(selector.ShiftImmKind, @fromBackingInt(@intCast(@as(u8, @intCast(ops[2].kind.imm_u64)))))) {
            .lsr => of(mfunc, made, params, ops[1], depth - 1, with_or) -| @as(u8, @intCast(ops[3].kind.imm_u64)),
            .ubfx => @intCast(ops[3].kind.imm_u64 >> 8),
            else => 64,
        },
        else => 64,
    };
}

fn raise(wanted: []u8, v: mir.VReg, bits: u8) bool {
    const w = &wanted[v.toIndex().?];
    if (bits <= w.*) return false;
    w.* = bits;
    return true;
}

/// P6.V2, after `branch_fuse`: `x + (a < b)` is `cmp; cinc`, one instruction less than `cmp; cset; add`
/// and one step less behind the compare. With a constant for `x`, the constant moves to a
/// register: as many instructions, one step less, and in a loop the constant is made once.
/// `constants`: only that step, before `const_hoist`; it leaves an addition of two registers for the
/// later call. Returns the number of changed additions.
pub fn foldCounts(allocator: std.mem.Allocator, mfunc: *mir.MFunction, constants: bool) error{ IdOverflow, OutOfMemory }!u32 {
    const Op = selector.AArch64Op;
    const n = mfunc.vregs.items.len;
    var defs: []u8 = &.{};
    var uses: []u8 = &.{};
    defer allocator.free(defs);
    defer allocator.free(uses);
    var folded: u32 = 0;
    for (mfunc.block_order.items) |bid| {
        const insts = &mfunc.blocks.items[bid.toIndex().?].insts;
        var tests: u32 = 0;
        var pos: usize = 0;
        while (pos < insts.items.len) : (pos += 1) {
            const inst = mfunc.insts.items[insts.items[pos].toIndex().?];
            if (inst.op != .target_op) continue;
            const op: Op = @fromBackingInt(@intCast(inst.target_opcode));
            if (isCompare(op)) tests += 1;
            if (tests == 0) continue;
            const wide = switch (op) {
                .add32, .add_imm32 => false,
                .add64, .add_imm64 => true,
                else => continue,
            };
            const imm = op == .add_imm32 or op == .add_imm64;
            if (imm != constants) continue;
            if (defs.len == 0) {
                defs = try allocator.alloc(u8, n);
                uses = try allocator.alloc(u8, n);
                countUses(mfunc, defs, uses);
            }
            var ops: [3]mir.MOperand = undefined;
            const old = mfunc.instOperands(insts.items[pos]);
            if (old[0].kind != .reg or old[0].kind.reg != .vreg or old[0].role != .def or old[0].constraint != .any_in_class) continue;
            @memcpy(&ops, old[0..3]);
            if (imm) {
                if (old[3].kind.imm_u64 != 0) continue;
                _ = countedCompare(mfunc, insts.items, pos, ops[1], defs, uses) orelse continue;
                const class: mir.RegClass = if (wide) .gpr64 else .gpr32;
                const k = try mfunc.newVReg(class);
                const value: mir.MOperand = .{ .kind = .{ .imm_i64 = @intCast(ops[2].kind.imm_u64) }, .role = .use, .constraint = .{ .any_in_class = class } };
                const kdef: mir.MOperand = .{ .kind = .{ .reg = .{ .vreg = k } }, .role = .def, .constraint = .{ .any_in_class = class } };
                mfunc.madeFor(insts.items[pos]);
                const make = try mfunc.createInst(.{ .op = .const_int }, &.{ kdef, value });
                var kuse = kdef;
                kuse.role = .use;
                mfunc.madeFor(insts.items[pos]);
                insts.items[pos] = try mfunc.createInst(targetInst(if (wide) .add64 else .add32), &.{ ops[0], kuse, ops[1] });
                try insts.insert(mfunc.allocator, pos, make);
                pos += 1;
                folded += 1;
                continue;
            }
            for ([_]usize{ 2, 1 }) |c| {
                const base = ops[3 - c];
                if (base.kind != .reg or base.kind.reg != .vreg or base.role != .use or base.constraint != .any_in_class) continue;
                const found = countedCompare(mfunc, insts.items, pos, ops[c], defs, uses) orelse continue;
                const cid = insts.items[found.compare];
                const cmp = mfunc.instOperands(cid);
                var out: [24]mir.MOperand = undefined;
                if (cmp.len + 3 > out.len) continue;
                // `!c ? x : x + 1`
                const how: selector.SelectElse = .{ .op = .plus_one, .inverted = true };
                out[0] = ops[0];
                out[1] = base;
                out[2] = base;
                out[3] = .{ .kind = .{ .imm_u64 = mfunc.insts.items[cid.toIndex().?].target_opcode | @as(u64, @as(u8, @bitCast(how))) << 16 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } };
                @memcpy(out[4..][0 .. cmp.len - 1], cmp[1..]);
                var sel = targetInst(if (wide) .csel_cmp64 else .csel_cmp32);
                sel.clobbers_flags = true;
                mfunc.madeFor(insts.items[pos]);
                insts.items[pos] = try mfunc.createInst(sel, out[0 .. cmp.len + 3]);
                if (found.copy) |k| {
                    _ = insts.orderedRemove(k);
                    pos -= 1;
                }
                _ = insts.orderedRemove(found.compare);
                pos -= 1;
                folded += 1;
                break;
            }
        }
    }
    return folded;
}

fn targetInst(op: selector.AArch64Op) mir.MInst {
    return .{ .op = .target_op, .target_opcode = @backingInt(op) };
}

fn isCompare(op: selector.AArch64Op) bool {
    return switch (op) {
        .cmp_set32, .cmp_set64, .cmp_set_imm32, .cmp_set_imm64, .fcmp_set32, .fcmp_set64, .cmp_chain => true,
        else => false,
    };
}

const Counted = struct { compare: usize, copy: ?usize };

/// The compare before `pos` whose 0 or 1 is `o`, read by nobody else, when its operands still have
/// their values at `pos`; and the copy or extension between them, if there is one.
fn countedCompare(mfunc: *const mir.MFunction, insts: []const mir.MInstId, pos: usize, o: mir.MOperand, defs: []const u8, uses: []const u8) ?Counted {
    var found: Counted = .{ .compare = pos, .copy = null };
    var x = o;
    while (true) {
        if (x.kind != .reg or x.kind.reg != .vreg or x.role != .use or x.constraint != .any_in_class) return null;
        const v = x.kind.reg.vreg;
        // Registers made by this pass have no counts; none of them holds a compare.
        if (v.toIndex().? >= defs.len or defs[v.toIndex().?] != 1 or uses[v.toIndex().?] != 1) return null;
        const from = found.compare;
        found.compare = for (0..@min(from, 32)) |back| {
            if (instDefsVReg(mfunc, insts[from - 1 - back], v)) break from - 1 - back;
        } else return null;
        const def = mfunc.insts.items[insts[found.compare].toIndex().?];
        if (def.op != .copy) {
            if (def.op != .target_op) return null;
            const op: selector.AArch64Op = @fromBackingInt(@intCast(def.target_opcode));
            if (isCompare(op)) break;
            // A wider 0 or 1 is the same number.
            if (op != .uxtw64 and op != .uxtb32 and op != .uxth32) return null;
        }
        const c = mfunc.instOperands(insts[found.compare]);
        if (found.copy != null or c[0].constraint != .any_in_class) return null;
        found.copy = found.compare;
        x = c[1];
    }
    for (mfunc.instOperands(insts[found.compare])[1..]) |y| {
        if (y.kind != .reg) continue;
        if (y.kind.reg != .vreg or y.role != .use) return null;
        for (insts[found.compare + 1 .. pos]) |mid| if (instDefsVReg(mfunc, mid, y.kind.reg.vreg)) return null;
    }
    return found;
}

/// P6.R16b, after `branch_fuse`: the arms of integer selects that need no register or no instruction
/// of their own. An arm that is zero reads the zero register; an arm `x + 1`, `~x` or `-x` with no
/// other use is made by the select itself, and so are 1 and -1. Returns the number of arms folded.
pub fn foldSelectArms(allocator: std.mem.Allocator, mfunc: *mir.MFunction) error{ IdOverflow, OutOfMemory }!u32 {
    const Op = selector.AArch64Op;
    const isSelect = struct {
        fn f(inst: mir.MInst) ?Op {
            if (inst.op != .target_op) return null;
            const o: Op = @fromBackingInt(@intCast(inst.target_opcode));
            return switch (o) {
                .csel32, .csel64, .csel_cmp32, .csel_cmp64 => o,
                else => null,
            };
        }
    }.f;
    const any = for (mfunc.block_order.items) |bid| {
        const found = for (mfunc.blocks.items[bid.toIndex().?].insts.items) |iid| {
            if (isSelect(mfunc.insts.items[iid.toIndex().?]) != null) break true;
        } else false;
        if (found) break true;
    } else false;
    if (!any) return 0;

    const n = mfunc.vregs.items.len;
    const defs = try allocator.alloc(u8, n);
    defer allocator.free(defs);
    const uses = try allocator.alloc(u32, n);
    defer allocator.free(uses);
    @memset(defs, 0);
    @memset(uses, 0);
    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        for (blk.params.items) |v| defs[v.toIndex().?] +|= 1;
        for (blk.insts.items) |iid| for (mfunc.instOperands(iid)) |o| {
            if (o.kind != .reg or o.kind.reg != .vreg) continue;
            const v = o.kind.reg.vreg.toIndex().?;
            if (o.role != .use) defs[v] +|= 1;
            if (o.role == .use or o.role == .tied_def_use) uses[v] += 1;
        };
        for (blk.succ_edges.items) |e| for (mfunc.edgeArgs(e)) |v| {
            uses[v.toIndex().?] += 1;
        };
    }

    const max_back = 32;
    const zero: mir.MOperand = .{ .kind = .{ .imm_u64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } };
    var folded: u32 = 0;
    for (mfunc.block_order.items) |bid| {
        const insts = &mfunc.blocks.items[bid.toIndex().?].insts;
        var pos: usize = 0;
        while (pos < insts.items.len) : (pos += 1) {
            const iid = insts.items[pos];
            const inst = mfunc.insts.items[iid.toIndex().?];
            const op = isSelect(inst) orelse continue;
            const wide = op == .csel64 or op == .csel_cmp64;
            const fused = op == .csel_cmp32 or op == .csel_cmp64;
            const old = mfunc.instOperands(iid);
            var ops: [16]mir.MOperand = undefined;
            if (old.len + 1 > ops.len or old[0].kind.reg != .vreg) continue;
            // From `foldCounts`: the select computes one arm already.
            if (fused and old[3].kind.imm_u64 >> 16 != 0) continue;
            var len = old.len;
            @memcpy(ops[0..len], old);
            const arms = ops[if (fused) 1 else 2..][0..2];
            var how: selector.SelectElse = .{};
            var changed = false;
            // The second arm first: only one of them can be computed by the select.
            for ([_]usize{ 1, 0 }) |a| {
                if (arms[a].kind != .reg or arms[a].kind.reg != .vreg) continue;
                const v = arms[a].kind.reg.vreg;
                const vi = v.toIndex().?;
                if (defs[vi] != 1) continue;
                const at = blk: {
                    var k = pos;
                    while (k > 0 and pos - k < max_back) {
                        k -= 1;
                        if (instDefsVReg(mfunc, insts.items[k], v)) break :blk k;
                    }
                    continue;
                };
                const did = insts.items[at];
                const def = mfunc.insts.items[did.toIndex().?];
                const dops = mfunc.instOperands(did);
                var part: selector.SelectElse.Op = .same;
                var from: mir.MOperand = zero;
                if (def.op == .const_int) {
                    const raw: u64 = @bitCast(dops[1].kind.imm_i64);
                    const bits: u64 = if (wide) raw else raw & 0xffff_ffff;
                    const ones: u64 = if (wide) std.math.maxInt(u64) else 0xffff_ffff;
                    if (bits == 1) part = .plus_one else if (bits == ones) part = .bit_not else if (bits != 0) continue;
                } else if (def.op == .target_op) {
                    if (uses[vi] != 1) continue;
                    switch (@as(Op, @fromBackingInt(@intCast(def.target_opcode)))) {
                        .add_imm32, .add_imm64 => |o| {
                            if ((o == .add_imm64) != wide or dops[2].kind.imm_u64 != 1 or dops[3].kind.imm_u64 != 0) continue;
                            part = .plus_one;
                        },
                        .mvn32, .mvn64 => |o| {
                            if ((o == .mvn64) != wide) continue;
                            part = .bit_not;
                        },
                        .neg32, .neg64 => |o| {
                            if ((o == .neg64) != wide) continue;
                            part = .negated;
                        },
                        else => continue,
                    }
                    from = dops[1];
                    if (from.kind != .reg or from.kind.reg != .vreg or from.role != .use or from.constraint != .any_in_class) continue;
                    if (defs[from.kind.reg.vreg.toIndex().?] != 1) continue;
                } else continue;
                if (part != .same) {
                    if (how.op != .same) continue;
                    how.op = part;
                    if (a == 0) {
                        std.mem.swap(mir.MOperand, &arms[0], &arms[1]);
                        how.inverted = true;
                    }
                }
                arms[if (part != .same) 1 else a] = from;
                changed = true;
                folded += 1;
                uses[vi] -= 1;
                if (uses[vi] == 0) {
                    _ = insts.orderedRemove(at);
                    pos -= 1;
                }
            }
            if (!changed) continue;
            if (fused) {
                ops[3].kind.imm_u64 |= @as(u64, @as(u8, @bitCast(how))) << 16;
            } else if (how.op != .same) {
                ops[len] = zero;
                ops[len].kind = .{ .imm_u64 = @as(u8, @bitCast(how)) };
                len += 1;
            }
            mfunc.madeFor(insts.items[pos]);
            insts.items[pos] = try mfunc.createInst(inst, ops[0..len]);
        }
    }
    return folded;
}

/// P6.R16c: `and`/`or` of two compares nobody else reads becomes one `cmp_chain`: `cmp` and a `ccmp`
/// per further link. Returns the number of joined pairs.
pub fn foldChains(allocator: std.mem.Allocator, mfunc: *mir.MFunction) error{ IdOverflow, OutOfMemory }!u32 {
    const Op = selector.AArch64Op;
    const Link = selector.ChainLink;
    const opOf = struct {
        fn f(inst: mir.MInst) ?Op {
            return if (inst.op == .target_op) @fromBackingInt(@intCast(inst.target_opcode)) else null;
        }
    }.f;
    const isTest = struct {
        fn f(o: ?Op) bool {
            return switch (o orelse return false) {
                .cmp_set32, .cmp_set64, .cmp_set_imm32, .cmp_set_imm64, .fcmp_set32, .fcmp_set64, .cmp_chain => true,
                else => false,
            };
        }
    }.f;
    const n = mfunc.vregs.items.len;
    var defs: []u8 = &.{};
    var uses: []u8 = &.{};
    defer allocator.free(defs);
    defer allocator.free(uses);
    var folded: u32 = 0;
    for (mfunc.block_order.items) |bid| {
        const insts = &mfunc.blocks.items[bid.toIndex().?].insts;
        var tests: u32 = 0;
        var pos: usize = 0;
        while (pos < insts.items.len) : (pos += 1) {
            const iid = insts.items[pos];
            const op = opOf(mfunc.insts.items[iid.toIndex().?]) orelse continue;
            if (isTest(op)) {
                tests += 1;
                continue;
            }
            if (tests < 2 or (op != .and32 and op != .orr32)) continue;
            if (defs.len == 0) {
                defs = try allocator.alloc(u8, n);
                uses = try allocator.alloc(u8, n);
                countUses(mfunc, defs, uses);
            }
            // The two compares, in this block and read here alone.
            const old = mfunc.instOperands(iid);
            var at: [2]usize = undefined;
            const both = for (old[1..3], &at) |o, *p| {
                if (o.kind != .reg or o.kind.reg != .vreg) break false;
                const v = o.kind.reg.vreg;
                if (defs[v.toIndex().?] != 1 or uses[v.toIndex().?] != 1) break false;
                p.* = for (0..@min(pos, 32)) |back| {
                    if (instDefsVReg(mfunc, insts.items[pos - 1 - back], v)) break pos - 1 - back;
                } else break false;
                if (!isTest(opOf(mfunc.insts.items[insts.items[p.*].toIndex().?]))) break false;
            } else true;
            if (!both) continue;
            // A chain first, then the compare with the larger constant: `ccmp` takes 0 to 31.
            const Parts = struct {
                shift12: bool = false,
                links: [Link.max]Link = @splat(.{}),
                ops: [2 * Link.max]mir.MOperand = undefined,
                n: usize = 0,

                fn read(q: *@This(), o: Op, x: []const mir.MOperand) void {
                    if (o == .cmp_chain) {
                        q.n = (x.len - 3) / 2;
                        @memcpy(q.ops[0 .. 2 * q.n], x[1..][0 .. 2 * q.n]);
                        for (0..q.n) |k| q.links[k] = Link.at(x[x.len - 2].kind.imm_u64, k);
                        return;
                    }
                    q.n = 1;
                    q.ops[0] = x[1];
                    q.ops[1] = x[2];
                    q.links[0] = .{
                        .cond = @intCast(x[x.len - 1].kind.imm_u64),
                        .wide = o == .cmp_set64 or o == .cmp_set_imm64 or o == .fcmp_set64,
                        .fp = o == .fcmp_set32 or o == .fcmp_set64,
                    };
                    if (o == .cmp_set_imm32 or o == .cmp_set_imm64) {
                        q.shift12 = x[3].kind.imm_u64 != 0;
                        q.links[0].negated = x[4].kind.imm_u64 != 0;
                    }
                }

                fn small(q: *const @This()) bool {
                    return q.ops[1].kind == .reg or (!q.shift12 and q.ops[1].kind.imm_u64 < 32);
                }
            };
            var a: Parts = .{};
            var b: Parts = .{};
            a.read(opOf(mfunc.insts.items[insts.items[at[0]].toIndex().?]).?, mfunc.instOperands(insts.items[at[0]]));
            b.read(opOf(mfunc.insts.items[insts.items[at[1]].toIndex().?]).?, mfunc.instOperands(insts.items[at[1]]));
            if (b.n > 1 and a.n > 1) continue;
            if (b.n > 1 or (a.n == 1 and !b.small() and a.small())) std.mem.swap(Parts, &a, &b);
            if (a.n == Link.max) continue;
            const fixed = for ([_][]const mir.MOperand{ a.ops[0 .. 2 * a.n], b.ops[0..2] }) |side| {
                const bad = for (side) |o| {
                    if (o.kind != .reg) continue;
                    if (o.kind.reg != .vreg) break true;
                    const v = o.kind.reg.vreg.toIndex().?;
                    if (v < n and defs[v] != 1) break true; // from `n` on: constants made here
                } else false;
                if (bad) break true;
            } else a.shift12;
            if (fixed) continue;

            var made: ?mir.MInstId = null;
            if (!b.small()) {
                const l = &b.links[0];
                const raw: i64 = @intCast(b.ops[1].kind.imm_u64 << (if (b.shift12) 12 else 0));
                const v = try mfunc.newVReg(.gpr64);
                mfunc.madeFor(insts.items[pos]);
                made = try mfunc.createInst(.{ .op = .const_int }, &.{
                    .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                    .{ .kind = .{ .imm_i64 = if (l.negated) -raw else raw }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                });
                b.ops[1] = .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
                l.negated = false;
            }
            b.links[0].any = op == .orr32;
            var ops: [2 * Link.max + 3]mir.MOperand = undefined;
            ops[0] = mfunc.instOperands(iid)[0];
            @memcpy(ops[1..][0 .. 2 * a.n], a.ops[0 .. 2 * a.n]);
            ops[1 + 2 * a.n] = b.ops[0];
            ops[2 + 2 * a.n] = b.ops[1];
            const len = 3 + 2 * a.n;
            var imms: u64 = 0;
            for (0..a.n) |k| imms |= @as(u64, @as(u8, @bitCast(a.links[k]))) << @intCast(8 * k);
            imms |= @as(u64, @as(u8, @bitCast(b.links[0]))) << @intCast(8 * a.n);
            const imm: mir.MOperand = .{ .kind = .{ .imm_u64 = imms }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
            ops[len] = imm;
            ops[len + 1] = imm;
            ops[len + 1].kind = .{ .imm_u64 = b.links[0].cond };
            var ni = mfunc.insts.items[iid.toIndex().?];
            ni.target_opcode = @backingInt(Op.cmp_chain);
            ni.clobbers_flags = true;
            mfunc.madeFor(insts.items[pos]);
            insts.items[pos] = try mfunc.createInst(ni, ops[0 .. len + 2]);
            const lo = @min(at[0], at[1]);
            const hi = @max(at[0], at[1]);
            _ = insts.orderedRemove(hi);
            if (made) |m| insts.items[lo] = m else _ = insts.orderedRemove(lo);
            pos -= if (made != null) 1 else 2;
            folded += 1;
        }
    }
    return folded;
}

/// Definitions and reads of every virtual register, saturating.
/// P5.3: a zero that is stored, subtracted from or added to a product is read from the zero register
/// and needs no register of its own. Returns the number of operands changed.
pub fn foldZeros(allocator: std.mem.Allocator, mfunc: *mir.MFunction) error{OutOfMemory}!u32 {
    const none = std.math.maxInt(u32);
    var zeros: [16]u32 = @splat(none);
    var n_zeros: usize = 0;
    for (mfunc.block_order.items) |bid| for (mfunc.blocks.items[bid.toIndex().?].insts.items) |iid| {
        if (mfunc.insts.items[iid.toIndex().?].op != .const_int) continue;
        const ops = mfunc.instOperands(iid);
        const is_zero = switch (ops[1].kind) {
            .imm_i64 => |v| v == 0,
            .imm_u64 => |v| v == 0,
            else => false,
        };
        if (!is_zero or n_zeros == zeros.len or ops[0].kind != .reg or ops[0].kind.reg != .vreg) continue;
        zeros[n_zeros] = @intCast(ops[0].kind.reg.vreg.toIndex().?);
        n_zeros += 1;
    };
    if (n_zeros == 0) return 0;
    const defs = try allocator.alloc(u8, mfunc.vregs.items.len);
    defer allocator.free(defs);
    @memset(defs, 0);
    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        for (blk.params.items) |v| defs[v.toIndex().?] +|= 1;
        for (blk.insts.items) |iid| for (mfunc.instOperands(iid)) |o| {
            if (o.kind == .reg and o.kind.reg == .vreg and o.role != .use) defs[o.kind.reg.vreg.toIndex().?] +|= 1;
        };
    }
    var folded: u32 = 0;
    for (mfunc.block_order.items) |bid| for (mfunc.blocks.items[bid.toIndex().?].insts.items) |iid| {
        const inst = mfunc.insts.items[iid.toIndex().?];
        if (inst.op != .target_op) continue;
        const at: usize = switch (@as(selector.AArch64Op, @fromBackingInt(@intCast(inst.target_opcode)))) {
            .str8, .str16, .str32, .str64, .sub32, .sub64 => 1,
            .madd32, .madd64, .msub32, .msub64 => 3,
            else => continue,
        };
        const o = &mfunc.operand_pool.items[inst.operands.start + at];
        if (o.role != .use or o.constraint != .any_in_class or o.kind != .reg or o.kind.reg != .vreg) continue;
        const v: u32 = @intCast(o.kind.reg.vreg.toIndex().?);
        if (defs[v] != 1 or std.mem.indexOfScalar(u32, zeros[0..n_zeros], v) == null) continue;
        o.kind = .{ .reg = .{ .preg = abi.PReg.xzr } };
        folded += 1;
    };
    if (folded > 0) _ = try mir_dce.removeDeadConstDefs(allocator, mfunc, &.{});
    return folded;
}

/// P6.V2: shorter ways to an address. A constant added to the index goes to the base, which usually
/// stays the same in a loop (`const_hoist` then moves the sum out): `[b, (y + C) << s]` is
/// `[b + (C << s), y << s]`, both modulo 2^64. A 32-bit index that is extended and then shifted
/// needs one instruction.
pub fn foldAddresses(allocator: std.mem.Allocator, mfunc: *mir.MFunction) error{ IdOverflow, OutOfMemory }!u32 {
    const n = mfunc.vregs.items.len;
    const counts = try allocator.alloc(u8, 2 * n);
    defer allocator.free(counts);
    const defs = counts[0..n];
    const uses = counts[n..];
    countUses(mfunc, defs, uses);
    const made = try allocator.alloc(mir.MInstId, n);
    defer allocator.free(made);
    @memset(made, .invalid);
    var folded: u32 = 0;
    for (mfunc.block_order.items) |bid| {
        const insts = &mfunc.blocks.items[bid.toIndex().?].insts;
        var pos: usize = 0;
        while (pos < insts.items.len) : (pos += 1) {
            const iid = insts.items[pos];
            const inst = mfunc.insts.items[iid.toIndex().?];
            const ops = mfunc.instOperands(iid);
            // A 32-bit value whose upper half is known to be clear.
            if (inst.op == .copy) {
                const d = onlyVReg(ops[0], .def) orelse continue;
                const v = onlyVReg(ops[1], .use) orelse continue;
                if (mfunc.vregs.items[d.toIndex().?] != .gpr64 or mfunc.vregs.items[v.toIndex().?] != .gpr32) continue;
                if (defs[d.toIndex().?] == 1 and uses[d.toIndex().?] == 1) made[d.toIndex().?] = iid;
            }
            if (inst.op != .target_op) continue;
            const aop: selector.AArch64Op = @fromBackingInt(@intCast(inst.target_opcode));
            switch (aop) {
                .add_imm64, .sub_imm64, .uxtw64 => if (onlyVReg(ops[0], .def)) |d| {
                    if (defs[d.toIndex().?] == 1 and uses[d.toIndex().?] == 1) made[d.toIndex().?] = iid;
                },
                .shift_imm => {
                    if (ops[2].kind.imm_u64 != @backingInt(selector.ShiftImmKind.lsl) or ops[4].kind.imm_u64 == 0) continue;
                    const amount = ops[3].kind.imm_u64;
                    if (amount == 0 or amount > 32) continue;
                    const x = onlyVReg(ops[1], .use) orelse continue;
                    const w = made[x.toIndex().?];
                    if (w == .invalid or (mfunc.insts.items[w.toIndex().?].op != .copy and targetOp(mfunc, w) != .uxtw64)) continue;
                    const src = mfunc.instOperands(w)[1];
                    if (defs[(onlyVReg(src, .use) orelse continue).toIndex().?] != 1) continue;
                    mfunc.madeFor(insts.items[pos]);
                    const id = try mfunc.createInst(targetInst(.uxtw_lsl64), &.{ ops[0], src, ops[3] });
                    insts.items[pos] = id;
                    if (removeInst(mfunc, w, bid)) pos -= 1;
                    folded += 1;
                },
                .ldr8, .ldr16, .ldr32, .ldr64, .ldrf32, .ldrf64, .ldr128, .str8, .str16, .str32, .str64, .strf32, .strf64, .str128 => {
                    if (ops.len != 4) continue;
                    const base_at: usize = switch (aop) {
                        .ldr8, .ldr16, .ldr32, .ldr64, .ldrf32, .ldrf64, .ldr128 => 1,
                        else => 0,
                    };
                    const base = onlyVReg(ops[base_at], .use) orelse continue;
                    const x = onlyVReg(ops[2], .use) orelse continue;
                    const a = made[x.toIndex().?];
                    if (a == .invalid or mfunc.insts.items[a.toIndex().?].op != .target_op) continue;
                    const by = targetOp(mfunc, a);
                    if (by != .add_imm64 and by != .sub_imm64) continue;
                    const add = mfunc.instOperands(a);
                    const y = onlyVReg(add[1], .use) orelse continue;
                    if (defs[y.toIndex().?] != 1 or defs[base.toIndex().?] != 1) continue;
                    const scale: u6 = if (ops[3].kind.imm_u64 == 0) 0 else switch (aop) {
                        .ldr8, .str8 => 0,
                        .ldr16, .str16 => 1,
                        .ldr32, .str32, .ldrf32, .strf32 => 2,
                        .ldr128, .str128 => 4,
                        else => 3,
                    };
                    const bytes = add[2].kind.imm_u64 << scale;
                    if (add[3].kind.imm_u64 != 0 or bytes > 0xfff) continue;
                    const sum = try mfunc.newVReg(.gpr64);
                    mfunc.madeFor(insts.items[pos]);
                    const id = try mfunc.createInst(targetInst(by), &.{
                        .{ .kind = .{ .reg = .{ .vreg = sum } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = base } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .imm_u64 = bytes }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        add[3],
                    });
                    const at = mfunc.insts.items[iid.toIndex().?].operands.start;
                    mfunc.operand_pool.items[at + base_at].kind.reg.vreg = sum;
                    mfunc.operand_pool.items[at + 2].kind.reg.vreg = y;
                    try insts.insert(mfunc.allocator, pos, id);
                    if (!removeInst(mfunc, a, bid)) pos += 1;
                    folded += 1;
                },
                else => {},
            }
        }
    }
    return folded;
}

fn targetOp(mfunc: *const mir.MFunction, iid: mir.MInstId) selector.AArch64Op {
    return @fromBackingInt(@intCast(mfunc.insts.items[iid.toIndex().?].target_opcode));
}

fn onlyVReg(o: mir.MOperand, role: mir.OperandRole) ?mir.VReg {
    if (o.role != role or o.constraint != .any_in_class or o.kind != .reg or o.kind.reg != .vreg) return null;
    return o.kind.reg.vreg;
}

/// Takes `iid` out of its block; true when that is `here`.
fn removeInst(mfunc: *mir.MFunction, iid: mir.MInstId, here: mir.MBlockId) bool {
    const near = &mfunc.blocks.items[here.toIndex().?].insts;
    if (std.mem.lastIndexOfScalar(mir.MInstId, near.items, iid)) |i| {
        _ = near.orderedRemove(i);
        return true;
    }
    for (mfunc.block_order.items) |bid| {
        const insts = &mfunc.blocks.items[bid.toIndex().?].insts;
        const i = std.mem.indexOfScalar(mir.MInstId, insts.items, iid) orelse continue;
        _ = insts.orderedRemove(i);
        break;
    }
    return false;
}

/// P6.V2: `x * 2.0` is `x + x`, for every value of `x`, and an addition takes a cycle less.
pub fn foldDoubles(allocator: std.mem.Allocator, mfunc: *mir.MFunction) error{OutOfMemory}!u32 {
    var consts: std.AutoHashMapUnmanaged(mir.VReg, u64) = .empty;
    defer consts.deinit(allocator);
    for (mfunc.block_order.items) |bid| for (mfunc.blocks.items[bid.toIndex().?].insts.items) |iid| {
        if (mfunc.insts.items[iid.toIndex().?].op != .const_fp) continue;
        const ops = mfunc.instOperands(iid);
        if (ops[1].kind != .imm_u64 or ops[0].constraint != .any_in_class) continue;
        const two: u64 = if (ops[0].constraint.any_in_class == .fp64) @bitCast(@as(f64, 2)) else @as(u32, @bitCast(@as(f32, 2)));
        if (ops[1].kind.imm_u64 == two) try consts.put(allocator, onlyVReg(ops[0], .def) orelse continue, 0);
    };
    if (consts.count() == 0) return 0;
    try keepConstants(allocator, mfunc, &consts);
    var folded: u32 = 0;
    for (mfunc.block_order.items) |bid| for (mfunc.blocks.items[bid.toIndex().?].insts.items) |iid| {
        const inst = &mfunc.insts.items[iid.toIndex().?];
        if (inst.op != .target_op) continue;
        const to: selector.AArch64Op = switch (targetOp(mfunc, iid)) {
            .fmul32 => .fadd32,
            .fmul64 => .fadd64,
            else => continue,
        };
        const ops = mfunc.operand_pool.items[inst.operands.start..][0..3];
        const a = onlyVReg(ops[1], .use) orelse continue;
        const b = onlyVReg(ops[2], .use) orelse continue;
        if (consts.contains(b)) ops[2] = ops[1] else if (consts.contains(a)) ops[1] = ops[2] else continue;
        inst.target_opcode = @backingInt(to);
        folded += 1;
    };
    if (folded > 0) _ = try mir_dce.removeDeadConstDefs(allocator, mfunc, &.{});
    return folded;
}

/// P5.3: a constant in every lane is one instruction, without a register for the lane.
pub fn foldSplats(allocator: std.mem.Allocator, mfunc: *mir.MFunction) error{OutOfMemory}!u32 {
    var consts: std.AutoHashMapUnmanaged(mir.VReg, u64) = .empty;
    defer consts.deinit(allocator);
    for (mfunc.block_order.items) |bid| for (mfunc.blocks.items[bid.toIndex().?].insts.items) |iid| {
        if (splatSource(mfunc, iid)) |v| try consts.put(allocator, v, 0);
    };
    if (consts.count() == 0) return 0;
    try keepConstants(allocator, mfunc, &consts);
    var folded: u32 = 0;
    for (mfunc.block_order.items) |bid| for (mfunc.blocks.items[bid.toIndex().?].insts.items) |iid| {
        const lane = consts.get(splatSource(mfunc, iid) orelse continue) orelse continue;
        const bits = @as(u7, 8) << @intCast(mfunc.instOperands(iid)[2].kind.imm_u64);
        var all: u64 = if (bits == 64) lane else lane & (@as(u64, 1) << @intCast(bits)) - 1;
        var have = bits;
        while (have < 64) : (have *= 2) all |= all << @intCast(have);
        const word = encoder.vecImm(all) orelse continue;
        const inst = &mfunc.insts.items[iid.toIndex().?];
        const start = inst.operands.start;
        mfunc.operand_pool.items[start + 1] = .{ .kind = .{ .imm_u64 = word }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } };
        inst.* = .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.vec_imm), .operands = .{ .start = start, .len = 2 } };
        folded += 1;
    };
    if (folded > 0) _ = try mir_dce.removeDeadConstDefs(allocator, mfunc, &.{});
    return folded;
}

/// The register a `dup` of a virtual register copies to every lane.
fn splatSource(mfunc: *const mir.MFunction, iid: mir.MInstId) ?mir.VReg {
    const inst = mfunc.insts.items[iid.toIndex().?];
    if (inst.op != .target_op) return null;
    const aop: selector.AArch64Op = @fromBackingInt(@intCast(inst.target_opcode));
    if (aop != .vdup_gpr and aop != .vdup_fp) return null;
    const o = mfunc.instOperands(iid)[1];
    return if (o.kind == .reg and o.kind.reg == .vreg) o.kind.reg.vreg else null;
}

/// Leaves the registers in `consts` whose only definition is a constant and enters its bits.
fn keepConstants(allocator: std.mem.Allocator, mfunc: *const mir.MFunction, consts: *std.AutoHashMapUnmanaged(mir.VReg, u64)) error{OutOfMemory}!void {
    var seen: std.AutoHashMapUnmanaged(mir.VReg, void) = .empty;
    defer seen.deinit(allocator);
    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        for (blk.params.items) |p| _ = consts.remove(p);
        for (blk.insts.items) |iid| for (mfunc.instOperands(iid)) |o| {
            if (o.kind != .reg or o.kind.reg != .vreg or o.role == .use) continue;
            const slot = consts.getPtr(o.kind.reg.vreg) orelse continue;
            const op = mfunc.insts.items[iid.toIndex().?].op;
            const value: ?u64 = if (op != .const_int and op != .const_fp) null else switch (mfunc.instOperands(iid)[1].kind) {
                .imm_i64 => |x| @bitCast(x),
                .imm_u64 => |x| x,
                else => null,
            };
            const again = (try seen.getOrPut(allocator, o.kind.reg.vreg)).found_existing;
            if (value != null and !again) slot.* = value.? else _ = consts.remove(o.kind.reg.vreg);
        };
    }
}

fn countUses(mfunc: *const mir.MFunction, defs: []u8, uses: []u8) void {
    @memset(defs, 0);
    @memset(uses, 0);
    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        for (blk.params.items) |v| defs[v.toIndex().?] +|= 1;
        for (blk.insts.items) |iid| for (mfunc.instOperands(iid)) |o| {
            if (o.kind != .reg or o.kind.reg != .vreg) continue;
            const v = o.kind.reg.vreg.toIndex().?;
            if (o.role != .use) defs[v] +|= 1;
            if (o.role == .use or o.role == .tied_def_use) uses[v] +|= 1;
        };
        for (blk.succ_edges.items) |e| for (mfunc.edgeArgs(e)) |v| {
            uses[v.toIndex().?] +|= 1;
        };
    }
}

/// Pass 2c (M05P/A64Q2): Same-block deduplication of `sdiv32/64` and `udiv32/64` (turns
/// `sdiv+srem` / `udiv+urem` into a single checked divide + `msub`). Fixed stack table, zero allocs.
fn cseSameBlockDiv(mfunc: *mir.MFunction) error{ IdOverflow, OutOfMemory }!u32 {
    const sdiv32_id = @backingInt(selector.AArch64Op.sdiv32);
    const sdiv64_id = @backingInt(selector.AArch64Op.sdiv64);
    const udiv32_id = @backingInt(selector.AArch64Op.udiv32);
    const udiv64_id = @backingInt(selector.AArch64Op.udiv64);
    const DivEntry = struct {
        opcode: u16,
        dst: mir.VReg,
        lhs: mir.VReg,
        rhs: mir.VReg,
        bits: u64,
        rc: mir.RegClass,
        valid: bool = false,
    };
    var replaced: u32 = 0;

    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        var table: [16]DivEntry = undefined;
        var count: usize = 0;
        var next_slot: usize = 0;

        for (blk.insts.items) |*iid_ptr| {
            const iid = iid_ptr.*;
            const inst = mfunc.insts.items[iid.toIndex().?];
            const ops = mfunc.instOperands(iid);

            if (inst.op == .target_op and
                (inst.target_opcode == sdiv32_id or inst.target_opcode == sdiv64_id or
                    inst.target_opcode == udiv32_id or inst.target_opcode == udiv64_id) and
                ops.len == 4 and
                ops[0].role == .def and ops[0].kind == .reg and ops[0].kind.reg == .vreg and
                ops[1].role == .use and ops[1].kind == .reg and ops[1].kind.reg == .vreg and
                ops[2].role == .use and ops[2].kind == .reg and ops[2].kind.reg == .vreg and
                ops[3].kind == .imm_u64 and
                ops[0].constraint == .any_in_class)
            {
                const dst = ops[0].kind.reg.vreg;
                const lhs = ops[1].kind.reg.vreg;
                const rhs = ops[2].kind.reg.vreg;
                const bits = ops[3].kind.imm_u64;
                const rc = ops[0].constraint.any_in_class;

                var match_dst: ?mir.VReg = null;
                var match_rc: mir.RegClass = rc;
                for (table[0..count]) |e| {
                    if (!e.valid) continue;
                    if (e.opcode == inst.target_opcode and e.bits == bits and
                        mir.VReg.eql(e.lhs, lhs) and mir.VReg.eql(e.rhs, rhs))
                    {
                        match_dst = e.dst;
                        match_rc = e.rc;
                        break;
                    }
                }
                if (match_dst) |prev_dst| {
                    // Earlier checked divide already executed with identical operands, so traps already fired.
                    mfunc.madeFor(iid);
                    const copy_iid = try mfunc.createInst(
                        .{ .op = .copy },
                        &.{
                            ops[0],
                            .{ .kind = .{ .reg = .{ .vreg = prev_dst } }, .role = .use, .constraint = .{ .any_in_class = match_rc } },
                        },
                    );
                    iid_ptr.* = copy_iid;
                    replaced += 1;
                    // Invalidate entries killed by copy's def (`dst`).
                    for (table[0..count]) |*e| {
                        if (e.valid and (mir.VReg.eql(e.dst, dst) or mir.VReg.eql(e.lhs, dst) or mir.VReg.eql(e.rhs, dst))) {
                            e.valid = false;
                        }
                    }
                    continue;
                }
                // Invalidate entries killed by this divide's def before recording it.
                for (table[0..count]) |*e| {
                    if (e.valid and (mir.VReg.eql(e.dst, dst) or mir.VReg.eql(e.lhs, dst) or mir.VReg.eql(e.rhs, dst))) {
                        e.valid = false;
                    }
                }
                const entry: DivEntry = .{ .opcode = inst.target_opcode, .dst = dst, .lhs = lhs, .rhs = rhs, .bits = bits, .rc = rc, .valid = true };
                if (count < table.len) {
                    table[count] = entry;
                    count += 1;
                } else {
                    table[next_slot] = entry;
                    next_slot = (next_slot + 1) % table.len;
                }
                continue;
            }

            if (count > 0) {
                for (ops) |op| {
                    if (op.role == .use) continue;
                    if (op.kind != .reg or op.kind.reg != .vreg) continue;
                    const dv = op.kind.reg.vreg;
                    for (table[0..count]) |*e| {
                        if (e.valid and (mir.VReg.eql(e.dst, dv) or mir.VReg.eql(e.lhs, dv) or mir.VReg.eql(e.rhs, dv))) {
                            e.valid = false;
                        }
                    }
                }
            }
        }
    }
    return replaced;
}

/// Pass 2d (M05P/A64Q2): Collapse `v1 = add_imm v0, c1; v2 = add_imm v1, c2` (and matching `sub_imm`)
/// within a block when `shift12 == 0`, `c1 + c2 <= 4095`, and `v1` has a single def and single use.
fn fuseAddImmChain(mfunc: *mir.MFunction, def_counts: []const u32, use_counts: []const u32) error{ IdOverflow, OutOfMemory }!u32 {
    const add32_id = @backingInt(selector.AArch64Op.add_imm32);
    const add64_id = @backingInt(selector.AArch64Op.add_imm64);
    const sub32_id = @backingInt(selector.AArch64Op.sub_imm32);
    const sub64_id = @backingInt(selector.AArch64Op.sub_imm64);
    var fused: u32 = 0;

    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        var pos: usize = 0;
        while (pos < blk.insts.items.len) : (pos += 1) {
            const iid = blk.insts.items[pos];
            const inst = mfunc.insts.items[iid.toIndex().?];
            if (inst.op != .target_op) continue;
            const opc = inst.target_opcode;
            if (opc != add32_id and opc != add64_id and opc != sub32_id and opc != sub64_id) continue;

            const ops = mfunc.instOperands(iid);
            if (ops.len != 4) continue;
            if (ops[0].role != .def or ops[1].role != .use) continue;
            if (ops[0].kind != .reg or ops[1].kind != .reg or ops[1].kind.reg != .vreg) continue;
            if (ops[2].kind != .imm_u64 or ops[3].kind != .imm_u64 or ops[3].kind.imm_u64 != 0) continue;
            if (ops[0].constraint != .any_in_class or ops[1].constraint != .any_in_class) continue;

            const v1 = ops[1].kind.reg.vreg;
            const v1_i = v1.toIndex().?;
            if (def_counts[v1_i] != 1 or use_counts[v1_i] != 1) continue;
            const c2 = ops[2].kind.imm_u64;

            var search = pos;
            var steps: usize = 0;
            var found_pos: ?usize = null;
            while (search > 0 and steps < 16) : (steps += 1) {
                search -= 1;
                const cand_iid = blk.insts.items[search];
                const cand_inst = mfunc.insts.items[cand_iid.toIndex().?];
                if (cand_inst.op == .target_op and cand_inst.target_opcode == opc) {
                    const cops = mfunc.instOperands(cand_iid);
                    if (cops.len == 4 and
                        cops[0].role == .def and cops[0].kind == .reg and cops[0].kind.reg == .vreg and
                        mir.VReg.eql(cops[0].kind.reg.vreg, v1) and
                        cops[1].role == .use and cops[1].kind == .reg and cops[1].kind.reg == .vreg and
                        cops[2].kind == .imm_u64 and cops[3].kind == .imm_u64 and cops[3].kind.imm_u64 == 0 and
                        cops[0].constraint == .any_in_class and cops[1].constraint == .any_in_class and
                        !mir.VReg.eql(cops[1].kind.reg.vreg, v1))
                    {
                        found_pos = search;
                        break;
                    }
                }
                if (instDefsVReg(mfunc, cand_iid, v1)) break;
            }
            const def_pos = found_pos orelse continue;
            const cops = mfunc.instOperands(blk.insts.items[def_pos]);
            const v0 = cops[1].kind.reg.vreg;
            const sum = std.math.add(u64, cops[2].kind.imm_u64, c2) catch continue;
            if (sum > 4095) continue;

            var clobbered = false;
            for (blk.insts.items[def_pos + 1 .. pos]) |mid_iid| {
                if (instDefsVReg(mfunc, mid_iid, v0)) {
                    clobbered = true;
                    break;
                }
            }
            if (clobbered) continue;

            mfunc.madeFor(blk.insts.items[pos]);
            const new_iid = try mfunc.createInst(
                .{ .op = .target_op, .target_opcode = opc },
                &.{
                    ops[0],
                    cops[1],
                    .{ .kind = .{ .imm_u64 = sum }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                    .{ .kind = .{ .imm_u64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                },
            );
            blk.insts.items[pos] = new_iid;
            _ = blk.insts.orderedRemove(def_pos);
            pos -= 1;
            fused += 1;
        }
    }
    return fused;
}

/// Pass 2b (M05P/A64Q): `t = shift_imm rm, kind, amt` (single-def, single-use) consumed by
/// `add/sub/and/orr/eor` in the same block folds into `alu_shift32/64`. Never commutes `sub`.
fn fuseAluShift(mfunc: *mir.MFunction, def_counts: []const u32, use_counts: []const u32) error{ IdOverflow, OutOfMemory }!u32 {
    const shift_id = @backingInt(selector.AArch64Op.shift_imm);
    var fused: u32 = 0;

    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        var pos: usize = 0;
        while (pos < blk.insts.items.len) : (pos += 1) {
            const alu_iid = blk.insts.items[pos];
            const alu_inst = mfunc.insts.items[alu_iid.toIndex().?];
            if (alu_inst.op != .target_op) continue;
            const aop: selector.AArch64Op = @fromBackingInt(@intCast(alu_inst.target_opcode));
            const Spec = struct { op: selector.AluShiftOp, is64: bool, commutes: bool };
            const spec: Spec = switch (aop) {
                .add32 => .{ .op = .add, .is64 = false, .commutes = true },
                .add64 => .{ .op = .add, .is64 = true, .commutes = true },
                .sub32 => .{ .op = .sub, .is64 = false, .commutes = false },
                .sub64 => .{ .op = .sub, .is64 = true, .commutes = false },
                .and32 => .{ .op = .@"and", .is64 = false, .commutes = true },
                .and64 => .{ .op = .@"and", .is64 = true, .commutes = true },
                .orr32 => .{ .op = .orr, .is64 = false, .commutes = true },
                .orr64 => .{ .op = .orr, .is64 = true, .commutes = true },
                .eor32 => .{ .op = .eor, .is64 = false, .commutes = true },
                .eor64 => .{ .op = .eor, .is64 = true, .commutes = true },
                else => continue,
            };
            const ops = mfunc.instOperands(alu_iid);
            if (ops.len != 3) continue;
            if (ops[0].role != .def or ops[1].role != .use or ops[2].role != .use) continue;
            if (ops[0].kind != .reg or ops[1].kind != .reg or ops[2].kind != .reg) continue;
            if (ops[1].kind.reg != .vreg or ops[2].kind.reg != .vreg) continue;
            if (ops[0].constraint != .any_in_class or ops[1].constraint != .any_in_class or ops[2].constraint != .any_in_class) continue;

            const Pair = struct { rn: mir.VReg, t: mir.VReg };
            const pairs: [2]Pair = .{
                .{ .rn = ops[1].kind.reg.vreg, .t = ops[2].kind.reg.vreg },
                .{ .rn = ops[2].kind.reg.vreg, .t = ops[1].kind.reg.vreg },
            };
            const pair_count: usize = if (spec.commutes) 2 else 1;
            for (pairs[0..pair_count]) |pair| {
                const t_vi = pair.t.toIndex().?;
                if (def_counts[t_vi] != 1 or use_counts[t_vi] != 1) continue;

                var search = pos;
                var found_pos: ?usize = null;
                while (search > 0) {
                    search -= 1;
                    const cand_iid = blk.insts.items[search];
                    const cand_inst = mfunc.insts.items[cand_iid.toIndex().?];
                    if (cand_inst.op == .target_op and cand_inst.target_opcode == shift_id) {
                        const sops = mfunc.instOperands(cand_iid);
                        if (sops.len == 5 and
                            sops[0].role == .def and sops[0].kind == .reg and sops[0].kind.reg == .vreg and
                            mir.VReg.eql(sops[0].kind.reg.vreg, pair.t) and
                            sops[1].role == .use and sops[1].kind == .reg and sops[1].kind.reg == .vreg and
                            sops[2].kind == .imm_u64 and sops[3].kind == .imm_u64 and sops[4].kind == .imm_u64 and
                            sops[2].kind.imm_u64 <= @backingInt(selector.ShiftImmKind.asr) and
                            (sops[4].kind.imm_u64 != 0) == spec.is64 and
                            sops[3].kind.imm_u64 < (if (spec.is64) @as(u64, 64) else 32))
                        {
                            found_pos = search;
                            break;
                        }
                    }
                    if (instDefsVReg(mfunc, cand_iid, pair.t)) break;
                }
                const sp = found_pos orelse continue;
                const sops = mfunc.instOperands(blk.insts.items[sp]);
                const rm = sops[1].kind.reg.vreg;

                var clobbered = false;
                for (blk.insts.items[sp + 1 .. pos]) |mid_iid| {
                    if (instDefsVReg(mfunc, mid_iid, pair.rn) or instDefsVReg(mfunc, mid_iid, rm)) {
                        clobbered = true;
                        break;
                    }
                }
                if (clobbered) continue;

                const rc: mir.RegClass = if (spec.is64) .gpr64 else .gpr32;
                const new_aop: selector.AArch64Op = if (spec.is64) .alu_shift64 else .alu_shift32;
                mfunc.madeFor(blk.insts.items[pos]);
                const new_iid = try mfunc.createInst(
                    .{ .op = .target_op, .target_opcode = @backingInt(new_aop) },
                    &.{
                        ops[0],
                        .{ .kind = .{ .reg = .{ .vreg = pair.rn } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = rm } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .imm_u64 = @backingInt(spec.op) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        .{ .kind = .{ .imm_u64 = sops[2].kind.imm_u64 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        .{ .kind = .{ .imm_u64 = sops[3].kind.imm_u64 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                    },
                );
                blk.insts.items[pos] = new_iid;
                _ = blk.insts.orderedRemove(sp);
                pos -= 1;
                fused += 1;
                break;
            }
        }
    }
    return fused;
}

/// Pass 3 (M05P/P4.2): `m = vcmp x, y (signed/unsigned >, >=, <, <=)` used only by
/// `vbsl dst, m, a, b` with `{a, b} == {x, y}` is a lane-wise min or max of `x` and `y` (ties pick
/// equal values): one SMIN/SMAX/UMIN/UMAX replaces the compare, the select and its two copies.
/// 64-bit lanes have no NEON min/max and keep the compare + select.
fn fuseVecMinMax(mfunc: *mir.MFunction, def_counts: []const u32, use_counts: []u32) error{ IdOverflow, OutOfMemory }!u32 {
    const vcmp_id = @backingInt(selector.AArch64Op.vcmp);
    const vbsl_id = @backingInt(selector.AArch64Op.vbsl);
    var fused: u32 = 0;
    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        var pos: usize = 0;
        while (pos < blk.insts.items.len) : (pos += 1) {
            const sel_iid = blk.insts.items[pos];
            const sel = mfunc.insts.items[sel_iid.toIndex().?];
            if (sel.op != .target_op or sel.target_opcode != vbsl_id) continue;
            const sops = mfunc.instOperands(sel_iid);
            if (sops.len != 4) continue;
            var all_vreg = true;
            for (sops) |o| all_vreg = all_vreg and o.kind == .reg and o.kind.reg == .vreg and o.constraint == .any_in_class;
            if (!all_vreg or sops[0].role != .def) continue;
            const m = sops[1].kind.reg.vreg;
            if (def_counts[m.toIndex().?] != 1) continue;
            // The unique `vcmp` defining the mask, earlier in this block.
            var cmp_pos: ?usize = null;
            var k = pos;
            while (k > 0) {
                k -= 1;
                if (instDefsVReg(mfunc, blk.insts.items[k], m)) {
                    cmp_pos = k;
                    break;
                }
            }
            const cp = cmp_pos orelse continue;
            const cmp_iid = blk.insts.items[cp];
            const cmp = mfunc.insts.items[cmp_iid.toIndex().?];
            if (cmp.op != .target_op or cmp.target_opcode != vcmp_id) continue;
            const cops = mfunc.instOperands(cmp_iid);
            if (cops.len != 4 or cops[3].kind != .imm_u64) continue;
            if (cops[1].kind != .reg or cops[1].kind.reg != .vreg or cops[2].kind != .reg or cops[2].kind.reg != .vreg) continue;
            const imm = cops[3].kind.imm_u64;
            const sz_bits: u2 = @truncate(imm >> 8);
            const sz: encoder.VecSize = @fromBackingInt(sz_bits);
            if (sz == .d2) continue;
            var x = cops[1].kind.reg.vreg;
            var y = cops[2].kind.reg.vreg;
            // Normalize to `m = x > y` / `x >= y`.
            const Norm = struct { swap: bool, unsigned: bool };
            const n: Norm = switch (@as(selector.VecCmp, @fromBackingInt(@as(u8, @truncate(imm))))) {
                .sgt, .sge => .{ .swap = false, .unsigned = false },
                .slt, .sle => .{ .swap = true, .unsigned = false },
                .ugt, .uge => .{ .swap = false, .unsigned = true },
                .ult, .ule => .{ .swap = true, .unsigned = true },
                else => continue,
            };
            if (n.swap) std.mem.swap(mir.VReg, &x, &y);
            const a = sops[2].kind.reg.vreg;
            const b = sops[3].kind.reg.vreg;
            // `m ? x : y` with m = x > y is max; `m ? y : x` is min.
            const is_max = if (mir.VReg.eql(a, x) and mir.VReg.eql(b, y))
                true
            else if (mir.VReg.eql(a, y) and mir.VReg.eql(b, x))
                false
            else
                continue;
            // A mask may serve several selects (a min and a max), all of them over x and y.
            var pairs: u32 = 0;
            for (blk.insts.items[cp + 1 ..]) |iid| {
                const other = mfunc.insts.items[iid.toIndex().?];
                if (other.op != .target_op or other.target_opcode != vbsl_id) continue;
                const oo = mfunc.instOperands(iid);
                if (oo.len != 4 or oo[1].kind != .reg or oo[1].kind.reg != .vreg or oo[2].kind != .reg or oo[2].kind.reg != .vreg or oo[3].kind != .reg or oo[3].kind.reg != .vreg) continue;
                if (!mir.VReg.eql(oo[1].kind.reg.vreg, m)) continue;
                const p = oo[2].kind.reg.vreg;
                const q = oo[3].kind.reg.vreg;
                pairs += @intFromBool((mir.VReg.eql(p, x) and mir.VReg.eql(q, y)) or (mir.VReg.eql(p, y) and mir.VReg.eql(q, x)));
            }
            if (pairs != use_counts[m.toIndex().?]) continue;
            var clobbered = false;
            for (blk.insts.items[cp + 1 .. pos]) |mid| {
                if (instDefsVReg(mfunc, mid, x) or instDefsVReg(mfunc, mid, y)) clobbered = true;
            }
            if (clobbered) continue;
            const kind: selector.VecMinMax = if (n.unsigned) (if (is_max) .umax else .umin) else (if (is_max) .smax else .smin);
            mfunc.madeFor(blk.insts.items[pos]);
            const mm_iid = try mfunc.createInst(
                .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.vminmax) },
                &.{
                    sops[0],
                    .{ .kind = .{ .reg = .{ .vreg = x } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                    .{ .kind = .{ .reg = .{ .vreg = y } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                    .{ .kind = .{ .imm_u64 = @as(u64, @backingInt(kind)) | (@as(u64, sz_bits) << 8) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                },
            );
            blk.insts.items[pos] = mm_iid;
            use_counts[m.toIndex().?] -= 1;
            if (use_counts[m.toIndex().?] == 0) {
                _ = blk.insts.orderedRemove(cp);
                pos -= 1;
            }
            fused += 1;
        }
    }
    return fused;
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

    const n_comb = try run(std.testing.allocator, &mf, false);
    try std.testing.expectEqual(@as(u32, 2), n_comb);
    try std.testing.expectEqual(@as(usize, 5), mf.blocks.items[b0.toIndex().?].insts.items.len);
    const fused_iid = mf.blocks.items[b0.toIndex().?].insts.items[3];
    try std.testing.expectEqual(@backingInt(selector.AArch64Op.msub64), mf.insts.items[fused_iid.toIndex().?].target_opcode);
    try mir.verifyMir(&mf, .{});
    _ = target_mod.Target.aarch64_macos;
}

test "M05P/P4.2 aarch64 combines: single-use vcmp + vbsl of its own operands becomes SMIN/SMAX/UMIN/UMAX; 64-bit lanes, other arms and shared masks stay" {
    const Case = struct { cmp: selector.VecCmp, sz: encoder.VecSize, swap_arms: bool, second_use: bool, other_arm: bool, want: ?selector.VecMinMax };
    const cases = [_]Case{
        // m = x > y; m ? x : y = max; m ? y : x = min.
        .{ .cmp = .sgt, .sz = .s4, .swap_arms = false, .second_use = false, .other_arm = false, .want = .smax },
        .{ .cmp = .sgt, .sz = .s4, .swap_arms = true, .second_use = false, .other_arm = false, .want = .smin },
        // m = x < y; m ? x : y = min.
        .{ .cmp = .slt, .sz = .h8, .swap_arms = false, .second_use = false, .other_arm = false, .want = .smin },
        .{ .cmp = .ule, .sz = .b16, .swap_arms = false, .second_use = false, .other_arm = false, .want = .umin },
        .{ .cmp = .uge, .sz = .s4, .swap_arms = true, .second_use = false, .other_arm = false, .want = .umin },
        .{ .cmp = .ugt, .sz = .b16, .swap_arms = false, .second_use = false, .other_arm = false, .want = .umax },
        .{ .cmp = .sge, .sz = .d2, .swap_arms = false, .second_use = false, .other_arm = false, .want = null },
        .{ .cmp = .eq, .sz = .s4, .swap_arms = false, .second_use = false, .other_arm = false, .want = null },
        .{ .cmp = .sgt, .sz = .s4, .swap_arms = false, .second_use = true, .other_arm = false, .want = null },
        .{ .cmp = .sgt, .sz = .s4, .swap_arms = false, .second_use = false, .other_arm = true, .want = null },
    };
    const reg = struct {
        fn d(v: mir.VReg) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } };
        }
        fn u(v: mir.VReg) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } };
        }
    };
    for (cases) |c| {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const x = try mf.addBlockParam(b0, .vec128);
        const y = try mf.addBlockParam(b0, .vec128);
        const z = try mf.addBlockParam(b0, .vec128);
        const m = try mf.newVReg(.vec128);
        const dst = try mf.newVReg(.vec128);
        const dst2 = try mf.newVReg(.vec128);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.vcmp) }, &.{
            reg.d(m),                                                                                                                                                reg.u(x), reg.u(y),
            .{ .kind = .{ .imm_u64 = @as(u64, @backingInt(c.cmp)) | (@as(u64, @backingInt(c.sz)) << 8) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        });
        const arm_a = if (c.other_arm) z else if (c.swap_arms) y else x;
        const arm_b = if (c.swap_arms) x else y;
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.vbsl) }, &.{ reg.d(dst), reg.u(m), reg.u(arm_a), reg.u(arm_b) });
        var ret_v = dst;
        if (c.second_use) {
            _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.vbsl) }, &.{ reg.d(dst2), reg.u(m), reg.u(z), reg.u(dst) });
            ret_v = dst2;
        }
        _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = ret_v } }, .role = .use, .constraint = .{ .fixed = abi.PReg.fp(0) } },
        });
        _ = try run(std.testing.allocator, &mf, false);
        const insts = mf.blocks.items[b0.toIndex().?].insts.items;
        if (c.want) |want| {
            try std.testing.expectEqual(@as(usize, 2), insts.len);
            const mm = mf.insts.items[insts[0].toIndex().?];
            try std.testing.expectEqual(@backingInt(selector.AArch64Op.vminmax), mm.target_opcode);
            const ops = mf.instOperands(insts[0]);
            try std.testing.expectEqual(@as(u64, @backingInt(want)) | (@as(u64, @backingInt(c.sz)) << 8), ops[3].kind.imm_u64);
            // The operands keep the compare's normalized order (x > y): min/max are symmetric.
            const lhs = ops[1].kind.reg.vreg;
            const rhs = ops[2].kind.reg.vreg;
            try std.testing.expect((mir.VReg.eql(lhs, x) and mir.VReg.eql(rhs, y)) or (mir.VReg.eql(lhs, y) and mir.VReg.eql(rhs, x)));
        } else {
            try std.testing.expectEqual(@backingInt(selector.AArch64Op.vcmp), mf.insts.items[insts[0].toIndex().?].target_opcode);
        }
        try mir.verifyMir(&mf, .{});
    }
}

test "M05P/A64Q combines: mul+add->madd and shift_imm+alu->alu_shift" {
    const reg = struct {
        fn d(v: mir.VReg, rc: mir.RegClass) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .def, .constraint = .{ .any_in_class = rc } };
        }
        fn u(v: mir.VReg, rc: mir.RegClass) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .use, .constraint = .{ .any_in_class = rc } };
        }
    };

    // 1. mul64 + add64 (both orders) -> madd64
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const a = try mf.addBlockParam(b0, .gpr64);
        const b = try mf.addBlockParam(b0, .gpr64);
        const c = try mf.addBlockParam(b0, .gpr64);
        const t = try mf.newVReg(.gpr64);
        const dst = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.mul64) }, &.{ reg.d(t, .gpr64), reg.u(a, .gpr64), reg.u(b, .gpr64) });
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.add64) }, &.{ reg.d(dst, .gpr64), reg.u(t, .gpr64), reg.u(c, .gpr64) });
        _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
        });
        _ = try run(std.testing.allocator, &mf, false);
        const insts = mf.blocks.items[b0.toIndex().?].insts.items;
        try std.testing.expectEqual(@as(usize, 2), insts.len);
        try std.testing.expectEqual(@backingInt(selector.AArch64Op.madd64), mf.insts.items[insts[0].toIndex().?].target_opcode);
    }

    // 2. shift_imm + eor64 -> alu_shift64
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const x = try mf.addBlockParam(b0, .gpr64);
        const t = try mf.newVReg(.gpr64);
        const dst = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.shift_imm) }, &.{
            reg.d(t, .gpr64), reg.u(x, .gpr64),
            .{ .kind = .{ .imm_u64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } }, // lsr
            .{ .kind = .{ .imm_u64 = 33 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
            .{ .kind = .{ .imm_u64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } }, // is64
        });
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.eor64) }, &.{ reg.d(dst, .gpr64), reg.u(x, .gpr64), reg.u(t, .gpr64) });
        _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
        });
        _ = try run(std.testing.allocator, &mf, false);
        const insts = mf.blocks.items[b0.toIndex().?].insts.items;
        try std.testing.expectEqual(@as(usize, 2), insts.len);
        try std.testing.expectEqual(@backingInt(selector.AArch64Op.alu_shift64), mf.insts.items[insts[0].toIndex().?].target_opcode);
    }

    // 3. Negative: non-commutative sub(shift, rn) MUST NOT fuse.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const x = try mf.addBlockParam(b0, .gpr64);
        const y = try mf.addBlockParam(b0, .gpr64);
        const t = try mf.newVReg(.gpr64);
        const dst = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.shift_imm) }, &.{
            reg.d(t, .gpr64),                                                                        reg.u(x, .gpr64),
            .{ .kind = .{ .imm_u64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } }, .{ .kind = .{ .imm_u64 = 2 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
            .{ .kind = .{ .imm_u64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        });
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.sub64) }, &.{ reg.d(dst, .gpr64), reg.u(t, .gpr64), reg.u(y, .gpr64) });
        _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
        });
        _ = try run(std.testing.allocator, &mf, false);
        const insts = mf.blocks.items[b0.toIndex().?].insts.items;
        try std.testing.expectEqual(@as(usize, 3), insts.len);
        try std.testing.expectEqual(@backingInt(selector.AArch64Op.shift_imm), mf.insts.items[insts[0].toIndex().?].target_opcode);
    }

    // 4. Negative: intervening redefine of rm MUST NOT fuse.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const x = try mf.addBlockParam(b0, .gpr64);
        const y = try mf.addBlockParam(b0, .gpr64);
        const t = try mf.newVReg(.gpr64);
        const dst = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.shift_imm) }, &.{
            reg.d(t, .gpr64),                                                                        reg.u(x, .gpr64),
            .{ .kind = .{ .imm_u64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } }, .{ .kind = .{ .imm_u64 = 3 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
            .{ .kind = .{ .imm_u64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        });
        _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{ reg.d(x, .gpr64), .{ .kind = .{ .imm_i64 = 9 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } } });
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.add64) }, &.{ reg.d(dst, .gpr64), reg.u(y, .gpr64), reg.u(t, .gpr64) });
        _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
        });
        _ = try run(std.testing.allocator, &mf, false);
        const insts = mf.blocks.items[b0.toIndex().?].insts.items;
        try std.testing.expectEqual(@as(usize, 4), insts.len);
        try std.testing.expectEqual(@backingInt(selector.AArch64Op.shift_imm), mf.insts.items[insts[0].toIndex().?].target_opcode);
    }

    // 5. Negative: multi-use shift MUST NOT fuse.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const x = try mf.addBlockParam(b0, .gpr64);
        const t = try mf.newVReg(.gpr64);
        const d1 = try mf.newVReg(.gpr64);
        const d2 = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.shift_imm) }, &.{
            reg.d(t, .gpr64),                                                                        reg.u(x, .gpr64),
            .{ .kind = .{ .imm_u64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } }, .{ .kind = .{ .imm_u64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
            .{ .kind = .{ .imm_u64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        });
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.add64) }, &.{ reg.d(d1, .gpr64), reg.u(x, .gpr64), reg.u(t, .gpr64) });
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.orr64) }, &.{ reg.d(d2, .gpr64), reg.u(d1, .gpr64), reg.u(t, .gpr64) });
        _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = d2 } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
        });
        _ = try run(std.testing.allocator, &mf, false);
        const insts = mf.blocks.items[b0.toIndex().?].insts.items;
        try std.testing.expectEqual(@as(usize, 4), insts.len);
        try std.testing.expectEqual(@backingInt(selector.AArch64Op.shift_imm), mf.insts.items[insts[0].toIndex().?].target_opcode);
    }
}

test "M05P/A64Q2 combines: same-block div CSE and add_imm chain folding" {
    const reg = struct {
        fn d(v: mir.VReg, rc: mir.RegClass) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .def, .constraint = .{ .any_in_class = rc } };
        }
        fn u(v: mir.VReg, rc: mir.RegClass) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .use, .constraint = .{ .any_in_class = rc } };
        }
        fn imm(val: u64) mir.MOperand {
            return .{ .kind = .{ .imm_u64 = val }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } };
        }
    };

    // 1. Same-block sdiv64 CSE replaces second sdiv64 with copy.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const a = try mf.addBlockParam(b0, .gpr64);
        const b = try mf.addBlockParam(b0, .gpr64);
        const q1 = try mf.newVReg(.gpr64);
        const q2 = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.sdiv64), .has_side_effects = true }, &.{ reg.d(q1, .gpr64), reg.u(a, .gpr64), reg.u(b, .gpr64), reg.imm(64) });
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.sdiv64), .has_side_effects = true }, &.{ reg.d(q2, .gpr64), reg.u(a, .gpr64), reg.u(b, .gpr64), reg.imm(64) });
        _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = q2 } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
        });
        _ = try run(std.testing.allocator, &mf, false);
        const insts = mf.blocks.items[b0.toIndex().?].insts.items;
        try std.testing.expectEqual(@backingInt(selector.AArch64Op.sdiv64), mf.insts.items[insts[0].toIndex().?].target_opcode);
        try std.testing.expectEqual(mir.MOp.copy, mf.insts.items[insts[1].toIndex().?].op);
        try std.testing.expect(mir.VReg.eql(q1, mf.instOperands(insts[1])[1].kind.reg.vreg));
    }

    // 2. Negative: redefined operand between sdiv64s MUST NOT CSE.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const a = try mf.addBlockParam(b0, .gpr64);
        const b = try mf.addBlockParam(b0, .gpr64);
        const q1 = try mf.newVReg(.gpr64);
        const q2 = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.sdiv64), .has_side_effects = true }, &.{ reg.d(q1, .gpr64), reg.u(a, .gpr64), reg.u(b, .gpr64), reg.imm(64) });
        _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{ reg.d(a, .gpr64), .{ .kind = .{ .imm_i64 = 7 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } } });
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.sdiv64), .has_side_effects = true }, &.{ reg.d(q2, .gpr64), reg.u(a, .gpr64), reg.u(b, .gpr64), reg.imm(64) });
        _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = q2 } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
        });
        _ = try run(std.testing.allocator, &mf, false);
        const insts = mf.blocks.items[b0.toIndex().?].insts.items;
        try std.testing.expectEqual(mir.MOp.target_op, mf.insts.items[insts[2].toIndex().?].op);
        try std.testing.expectEqual(@backingInt(selector.AArch64Op.sdiv64), mf.insts.items[insts[2].toIndex().?].target_opcode);
    }

    // 3. 4x add_imm64 #1 collapses into a single add_imm64 #4.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const x0 = try mf.addBlockParam(b0, .gpr64);
        const x1 = try mf.newVReg(.gpr64);
        const x2 = try mf.newVReg(.gpr64);
        const x3 = try mf.newVReg(.gpr64);
        const x4 = try mf.newVReg(.gpr64);
        const add_id = @backingInt(selector.AArch64Op.add_imm64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = add_id }, &.{ reg.d(x1, .gpr64), reg.u(x0, .gpr64), reg.imm(1), reg.imm(0) });
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = add_id }, &.{ reg.d(x2, .gpr64), reg.u(x1, .gpr64), reg.imm(1), reg.imm(0) });
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = add_id }, &.{ reg.d(x3, .gpr64), reg.u(x2, .gpr64), reg.imm(1), reg.imm(0) });
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = add_id }, &.{ reg.d(x4, .gpr64), reg.u(x3, .gpr64), reg.imm(1), reg.imm(0) });
        _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = x4 } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
        });
        _ = try run(std.testing.allocator, &mf, false);
        const insts = mf.blocks.items[b0.toIndex().?].insts.items;
        try std.testing.expectEqual(@as(usize, 2), insts.len);
        try std.testing.expectEqual(add_id, mf.insts.items[insts[0].toIndex().?].target_opcode);
        try std.testing.expectEqual(@as(u64, 4), mf.instOperands(insts[0])[2].kind.imm_u64);
    }

    // 4. Negative: add_imm chain exceeding 4095 MUST NOT fold.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const x0 = try mf.addBlockParam(b0, .gpr64);
        const x1 = try mf.newVReg(.gpr64);
        const x2 = try mf.newVReg(.gpr64);
        const add_id = @backingInt(selector.AArch64Op.add_imm64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = add_id }, &.{ reg.d(x1, .gpr64), reg.u(x0, .gpr64), reg.imm(3000), reg.imm(0) });
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = add_id }, &.{ reg.d(x2, .gpr64), reg.u(x1, .gpr64), reg.imm(2000), reg.imm(0) });
        _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = x2 } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
        });
        _ = try run(std.testing.allocator, &mf, false);
        const insts = mf.blocks.items[b0.toIndex().?].insts.items;
        try std.testing.expectEqual(@as(usize, 3), insts.len);
    }
}

test "P5.3 combines: zero operands, constant splats and extensions of narrow values" {
    const alloc = std.testing.allocator;
    const reg = struct {
        fn f(v: mir.VReg, role: mir.OperandRole, rc: mir.RegClass) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = role, .constraint = .{ .any_in_class = rc } };
        }
    }.f;
    const num = struct {
        fn f(v: u64) mir.MOperand {
            return .{ .kind = .{ .imm_u64 = v }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } };
        }
    }.f;
    const op = struct {
        fn f(o: selector.AArch64Op) mir.MInst {
            return .{ .op = .target_op, .target_opcode = @backingInt(o) };
        }
    }.f;
    const isOp = struct {
        fn f(mf: *const mir.MFunction, i: mir.MInstId, o: selector.AArch64Op) bool {
            const inst = mf.insts.items[i.toIndex().?];
            return inst.op == .target_op and inst.target_opcode == @backingInt(o);
        }
    }.f;
    // The zero of `0 - x` becomes xzr, that of `x - 0` stays; a splat of 7 is one instruction, one of 0x12345 is not.
    {
        var mf = mir.MFunction.init(alloc, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b = try mf.createBlock();
        const x = try mf.addBlockParam(b, .gpr32);
        const zero = try mf.newVReg(.gpr32);
        const d = [_]mir.VReg{ try mf.newVReg(.gpr32), try mf.newVReg(.gpr32) };
        const k = [_]mir.VReg{ try mf.newVReg(.gpr32), try mf.newVReg(.gpr32) };
        const v = [_]mir.VReg{ try mf.newVReg(.vec128), try mf.newVReg(.vec128) };
        _ = try mf.appendInst(b, .{ .op = .const_int }, &.{ reg(zero, .def, .gpr32), num(0) });
        const neg = try mf.appendInst(b, op(.sub32), &.{ reg(d[0], .def, .gpr32), reg(zero, .use, .gpr32), reg(x, .use, .gpr32) });
        const same = try mf.appendInst(b, op(.sub32), &.{ reg(d[1], .def, .gpr32), reg(x, .use, .gpr32), reg(zero, .use, .gpr32) });
        var dups: [2]mir.MInstId = undefined;
        for (0..2) |i| {
            _ = try mf.appendInst(b, .{ .op = .const_int }, &.{ reg(k[i], .def, .gpr32), num(if (i == 0) 7 else 0x12345) });
            dups[i] = try mf.appendInst(b, op(.vdup_gpr), &.{ reg(v[i], .def, .vec128), reg(k[i], .use, .gpr32), num(@backingInt(encoder.VecSize.s4)) });
        }
        _ = try mf.appendInst(b, .{ .op = .ret, .is_terminator = true }, &.{ reg(d[0], .use, .gpr32), reg(d[1], .use, .gpr32), reg(v[0], .use, .vec128), reg(v[1], .use, .vec128) });
        try std.testing.expectEqual(1, try foldZeros(alloc, &mf));
        try std.testing.expect(abi.PReg.eql(abi.PReg.xzr, mf.instOperands(neg)[1].kind.reg.preg));
        try std.testing.expectEqual(zero, mf.instOperands(same)[2].kind.reg.vreg);
        try std.testing.expectEqual(1, try foldSplats(alloc, &mf));
        try std.testing.expect(isOp(&mf, dups[0], .vec_imm) and isOp(&mf, dups[1], .vdup_gpr));
        try std.testing.expectEqual(encoder.vecImm(0x7_0000_0007).?, @as(u32, @intCast(mf.instOperands(dups[0])[1].kind.imm_u64)));
        try std.testing.expectEqual(7, mf.blocks.items[0].insts.items.len); // the 7 is gone
    }
    // `(u8)(x - k) <u c`: the extension goes when `x` is a byte and `k + c` is at most 256.
    const Case = struct { load: selector.AArch64Op, k: u64, c: u64, cond: encoder.Cond, goes: bool, bit: u64 = 0, with_or: bool = true };
    for ([_]Case{
        .{ .load = .ldr8, .k = 48, .c = 10, .cond = .cc, .goes = true },
        .{ .load = .ldr8, .k = 97, .c = 26, .cond = .cc, .goes = true, .bit = 0x20 },
        .{ .load = .ldr8, .k = 97, .c = 26, .cond = .cc, .goes = false, .bit = 0x20, .with_or = false },
        .{ .load = .ldr8, .k = 97, .c = 26, .cond = .cc, .goes = false, .bit = 0x100 },
        .{ .load = .ldr8, .k = 48, .c = 208, .cond = .cs, .goes = true },
        .{ .load = .ldr8, .k = 48, .c = 208, .cond = .hi, .goes = false },
        .{ .load = .ldr8, .k = 48, .c = 209, .cond = .cc, .goes = false },
        .{ .load = .ldr8, .k = 48, .c = 10, .cond = .lt, .goes = false },
        .{ .load = .ldr16, .k = 48, .c = 10, .cond = .cc, .goes = false },
    }) |c| {
        var mf = mir.MFunction.init(alloc, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b = try mf.createBlock();
        const p = try mf.addBlockParam(b, .gpr64);
        var r: [5]mir.VReg = undefined;
        for (&r) |*x| x.* = try mf.newVReg(.gpr32);
        _ = try mf.appendInst(b, op(c.load), &.{ reg(r[0], .def, .gpr32), reg(p, .use, .gpr64) });
        const known = try mf.appendInst(b, op(.uxtb32), &.{ reg(r[1], .def, .gpr32), reg(r[0], .use, .gpr32) });
        const low = try mf.newVReg(.gpr32);
        if (c.bit != 0) _ = try mf.appendInst(b, op(.orr_imm32), &.{ reg(low, .def, .gpr32), reg(r[0], .use, .gpr32), num(c.bit) });
        _ = try mf.appendInst(b, op(.sub_imm32), &.{ reg(r[2], .def, .gpr32), reg(if (c.bit != 0) low else r[0], .use, .gpr32), num(c.k), num(0) });
        const ext = try mf.appendInst(b, op(.uxtb32), &.{ reg(r[3], .def, .gpr32), reg(r[2], .use, .gpr32) });
        _ = try mf.appendInst(b, op(.cmp_set_imm32), &.{ reg(r[4], .def, .gpr32), reg(r[3], .use, .gpr32), num(c.c), num(0), num(0), num(@backingInt(c.cond)) });
        _ = try mf.appendInst(b, .{ .op = .ret, .is_terminator = true }, &.{ reg(r[1], .use, .gpr32), reg(r[4], .use, .gpr32) });
        _ = try dropKnownExtensions(alloc, &mf, c.with_or);
        try std.testing.expectEqual(!c.goes, isOp(&mf, ext, .uxtb32));
        try std.testing.expectEqual(c.load == .ldr16, isOp(&mf, known, .uxtb32));
    }
    // P6.V2: a block parameter is a byte when every edge passes one.
    const Param = struct { back: enum { byte, half, small, negative }, with_or: bool = true, goes: bool };
    for ([_]Param{
        .{ .back = .byte, .goes = true },
        .{ .back = .small, .goes = true },
        .{ .back = .half, .goes = false },
        .{ .back = .negative, .goes = false },
        .{ .back = .byte, .with_or = false, .goes = false },
    }) |c| {
        var mf = mir.MFunction.init(alloc, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const b1 = try mf.createBlock();
        const p = try mf.addBlockParam(b0, .gpr64);
        const own = try mf.addBlockParam(b0, .gpr32); // from the caller: any bits
        const x = try mf.addBlockParam(b1, .gpr32);
        var r: [4]mir.VReg = undefined;
        for (&r) |*v| v.* = try mf.newVReg(.gpr32);
        _ = try mf.appendInst(b0, op(.ldr8), &.{ reg(r[0], .def, .gpr32), reg(p, .use, .gpr64) });
        const caller = try mf.appendInst(b0, op(.uxtb32), &.{ reg(r[3], .def, .gpr32), reg(own, .use, .gpr32) });
        _ = try mf.appendInst(b0, .{ .op = .jump, .is_terminator = true }, &.{});
        try mf.addEdge(b0, b1, &.{r[0]});
        const ext = try mf.appendInst(b1, op(.uxtb32), &.{ reg(r[1], .def, .gpr32), reg(x, .use, .gpr32) });
        _ = switch (c.back) {
            .byte => try mf.appendInst(b1, op(.ldr8), &.{ reg(r[2], .def, .gpr32), reg(p, .use, .gpr64) }),
            .half => try mf.appendInst(b1, op(.ldr16), &.{ reg(r[2], .def, .gpr32), reg(p, .use, .gpr64) }),
            .small, .negative => try mf.appendInst(b1, .{ .op = .const_int }, &.{ reg(r[2], .def, .gpr32), .{ .kind = .{ .imm_i64 = if (c.back == .small) 200 else -1 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } } }),
        };
        _ = try mf.appendInst(b1, .{ .op = .jump, .is_terminator = true }, &.{});
        try mf.addEdge(b1, b1, &.{r[2]});
        _ = try dropKnownExtensions(alloc, &mf, c.with_or);
        try std.testing.expectEqual(!c.goes, isOp(&mf, ext, .uxtb32));
        try std.testing.expect(isOp(&mf, caller, .uxtb32));
    }
}

test "P6.V2 a compare added to a value is one conditional increment" {
    const alloc = std.testing.allocator;
    const Op = selector.AArch64Op;
    const reg = struct {
        fn f(v: mir.VReg, role: mir.OperandRole, class: mir.RegClass) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = role, .constraint = .{ .any_in_class = class } };
        }
    }.f;
    const num = struct {
        fn f(v: u64) mir.MOperand {
            return .{ .kind = .{ .imm_u64 = v }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } };
        }
    }.f;
    const Shape = enum { plain, swapped, constant, read_twice, operand_changes };
    for ([_]Shape{ .plain, .swapped, .constant, .read_twice, .operand_changes }) |shape| {
        errdefer std.debug.print("{t}\n", .{shape});
        var mf = mir.MFunction.init(alloc, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b = try mf.createBlock();
        const x = try mf.addBlockParam(b, .gpr64);
        const y = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b, targetInst(.neg64), &.{ reg(y, .def, .gpr64), reg(x, .use, .gpr64) });
        const c = try mf.newVReg(.gpr32);
        const w = try mf.newVReg(.gpr64);
        const d = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b, targetInst(.cmp_set64), &.{ reg(c, .def, .gpr32), reg(x, .use, .gpr64), reg(y, .use, .gpr64), num(0), num(@backingInt(encoder.Cond.lt)) });
        _ = try mf.appendInst(b, targetInst(.uxtw64), &.{ reg(w, .def, .gpr64), reg(c, .use, .gpr32) });
        if (shape == .operand_changes) _ = try mf.appendInst(b, targetInst(.neg64), &.{ reg(y, .def, .gpr64), reg(x, .use, .gpr64) });
        _ = switch (shape) {
            .constant => try mf.appendInst(b, targetInst(.add_imm64), &.{ reg(d, .def, .gpr64), reg(w, .use, .gpr64), num(1), num(0) }),
            .swapped => try mf.appendInst(b, targetInst(.add64), &.{ reg(d, .def, .gpr64), reg(w, .use, .gpr64), reg(x, .use, .gpr64) }),
            else => try mf.appendInst(b, targetInst(.add64), &.{ reg(d, .def, .gpr64), reg(x, .use, .gpr64), reg(w, .use, .gpr64) }),
        };
        _ = try mf.appendInst(b, .{ .op = .ret, .is_terminator = true }, &.{ reg(d, .use, .gpr64), reg(if (shape == .read_twice) c else d, .use, .gpr64) });

        const goes = shape != .read_twice and shape != .operand_changes;
        try std.testing.expectEqual(@intFromBool(shape == .constant), try foldCounts(alloc, &mf, true));
        try std.testing.expectEqual(@intFromBool(goes), try foldCounts(alloc, &mf, false));
        if (!goes) continue;
        // The arm the select makes stays its own, also when the value is a constant 1.
        _ = try foldSelectArms(alloc, &mf);
        const insts = mf.blocks.items[0].insts.items;
        try std.testing.expectEqual(@as(usize, if (shape == .constant) 4 else 3), insts.len);
        const sel = insts[insts.len - 2];
        try std.testing.expectEqual(@backingInt(Op.csel_cmp64), mf.insts.items[sel.toIndex().?].target_opcode);
        const ops = mf.instOperands(sel);
        const how: selector.SelectElse = @bitCast(@as(u8, @intCast(ops[3].kind.imm_u64 >> 16)));
        try std.testing.expect(how.op == .plus_one and how.inverted);
        try std.testing.expect(ops[1].kind == .reg and mir.VReg.eql(ops[1].kind.reg.vreg, ops[2].kind.reg.vreg));
        if (shape != .constant) try std.testing.expectEqual(x, ops[1].kind.reg.vreg);
    }
}

test "P6.V2 an index gives its constant to the base and is extended by its shift; a double is a sum" {
    const alloc = std.testing.allocator;
    const Op = selector.AArch64Op;
    const reg = struct {
        fn f(v: mir.VReg, role: mir.OperandRole, class: mir.RegClass) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = role, .constraint = .{ .any_in_class = class } };
        }
    }.f;
    const num = struct {
        fn f(v: u64) mir.MOperand {
            return .{ .kind = .{ .imm_u64 = v }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } };
        }
    }.f;
    const Shape = enum { plain, far, read_twice };
    for ([_]Shape{ .plain, .far, .read_twice }) |shape| for ([_]bool{ false, true }) |copied| {
        errdefer std.debug.print("{t} {}\n", .{ shape, copied });
        var mf = mir.MFunction.init(alloc, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b = try mf.createBlock();
        const base = try mf.addBlockParam(b, .gpr64);
        const w = try mf.addBlockParam(b, .gpr32);
        const x = try mf.newVReg(.gpr64);
        const y = try mf.newVReg(.gpr64);
        const i = try mf.newVReg(.gpr64);
        const d = try mf.newVReg(.gpr32);
        _ = try mf.appendInst(b, if (copied) .{ .op = .copy } else targetInst(.uxtw64), &.{ reg(x, .def, .gpr64), reg(w, .use, .gpr32) });
        _ = try mf.appendInst(b, targetInst(.shift_imm), &.{ reg(y, .def, .gpr64), reg(x, .use, .gpr64), num(@backingInt(selector.ShiftImmKind.lsl)), num(4), num(1) });
        _ = try mf.appendInst(b, targetInst(.add_imm64), &.{ reg(i, .def, .gpr64), reg(y, .use, .gpr64), num(if (shape == .far) 1024 else 8), num(0) });
        const load = try mf.appendInst(b, targetInst(.ldr32), &.{ reg(d, .def, .gpr32), reg(base, .use, .gpr64), reg(i, .use, .gpr64), num(1) });
        _ = try mf.appendInst(b, .{ .op = .ret, .is_terminator = true }, &.{ reg(d, .use, .gpr32), if (shape == .read_twice) reg(i, .use, .gpr64) else reg(d, .use, .gpr32) });
        // 1024 elements of four bytes do not fit the immediate of `add`.
        const goes = shape == .plain;
        try std.testing.expectEqual(@as(u32, if (goes) 2 else 1), try foldAddresses(alloc, &mf));
        const insts = mf.blocks.items[0].insts.items;
        try std.testing.expectEqual(@as(usize, 4), insts.len);
        try std.testing.expectEqual(Op.uxtw_lsl64, targetOp(&mf, insts[0]));
        try std.testing.expectEqual(w, mf.instOperands(insts[0])[1].kind.reg.vreg);
        const sum = mf.instOperands(insts[1]);
        try std.testing.expectEqual(if (goes) base else y, sum[1].kind.reg.vreg);
        try std.testing.expectEqual(@as(u64, switch (shape) {
            .plain => 32,
            .far => 1024,
            .read_twice => 8,
        }), sum[2].kind.imm_u64);
        try std.testing.expectEqual(if (goes) y else i, mf.instOperands(load)[2].kind.reg.vreg);
    };
    for ([_]f64{ 2, 4 }) |k| {
        var mf = mir.MFunction.init(alloc, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b = try mf.createBlock();
        const x = try mf.addBlockParam(b, .fp64);
        const c = try mf.newVReg(.fp64);
        const d = try mf.newVReg(.fp64);
        _ = try mf.appendInst(b, .{ .op = .const_fp }, &.{ reg(c, .def, .fp64), num(@bitCast(k)) });
        const mul = try mf.appendInst(b, targetInst(.fmul64), &.{ reg(d, .def, .fp64), reg(c, .use, .fp64), reg(x, .use, .fp64) });
        _ = try mf.appendInst(b, .{ .op = .ret, .is_terminator = true }, &.{reg(d, .use, .fp64)});
        try std.testing.expectEqual(@as(u32, if (k == 2) 1 else 0), try foldDoubles(alloc, &mf));
        try std.testing.expectEqual(if (k == 2) Op.fadd64 else Op.fmul64, targetOp(&mf, mul));
        if (k == 2) for (mf.instOperands(mul)[1..]) |o| try std.testing.expectEqual(x, o.kind.reg.vreg);
        try std.testing.expectEqual(@as(usize, if (k == 2) 2 else 3), mf.blocks.items[0].insts.items.len);
    }
}
