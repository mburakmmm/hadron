//! x86-64 MIR vector combines (M05P/P4.2).
//!
//! `m = vicmp x, y (signed/unsigned >, >=, <, <=)` used only by `vselect dst, m, a, b` with
//! `{a, b} == {x, y}` (one, or a min and a max) is a lane-wise min or max of `x` and `y` (ties select equal values). Where the
//! CPU has the instruction (SSE2: `pminub/pmaxub`, `pminsw/pmaxsw`; SSE4.1: the signed byte,
//! unsigned word and both dword forms) one `vbin` replaces the compare (up to two bias `pxor`s and
//! the compare itself) and the and/andn/or select. 64-bit lanes have no packed min/max below
//! AVX-512 and keep the compare + select.
const std = @import("std");
const mir = @import("../../mir/mir.zig");
const isel = @import("isel.zig");
const features_mod = @import("../../target/features.zig");

/// Packed min/max encoding: (0F 38 map?, opcode); `null` when the CPU lacks it.
pub fn minMaxEnc(lane_bytes: u64, unsigned: bool, is_min: bool, sse4_1: bool) ?struct { map38: bool, opc: u8 } {
    return switch (lane_bytes) {
        1 => if (unsigned)
            .{ .map38 = false, .opc = if (is_min) 0xda else 0xde }
        else if (sse4_1)
            .{ .map38 = true, .opc = if (is_min) 0x38 else 0x3c }
        else
            null,
        2 => if (!unsigned)
            .{ .map38 = false, .opc = if (is_min) 0xea else 0xee }
        else if (sse4_1)
            .{ .map38 = true, .opc = if (is_min) 0x3a else 0x3e }
        else
            null,
        4 => if (sse4_1) .{ .map38 = true, .opc = if (unsigned) (if (is_min) @as(u8, 0x3b) else 0x3f) else (if (is_min) @as(u8, 0x39) else 0x3d) } else null,
        else => null,
    };
}

fn isVReg(op: mir.MOperand) bool {
    return op.kind == .reg and op.kind.reg == .vreg;
}

fn defines(mf: *const mir.MFunction, iid: mir.MInstId, v: mir.VReg) bool {
    for (mf.instOperands(iid)) |op| {
        if (op.role == .use or !isVReg(op)) continue;
        if (mir.VReg.eql(op.kind.reg.vreg, v)) return true;
    }
    return false;
}

/// Runs the fusion over every block; returns the number of compare + select pairs fused.
pub fn run(allocator: std.mem.Allocator, mf: *mir.MFunction, features: features_mod.X86_64Features) error{ IdOverflow, OutOfMemory }!u32 {
    const n = mf.vregs.items.len;
    if (n == 0) return 0;
    const defs = try allocator.alloc(u32, n);
    defer allocator.free(defs);
    const uses = try allocator.alloc(u32, n);
    defer allocator.free(uses);
    @memset(defs, 0);
    @memset(uses, 0);
    for (mf.block_order.items) |bid| {
        const blk = &mf.blocks.items[bid.toIndex().?];
        for (blk.params.items) |bp| defs[bp.toIndex().?] += 1;
        for (blk.insts.items) |iid| {
            for (mf.instOperands(iid)) |op| {
                if (!isVReg(op)) continue;
                const vi = op.kind.reg.vreg.toIndex().?;
                switch (op.role) {
                    .use => uses[vi] += 1,
                    .def, .early_clobber_def => defs[vi] += 1,
                    .tied_def_use => {
                        defs[vi] += 1;
                        uses[vi] += 1;
                    },
                }
            }
        }
        for (blk.succ_edges.items) |edge| {
            for (mf.edgeArgs(edge)) |ev| uses[ev.toIndex().?] += 1;
        }
    }

    const vicmp_id = @backingInt(isel.X86Op.vicmp);
    const vselect_id = @backingInt(isel.X86Op.vselect);
    var fused: u32 = 0;
    for (mf.block_order.items) |bid| {
        const blk = &mf.blocks.items[bid.toIndex().?];
        var pos: usize = 0;
        while (pos < blk.insts.items.len) : (pos += 1) {
            const sel_iid = blk.insts.items[pos];
            const sel = mf.insts.items[sel_iid.toIndex().?];
            if (sel.op != .target_op or sel.target_opcode != vselect_id) continue;
            const sops = mf.instOperands(sel_iid);
            if (sops.len != 5 or !isVReg(sops[0]) or !isVReg(sops[1]) or !isVReg(sops[2]) or !isVReg(sops[3])) continue;
            if (sops[0].role != .def) continue;
            const m = sops[1].kind.reg.vreg;
            if (defs[m.toIndex().?] != 1) continue;
            var cmp_pos: ?usize = null;
            var k = pos;
            while (k > 0) {
                k -= 1;
                if (defines(mf, blk.insts.items[k], m)) {
                    cmp_pos = k;
                    break;
                }
            }
            const cp = cmp_pos orelse continue;
            const cmp_iid = blk.insts.items[cp];
            const cmp = mf.insts.items[cmp_iid.toIndex().?];
            if (cmp.op != .target_op or cmp.target_opcode != vicmp_id) continue;
            const cops = mf.instOperands(cmp_iid);
            if (cops.len != 11 or !isVReg(cops[1]) or !isVReg(cops[2]) or cops[7].kind != .imm_u64 or cops[8].kind != .imm_u64) continue;
            var x = cops[1].kind.reg.vreg;
            var y = cops[2].kind.reg.vreg;
            const Norm = struct { swap: bool, unsigned: bool };
            const nrm: Norm = switch (@as(isel.ICmpKind, @fromBackingInt(@as(u8, @truncate(cops[7].kind.imm_u64))))) {
                .sgt, .sge => .{ .swap = false, .unsigned = false },
                .slt, .sle => .{ .swap = true, .unsigned = false },
                .ugt, .uge => .{ .swap = false, .unsigned = true },
                .ult, .ule => .{ .swap = true, .unsigned = true },
                else => continue,
            };
            if (nrm.swap) std.mem.swap(mir.VReg, &x, &y);
            const a = sops[2].kind.reg.vreg;
            const b = sops[3].kind.reg.vreg;
            // `m ? x : y` with m = x > y (or >=) is max; `m ? y : x` is min.
            const is_min = if (mir.VReg.eql(a, x) and mir.VReg.eql(b, y))
                false
            else if (mir.VReg.eql(a, y) and mir.VReg.eql(b, x))
                true
            else
                continue;
            // A mask may serve several selects (a min and a max), all of them over x and y.
            var pairs: u32 = 0;
            for (blk.insts.items[cp + 1 ..]) |iid| {
                const other = mf.insts.items[iid.toIndex().?];
                if (other.op != .target_op or other.target_opcode != vselect_id) continue;
                const oo = mf.instOperands(iid);
                if (oo.len != 5 or !isVReg(oo[1]) or !isVReg(oo[2]) or !isVReg(oo[3]) or !mir.VReg.eql(oo[1].kind.reg.vreg, m)) continue;
                const p = oo[2].kind.reg.vreg;
                const q = oo[3].kind.reg.vreg;
                pairs += @intFromBool((mir.VReg.eql(p, x) and mir.VReg.eql(q, y)) or (mir.VReg.eql(p, y) and mir.VReg.eql(q, x)));
            }
            if (pairs != uses[m.toIndex().?]) continue;
            const enc = minMaxEnc(cops[8].kind.imm_u64, nrm.unsigned, is_min, features.sse4_1) orelse continue;
            var clobbered = false;
            for (blk.insts.items[cp + 1 .. pos]) |mid| {
                if (defines(mf, mid, x) or defines(mf, mid, y)) clobbered = true;
            }
            if (clobbered) continue;
            mf.madeFor(blk.insts.items[pos]);
            const vb_iid = try mf.createInst(
                .{ .op = .target_op, .target_opcode = @backingInt(isel.X86Op.vbin) },
                &.{
                    sops[0],
                    .{ .kind = .{ .reg = .{ .vreg = x } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                    .{ .kind = .{ .reg = .{ .vreg = y } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                    .{ .kind = .{ .imm_u64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    .{ .kind = .{ .imm_u64 = @intFromBool(enc.map38) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    .{ .kind = .{ .imm_u64 = enc.opc }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    // Packed min/max are commutative.
                    .{ .kind = .{ .imm_u64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                },
            );
            blk.insts.items[pos] = vb_iid;
            uses[m.toIndex().?] -= 1;
            if (uses[m.toIndex().?] == 0) {
                _ = blk.insts.orderedRemove(cp);
                pos -= 1;
            }
            fused += 1;
        }
    }
    return fused;
}

test "M05P/P4.2 x86-64 packed min/max encodings match an independent assembler; SSE2-only forms without SSE4.1; no 64-bit lanes" {
    const encoder = @import("encoder.zig");
    // Goldens: clang integrated assembler (`pminsb xmm1, xmm2` ... `pmaxud xmm1, xmm2`).
    const Row = struct { eb: u64, unsigned: bool, is_min: bool, bytes: []const u8 };
    const rows = [_]Row{
        .{ .eb = 1, .unsigned = false, .is_min = true, .bytes = &.{ 0x66, 0x0f, 0x38, 0x38, 0xca } },
        .{ .eb = 1, .unsigned = false, .is_min = false, .bytes = &.{ 0x66, 0x0f, 0x38, 0x3c, 0xca } },
        .{ .eb = 1, .unsigned = true, .is_min = true, .bytes = &.{ 0x66, 0x0f, 0xda, 0xca } },
        .{ .eb = 1, .unsigned = true, .is_min = false, .bytes = &.{ 0x66, 0x0f, 0xde, 0xca } },
        .{ .eb = 2, .unsigned = false, .is_min = true, .bytes = &.{ 0x66, 0x0f, 0xea, 0xca } },
        .{ .eb = 2, .unsigned = false, .is_min = false, .bytes = &.{ 0x66, 0x0f, 0xee, 0xca } },
        .{ .eb = 2, .unsigned = true, .is_min = true, .bytes = &.{ 0x66, 0x0f, 0x38, 0x3a, 0xca } },
        .{ .eb = 2, .unsigned = true, .is_min = false, .bytes = &.{ 0x66, 0x0f, 0x38, 0x3e, 0xca } },
        .{ .eb = 4, .unsigned = false, .is_min = true, .bytes = &.{ 0x66, 0x0f, 0x38, 0x39, 0xca } },
        .{ .eb = 4, .unsigned = false, .is_min = false, .bytes = &.{ 0x66, 0x0f, 0x38, 0x3d, 0xca } },
        .{ .eb = 4, .unsigned = true, .is_min = true, .bytes = &.{ 0x66, 0x0f, 0x38, 0x3b, 0xca } },
        .{ .eb = 4, .unsigned = true, .is_min = false, .bytes = &.{ 0x66, 0x0f, 0x38, 0x3f, 0xca } },
    };
    for (rows) |r| {
        const e = minMaxEnc(r.eb, r.unsigned, r.is_min, true).?;
        var xb = encoder.X64Buffer.init(std.testing.allocator);
        defer xb.deinit();
        try xb.sse66(if (e.map38) 0x38 else null, e.opc, .xmm1, .xmm2);
        try std.testing.expectEqualSlices(u8, r.bytes, xb.bytes.items);
        // SSE2 has exactly the unsigned byte and signed word forms.
        const sse2_only = minMaxEnc(r.eb, r.unsigned, r.is_min, false);
        try std.testing.expectEqual((r.eb == 1 and r.unsigned) or (r.eb == 2 and !r.unsigned), sse2_only != null);
    }
    {
        // REX form: pminsd xmm9, xmm12 = 66 45 0f 38 39 cc.
        var xb = encoder.X64Buffer.init(std.testing.allocator);
        defer xb.deinit();
        try xb.sse66(0x38, 0x39, .xmm9, .xmm12);
        try std.testing.expectEqualSlices(u8, &.{ 0x66, 0x45, 0x0f, 0x38, 0x39, 0xcc }, xb.bytes.items);
    }
    try std.testing.expectEqual(null, minMaxEnc(8, false, true, true));
    try std.testing.expectEqual(null, minMaxEnc(8, true, false, true));
}

test "M05P/P4.2 x86-64 vec combines: single-use vicmp + vselect of its operands becomes one packed min/max; shared masks, other arms, 64-bit lanes and missing SSE4.1 stay" {
    const Case = struct { cmp: isel.ICmpKind, eb: u64, swap_arms: bool, shared: bool, other_arm: bool, sse41: bool, want_opc: ?u8 };
    const cases = [_]Case{
        .{ .cmp = .sgt, .eb = 4, .swap_arms = false, .shared = false, .other_arm = false, .sse41 = true, .want_opc = 0x3d }, // pmaxsd
        .{ .cmp = .sgt, .eb = 4, .swap_arms = true, .shared = false, .other_arm = false, .sse41 = true, .want_opc = 0x39 }, // pminsd
        .{ .cmp = .slt, .eb = 2, .swap_arms = false, .shared = false, .other_arm = false, .sse41 = false, .want_opc = 0xea }, // pminsw
        .{ .cmp = .ugt, .eb = 1, .swap_arms = false, .shared = false, .other_arm = false, .sse41 = false, .want_opc = 0xde }, // pmaxub
        .{ .cmp = .ule, .eb = 4, .swap_arms = true, .shared = false, .other_arm = false, .sse41 = true, .want_opc = 0x3f }, // pmaxud
        .{ .cmp = .ult, .eb = 4, .swap_arms = false, .shared = false, .other_arm = false, .sse41 = false, .want_opc = null },
        .{ .cmp = .sgt, .eb = 8, .swap_arms = false, .shared = false, .other_arm = false, .sse41 = true, .want_opc = null },
        .{ .cmp = .ne, .eb = 4, .swap_arms = false, .shared = false, .other_arm = false, .sse41 = true, .want_opc = null },
        .{ .cmp = .sgt, .eb = 4, .swap_arms = false, .shared = true, .other_arm = false, .sse41 = true, .want_opc = null },
        .{ .cmp = .sgt, .eb = 4, .swap_arms = false, .shared = false, .other_arm = true, .sse41 = true, .want_opc = null },
    };
    const R = struct {
        fn d(v: mir.VReg) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } };
        }
        fn ec(v: mir.VReg, rc: mir.RegClass) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .early_clobber_def, .constraint = .{ .any_in_class = rc } };
        }
        fn u(v: mir.VReg) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } };
        }
        fn imm(x: u64) mir.MOperand {
            return .{ .kind = .{ .imm_u64 = x }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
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
        var tmp: [5]mir.VReg = undefined;
        for (&tmp) |*t| t.* = try mf.newVReg(.vec128);
        const g = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(isel.X86Op.vicmp) }, &.{
            R.ec(m, .vec128), R.u(x),                    R.u(y),      R.ec(tmp[0], .vec128),        R.ec(tmp[1], .vec128), R.ec(tmp[2], .vec128),
            R.ec(g, .gpr64),  R.imm(@backingInt(c.cmp)), R.imm(c.eb), R.imm(@intFromBool(c.sse41)), R.imm(0),
        });
        const dst = try mf.newVReg(.vec128);
        const dst2 = try mf.newVReg(.vec128);
        const arm_a = if (c.other_arm) z else if (c.swap_arms) y else x;
        const arm_b = if (c.swap_arms) x else y;
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(isel.X86Op.vselect) }, &.{ R.d(dst), R.u(m), R.u(arm_a), R.u(arm_b), R.ec(tmp[3], .vec128) });
        var ret_v = dst;
        if (c.shared) {
            _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(isel.X86Op.vselect) }, &.{ R.d(dst2), R.u(m), R.u(z), R.u(dst), R.ec(tmp[4], .vec128) });
            ret_v = dst2;
        }
        _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{R.u(ret_v)});
        var feats: features_mod.X86_64Features = .{ .sse2 = true };
        feats.sse4_1 = c.sse41;
        const n_fused = try run(std.testing.allocator, &mf, feats);
        const insts = mf.blocks.items[b0.toIndex().?].insts.items;
        if (c.want_opc) |opc| {
            try std.testing.expectEqual(@as(u32, 1), n_fused);
            try std.testing.expectEqual(@as(usize, 2), insts.len);
            const ops = mf.instOperands(insts[0]);
            try std.testing.expectEqual(@backingInt(isel.X86Op.vbin), mf.insts.items[insts[0].toIndex().?].target_opcode);
            try std.testing.expectEqual(@as(u64, opc), ops[5].kind.imm_u64);
        } else {
            try std.testing.expectEqual(@as(u32, 0), n_fused);
            try std.testing.expectEqual(@backingInt(isel.X86Op.vicmp), mf.insts.items[insts[0].toIndex().?].target_opcode);
        }
    }
}
