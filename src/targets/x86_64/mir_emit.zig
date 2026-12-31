//! x86-64 machine-code emission from register-allocated MIR (H04).
//!
//! Frame (rbp-based, rbp is 16-byte aligned after `push rbp`):
//!   [rbp+8] return address, [rbp] saved rbp,
//!   [rbp-8*n ..] pushed callee-saved GPRs (every callee-saved GPR the allocated MIR names,
//!                including the reserved scratch `rbx`),
//!   then Win64 callee-saved XMM saves (16 bytes each), then spill/local frame slots;
//!   rsp is 16-byte aligned after the prologue.
const std = @import("std");
const unwind = @import("../../codegen/unwind.zig");
const stack_map = @import("../../codegen/stack_map.zig");
const lines = @import("../../codegen/lines.zig");
const module_mod = @import("../../hir/module.zig");
const target_mod = @import("../../target/target.zig");
const carry_link = @import("../../mir/carry_link.zig");
const mir = @import("../../mir/mir.zig");
const switch_lower = @import("../../mir/switch_lower.zig");
const shrink_wrap = @import("../../mir/shrink_wrap.zig");
const RegInfo = @import("../../mir/reginfo.zig").RegInfo;
const abi = @import("abi.zig");
const encoder = @import("encoder.zig");
const relax = @import("relax.zig");
const isel = @import("isel.zig");
const fp_canon = @import("../../target/fp_canon.zig");
const div_facts = @import("../../opt/div_facts.zig");
const codegen = @import("codegen.zig");
const code_align = @import("../../target/code_align.zig");

pub const EmitError = error{
    UnsupportedInstruction,
    LayoutOverflow,
    OutOfMemory,
};

fn gpr(op: mir.MOperand) EmitError!abi.Gpr {
    if (op.kind != .reg or op.kind.reg != .preg or op.kind.reg.preg.bank != .gpr) return error.UnsupportedInstruction;
    const idx = op.kind.reg.preg.index;
    if (idx >= 16) return error.UnsupportedInstruction;
    return @fromBackingInt(@intCast(@as(u4, @intCast(idx))));
}

fn xmm(op: mir.MOperand) EmitError!abi.Xmm {
    if (op.kind != .reg or op.kind.reg != .preg or op.kind.reg.preg.bank != .fp) return error.UnsupportedInstruction;
    const idx = op.kind.reg.preg.index;
    if (idx >= 16) return error.UnsupportedInstruction;
    return @fromBackingInt(@intCast(@as(u4, @intCast(idx))));
}

fn isFp(op: mir.MOperand) bool {
    return op.kind == .reg and op.kind.reg == .preg and op.kind.reg.preg.bank == .fp;
}

fn fpw(is64: u64) encoder.FpWidth {
    return if (is64 != 0) .f64 else .f32;
}

fn invertCond(c: encoder.Cond) encoder.Cond {
    return @fromBackingInt(@backingInt(c) ^ 1);
}

/// M05P/P3.1: emits the flag-setting part of `cmp_set` (`[a, b, cond, bits, signed]`) or
/// `cmp_set_imm` (`[a, cond, bits, value]`), both without the def, and returns the condition that
/// holds when the compare is true.
fn emitCompare(xb: *encoder.X64Buffer, x_op: isel.X86Op, ops: []const mir.MOperand) !encoder.Cond {
    switch (x_op) {
        .fcmp_set => {
            const kind: isel.FCmpKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[2])))));
            const a = try xmm(ops[0]);
            const b = try xmm(ops[1]);
            const fw = fpw(immOf(ops[3]));
            switch (kind) {
                // a < b, a <= b ordered and a > b, a >= b unordered: compare swapped.
                .olt, .ole, .ugt, .uge => try xb.ucomis(fw, b, a),
                else => try xb.ucomis(fw, a, b),
            }
            return switch (kind) {
                .uno => .p,
                .ord => .np,
                .ogt, .olt => .a,
                .oge, .ole => .ae,
                .ult, .ugt => .b,
                .ule, .uge => .be,
                .ueq => .e,
                .oeq, .une, .one => error.UnsupportedInstruction,
            };
        },
        .cmp_set => {
            const a = try gpr(ops[0]);
            const b = try gpr(ops[1]);
            const bits = immOf(ops[3]);
            const signed = immOf(ops[4]) != 0;
            if (signed and bits == 8) {
                try xb.cmpGprNarrow(.b8, a, b);
            } else if (signed and bits == 16) {
                try xb.cmpGprNarrow(.b16, a, b);
            } else {
                try xb.cmpGpr(width(bits), a, b);
            }
            return @fromBackingInt(@intCast(@as(u4, @intCast(immOf(ops[2])))));
        },
        .cmp_set_imm => {
            const a = try gpr(ops[0]);
            const bits = immOf(ops[2]);
            const w = width(bits);
            const v: i32 = @intCast(@as(i64, @bitCast(immOf(ops[3]))));
            const cond: encoder.Cond = @fromBackingInt(@intCast(@as(u4, @intCast(immOf(ops[1])))));
            // `test a, a` sets ZF/SF like `cmp a, 0` and clears CF/OF as it does.
            if (bits == 8 or bits == 16) {
                try xb.cmpImm8Narrow(if (bits == 8) .b8 else .b16, a, @intCast(v));
            } else if (xb.mem_src != null) {
                if (xb.mem_src.?.bytes * 8 < bits)
                    try xb.cmpImm8Narrow(if (xb.mem_src.?.bytes == 1) .b8 else .b16, a, @intCast(v))
                else
                    try xb.cmpImm32(w, a, v);
            } else if (v == 0) try xb.testFor(w, a, cond) else try xb.cmpImm32(w, a, v);
            return cond;
        },
        else => return error.UnsupportedInstruction,
    }
}

/// `emitCompare` for a `cmov`. `cmp r, 0` in front of one runs faster on Golden Cove than the shorter
/// `test r, r` (measured: 2 against 3 cycles per trip of a loop with two of them).
fn emitSelectCompare(xb: *encoder.X64Buffer, x_op: isel.X86Op, ops: []const mir.MOperand) !encoder.Cond {
    if (x_op == .cmp_set_imm and !xb.size and immOf(ops[2]) >= 32 and immOf(ops[3]) == 0) {
        const a = try gpr(ops[0]);
        const w = width(immOf(ops[2]));
        const cond: encoder.Cond = @fromBackingInt(@intCast(@as(u4, @intCast(immOf(ops[1])))));
        if (!xb.flagsHold(w, a, cond)) try xb.cmpImm32(w, a, 0);
        return cond;
    }
    return emitCompare(xb, x_op, ops);
}

/// Compares the operands `[a, b, kind, is64]` of `fcmp_eq`. Returns whether the predicate is `oeq`
/// (ZF and not PF); `une` is the opposite (not ZF or PF).
fn emitFcmpEq(xb: *encoder.X64Buffer, ops: []const mir.MOperand) !bool {
    try xb.ucomis(fpw(immOf(ops[3])), try xmm(ops[0]), try xmm(ops[1]));
    return immOf(ops[2]) == @backingInt(isel.FCmpKind.oeq);
}

fn immOf(op: mir.MOperand) u64 {
    return switch (op.kind) {
        .imm_u64 => |v| v,
        .imm_i64 => |v| @bitCast(v),
        else => 0,
    };
}

fn classOf(op: mir.MOperand) mir.RegClass {
    return switch (op.constraint) {
        .any_in_class => |rc| rc,
        else => .gpr64,
    };
}

fn alignUp(v: u32, a: u32) u32 {
    return (v + a - 1) / a * a;
}

fn width(bits: u64) encoder.Width {
    return if (bits == 64) .w64 else .w32;
}

/// Re-establishes the narrow-integer invariant (8/16-bit values zero-extended to 32 bits).
fn canon(xb: *encoder.X64Buffer, bits: u64, r: abi.Gpr) !void {
    if (bits == 8) try xb.movzx8(r, r) else if (bits == 16) try xb.movzx16(r, r);
}

/// Of zero-extended operands these need no `canon`.
fn isBitwise(kind: isel.AluKind) bool {
    return kind == .@"and" or kind == .@"or" or kind == .xor;
}

const Frame = struct {
    saved_gprs: [16]abi.Gpr = undefined,
    n_saved_gprs: u32 = 0,
    saved_xmms: [16]u8 = undefined,
    n_saved_xmms: u32 = 0,
    xmm_save_off: i32 = 0,
    slot_off: []i32,
    sub_bytes: u32 = 0,
    /// `rbp` holds the frame base.
    base: bool = true,
};

fn emitAlu(xb: *encoder.X64Buffer, kind: isel.AluKind, w: encoder.Width, dst: abi.Gpr, src: abi.Gpr) !void {
    switch (kind) {
        .add => try xb.addGpr(w, dst, src),
        .sub => try xb.subGpr(w, dst, src),
        .mul => try xb.imulGpr(w, dst, src),
        .@"and" => try xb.andGpr(w, dst, src),
        .@"or" => try xb.orGpr(w, dst, src),
        .xor => try xb.xorGpr(w, dst, src),
    }
}

fn memSize(v: u64) encoder.MemSize {
    return switch (v) {
        0 => .b8,
        1 => .b16,
        2 => .b32,
        else => .b64,
    };
}

fn invert(c: encoder.Cond) encoder.Cond {
    return @fromBackingInt(@intCast(@backingInt(c) ^ 1));
}

/// Jumps over a `ud2` when `ok` holds.
fn trapUnless(xb: *encoder.X64Buffer, ok: encoder.Cond) !void {
    const j = try xb.jccRel32LocalPlaceholder(ok);
    try xb.ud2();
    xb.patchRel32At(j, xb.currentOffset());
}

fn sseOp(xb: *encoder.X64Buffer, p66: bool, map38: bool, opc: u8, dst: abi.Xmm, src: abi.Xmm) !void {
    if (p66) try xb.sse66(if (map38) 0x38 else null, opc, dst, src) else try xb.ssePs(opc, dst, src);
}

/// dst = the 64-bit `word` in both halves. Clobbers g.
fn broadcastConst(xb: *encoder.X64Buffer, dst: abi.Xmm, g: abi.Gpr, word: u64) !void {
    try xb.movImm64(g, word);
    try xb.movGprToXmm(.w64, dst, g);
    try xb.punpcklqdq(dst, dst);
}

/// `imm8` of PSHUFD/SHUFPS/PSHUFLW for four 2-bit lane indices.
fn shufImm(l: [4]u8) u8 {
    return (l[0] & 3) | ((l[1] & 3) << 2) | ((l[2] & 3) << 4) | ((l[3] & 3) << 6);
}

/// Immediate with `bits` bits for one column, repeated for the second one of a ymm register.
fn columnImm(xb: *const encoder.X64Buffer, v: u8, bits: u3) u8 {
    return if (xb.l256) v | v << bits else v;
}

/// Whether `emitShuffle` can shuffle both columns of a ymm register by the 128-bit mask `idx`.
pub fn columnsShuffle(idx: [2]u64, eb: u8, same: bool) bool {
    var buf: [512]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&buf);
    var xb = encoder.X64Buffer.init(fba.allocator());
    xb.vex128 = true;
    xb.l256 = true;
    return emitShuffle(&xb, &.{ .dst = .xmm0, .a = .xmm1, .b = if (same) .xmm1 else .xmm2, .tx = .xmm3, .g = .rax }, idx, eb, 16 / eb, true) catch false;
}

/// Registers of `emitShuffle`. A struct because the x86-64 backend of Zig 0.17.1, the default for Debug
/// builds on Linux, fails on the function when `tx` and `g` are parameters of their own, passed on the
/// stack ("emit MIR failed: CannotEncode").
const ShuffleRegs = struct { dst: abi.Xmm, a: abi.Xmm, b: abi.Xmm, tx: abi.Xmm, g: abi.Gpr };

/// A 128-bit shuffle with whole-register instructions; false when the lanes must be moved one by
/// one. `dst` and `tx` differ from `a` and `b`. Lane indices `>= lanes` select from `b`.
fn emitShuffle(xb: *encoder.X64Buffer, regs: *const ShuffleRegs, idx: [2]u64, eb_in: u8, lanes_in: u8, ssse3: bool) !bool {
    const dst = regs.dst;
    const a = regs.a;
    const b = regs.b;
    const tx = regs.tx;
    const g = regs.g;
    var m: [16]u8 = undefined;
    var n = lanes_in;
    var eb = eb_in;
    for (0..n) |i| {
        m[i] = @truncate(idx[i / 8] >> @intCast(8 * (i % 8)));
        if (a == b) m[i] %= n;
    }
    // Pairs of neighbours that move together are one lane of twice the width.
    widen: while (eb < 8) {
        for (0..n / 2) |i| if (m[2 * i] % 2 != 0 or m[2 * i + 1] != m[2 * i] + 1) break :widen;
        for (0..n / 2) |i| m[i] = m[2 * i] / 2;
        n /= 2;
        eb *= 2;
    }
    if (try emitUnzip(xb, dst, a, b, tx, m[0..n], eb)) return true;
    var from_b: u8 = 0;
    for (m[0..n]) |x| from_b += @intFromBool(x >= n);
    if (from_b == 0 or from_b == n) {
        const src = if (from_b == 0) a else b;
        for (m[0..n]) |*x| x.* %= n;
        switch (eb) {
            8 => {
                if (m[0] == 0 and m[1] == 1) try xb.movdqaReg(dst, src) else try xb.pshufd(dst, src, shufImm(.{ m[0] * 2, m[0] * 2 + 1, m[1] * 2, m[1] * 2 + 1 }));
                return true;
            },
            4 => {
                try xb.pshufd(dst, src, shufImm(m[0..4].*));
                return true;
            },
            else => {},
        }
        if (try emitInterleave(xb, dst, src, src, m[0..n], eb)) return true;
        if (eb == 2) {
            var split = true;
            for (m[0..8], 0..) |x, i| split = split and (x < 4) == (i < 4);
            if (split) {
                try xb.pshufWords(false, dst, src, shufImm(m[0..4].*));
                try xb.pshufWords(true, dst, dst, shufImm(m[4..8].*));
                return true;
            }
        }
        if (!ssse3 or xb.l256) return false;
        var ctl = [2]u64{ 0, 0 };
        for (0..16) |i| ctl[i / 8] |= @as(u64, m[i / eb] * eb + @as(u8, @intCast(i % eb))) << @intCast(8 * (i % 8));
        try xb.movImm64(g, ctl[0]);
        try xb.movGprToXmm(.w64, tx, g);
        try xb.movImm64(g, ctl[1]);
        try xb.movGprToXmm(.w64, dst, g);
        try xb.punpcklqdq(tx, dst);
        try xb.copyForOp(dst, src);
        try xb.sse66(0x38, 0x00, dst, tx); // pshufb
        return true;
    }
    if (try emitInterleave(xb, dst, a, b, m[0..n], eb)) return true;
    if (eb == 8) {
        const x = if (m[0] < 2) a else b;
        const y = if (m[1] < 2) a else b;
        try xb.copyForOp(dst, x);
        try xb.shufpd(dst, y, columnImm(xb, (m[0] & 1) | ((m[1] & 1) << 1), 2));
        return true;
    }
    if (eb != 4) return false;
    const hi = [4]bool{ m[0] >= 4, m[1] >= 4, m[2] >= 4, m[3] >= 4 };
    if (hi[0] == hi[1] and hi[2] == hi[3]) {
        try xb.copyForOp(dst, if (hi[0]) b else a);
        try xb.shufps(dst, if (hi[2]) b else a, shufImm(m[0..4].*));
        return true;
    }
    var in_place = ssse3;
    var blend: u8 = 0;
    for (m[0..4], 0..) |x, i| {
        in_place = in_place and x % 4 == i;
        if (x >= 4) blend |= @as(u8, 1) << @intCast(i);
    }
    if (in_place) {
        try xb.movdqaReg(dst, a);
        try xb.blendps(dst, b, columnImm(xb, blend, 4));
        return true;
    }
    if (from_b == 2) {
        // Gather the two lanes of each source, then put the four in order.
        var pick: [4]u8 = undefined;
        var perm: [4]u8 = undefined;
        var na: u8 = 0;
        var nb: u8 = 2;
        for (m[0..4], 0..) |x, i| {
            const at = if (x < 4) &na else &nb;
            pick[at.*] = x;
            perm[i] = at.*;
            at.* += 1;
        }
        try xb.movdqaReg(dst, a);
        try xb.shufps(dst, b, shufImm(pick));
        try xb.pshufd(dst, dst, shufImm(perm));
        return true;
    }
    // Three lanes of `major`, one of `minor` at `p`: join that lane with its neighbour first.
    const major = if (from_b == 1) a else b;
    const minor = if (from_b == 1) b else a;
    const p: u8 = for (hi, 0..) |h, i| {
        if (h == (from_b == 1)) break @intCast(i);
    } else unreachable;
    try xb.movdqaReg(tx, minor);
    try xb.shufps(tx, major, shufImm(.{ m[p], m[p], m[p ^ 1], m[p ^ 1] }));
    const l0: u8 = if (p % 2 == 0) 0 else 2;
    if (p < 2) {
        try xb.movdqaReg(dst, tx);
        try xb.shufps(dst, major, shufImm(.{ l0, 2 - l0, m[2], m[3] }));
    } else {
        try xb.movdqaReg(dst, major);
        try xb.shufps(dst, tx, shufImm(.{ m[0], m[1], l0, 2 - l0 }));
    }
    return true;
}

/// Even or odd 8- or 16-bit lanes of `a`, then of `b`: each pair of lanes is reduced to the wanted one,
/// extended to both, and PACKUSWB/PACKSSDW, which then cannot saturate, joins the two registers.
fn emitUnzip(xb: *encoder.X64Buffer, dst: abi.Xmm, a: abi.Xmm, b: abi.Xmm, tx: abi.Xmm, m: []const u8, eb: u8) !bool {
    if (eb > 2) return false;
    const odd = m[0] == 1;
    for (m, 0..) |x, i| {
        const want = 2 * i + @intFromBool(odd);
        if (x != if (a == b) want % m.len else want) return false;
    }
    for ([_]abi.Xmm{ dst, tx }, [_]abi.Xmm{ a, b }) |r, src| {
        if (r == tx and a == b) break;
        try xb.copyForOp(r, src);
        if (!odd) try xb.psImm(if (eb == 1) .sllw else .slld, r, 8 * eb);
        try xb.psImm(if (eb == 1) .srlw else .srad, r, 8 * eb);
    }
    try xb.sse66(null, if (eb == 1) 0x67 else 0x6b, dst, if (a == b) dst else tx);
    return true;
}

/// PUNPCKL/PUNPCKH when `m` interleaves the low or high halves of `a` and `b` in either order.
fn emitInterleave(xb: *encoder.X64Buffer, dst: abi.Xmm, a: abi.Xmm, b: abi.Xmm, m: []const u8, eb: u8) !bool {
    const n: u8 = @intCast(m.len);
    for ([_]bool{ false, true }) |high| for ([_]bool{ false, true }) |swap| {
        var ok = true;
        for (m, 0..) |x, i| {
            const lane: u8 = @as(u8, @intCast(i / 2)) + if (high) n / 2 else 0;
            const second = (i % 2 == 1) != swap;
            ok = ok and x == lane + if (second and a != b) n else 0;
        }
        if (!ok) continue;
        const opc = ([_]u8{ 0x60, 0x61, 0x62, 0x6c })[log2Bytes(eb)] + @as(u8, if (!high) 0 else if (eb == 8) 1 else 8);
        try xb.copyForOp(dst, if (swap) b else a);
        try xb.sse66(null, opc, dst, if (swap) a else b);
        return true;
    };
    return false;
}

/// Fills each 32- or 64-bit lane of `r` with its sign bit (SSE2 has no 64-bit arithmetic shift).
fn laneSignMask(xb: *encoder.X64Buffer, r: abi.Xmm, wide: bool) !void {
    try xb.psImm(.srad, r, 31);
    if (wide) try xb.pshufd(r, r, 0xf5);
}

fn log2Bytes(eb: u64) u6 {
    return switch (eb) {
        1 => 0,
        2 => 1,
        4 => 2,
        else => 3,
    };
}

/// g = lane `lane` of src, zero-extended (32-bit lanes and narrower into the low 32 bits). Clobbers tx.
fn extractLaneGpr(xb: *encoder.X64Buffer, g: abi.Gpr, src: abi.Xmm, tx: abi.Xmm, lane: u8, eb: u64) !void {
    switch (eb) {
        1 => {
            try xb.pextrw(g, src, lane / 2);
            if (lane % 2 == 1) try xb.shrImm(.w32, g, 8) else try xb.movzx8(g, g);
        },
        2 => try xb.pextrw(g, src, lane),
        4 => if (lane == 0) try xb.movXmmToGpr(.w32, g, src) else {
            try xb.pshufd(tx, src, lane);
            try xb.movXmmToGpr(.w32, g, tx);
        },
        else => if (lane == 0) try xb.movXmmToGpr(.w64, g, src) else {
            try xb.pshufd(tx, src, 0xee);
            try xb.movXmmToGpr(.w64, g, tx);
        },
    }
}

/// Lane `lane` of dst = low `eb` bytes of g (SSE2 PINSRW only). Clobbers g and g2.
fn insertLaneGpr(xb: *encoder.X64Buffer, dst: abi.Xmm, g: abi.Gpr, g2: abi.Gpr, lane: u8, eb: u64) !void {
    switch (eb) {
        1 => {
            try xb.pextrw(g2, dst, lane / 2);
            try xb.movzx8(g, g);
            if (lane % 2 == 0) {
                try xb.andImm32(.w32, g2, 0xff00);
            } else {
                try xb.andImm32(.w32, g2, 0x00ff);
                try xb.shlImm(.w32, g, 8);
            }
            try xb.orGpr(.w32, g2, g);
            try xb.pinsrw(dst, g2, lane / 2);
        },
        2 => try xb.pinsrw(dst, g, lane),
        4 => {
            try xb.pinsrw(dst, g, 2 * lane);
            try xb.shrImm(.w32, g, 16);
            try xb.pinsrw(dst, g, 2 * lane + 1);
        },
        else => for (0..4) |k| {
            try xb.pinsrw(dst, g, @intCast(4 * lane + k));
            if (k < 3) try xb.shrImm(.w64, g, 16);
        },
    }
}

/// Bounds-checks `idx` against `lanes` (trap when out of range) and leaves t = slot address of the lane.
fn dynLaneAddr(xb: *encoder.X64Buffer, idx: abi.Gpr, g: abi.Gpr, t: abi.Gpr, off: i32, eb: u64, lanes: u64, ib: u64) !void {
    try xb.cmpImm32(width(ib), idx, @intCast(lanes));
    try trapUnless(xb, .b);
    try xb.movGpr(width(ib), g, idx);
    if (eb > 1) try xb.shlImm(.w64, g, log2Bytes(eb));
    try xb.leaDisp(t, .rbp, off);
    try xb.addGpr(.w64, t, g);
}

const canon_pair_f32: u64 = (@as(u64, fp_canon.canonical_f32) << 32) | fp_canon.canonical_f32;

fn vcanonEmit(xb: *encoder.X64Buffer, dst: abi.Xmm, raw: abi.Xmm, t1: abi.Xmm, t2: abi.Xmm, g: abi.Gpr, is64: bool) !void {
    try xb.movdqaReg(t1, raw);
    try xb.cmpPacked(if (is64) .f64 else .f32, t1, raw, 3); // NaN lanes
    try broadcastConst(xb, t2, g, if (is64) fp_canon.canonical_f64 else canon_pair_f32);
    try xb.pand(t2, t1);
    try xb.pandn(t1, raw);
    try xb.por(t1, t2);
    try xb.movdqaReg(dst, t1);
}

/// Out-of-line NaN fix-up of one `canon_cold` test.
const ColdCanon = struct {
    form: isel.CanonForm,
    vals: [16]abi.Xmm,
    n: u8,
    g: abi.Gpr,
    t: abi.Xmm,
    /// Displacement field of the jump here, and where to continue.
    jcc: u32,
    back: u32,
};

/// Out-of-line part of `fminmax`: the operands are equal, or one is a NaN.
const ColdMinMax = struct {
    kind: isel.FMinMaxKind,
    fw: encoder.FpWidth,
    dst: abi.Xmm,
    a: abi.Xmm,
    b: abi.Xmm,
    g: abi.Gpr,
    jcc: u32,
    back: u32,
};

/// Conversion to an integer, and the out-of-line part of the short form.
const ColdToInt = struct {
    dst: abi.Gpr,
    src: abi.Xmm,
    tx: abi.Xmm,
    tx2: abi.Xmm,
    tg: abi.Gpr,
    bits: u8,
    signed: bool,
    saturating: bool,
    fw: encoder.FpWidth,
    jcc: u32 = 0,
    back: u32 = 0,
};

const EmitCtx = struct {
    mod: *const module_mod.Module,
    elf: bool = false,
    shared: bool = false,
    slot_off: []const i32,
    allocator: std.mem.Allocator,
    cold: std.ArrayList(ColdCanon) = .empty,
    cold_minmax: std.ArrayList(ColdMinMax) = .empty,
    cold_to_int: std.ArrayList(ColdToInt) = .empty,
    /// Displacement of the `lea` of the last `switch_target`, waiting for its table.
    table_lea: u32 = 0,
    /// P6.X: the compare of the last `select_cmp`, `[op, <compare operands>]`, while the flags hold its answer.
    asked: []const mir.MOperand = &.{},
    asked_cond: encoder.Cond = .e,
    /// Whether the selects behind the last compare reuse it (`sharesCompare`).
    share: bool = false,

    /// Two selects compare twice at the speed levels: i5-12450H runs a loop with one compare and two `cmov`
    /// in a row 7 % slower than with a second compare (or any other instruction) between them.
    fn sharesCompare(ec: *EmitCtx, mf: *const mir.MFunction, insts: []const mir.MInstId, size: bool) bool {
        if (size) return true;
        const before = ec.asked;
        defer ec.asked = before;
        ec.asked = mf.instOperands(insts[0])[4..];
        var n: u32 = 0;
        for (insts) |iid| {
            const inst = mf.insts.items[iid.toIndex().?];
            const ops = mf.instOperands(iid);
            if (inst.folded) break;
            if (inst.op == .target_op and inst.target_opcode == @backingInt(isel.X86Op.select_cmp)) {
                if (!ec.asksAgain(ops[4..])) break;
                n += 1;
            }
            if (n == 3) return true;
            if (!ec.keepsAsked(inst, ops)) break;
        }
        return false;
    }

    /// Whether `inst` leaves the flags and the compared registers as they are.
    fn keepsAsked(ec: *const EmitCtx, inst: mir.MInst, ops: []const mir.MOperand) bool {
        switch (inst.op) {
            .copy, .spill_store, .spill_reload => {},
            .target_op => if (inst.target_opcode != @backingInt(isel.X86Op.select_cmp)) return false,
            else => return false,
        }
        if (inst.op == .spill_store) return true;
        for (ec.asked[1..]) |o| if (o.kind == .reg and std.meta.eql(o.kind.reg, ops[0].kind.reg)) return false;
        return true;
    }

    fn asksAgain(ec: *const EmitCtx, cmp: []const mir.MOperand) bool {
        if (ec.asked.len != cmp.len) return false;
        for (ec.asked, cmp) |a, b| if (!std.meta.eql(a.kind, b.kind)) return false;
        return true;
    }
};

/// Common path of `canon_cold`: one test of the first one or two values, and a jump taken only when
/// one of them is a NaN. The values stay in their registers.
fn emitCanonCold(xb: *encoder.X64Buffer, ops: []const mir.MOperand, ec: *EmitCtx) !void {
    const form: isel.CanonForm = @fromBackingInt(@as(u8, @intCast(immOf(ops[ops.len - 1]))));
    const tested: usize = @intCast(immOf(ops[ops.len - 2]));
    const n: usize = @intCast(immOf(ops[ops.len - 3]));
    var c: ColdCanon = .{ .form = form, .vals = undefined, .n = @intCast(n), .g = try gpr(ops[n]), .t = .xmm0, .jcc = 0, .back = 0 };
    for (0..n) |i| c.vals[i] = try xmm(ops[i]);
    const a = c.vals[0];
    const b = c.vals[tested - 1];
    const fw: encoder.FpWidth = switch (form) {
        .f32_scalar, .f32_x128, .f32_x256 => .f32,
        .f64_scalar, .f64_x128, .f64_x256 => .f64,
    };
    const wide = form == .f32_x256 or form == .f64_x256;
    const scalar = form == .f32_scalar or form == .f64_scalar;
    // An unordered compare of two values is true when either is a NaN.
    if (scalar) try xb.ucomis(fw, a, b) else {
        c.t = try xmm(ops[n + 1]);
        if (xb.vex128) {
            try xb.vcmpPacked(wide, fw, c.t, a, b, 3);
        } else {
            try xb.movdqaReg(c.t, a);
            try xb.cmpPacked(fw, c.t, b, 3);
        }
        if (wide) try xb.vmovmskps256(c.g, c.t) else try xb.movmskps(c.g, c.t);
        try xb.testGpr(.w32, c.g, c.g);
    }
    c.jcc = try xb.jccRel32LocalPlaceholder(if (scalar) .p else .ne);
    c.back = xb.currentOffset();
    try ec.cold.append(ec.allocator, c);
}

/// Base register and displacement of a memory operand: a register, or a frame slot.
fn memBase(o: mir.MOperand, disp: i32, ec: *const EmitCtx) !struct { abi.Gpr, i32 } {
    if (o.kind == .frame_slot) return .{ .rbp, ec.slot_off[o.kind.frame_slot] + disp };
    return .{ try gpr(o), disp };
}

/// P6.S4: the SSE2 instruction (66 0F `opc`) that combines two vectors for `kind`; null where the
/// lanes are taken out one by one.
fn halvingOp(kind: isel.VRedKind, eb: u64) ?u8 {
    return switch (kind) {
        .add => switch (eb) {
            1 => 0xfc,
            2 => 0xfd,
            4 => 0xfe,
            else => 0xd4,
        },
        .@"and" => 0xdb,
        .@"or" => 0xeb,
        .xor => 0xef,
        else => null,
    };
}

/// Combines the two halves until eight bytes are left, the rest in `dst` with the help of `g`.
/// `t` is scratch; `x` is not changed.
fn emitHalvingReduce(xb: *encoder.X64Buffer, kind: isel.VRedKind, eb: u64, opc: u8, dst: abi.Gpr, x: abi.Xmm, g: abi.Gpr, t: abi.Xmm) EmitError!void {
    if (eb == 1 and kind == .add) {
        // PSADBW against zero: the sum of the bytes of each half.
        try xb.pxor(t, t);
        try xb.sse66(null, 0xf6, t, x);
        try xb.movXmmToGpr(.w32, dst, t);
        try xb.pshufd(t, t, 0xee);
        try xb.movXmmToGpr(.w32, g, t);
        try xb.addGpr(.w32, dst, g);
        return canon(xb, 8, dst);
    }
    try xb.pshufd(t, x, 0xee);
    try xb.sse66(null, opc, t, x);
    try xb.movXmmToGpr(.w64, dst, t);
    if (eb == 8) return;
    const op: isel.AluKind = switch (kind) {
        .add => .add,
        .@"and" => .@"and",
        .@"or" => .@"or",
        .xor => .xor,
        else => return error.UnsupportedInstruction,
    };
    if (eb == 2 and kind == .add) {
        // One lane after the other: halving would carry from lane to lane.
        try xb.movGpr(.w64, g, dst);
        for (0..3) |_| {
            try xb.shrImm(.w64, g, 16);
            try xb.addGpr(.w32, dst, g);
        }
        return canon(xb, 16, dst);
    }
    var bits: u6 = 32;
    while (bits >= eb * 8) : (bits /= 2) {
        try xb.movGpr(.w64, g, dst);
        try xb.shrImm(.w64, g, bits);
        try emitAlu(xb, op, .w32, dst, g);
    }
    if (eb < 4) try canon(xb, eb * 8, dst);
}

fn foldedAddress(inst: mir.MInst, ops: []const mir.MOperand, ec: *const EmitCtx) !encoder.MemSrc {
    const fp = isFp(ops[0]);
    const reg: u4 = if (fp) @backingInt(try xmm(ops[0])) else @backingInt(try gpr(ops[0]));
    if (inst.op == .spill_reload) return .{
        .fp = fp,
        .reg = reg,
        .bytes = if (classOf(ops[0]) == .gpr32 or classOf(ops[0]) == .fp32) 4 else 8,
        .base = .rbp,
        .index = null,
        .disp = ec.slot_off[ops[1].kind.frame_slot],
    };
    const base, const disp = try memBase(ops[1], if (ops.len > 3) @intCast(@as(i64, @bitCast(immOf(ops[3])))) else 0, ec);
    return .{
        .fp = fp,
        .reg = reg,
        .bytes = @as(u8, 1) << @intCast(immOf(ops[2])),
        .base = base,
        .index = if (ops.len > 5) .{ .reg = try gpr(ops[4]), .scale = @intCast(immOf(ops[5])) } else null,
        .disp = disp,
    };
}

fn emitColdCanonBlocks(xb: *encoder.X64Buffer, cold: []const ColdCanon) !void {
    for (cold) |c| {
        try xb.coldFrame(c.jcc);
        xb.patchRel32At(c.jcc, xb.currentOffset());
        for (c.vals[0..c.n]) |v| switch (c.form) {
            .f32_scalar, .f64_scalar => {
                const is64 = c.form == .f64_scalar;
                try xb.ucomis(if (is64) .f64 else .f32, v, v);
                const ordered = try xb.jccRel32LocalPlaceholder(.np);
                try xb.movImm64(c.g, if (is64) fp_canon.canonical_f64 else fp_canon.canonical_f32);
                try xb.movGprToXmm(if (is64) .w64 else .w32, v, c.g);
                xb.patchRel32At(ordered, xb.currentOffset());
            },
            // t = NaN lanes; v = v with those lanes cleared; the canonical NaN is t shifted right,
            // then left (a run of ones from the quiet bit through the exponent).
            .f32_x128, .f64_x128 => {
                const is64 = c.form == .f64_x128;
                try xb.movdqaReg(c.t, v);
                try xb.cmpPacked(if (is64) .f64 else .f32, c.t, v, 3);
                try xb.por(v, c.t);
                try xb.pxor(v, c.t);
                try xb.psImm(if (is64) .srlq else .srld, c.t, if (is64) 52 else 23);
                try xb.psImm(if (is64) .sllq else .slld, c.t, if (is64) 51 else 22);
                try xb.por(v, c.t);
            },
            .f32_x256, .f64_x256 => {
                const is64 = c.form == .f64_x256;
                try xb.vcmpPacked(true, if (is64) .f64 else .f32, c.t, v, v, 3);
                try xb.vporPxor256(false, v, c.t);
                try xb.vporPxor256(true, v, c.t);
                try xb.psImm256(if (is64) .srlq else .srld, c.t, c.t, if (is64) 52 else 23);
                try xb.psImm256(if (is64) .sllq else .slld, c.t, c.t, if (is64) 51 else 22);
                try xb.vporPxor256(false, v, c.t);
            },
        };
        const j = try xb.jmpRel32LocalPlaceholder();
        xb.patchRel32At(j, c.back);
    }
}

/// Looks at the operand before it converts it.
fn emitToInt(xb: *encoder.X64Buffer, c: ColdToInt) !void {
    if (c.fw == .f64) try xb.movdqaReg(c.tx, c.src) else try xb.unaryFpFresh(.f32, 0x5a, c.tx, c.src);
    try codegen.emitFpToIntCheckedRegs(xb, c.bits, c.signed, c.saturating, c.tx, c.tx2, c.dst, c.tg);
    if (c.bits == 32) try xb.movGpr(.w32, c.dst, c.dst);
    try canon(xb, c.bits, c.dst);
}

fn emitColdToIntBlocks(xb: *encoder.X64Buffer, cold: []const ColdToInt) !void {
    for (cold) |c| {
        try xb.coldFrame(c.jcc);
        xb.patchRel32At(c.jcc, xb.currentOffset());
        try emitToInt(xb, c);
        xb.patchRel32At(try xb.jmpRel32LocalPlaceholder(), c.back);
    }
}

fn emitColdMinMaxBlocks(xb: *encoder.X64Buffer, cold: []const ColdMinMax) !void {
    for (cold) |c| {
        try xb.coldFrame(c.jcc);
        xb.patchRel32At(c.jcc, xb.currentOffset());
        const is_max = c.kind == .max or c.kind == .maxnum;
        const j_nan = try xb.jccRel32LocalPlaceholder(.p);
        if (c.dst != c.a and c.dst != c.b) try xb.movdqaReg(c.dst, c.a);
        try codegen.emitMinMaxOfEqual(xb, is_max, c.dst, if (c.dst == c.b) c.a else c.b);
        xb.patchRel32At(try xb.jmpRel32LocalPlaceholder(), c.back);
        xb.patchRel32At(j_nan, xb.currentOffset());
        if (c.kind == .min or c.kind == .max) {
            try xb.movImm64(c.g, if (c.fw == .f64) fp_canon.canonical_f64 else fp_canon.canonical_f32);
            try xb.movGprToXmm(if (c.fw == .f64) .w64 else .w32, c.dst, c.g);
        } else {
            // One NaN (quiet or signaling) selects the number; both NaN: a NaN, canonicalized by the NaN plan.
            const keep = if (c.dst == c.b) c.b else c.a;
            const other = if (c.dst == c.b) c.a else c.b;
            try xb.ucomis(c.fw, keep, keep);
            const j_other = try xb.jccRel32LocalPlaceholder(.p);
            if (c.dst != keep) try xb.movdqaReg(c.dst, keep);
            xb.patchRel32At(try xb.jmpRel32LocalPlaceholder(), c.back);
            xb.patchRel32At(j_other, xb.currentOffset());
            if (c.dst != other) try xb.movdqaReg(c.dst, other);
        }
        xb.patchRel32At(try xb.jmpRel32LocalPlaceholder(), c.back);
    }
}

/// Divides `a` by `b` into rax (quotient) and rdx (remainder), with the HIR traps unless `fact` proves
/// that they cannot happen. `tmp` is early-clobber and rax/rdx are clobbered: it is none of a, b, rax, rdx.
fn emitDivide(xb: *encoder.X64Buffer, tmp: abi.Gpr, a: abi.Gpr, b: abi.Gpr, signed: bool, bits: u64, fact: div_facts.Fact) !void {
    if (tmp == a or tmp == b or tmp == .rax or tmp == .rdx) return error.UnsupportedInstruction;
    const narrow = bits == 64 and fact.fits_u32;
    const w = if (narrow) .w32 else width(bits);
    var d = b;
    if (signed and bits < 32) {
        if (bits == 8) try xb.movsx8(.w32, tmp, b) else try xb.movsx16(.w32, tmp, b);
        d = tmp;
    } else if (b == .rax or b == .rdx) {
        try xb.movGpr(.w64, tmp, b);
        d = tmp;
    }
    if (a != .rax) try xb.movGpr(.w64, .rax, a);
    if (signed and bits == 8) try xb.movsx8(.w32, .rax, .rax);
    if (signed and bits == 16) try xb.movsx16(.w32, .rax, .rax);
    if (!fact.nonzero) {
        try xb.testGpr(w, d, d);
        try trapUnless(xb, .ne); // division by zero
    }
    if (!signed or narrow) {
        try xb.xorGpr(.w32, .rdx, .rdx);
        return xb.divGpr(w, d);
    }
    if (!fact.no_overflow) {
        try xb.cmpImm32(w, d, -1);
        const not_m1 = try xb.jccRel32LocalPlaceholder(.ne);
        switch (bits) {
            64 => {
                try xb.movImm64(.rdx, @bitCast(@as(i64, std.math.minInt(i64))));
                try xb.cmpGpr(.w64, .rax, .rdx);
            },
            32 => try xb.cmpImm32(.w32, .rax, std.math.minInt(i32)),
            16 => try xb.cmpImm32(.w32, .rax, std.math.minInt(i16)),
            else => try xb.cmpImm32(.w32, .rax, std.math.minInt(i8)),
        }
        const not_min = try xb.jccRel32LocalPlaceholder(.ne);
        try xb.ud2(); // MIN / -1 overflows
        xb.patchRel32At(not_m1, xb.currentOffset());
        xb.patchRel32At(not_min, xb.currentOffset());
    }
    if (w == .w64) try xb.cqo() else try xb.cdq();
    try xb.idivGpr(w, d);
}

fn emitTargetOp(xb: *encoder.X64Buffer, op: isel.X86Op, ops: []const mir.MOperand, ec: *EmitCtx) !void {
    switch (op) {
        .canon_cold => try emitCanonCold(xb, ops, ec),
        .alu => {
            const dst = try gpr(ops[0]);
            const a = try gpr(ops[1]);
            const b = try gpr(ops[2]);
            const kind: isel.AluKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[3])))));
            const bits = immOf(ops[4]);
            const w = width(bits);
            if (dst == a) {
                try emitAlu(xb, kind, w, dst, b);
            } else if (dst == b) {
                if (kind == .sub) {
                    // dst = a - dst  ==  -dst + a
                    try xb.negGpr(w, dst);
                    try xb.addGpr(w, dst, a);
                } else {
                    try emitAlu(xb, kind, w, dst, a);
                }
            } else if (kind == .add) {
                try xb.leaMemW(w, dst, a, .{ .reg = b, .scale = 0 }, 0);
                return canon(xb, bits, dst);
            } else {
                try xb.movGpr(.w64, dst, a);
                try emitAlu(xb, kind, w, dst, b);
            }
            if (!isBitwise(kind)) try canon(xb, bits, dst);
            if (kind != .mul and (isBitwise(kind) or bits >= 32)) xb.noteFlags(w, dst, isBitwise(kind));
        },
        .shift => {
            // dst is an early-clobber def and rcx is clobbered, so dst != a, dst != count, dst != rcx;
            // `a` may sit in rcx only if this is its last use, so it is read before rcx is written.
            const dst = try gpr(ops[0]);
            const a = try gpr(ops[1]);
            const cnt = try gpr(ops[2]);
            const kind: isel.ShiftKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[3])))));
            const bits = immOf(ops[4]);
            const w = width(bits);
            if (dst == .rcx or dst == a or dst == cnt) return error.UnsupportedInstruction;
            if (kind == .shl or kind == .lshr or kind == .ashr) {
                // HIR: shift amounts >= bit width trap (`*_inrange`: the selector proved count < width).
                try xb.cmpImm32(w, cnt, @intCast(bits));
                const ok = try xb.jccRel32LocalPlaceholder(.b);
                try xb.ud2();
                xb.patchRel32At(ok, xb.currentOffset());
            }
            if ((kind == .ashr or kind == .ashr_inrange) and bits == 8) {
                try xb.movsx8(.w32, dst, a);
            } else if ((kind == .ashr or kind == .ashr_inrange) and bits == 16) {
                try xb.movsx16(.w32, dst, a);
            } else {
                try xb.movGpr(.w64, dst, a);
            }
            if (cnt != .rcx) try xb.movGpr(.w64, .rcx, cnt);
            switch (kind) {
                .shl, .shl_inrange => try xb.shlCl(w, dst),
                .lshr, .lshr_inrange => try xb.shrCl(w, dst),
                .ashr, .ashr_inrange => try xb.sarCl(w, dst),
                .rotl => if (bits < 32) try xb.rotNarrowCl(if (bits == 8) .b8 else .b16, false, dst) else try xb.rolCl(w, dst),
                .rotr => if (bits < 32) try xb.rotNarrowCl(if (bits == 8) .b8 else .b16, true, dst) else try xb.rorCl(w, dst),
            }
            try canon(xb, bits, dst);
        },
        .shiftx => {
            const cnt = try gpr(ops[2]);
            const kind: isel.ShiftKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[3])))));
            const w = width(immOf(ops[4]));
            if (kind == .shl or kind == .lshr or kind == .ashr) {
                try xb.cmpImm32(w, cnt, @intCast(immOf(ops[4])));
                const ok = try xb.jccRel32LocalPlaceholder(.b);
                try xb.ud2();
                xb.patchRel32At(ok, xb.currentOffset());
            }
            try xb.shiftX(switch (kind) {
                .shl, .shl_inrange => .shl,
                .lshr, .lshr_inrange => .shr,
                .ashr, .ashr_inrange => .sar,
                else => return error.UnsupportedInstruction,
            }, w, try gpr(ops[0]), try gpr(ops[1]), cnt);
        },
        .vconst => {
            const dst = try xmm(ops[0]);
            const g = try gpr(ops[1]);
            const lanes = immOf(ops[2]);
            const eb: u8 = @truncate(immOf(ops[3]));
            const tmp = try xmm(ops[4]);
            if (lanes == 0) return xb.pxor(dst, dst);
            try xb.movImm64Flags(g, lanes);
            try xb.movGprToXmm(if (lanes >> 32 != 0) .w64 else .w32, dst, g);
            if (immOf(ops[3]) >> 11 != 0) {
                return if (immOf(ops[3]) >> 10 & 1 != 0) xb.vpbroadcastq256(dst, dst) else xb.punpcklqdq(dst, dst);
            }
            if (immOf(ops[3]) >> 9 & 1 != 0) {
                xb.l256 = immOf(ops[3]) >> 10 != 0;
                defer xb.l256 = false;
                return xb.pmovxb(immOf(ops[3]) >> 8 & 1 != 0, eb, dst, dst);
            }
            try xb.pxor(tmp, tmp);
            var from: u8 = 1;
            while (from < eb) : (from *= 2) try xb.punpckl(from, dst, tmp);
        },
        .cmp_set => {
            const dst = try gpr(ops[0]);
            const a = try gpr(ops[1]);
            const b = try gpr(ops[2]);
            const cond: encoder.Cond = @fromBackingInt(@intCast(@as(u4, @intCast(immOf(ops[3])))));
            const bits = immOf(ops[4]);
            const signed = immOf(ops[5]) != 0;
            if (signed and bits == 8) {
                try xb.cmpGprNarrow(.b8, a, b);
            } else if (signed and bits == 16) {
                try xb.cmpGprNarrow(.b16, a, b);
            } else {
                try xb.cmpGpr(width(bits), a, b);
            }
            try xb.setcc(cond, dst);
            try xb.movzx8(dst, dst);
        },
        .select_cmp => {
            const dst = try gpr(ops[0]);
            const t = try gpr(ops[1]);
            const f = try gpr(ops[2]);
            const w = width(immOf(ops[3]));
            // The compare reads its inputs before `dst` is written (dst may share their registers).
            const cmp_op: isel.X86Op = @fromBackingInt(@intCast(immOf(ops[4])));
            // Neighbours that ask the same question share one compare.
            const cond = if (ec.share and xb.mem_src == null and ec.asksAgain(ops[4..])) ec.asked_cond else try emitSelectCompare(xb, cmp_op, ops[5..]);
            ec.asked = ops[4..];
            ec.asked_cond = cond;
            if (dst == t and dst == f) {
                // both arms already in dst
            } else if (dst == t) {
                try xb.cmovcc(w, invertCond(cond), dst, f);
            } else if (dst == f) {
                try xb.cmovcc(w, cond, dst, t);
            } else {
                try xb.movGpr(.w64, dst, f); // mov leaves flags intact
                try xb.cmovcc(w, cond, dst, t);
            }
        },
        .select => {
            const dst = try gpr(ops[0]);
            const c = try gpr(ops[1]);
            const t = try gpr(ops[2]);
            const f = try gpr(ops[3]);
            const w = width(immOf(ops[4]));
            try xb.testGpr(.w32, c, c);
            if (dst == t and dst == f) {
                // both arms already in dst
            } else if (dst == t) {
                try xb.cmovcc(w, .e, dst, f);
            } else if (dst == f) {
                try xb.cmovcc(w, .ne, dst, t);
            } else {
                try xb.movGpr(.w64, dst, f); // mov leaves flags intact
                try xb.cmovcc(w, .ne, dst, t);
            }
        },
        .ext => {
            const dst = try gpr(ops[0]);
            const src = try gpr(ops[1]);
            const kind: isel.ExtKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[2])))));
            switch (kind) {
                .zx8 => try xb.movzx8(dst, src),
                .zx16 => try xb.movzx16(dst, src),
                .mov32 => try xb.movGpr(.w32, dst, src),
                .mov64 => if (dst != src) try xb.movGpr(.w64, dst, src),
                .clear32 => if (dst != src) try xb.movGpr(.w32, dst, src),
                .sx8_16 => {
                    try xb.movsx8(.w32, dst, src);
                    try xb.movzx16(dst, dst);
                },
                .sx8_32 => try xb.movsx8(.w32, dst, src),
                .sx8_64 => try xb.movsx8(.w64, dst, src),
                .sx16_32 => try xb.movsx16(.w32, dst, src),
                .sx16_64 => try xb.movsx16(.w64, dst, src),
                .sx32_64 => try xb.movsxd(dst, src),
                .to_bool32, .to_bool64 => {
                    try xb.testGpr(if (kind == .to_bool64) .w64 else .w32, src, src);
                    try xb.setcc(.ne, dst);
                    try xb.movzx8(dst, dst);
                },
            }
        },
        .carry => {
            const dst = try gpr(ops[0]);
            var a = try gpr(ops[1]);
            const sub = immOf(ops[5]) != 0;
            try xb.cmpGpr(.w64, try gpr(ops[3]), try gpr(ops[4])); // CF = x <u y; moves keep it
            if (ops[2].kind != .reg) {
                if (dst != a) try xb.movGpr(.w64, dst, a);
                return if (sub) xb.sbbImm32(.w64, dst, 0) else xb.adcImm32(.w64, dst, 0);
            }
            var b = try gpr(ops[2]);
            if (dst == b and !sub) std.mem.swap(abi.Gpr, &a, &b);
            if (dst != a) try xb.movGpr(.w64, dst, a);
            if (sub) try xb.sbbGpr(.w64, dst, b) else try xb.adcGpr(.w64, dst, b);
        },
        .add_carry => {
            const m = carry_link.Mode.of(ops);
            const dst = try gpr(ops[0]);
            var a = try gpr(ops[2]);
            const in = ops[4].kind == .reg;
            if (in and !m.from_flags) try xb.btBit0(try gpr(ops[4])); // moves keep the flags
            if (ops[3].kind != .reg) {
                const k: i32 = @intCast(@as(i64, @bitCast(immOf(ops[3]))));
                if (dst != a) try xb.movGpr(.w64, dst, a);
                if (m.sub) {
                    if (in) try xb.sbbImm32(.w64, dst, k) else try xb.subImm32(.w64, dst, k);
                } else if (in) try xb.adcImm32(.w64, dst, k) else try xb.addImm32(.w64, dst, k);
            } else {
                var b = try gpr(ops[3]);
                if (dst == b and dst != a) {
                    if (m.sub) return error.UnsupportedInstruction;
                    std.mem.swap(abi.Gpr, &a, &b);
                }
                if (dst != a) try xb.movGpr(.w64, dst, a);
                if (m.sub) {
                    if (in) try xb.sbbGpr(.w64, dst, b) else try xb.subGpr(.w64, dst, b);
                } else if (in) try xb.adcGpr(.w64, dst, b) else try xb.addGpr(.w64, dst, b);
            }
            if (ops[1].kind == .reg and m.to_reg) {
                try xb.setcc(.b, try gpr(ops[1]));
                try xb.movzx8(try gpr(ops[1]), try gpr(ops[1]));
            }
        },
        .cmp128 => {
            const dst = try gpr(ops[0]);
            const t = try gpr(ops[6]);
            try xb.cmpGpr(.w64, try gpr(ops[1]), try gpr(ops[3]));
            try xb.movGpr(.w64, t, try gpr(ops[2]));
            try xb.sbbGpr(.w64, t, try gpr(ops[4]));
            try xb.setcc(@fromBackingInt(@intCast(@as(u4, @intCast(immOf(ops[5]))))), dst);
            try xb.movzx8(dst, dst);
        },
        .mul_wide => {
            // lo/hi are early-clobber defs and rax/rdx are clobbered: neither is a, b, rax or rdx.
            const lo = try gpr(ops[0]);
            const hi = try gpr(ops[1]);
            const a = try gpr(ops[2]);
            const b = try gpr(ops[3]);
            if (lo == hi or lo == .rax or lo == .rdx or hi == .rax or hi == .rdx) return error.UnsupportedInstruction;
            if (a == .rax) {
                try xb.mulGpr(.w64, b);
            } else if (b == .rax) {
                try xb.mulGpr(.w64, a);
            } else {
                // b may sit in rdx: `mul` reads it before writing rdx.
                try xb.movGpr(.w64, .rax, a);
                try xb.mulGpr(.w64, b);
            }
            try xb.movGpr(.w64, lo, .rax);
            try xb.movGpr(.w64, hi, .rdx);
        },
        .mul_high => {
            // Both factors are read before rdx is written; either may sit in rax or rdx.
            const a = try gpr(ops[1]);
            const b = try gpr(ops[2]);
            const other = if (b == .rax) a else b;
            if (a != .rax and b != .rax) try xb.movGpr(.w64, .rax, a);
            if (immOf(ops[3]) != 0) try xb.imulWideGpr(.w64, other) else try xb.mulGpr(.w64, other);
            if (try gpr(ops[0]) != .rdx) return error.UnsupportedInstruction;
        },
        .divrem => {
            const kind: isel.DivKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[3])))));
            const signed = kind == .sdiv or kind == .srem;
            const dst = try gpr(ops[0]);
            const bits = immOf(ops[4]);
            try emitDivide(xb, dst, try gpr(ops[1]), try gpr(ops[2]), signed, bits, @bitCast(@as(u8, @intCast(immOf(ops[5])))));
            try xb.movGpr(.w64, dst, if (kind == .srem or kind == .urem) .rdx else .rax);
            try canon(xb, bits, dst);
        },
        .div_step => {
            const dst = try gpr(ops[0]);
            const hi = try gpr(ops[1]);
            const lo = try gpr(ops[2]);
            var d = try gpr(ops[3]);
            if (dst == hi or dst == lo or dst == d or dst == .rax or dst == .rdx) return error.UnsupportedInstruction;
            if (d == .rax or d == .rdx) {
                try xb.movGpr(.w64, dst, d);
                d = dst;
            }
            if (lo != .rdx) {
                if (hi != .rdx) try xb.movGpr(.w64, .rdx, hi);
                if (lo != .rax) try xb.movGpr(.w64, .rax, lo);
            } else if (hi != .rax) {
                try xb.movGpr(.w64, .rax, lo);
                try xb.movGpr(.w64, .rdx, hi);
            } else {
                // Both sit in the other's place, so the divisor does not: `dst` is free.
                try xb.movGpr(.w64, dst, .rax);
                try xb.movGpr(.w64, .rax, .rdx);
                try xb.movGpr(.w64, .rdx, dst);
            }
            try xb.divGpr(.w64, d);
            try xb.movGpr(.w64, dst, .rax);
        },
        .divrem_both => {
            // The quotient stays in rax; the remainder register is early-clobber like `dst` above.
            const rem = try gpr(ops[1]);
            const kind: isel.DivKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[4])))));
            const bits = immOf(ops[5]);
            if (try gpr(ops[0]) != .rax) return error.UnsupportedInstruction;
            try emitDivide(xb, rem, try gpr(ops[2]), try gpr(ops[3]), kind == .sdiv, bits, @bitCast(@as(u8, @intCast(immOf(ops[6])))));
            try xb.movGpr(.w64, rem, .rdx);
            try canon(xb, bits, rem);
            try canon(xb, bits, .rax);
        },
        .unary => {
            const dst = try gpr(ops[0]);
            const a = try gpr(ops[1]);
            const kind: isel.UnaryKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[2])))));
            const bits = immOf(ops[3]);
            const w = width(bits);
            if (dst != a) try xb.movGpr(.w64, dst, a);
            switch (kind) {
                .neg => try xb.negGpr(w, dst),
                .not => if (bits == 1) try xb.xorImm32(.w32, dst, 1) else try xb.notGpr(w, dst),
                .bswap => if (bits == 16) {
                    try xb.bswap(.w32, dst);
                    try xb.shrImm(.w32, dst, 16);
                } else try xb.bswap(w, dst),
            }
            try canon(xb, bits, dst);
        },
        .bitcount => {
            const dst = try gpr(ops[0]);
            const a = try gpr(ops[1]);
            const t1 = try gpr(ops[2]);
            const kind: isel.BitKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[3])))));
            const bits = immOf(ops[4]);
            const feats = immOf(ops[5]);
            const w = width(bits);
            const b32: u32 = @intCast(bits);
            switch (kind) {
                .clz => if (feats & isel.feat_lzcnt != 0) {
                    try xb.lzcnt(w, dst, a);
                    if (bits < 32) try xb.subImm32(.w32, dst, @intCast(32 - bits));
                } else {
                    try xb.movImm32(dst, b32);
                    try xb.testGpr(w, a, a);
                    const zero = try xb.jccRel32LocalPlaceholder(.e);
                    try xb.bsr(w, t1, a);
                    try xb.movImm32(dst, b32 - 1);
                    try xb.subGpr(.w32, dst, t1);
                    xb.patchRel32At(zero, xb.currentOffset());
                },
                .ctz => if (bits < 32) {
                    // A sentinel bit at position `bits` makes ctz(0) = bits.
                    try xb.movGpr(.w32, t1, a);
                    try xb.orImm32(.w32, t1, @as(i32, 1) << @intCast(bits));
                    if (feats & isel.feat_bmi1 != 0) try xb.tzcnt(.w32, dst, t1) else try xb.bsf(.w32, dst, t1);
                } else if (feats & isel.feat_bmi1 != 0) {
                    try xb.tzcnt(w, dst, a);
                } else {
                    try xb.movImm32(dst, b32);
                    try xb.testGpr(w, a, a);
                    const zero = try xb.jccRel32LocalPlaceholder(.e);
                    try xb.bsf(w, dst, a);
                    xb.patchRel32At(zero, xb.currentOffset());
                },
                .popcnt => if (feats & isel.feat_popcnt != 0) {
                    try xb.popcnt(w, dst, a);
                } else {
                    // SWAR popcount of the zero-extended value (64 bits: `isel.selectMasked64`).
                    if (bits > 32) return error.UnsupportedInstruction;
                    try xb.movGpr(.w32, dst, a);
                    try xb.movGpr(.w32, t1, dst);
                    try xb.shrImm(.w32, t1, 1);
                    try xb.andImm32(.w32, t1, 0x5555_5555);
                    try xb.subGpr(.w32, dst, t1);
                    try xb.movGpr(.w32, t1, dst);
                    try xb.andImm32(.w32, dst, 0x3333_3333);
                    try xb.shrImm(.w32, t1, 2);
                    try xb.andImm32(.w32, t1, 0x3333_3333);
                    try xb.addGpr(.w32, dst, t1);
                    try xb.movGpr(.w32, t1, dst);
                    try xb.shrImm(.w32, t1, 4);
                    try xb.addGpr(.w32, dst, t1);
                    try xb.andImm32(.w32, dst, 0x0f0f_0f0f);
                    try xb.imulImm(.w32, dst, dst, 0x0101_0101);
                    try xb.shrImm(.w32, dst, 24);
                },
                .bitrev => {
                    // M05P/P3.6: straight-line reversal. Swap adjacent bits, bit pairs and nibbles
                    // with mask-and-shift steps (reverses every byte in place), then `bswap`
                    // reverses the byte order. Narrower values are reversed in 32 bits and shifted
                    // down, so bits above `bits` (zero under the narrow-integer invariant) never
                    // reach the result and it comes out zero-extended. 8-bit values need no byte
                    // swap: the low byte is already reversed. 64 bits: `isel.selectMasked64`.
                    if (bits > 32) return error.UnsupportedInstruction;
                    try xb.movGpr(.w32, dst, a);
                    const steps = [_]struct { k: u6, m: i32 }{
                        .{ .k = 1, .m = 0x5555_5555 },
                        .{ .k = 2, .m = 0x3333_3333 },
                        .{ .k = 4, .m = 0x0f0f_0f0f },
                    };
                    for (steps) |st| {
                        try xb.movGpr(.w32, t1, dst);
                        try xb.shrImm(.w32, t1, st.k);
                        try xb.andImm32(.w32, t1, st.m);
                        try xb.andImm32(.w32, dst, st.m);
                        try xb.shlImm(.w32, dst, st.k);
                        try xb.orGpr(.w32, dst, t1);
                    }
                    if (bits <= 8) {
                        try xb.andImm32(.w32, dst, @intCast((@as(u32, 1) << @intCast(bits)) - 1 << @intCast(8 - bits)));
                        if (bits < 8) try xb.shrImm(.w32, dst, @intCast(8 - bits));
                    } else {
                        try xb.bswap(.w32, dst);
                        if (bits < 32) try xb.shrImm(.w32, dst, @intCast(32 - bits));
                    }
                },
            }
        },
        .guard => {
            const c = try gpr(ops[0]);
            try xb.testGpr(.w32, c, c);
            try trapUnless(xb, .ne);
        },
        .ovf => {
            const dst = try gpr(ops[0]);
            const flag = try gpr(ops[1]);
            const a = try gpr(ops[2]);
            const b = try gpr(ops[3]);
            const t = try gpr(ops[4]);
            const kind: isel.OvfKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[5])))));
            const bits = immOf(ops[6]);
            const signed = immOf(ops[7]) != 0;
            const trap = immOf(ops[8]) != 0;
            const w = width(bits);
            var cond: encoder.Cond = undefined;
            if (bits >= 32 and kind == .mul and !signed) {
                if (bits == 64) {
                    if (a == .rax) {
                        try xb.mulGpr(.w64, b);
                    } else if (b == .rax) {
                        try xb.mulGpr(.w64, a);
                    } else {
                        try xb.movGpr(.w64, .rax, a);
                        try xb.mulGpr(.w64, b);
                    }
                    try xb.movGpr(.w64, dst, .rax);
                    cond = .o;
                } else {
                    // Exact 64-bit product of the zero-extended operands; overflow iff high half != 0.
                    try xb.movGpr(.w32, dst, a);
                    try xb.movGpr(.w32, t, b);
                    try xb.imulGpr(.w64, dst, t);
                    try xb.movGpr(.w64, t, dst);
                    try xb.shrImm(.w64, t, 32);
                    try xb.testGpr(.w64, t, t);
                    cond = .ne;
                }
            } else if (bits >= 32) {
                try xb.movGpr(.w64, dst, a);
                switch (kind) {
                    .add => try xb.addGpr(w, dst, b),
                    .sub => try xb.subGpr(w, dst, b),
                    .mul => try xb.imulGpr(w, dst, b),
                }
                cond = if (signed) .o else .b;
            } else {
                // 8/16-bit: exact 32-bit arithmetic on the extended operands, then a range check.
                if (signed) {
                    if (bits == 8) try xb.movsx8(.w32, dst, a) else try xb.movsx16(.w32, dst, a);
                    if (bits == 8) try xb.movsx8(.w32, t, b) else try xb.movsx16(.w32, t, b);
                } else {
                    try xb.movGpr(.w32, dst, a);
                    try xb.movGpr(.w32, t, b);
                }
                switch (kind) {
                    .add => try xb.addGpr(.w32, dst, t),
                    .sub => try xb.subGpr(.w32, dst, t),
                    .mul => try xb.imulGpr(.w32, dst, t),
                }
                if (signed) {
                    if (bits == 8) try xb.movsx8(.w32, t, dst) else try xb.movsx16(.w32, t, dst);
                    try xb.cmpGpr(.w32, t, dst);
                    cond = .ne;
                } else {
                    try xb.cmpImm32(.w32, dst, if (bits == 8) 0xff else 0xffff);
                    cond = .a;
                }
            }
            if (trap) {
                try trapUnless(xb, invert(cond));
            } else {
                try xb.setcc(cond, flag);
                try xb.movzx8(flag, flag);
            }
            if (bits == 32) try xb.movGpr(.w32, dst, dst);
            try canon(xb, bits, dst);
        },
        .load => {
            const base, const disp = try memBase(ops[1], if (ops.len > 3) @intCast(@as(i64, @bitCast(immOf(ops[3])))) else 0, ec);
            const index: ?encoder.MemIndex = if (ops.len > 5) .{ .reg = try gpr(ops[4]), .scale = @intCast(immOf(ops[5])) } else null;
            if (isFp(ops[0]) and immOf(ops[2]) == 5) {
                try xb.vmovdquLoad256Mem(try xmm(ops[0]), base, index, disp);
            } else if (isFp(ops[0]) and immOf(ops[2]) == 4)
                try xb.movdquLoadMem(try xmm(ops[0]), base, index, disp)
            else if (isFp(ops[0]))
                try xb.loadXmmMem(if (immOf(ops[2]) == 3) .f64 else .f32, try xmm(ops[0]), base, index, disp)
            else
                try xb.loadGprMem(memSize(immOf(ops[2])), try gpr(ops[0]), base, index, disp);
        },
        .store => {
            const base, const disp = try memBase(ops[0], if (ops.len > 3) @intCast(@as(i64, @bitCast(immOf(ops[3])))) else 0, ec);
            const index: ?encoder.MemIndex = if (ops.len > 5) .{ .reg = try gpr(ops[4]), .scale = @intCast(immOf(ops[5])) } else null;
            if (isFp(ops[1]) and immOf(ops[2]) == 5) {
                try xb.vmovdquStore256Mem(base, index, disp, try xmm(ops[1]));
            } else if (isFp(ops[1]) and immOf(ops[2]) == 4)
                try xb.movdquStoreMem(base, index, disp, try xmm(ops[1]))
            else if (isFp(ops[1]))
                try xb.storeXmmMem(if (immOf(ops[2]) == 3) .f64 else .f32, base, index, disp, try xmm(ops[1]))
            else
                try xb.storeGprMem(memSize(immOf(ops[2])), base, index, disp, try gpr(ops[1]));
        },
        .store_imm => {
            const base, const disp = try memBase(ops[0], if (ops.len > 3) @intCast(@as(i64, @bitCast(immOf(ops[3])))) else 0, ec);
            const index: ?encoder.MemIndex = if (ops.len > 5) .{ .reg = try gpr(ops[4]), .scale = @intCast(immOf(ops[5])) } else null;
            try xb.storeImmMem(memSize(immOf(ops[2])), base, index, disp, @intCast(@as(i64, @bitCast(immOf(ops[1])))));
        },
        .lea_mem => {
            const disp: i32 = @intCast(@as(i64, @bitCast(immOf(ops[4]))));
            try xb.leaMem(try gpr(ops[0]), try gpr(ops[1]), .{ .reg = try gpr(ops[2]), .scale = @intCast(immOf(ops[3])) }, disp);
        },
        .alu_imm => {
            const dst = try gpr(ops[0]);
            const a = try gpr(ops[1]);
            const kind: isel.AluKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[2])))));
            const bits = immOf(ops[3]);
            const v: i32 = @intCast(@as(i64, @bitCast(immOf(ops[4]))));
            const w = width(bits);
            if (dst != a and (kind == .add or (kind == .sub and v != std.math.minInt(i32)))) {
                try xb.leaMemW(w, dst, a, null, if (kind == .add) v else -v);
                return canon(xb, bits, dst);
            }
            if (dst != a) try xb.movGpr(.w64, dst, a);
            switch (kind) {
                // One byte shorter; the carry flag it leaves alone is never read from here.
                .add, .sub => if (xb.size and (v == 1 or v == -1)) {
                    try xb.stepGpr(w, dst, (kind == .add) == (v == 1));
                } else if (kind == .add) try xb.addImm32(w, dst, v) else try xb.subImm32(w, dst, v),
                // A mask without its sign bit clears the upper half in either width.
                .@"and" => try xb.andImm32(if (v >= 0) .w32 else w, dst, v),
                .@"or" => try xb.orImm32(w, dst, v),
                .xor => try xb.xorImm32(w, dst, v),
                .mul => return error.UnsupportedInstruction,
            }
            if (!isBitwise(kind)) try canon(xb, bits, dst);
            // Golden Cove adds small constants while renaming registers, at no latency, unless the
            // flags are read (measured: 0.5 against 1 cycle per step of a countdown).
            if (isBitwise(kind) or (bits >= 32 and xb.size)) xb.noteFlags(w, dst, isBitwise(kind));
        },
        .mul_imm => {
            const dst = try gpr(ops[0]);
            const a = try gpr(ops[1]);
            const bits = immOf(ops[2]);
            const v: i32 = @intCast(@as(i64, @bitCast(immOf(ops[3]))));
            if (bits == 64 and (v == 3 or v == 5 or v == 9)) {
                try xb.leaMem(dst, a, .{ .reg = a, .scale = @intCast(@ctz(v - 1)) }, 0);
            } else if (bits >= 32 and v > 1 and std.math.isPowerOfTwo(v)) {
                // One cycle instead of three.
                if (dst != a) try xb.movGpr(.w64, dst, a);
                try xb.shlImm(width(bits), dst, @intCast(@ctz(v)));
            } else {
                try xb.imulImm(width(bits), dst, a, v);
                try canon(xb, bits, dst);
            }
        },
        .shift_imm => {
            const dst = try gpr(ops[0]);
            const a = try gpr(ops[1]);
            const kind: isel.ShiftKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[2])))));
            const bits = immOf(ops[3]);
            const amount = immOf(ops[4]);
            if (amount == 0 or amount >= bits) return error.UnsupportedInstruction;
            const amt: u6 = @intCast(amount);
            const w = width(bits);
            if (kind == .ashr and bits == 8) {
                try xb.movsx8(.w32, dst, a);
            } else if (kind == .ashr and bits == 16) {
                try xb.movsx16(.w32, dst, a);
            } else if (dst != a) {
                try xb.movGpr(.w64, dst, a);
            }
            switch (kind) {
                .shl => try xb.shlImm(w, dst, amt),
                .lshr => try xb.shrImm(w, dst, amt),
                .ashr => try xb.sarImm(w, dst, amt),
                .rotl, .rotr => {
                    if (bits < 32) return error.UnsupportedInstruction;
                    if (kind == .rotl) try xb.rolImm(w, dst, amt) else try xb.rorImm(w, dst, amt);
                },
                .shl_inrange, .lshr_inrange, .ashr_inrange => return error.UnsupportedInstruction,
            }
            try canon(xb, bits, dst);
        },
        .cmp_set_imm => {
            const dst = try gpr(ops[0]);
            try xb.setcc(try emitCompare(xb, .cmp_set_imm, ops[1..]), dst);
            try xb.movzx8(dst, dst);
        },
        .lea_frame => try xb.leaDisp(try gpr(ops[0]), .rbp, ec.slot_off[ops[1].kind.frame_slot]),
        .lea_sym => {
            const name = ec.mod.symbols.resolve(ops[1].kind.symbol) orelse return error.UnsupportedInstruction;
            try xb.leaRipRel(try gpr(ops[0]), name, ec.mod.needsGot(if (ec.elf) .elf else .coff, .x86_64, ops[1].kind.symbol, ec.shared));
        },
        .addr_tls => {
            const name = ec.mod.symbols.resolve(ops[1].kind.symbol) orelse return error.UnsupportedInstruction;
            const dst = try gpr(ops[0]);
            switch (immOf(ops[2])) {
                1 => { // in the program itself: at a fixed distance from the thread pointer
                    try xb.segmentOp(0x64, 0x8b, dst, 0);
                    try xb.leaTls(dst, name, .x86_64_tpoff32);
                },
                3 => { // maybe in a shared library loaded with the program: the distance is in the GOT
                    try xb.segmentOp(0x64, 0x8b, dst, 0);
                    try xb.tlsRip(true, 0x03, dst, name, .x86_64_gottpoff);
                },
                else => { // Windows: `ThreadLocalStoragePointer[_tls_index]`, where the block of this module starts
                    try xb.tlsRip(false, 0x8b, dst, "_tls_index", .x86_64_pc32);
                    try xb.shlImm64(dst, 3);
                    try xb.segmentOp(0x65, 0x03, dst, 0x58);
                    try xb.loadGpr(.b64, dst, dst, 0);
                    try xb.leaTls(dst, name, .x86_64_secrel32);
                },
            }
        },
        .load_in_stack => {
            const off = std.math.cast(i32, 16 + immOf(ops[1])) orelse return error.LayoutOverflow;
            if (isFp(ops[0]) and immOf(ops[2]) == 4) {
                try xb.movdquLoad(try xmm(ops[0]), .rbp, off);
            } else if (isFp(ops[0])) {
                try xb.loadXmm(if (immOf(ops[2]) == 3) .f64 else .f32, try xmm(ops[0]), .rbp, off);
            } else {
                try xb.loadGpr(memSize(immOf(ops[2])), try gpr(ops[0]), .rbp, off);
            }
        },
        .store_out_stack, .store_in_stack => {
            const base: abi.Gpr, const skip: u64 = if (op == .store_out_stack) .{ .rsp, 0 } else .{ .rbp, 16 };
            const off = std.math.cast(i32, skip + immOf(ops[1])) orelse return error.LayoutOverflow;
            if (isFp(ops[0]) and immOf(ops[2]) == 4) {
                try xb.movdquStore(base, off, try xmm(ops[0]));
            } else if (isFp(ops[0])) {
                try xb.storeXmm(if (immOf(ops[2]) == 3) .f64 else .f32, base, off, try xmm(ops[0]));
            } else {
                try xb.storeGpr(.b64, base, off, try gpr(ops[0]));
            }
        },
        .fconst => {
            const dst = try xmm(ops[0]);
            const t = try gpr(ops[1]);
            const bits = immOf(ops[2]);
            if (bits == 0) {
                try xb.pxor(dst, dst);
            } else {
                try xb.movImm64Flags(t, bits);
                try xb.movGprToXmm(if (immOf(ops[3]) != 0) .w64 else .w32, dst, t);
            }
        },
        .fbin => {
            const dst = try xmm(ops[0]);
            const a = try xmm(ops[1]);
            const b = try xmm(ops[2]);
            const kind: isel.FBinKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[3])))));
            const fw = fpw(immOf(ops[4]));
            var src = b;
            if (dst == b and dst != a) {
                // Only add/mul are plain defs; NaN payloads are canonicalized where observable.
                if (kind != .add and kind != .mul) return error.UnsupportedInstruction;
                src = a;
            } else if (dst != a) {
                try xb.copyForOp(dst, a);
            }
            switch (kind) {
                .add => try xb.addFp(fw, dst, src),
                .sub => try xb.subFp(fw, dst, src),
                .mul => try xb.mulFp(fw, dst, src),
                .div => try xb.divFp(fw, dst, src),
            }
        },
        .funary => {
            const dst = try xmm(ops[0]);
            const a = try xmm(ops[1]);
            const t = try gpr(ops[2]);
            const tx = try xmm(ops[3]);
            const kind: isel.FUnaryKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[4])))));
            const is64 = immOf(ops[5]) != 0;
            const fw = fpw(immOf(ops[5]));
            switch (kind) {
                .sqrt => try xb.unaryFpFresh(fw, 0x51, dst, a),
                .neg, .abs => {
                    try xb.movdqaReg(dst, a);
                    const m: u64 = if (kind == .neg)
                        (if (is64) 0x8000_0000_0000_0000 else 0x8000_0000)
                    else
                        (if (is64) 0x7fff_ffff_ffff_ffff else 0x7fff_ffff);
                    try xb.movImm64(t, m);
                    try xb.movGprToXmm(if (is64) .w64 else .w32, tx, t);
                    if (kind == .neg) try xb.xorFp(fw, dst, tx) else try xb.pand(dst, tx);
                },
            }
        },
        .fsign => {
            const dst = try xmm(ops[0]);
            var a = try xmm(ops[1]);
            var m = try xmm(ops[2]);
            if (dst == m) std.mem.swap(abi.Xmm, &a, &m);
            if (dst != a) try xb.movdqaReg(dst, a);
            if (immOf(ops[3]) != 0) try xb.xorFp(fpw(immOf(ops[4])), dst, m) else try xb.pand(dst, m);
        },
        .fminmax => {
            // P6.S3: MINSS answers for two numbers that differ; the rest is out of line, so that no
            // branch depends on which of them is smaller.
            const kind: isel.FMinMaxKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[4])))));
            var c: ColdMinMax = .{ .kind = kind, .fw = fpw(immOf(ops[5])), .dst = try xmm(ops[0]), .a = try xmm(ops[1]), .b = try xmm(ops[2]), .g = try gpr(ops[3]), .jcc = 0, .back = 0 };
            try xb.ucomis(c.fw, c.a, c.b);
            c.jcc = try xb.jccRel32LocalPlaceholder(.e); // equal or unordered
            if (c.dst != c.a and c.dst != c.b) try xb.movdqaReg(c.dst, c.a);
            try xb.minMaxFp(c.fw, kind == .max or kind == .maxnum, c.dst, if (c.dst == c.b) c.a else c.b);
            c.back = xb.currentOffset();
            try ec.cold_minmax.append(ec.allocator, c);
        },
        .fround => try xb.roundScalar(fpw(immOf(ops[3])), try xmm(ops[0]), try xmm(ops[1]), @intCast(immOf(ops[2]))),
        .fma => {
            // dst = a * b + c; dst may share a register with any input at its last use.
            const dst = try xmm(ops[0]);
            const a = try xmm(ops[1]);
            const b = try xmm(ops[2]);
            const c = try xmm(ops[3]);
            const is64 = immOf(ops[4]) != 0;
            if (dst == c and dst != a and dst != b) {
                try xb.vfmadd231(is64, false, dst, a, b);
            } else {
                const m = if (dst == b and dst != a) a else b; // the product is commutative and exact
                if (dst != a and dst != b) try xb.movdqaReg(dst, a);
                if (dst == c and (dst == a or dst == b)) {
                    // c aliases the destination factor too: dst = dst * m + dst.
                    if (is64) try xb.vfmadd213pd(false, dst, m, dst) else try xb.vfmadd213ps(false, dst, m, dst);
                } else if (is64) try xb.vfmadd213pd(false, dst, m, c) else try xb.vfmadd213ps(false, dst, m, c);
            }
        },
        .fcmp => {
            // `one` only (the other predicates are `fcmp_set` and `fcmp_eq`).
            const dst = try gpr(ops[0]);
            const t = try gpr(ops[3]);
            if (immOf(ops[4]) != @backingInt(isel.FCmpKind.one)) return error.UnsupportedInstruction;
            try xb.ucomis(fpw(immOf(ops[5])), try xmm(ops[1]), try xmm(ops[2]));
            try xb.setcc(.ne, dst);
            try xb.setcc(.np, t);
            try xb.andGpr(.w32, dst, t);
            try xb.movzx8(dst, dst);
        },
        .fcmp_set => {
            const dst = try gpr(ops[0]);
            try xb.setcc(try emitCompare(xb, .fcmp_set, ops[1..]), dst);
            try xb.movzx8(dst, dst);
        },
        .fcmp_eq => {
            const dst = try gpr(ops[0]);
            const eq = try emitFcmpEq(xb, ops[1..]);
            try xb.setcc(if (eq) .e else .ne, dst);
            try xb.movzx8(dst, dst); // keeps the flags
            const ordered = try xb.jccRel32LocalPlaceholder(.np);
            try xb.movImm64(dst, @intFromBool(!eq));
            xb.patchRel32At(ordered, xb.currentOffset());
        },
        .fselect_cmp => {
            const dst = try xmm(ops[0]);
            const t = try xmm(ops[1]);
            const f = try xmm(ops[2]);
            const cmp_op: isel.X86Op = @fromBackingInt(@intCast(immOf(ops[3])));
            const cmp = ops[4..];
            if (cmp_op == .fcmp_set and classOf(ops[0]) != .vec128) {
                const kind: isel.FCmpKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(cmp[2])))));
                // x > y in either spelling. MINSx/MAXSx return their second source for unordered
                // or equal operands, as the select does.
                const gt: ?[2]abi.Xmm = switch (kind) {
                    .ogt => .{ try xmm(cmp[0]), try xmm(cmp[1]) },
                    .olt => .{ try xmm(cmp[1]), try xmm(cmp[0]) },
                    else => null,
                };
                if (gt) |xy| if ((t == xy[0] and f == xy[1]) or (t == xy[1] and f == xy[0])) {
                    try xb.movdqaReg(dst, t);
                    try xb.minMaxFp(fpw(immOf(cmp[3])), t == xy[0], dst, f);
                    return;
                };
            }
            const cond = try emitCompare(xb, cmp_op, cmp);
            try xb.movdqaReg(dst, f); // moves leave the flags intact
            const skip = try xb.jccRel32LocalPlaceholder(invertCond(cond));
            try xb.movdqaReg(dst, t);
            xb.patchRel32At(skip, xb.currentOffset());
        },
        .fselect => {
            const dst = try xmm(ops[0]);
            const c = try gpr(ops[1]);
            try xb.movdqaReg(dst, try xmm(ops[3]));
            try xb.testGpr(.w32, c, c);
            const skip = try xb.jccRel32LocalPlaceholder(.e);
            try xb.movdqaReg(dst, try xmm(ops[2]));
            xb.patchRel32At(skip, xb.currentOffset());
        },
        .fcanon => {
            const dst = try xmm(ops[0]);
            const raw = try xmm(ops[1]);
            const t = try gpr(ops[2]);
            const is64 = immOf(ops[3]) != 0;
            try xb.ucomis(if (is64) .f64 else .f32, raw, raw);
            if (dst != raw) try xb.movdqaReg(dst, raw); // flags survive the move
            const ordered = try xb.jccRel32LocalPlaceholder(.np);
            try xb.movImm64Flags(t, if (is64) fp_canon.canonical_f64 else fp_canon.canonical_f32);
            try xb.movGprToXmm(if (is64) .w64 else .w32, dst, t);
            xb.patchRel32At(ordered, xb.currentOffset());
        },
        .sitofp => {
            const dst = try xmm(ops[0]);
            const src = try gpr(ops[1]);
            const t = try gpr(ops[2]);
            switch (immOf(ops[3])) {
                8 => try xb.movsx8(.w64, t, src),
                16 => try xb.movsx16(.w64, t, src),
                32 => try xb.movsxd(t, src),
                else => try xb.movGpr(.w64, t, src),
            }
            try xb.cvtsi2sFresh(fpw(immOf(ops[4])), .w64, dst, t);
        },
        .uitofp => {
            const dst = try xmm(ops[0]);
            const src = try gpr(ops[1]);
            const t = try gpr(ops[2]);
            const t2 = try gpr(ops[3]);
            const fw = fpw(immOf(ops[5]));
            if (immOf(ops[4]) == 64) {
                try xb.movGpr(.w64, t, src);
                try codegen.emitU64ToFpRegs(xb, fw, t, t2, dst);
            } else {
                try xb.movGpr(.w32, t, src); // 8/16/32-bit sources are zero-extended
                try xb.cvtsi2sFresh(fw, .w64, dst, t);
            }
        },
        .fptoint => {
            var c: ColdToInt = .{
                .dst = try gpr(ops[0]),
                .src = try xmm(ops[1]),
                .tx = try xmm(ops[2]),
                .tx2 = try xmm(ops[3]),
                .tg = try gpr(ops[4]),
                .bits = @intCast(immOf(ops[5])),
                .signed = immOf(ops[6]) != 0,
                .saturating = immOf(ops[7]) != 0,
                .fw = fpw(immOf(ops[8])),
            };
            if (ops.len < 10 or immOf(ops[9]) == 0) return emitToInt(xb, c);
            // P6.W3: what does not fit, a NaN too, becomes the smallest integer. So does that number
            // itself: the part out of line looks at the operand.
            const cond: encoder.Cond = if (c.signed) blk: {
                const w: encoder.Width = if (c.bits == 64) .w64 else .w32;
                try xb.cvttfp2si(w, c.fw, c.dst, c.src);
                try xb.cmpImm32(w, c.dst, 1);
                break :blk .o;
            } else blk: {
                try xb.cvttfp2si(.w64, c.fw, c.dst, c.src);
                if (c.bits == 64) {
                    try xb.testGpr(.w64, c.dst, c.dst);
                    break :blk .s;
                }
                try xb.movGpr(.w32, c.tg, c.dst);
                try xb.cmpGpr(.w64, c.tg, c.dst);
                break :blk .ne;
            };
            c.jcc = try xb.jccRel32LocalPlaceholder(cond);
            c.back = xb.currentOffset();
            xb.flags = null; // two ways lead here
            try ec.cold_to_int.append(ec.allocator, c);
        },
        .fcvt => try xb.unaryFpFresh(if (immOf(ops[2]) != 0) .f32 else .f64, 0x5a, try xmm(ops[0]), try xmm(ops[1])),
        .vbin => {
            const dst = try xmm(ops[0]);
            const a = try xmm(ops[1]);
            const b = try xmm(ops[2]);
            var src = b;
            if (dst == b and dst != a) {
                if (immOf(ops[6]) == 0) return error.UnsupportedInstruction;
                src = a;
            } else if (dst != a) {
                try xb.copyForOp(dst, a);
            }
            try sseOp(xb, immOf(ops[3]) != 0, immOf(ops[4]) != 0, @intCast(immOf(ops[5])), dst, src);
        },
        .vmul64 => {
            const dst = try xmm(ops[0]);
            const a = try xmm(ops[1]);
            const b = try xmm(ops[2]);
            const g1 = try gpr(ops[3]);
            const g2 = try gpr(ops[4]);
            const tx = try xmm(ops[5]);
            try xb.movXmmToGpr(.w64, g1, a);
            try xb.movXmmToGpr(.w64, g2, b);
            try xb.imulGpr(.w64, g1, g2);
            try xb.movGprToXmm(.w64, dst, g1);
            try xb.pshufd(tx, a, 0xee);
            try xb.movXmmToGpr(.w64, g1, tx);
            try xb.pshufd(tx, b, 0xee);
            try xb.movXmmToGpr(.w64, g2, tx);
            try xb.imulGpr(.w64, g1, g2);
            try xb.movGprToXmm(.w64, tx, g1);
            try xb.punpcklqdq(dst, tx);
        },
        .vmul8 => {
            const dst = try xmm(ops[0]);
            const a = try xmm(ops[1]);
            const b = try xmm(ops[2]);
            const t1 = try xmm(ops[3]);
            const t2 = try xmm(ops[4]);
            const g = try gpr(ops[5]);
            // Odd bytes: (a >> 8) * (b >> 8) per word, shifted back; even bytes: low byte of a * b per word.
            try xb.movdqaReg(t1, a);
            try xb.psImm(.srlw, t1, 8);
            try xb.movdqaReg(t2, b);
            try xb.psImm(.srlw, t2, 8);
            try xb.pmullw(t1, t2);
            try xb.psImm(.sllw, t1, 8);
            try xb.movdqaReg(dst, a);
            try xb.pmullw(dst, b);
            try broadcastConst(xb, t2, g, 0x00ff_00ff_00ff_00ff);
            try xb.pand(dst, t2);
            try xb.por(dst, t1);
        },
        .vmul32 => {
            const dst = try xmm(ops[0]);
            const a = try xmm(ops[1]);
            const b = try xmm(ops[2]);
            const t1 = try xmm(ops[3]);
            try xb.movdqaReg(dst, a);
            try xb.sse66(null, 0xf4, dst, b); // pmuludq: lanes 0, 2
            try xb.movdqaReg(t1, a);
            try xb.psImm(.srlq, t1, 32);
            var odd = b;
            if (ops.len > 4) {
                odd = try xmm(ops[4]);
                try xb.movdqaReg(odd, b);
                try xb.psImm(.srlq, odd, 32);
            }
            try xb.sse66(null, 0xf4, t1, odd); // lanes 1, 3
            try xb.pshufd(dst, dst, 0x08);
            try xb.pshufd(t1, t1, 0x08);
            try xb.sse66(null, 0x62, dst, t1); // punpckldq
        },
        .vsat => {
            const dst = try xmm(ops[0]);
            const a = try xmm(ops[1]);
            const b = try xmm(ops[2]);
            const t1 = try xmm(ops[3]);
            const t2 = try xmm(ops[4]);
            const t3 = try xmm(ops[5]);
            const signed = immOf(ops[6]) != 0;
            const sub = immOf(ops[7]) != 0;
            const wide = immOf(ops[8]) == 8;
            try xb.movdqaReg(dst, a);
            const arith: u8 = if (sub) (if (wide) 0xfb else 0xfa) else (if (wide) 0xd4 else 0xfe);
            try xb.sse66(null, arith, dst, b); // the wrapped result
            try xb.movdqaReg(t1, a);
            if (signed) {
                // Overflow: add (r^a)&(r^b), subtract (r^a)&(a^b), in the sign bit of each lane.
                try xb.pxor(t1, dst);
                try xb.movdqaReg(t2, b);
                try xb.pxor(t2, if (sub) a else dst);
                try xb.pand(t1, t2);
                try laneSignMask(xb, t1, wide);
                // The limit has the opposite sign of the wrapped result: (r >> W-1) ^ MIN.
                try xb.movdqaReg(t2, dst);
                try laneSignMask(xb, t2, wide);
                try xb.pand(t2, t1);
                try xb.movdqaReg(t3, t1);
                try xb.psImm(if (wide) .sllq else .slld, t3, if (wide) 63 else 31);
                try xb.pxor(t2, t3);
                try xb.pandn(t1, dst);
                try xb.por(t1, t2);
                try xb.movdqaReg(dst, t1);
            } else if (sub) {
                // Borrow: (~a & b) | (~(a ^ b) & r).
                try xb.pandn(t1, b);
                try xb.movdqaReg(t2, a);
                try xb.pxor(t2, b);
                try xb.pandn(t2, dst);
                try xb.por(t1, t2);
                try laneSignMask(xb, t1, wide);
                try xb.pandn(t1, dst);
                try xb.movdqaReg(dst, t1);
            } else {
                // Carry: (a & b) | ((a | b) & ~r).
                try xb.por(t1, b);
                try xb.movdqaReg(t2, dst);
                try xb.pandn(t2, t1);
                try xb.movdqaReg(t1, a);
                try xb.pand(t1, b);
                try xb.por(t1, t2);
                try laneSignMask(xb, t1, wide);
                try xb.por(dst, t1);
            }
        },
        .vsat_imm => {
            const dst = try xmm(ops[0]);
            const a = try xmm(ops[1]);
            const b = try xmm(ops[2]);
            const t = try xmm(ops[3]);
            const sub = immOf(ops[4]) != 0;
            const up = immOf(ops[5]) != 0;
            const wide = immOf(ops[6]) == 8;
            try xb.movdqaReg(dst, a);
            try xb.sse66(null, if (sub) (if (wide) 0xfb else 0xfa) else (if (wide) 0xd4 else 0xfe), dst, b);
            // Overflow shows in the sign bits: towards MAX as ~a & r, towards MIN as a & ~r.
            try xb.movdqaReg(t, if (up) a else dst);
            try xb.pandn(t, if (up) dst else a);
            try laneSignMask(xb, t, wide);
            // Overflowed lanes become all ones, then all ones without the bits that MAX or MIN lacks.
            try xb.por(dst, t);
            if (up) {
                try xb.psImm(if (wide) .sllq else .slld, t, if (wide) 63 else 31);
            } else {
                try xb.psImm(if (wide) .srlq else .srld, t, 1);
            }
            try xb.pxor(dst, t);
        },
        .vshift_imm => {
            const dst = try xmm(ops[0]);
            const a = try xmm(ops[1]);
            if (dst != a) try xb.copyForOp(dst, a);
            try xb.psImm(@fromBackingInt(@as(u4, @intCast(immOf(ops[2])))), dst, @intCast(immOf(ops[3])));
        },
        .vshift_var => try xb.vpshiftv(@intCast(immOf(ops[3])), immOf(ops[4]) != 0, immOf(ops[5]) != 0, try xmm(ops[0]), try xmm(ops[1]), try xmm(ops[2])),
        .vneg => {
            const dst = try xmm(ops[0]);
            try xb.pxor(dst, dst);
            try xb.sse66(null, @intCast(immOf(ops[2])), dst, try xmm(ops[1]));
        },
        .vmask => {
            // All ones, for `fneg` only the top bit of every lane, for `fabs` all but that.
            const dst = try xmm(ops[0]);
            const a = try xmm(ops[1]);
            const is64 = immOf(ops[3]) != 0;
            try xb.sse66(null, 0x76, dst, dst); // pcmpeqd
            switch (@as(isel.VMaskKind, @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[2]))))))) {
                .not => try xb.pxor(dst, a),
                .fneg => {
                    try xb.psImm(if (is64) .sllq else .slld, dst, if (is64) 63 else 31);
                    try xb.pxor(dst, a);
                },
                .fabs => {
                    try xb.psImm(if (is64) .srlq else .srld, dst, 1);
                    try xb.pand(dst, a);
                },
            }
        },
        .vsqrt => if (immOf(ops[2]) != 0) try xb.sse66(null, 0x51, try xmm(ops[0]), try xmm(ops[1])) else try xb.ssePs(0x51, try xmm(ops[0]), try xmm(ops[1])),
        .vfminmax => {
            const dst = try xmm(ops[0]);
            const a = try xmm(ops[1]);
            const b = try xmm(ops[2]);
            const t1 = try xmm(ops[3]);
            const is_max = immOf(ops[ops.len - 2]) != 0;
            const is64 = immOf(ops[ops.len - 1]) != 0;
            const opc: u8 = if (is_max) 0x5f else 0x5d;
            // MINPS/MAXPS return the second operand for NaNs and equal operands: run both orders and
            // merge so -0 < +0 holds. NaN lanes only have to stay some NaN (the NaN plan makes them
            // canonical where that is observable): OR keeps one, AND needs the unordered mask.
            try xb.movdqaReg(t1, a);
            try sseOp(xb, is64, false, opc, t1, b);
            try xb.movdqaReg(dst, b);
            try sseOp(xb, is64, false, opc, dst, a);
            if (is_max) {
                const t2 = try xmm(ops[4]);
                try xb.pand(dst, t1);
                try xb.movdqaReg(t2, a);
                try xb.cmpPacked(if (is64) .f64 else .f32, t2, b, 3);
                try xb.por(dst, t2);
            } else try xb.por(dst, t1);
        },
        .vicmp => {
            const dst = try xmm(ops[0]);
            const a = try xmm(ops[1]);
            const b = try xmm(ops[2]);
            const t1 = try xmm(ops[3]);
            const t2 = try xmm(ops[4]);
            const t3 = try xmm(ops[5]);
            const g = try gpr(ops[6]);
            const kind: isel.ICmpKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[7])))));
            const eb = immOf(ops[8]);
            const sse41 = immOf(ops[9]) != 0;
            const unsigned = switch (kind) {
                .ult, .ule, .ugt, .uge => true,
                else => false,
            };
            const swap = switch (kind) {
                .slt, .ult, .sge, .uge => true,
                else => false,
            };
            const inv = switch (kind) {
                .ne, .sle, .ule, .sge, .uge => true,
                else => false,
            };
            const x = if (swap) b else a;
            const y = if (swap) a else b;
            if (kind == .eq or kind == .ne) {
                try xb.movdqaReg(dst, a);
                if (eb == 8 and !sse41) {
                    try xb.sse66(null, 0x76, dst, b); // pcmpeqd
                    try xb.pshufd(t1, dst, 0xb1);
                    try xb.pand(dst, t1);
                } else switch (eb) {
                    1 => try xb.sse66(null, 0x74, dst, b),
                    2 => try xb.sse66(null, 0x75, dst, b),
                    4 => try xb.sse66(null, 0x76, dst, b),
                    else => try xb.sse66(0x38, 0x29, dst, b),
                }
            } else if (eb < 8) {
                var xx = x;
                var yy = y;
                if (unsigned) {
                    const sign: u64 = switch (eb) {
                        1 => 0x8080_8080_8080_8080,
                        2 => 0x8000_8000_8000_8000,
                        else => 0x8000_0000_8000_0000,
                    };
                    try broadcastConst(xb, t3, g, sign);
                    try xb.movdqaReg(t1, x);
                    try xb.pxor(t1, t3);
                    try xb.movdqaReg(t2, y);
                    try xb.pxor(t2, t3);
                    xx = t1;
                    yy = t2;
                }
                try xb.movdqaReg(dst, xx);
                try xb.sse66(null, @as(u8, switch (eb) {
                    1 => 0x64,
                    2 => 0x65,
                    else => 0x66,
                }), dst, yy);
            } else {
                // 64-bit lanes from 32-bit compares: gt = gt_hi | (eq_hi & gt_lo), the low halves
                // compared unsigned (and the high halves too for unsigned compares).
                try broadcastConst(xb, t3, g, if (unsigned) 0x8000_0000_8000_0000 else 0x0000_0000_8000_0000);
                try xb.movdqaReg(t1, x);
                try xb.pxor(t1, t3);
                try xb.movdqaReg(t2, y);
                try xb.pxor(t2, t3);
                try xb.movdqaReg(dst, t1);
                try xb.sse66(null, 0x66, dst, t2); // pcmpgtd
                try xb.sse66(null, 0x76, t1, t2); // pcmpeqd
                try xb.pshufd(t2, dst, 0xa0);
                try xb.pshufd(t1, t1, 0xf5);
                try xb.pand(t1, t2);
                try xb.pshufd(dst, dst, 0xf5);
                try xb.por(dst, t1);
            }
            if (inv) {
                try xb.sse66(null, 0x76, t1, t1);
                try xb.pxor(dst, t1);
            }
        },
        .vfcmp => {
            const dst = try xmm(ops[0]);
            const a = try xmm(ops[1]);
            const b = try xmm(ops[2]);
            const t = try xmm(ops[3]);
            const fw = fpw(immOf(ops[5]));
            const kind: isel.FCmpKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[4])))));
            switch (kind) {
                .one, .ueq => {
                    try xb.movdqaReg(dst, a);
                    try xb.cmpPacked(fw, dst, b, if (kind == .one) 7 else 3);
                    try xb.movdqaReg(t, a);
                    try xb.cmpPacked(fw, t, b, if (kind == .one) 4 else 0);
                    if (kind == .one) try xb.pand(dst, t) else try xb.por(dst, t);
                },
                else => {
                    const swap = kind == .ogt or kind == .oge or kind == .ult or kind == .ule;
                    const pred: u8 = switch (kind) {
                        .oeq => 0,
                        .olt, .ogt => 1,
                        .ole, .oge => 2,
                        .uno => 3,
                        .une => 4,
                        .uge, .ule => 5,
                        .ugt, .ult => 6,
                        else => 7,
                    };
                    try xb.movdqaReg(dst, if (swap) b else a);
                    try xb.cmpPacked(fw, dst, if (swap) a else b, pred);
                },
            }
        },
        .vselect => {
            // dst = (m & a) | (~m & b); dst may share a register with any input at its last use.
            const dst = try xmm(ops[0]);
            const m = try xmm(ops[1]);
            const a = try xmm(ops[2]);
            const t = try xmm(ops[4]);
            try xb.movdqaReg(t, m);
            try xb.pandn(t, try xmm(ops[3])); // b is dead from here on
            if (dst == a) {
                try xb.pand(dst, m);
            } else {
                if (dst != m) try xb.movdqaReg(dst, m);
                try xb.pand(dst, a);
            }
            try xb.por(dst, t);
        },
        .vmask_reduce => {
            const dst = try gpr(ops[0]);
            try xb.pmovmskb(dst, try xmm(ops[1]));
            if (immOf(ops[2]) != 0) {
                try xb.testGpr(.w32, dst, dst);
                try xb.setcc(.ne, dst);
            } else {
                try xb.cmpImm32(.w32, dst, 0xffff);
                try xb.setcc(.e, dst);
            }
            try xb.movzx8(dst, dst);
        },
        .vsplat => {
            const eb = immOf(ops[2]);
            const kind = immOf(ops[3]);
            if (kind == 2) return; // value of an extract that has already trapped (out-of-range lane)
            const dst = try xmm(ops[0]);
            if (kind == 1) {
                try xb.pshufd(dst, try xmm(ops[1]), if (eb == 8) 0x44 else 0x00);
                return;
            }
            const src = try gpr(ops[1]);
            if (eb == 8) {
                try xb.movGprToXmm(.w64, dst, src);
                try xb.punpcklqdq(dst, dst);
                return;
            }
            try xb.movGprToXmm(.w32, dst, src);
            if (eb == 1) try xb.sse66(null, 0x60, dst, dst); // punpcklbw
            if (eb <= 2) try xb.sse66(null, 0x61, dst, dst); // punpcklwd
            try xb.pshufd(dst, dst, 0x00);
        },
        .vextract => {
            const src = try xmm(ops[1]);
            const lane: u8 = @intCast(immOf(ops[3]));
            const eb = immOf(ops[4]);
            if (immOf(ops[5]) != 0) {
                try xb.pshufd(try xmm(ops[0]), src, if (eb == 8) (if (lane == 0) 0x44 else 0xee) else lane);
            } else {
                try extractLaneGpr(xb, try gpr(ops[0]), src, try xmm(ops[2]), lane, eb);
            }
        },
        .vinsert => {
            const dst = try xmm(ops[0]);
            const g = try gpr(ops[3]);
            const eb = immOf(ops[6]);
            if (eb == 8) {
                // The value goes into the low half, then the other lane of the vector beside it.
                const vec = try xmm(ops[1]);
                if (immOf(ops[7]) != 0) try xb.movdqaReg(dst, try xmm(ops[2])) else try xb.movGprToXmm(.w64, dst, try gpr(ops[2]));
                if (immOf(ops[5]) == 0) return xb.shufpd(dst, vec, 0b10);
                try xb.punpcklqdq(dst, vec);
                return xb.pshufd(dst, dst, 0x4e);
            }
            try xb.movdqaReg(dst, try xmm(ops[1]));
            if (immOf(ops[7]) != 0) try xb.movXmmToGpr(width(eb * 8), g, try xmm(ops[2])) else try xb.movGpr(.w64, g, try gpr(ops[2]));
            try insertLaneGpr(xb, dst, g, try gpr(ops[4]), @intCast(immOf(ops[5])), eb);
        },
        .vextract_dyn => {
            const src = try xmm(ops[1]);
            const t = try gpr(ops[4]);
            const off = ec.slot_off[ops[5].kind.frame_slot];
            const eb = immOf(ops[6]);
            try dynLaneAddr(xb, try gpr(ops[2]), try gpr(ops[3]), t, off, eb, immOf(ops[8]), immOf(ops[9]));
            try xb.movdquStore(.rbp, off, src);
            if (ops.len > 10) try xb.movdquStore(.rbp, off + 16, try xmm(ops[10])); // 256-bit: high half
            if (immOf(ops[7]) != 0) {
                try xb.loadXmm(if (eb == 8) .f64 else .f32, try xmm(ops[0]), t, 0);
            } else {
                try xb.loadGpr(memSize(log2Bytes(eb)), try gpr(ops[0]), t, 0);
            }
        },
        .vinsert_dyn => {
            const dst = try xmm(ops[0]);
            const t = try gpr(ops[5]);
            const off = ec.slot_off[ops[6].kind.frame_slot];
            const eb = immOf(ops[7]);
            try dynLaneAddr(xb, try gpr(ops[3]), try gpr(ops[4]), t, off, eb, immOf(ops[9]), immOf(ops[10]));
            // Inputs go to memory before any output is written (outputs may reuse input registers).
            try xb.movdquStore(.rbp, off, try xmm(ops[1]));
            if (ops.len > 11) try xb.movdquStore(.rbp, off + 16, try xmm(ops[11]));
            if (immOf(ops[8]) != 0) {
                try xb.storeXmm(if (eb == 8) .f64 else .f32, t, 0, try xmm(ops[2]));
            } else {
                try xb.storeGpr(memSize(log2Bytes(eb)), t, 0, try gpr(ops[2]));
            }
            try xb.movdquLoad(dst, .rbp, off);
            if (ops.len > 12) try xb.movdquLoad(try xmm(ops[12]), .rbp, off + 16);
        },
        .vshuffle => {
            const dst = try xmm(ops[0]);
            const a = try xmm(ops[1]);
            const b = try xmm(ops[2]);
            const tx = try xmm(ops[3]);
            const g = try gpr(ops[4]);
            const g2 = try gpr(ops[5]);
            const idx = [2]u64{ immOf(ops[6]), immOf(ops[7]) };
            const eb = immOf(ops[8]);
            const lanes: u8 = @intCast(immOf(ops[9]));
            if (try emitShuffle(xb, &.{ .dst = dst, .a = a, .b = b, .tx = tx, .g = g }, idx, @intCast(eb), lanes, immOf(ops[10]) != 0)) return;
            for (0..lanes) |i| {
                const m: u8 = @truncate(idx[i / 8] >> @intCast(8 * (i % 8)));
                try extractLaneGpr(xb, g, if (m < lanes) a else b, tx, m % lanes, eb);
                try insertLaneGpr(xb, dst, g, g2, @intCast(i), eb);
            }
        },
        .vreduce => {
            const dst = try gpr(ops[0]);
            const src = try xmm(ops[1]);
            const g = try gpr(ops[2]);
            const tx = try xmm(ops[3]);
            const kind: isel.VRedKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[4])))));
            const eb = immOf(ops[5]);
            const lanes: u8 = @intCast(immOf(ops[6]));
            const w = width(eb * 8);
            const sext = (kind == .min_s or kind == .max_s) and eb < 4;
            // 256-bit sources continue with the lanes of the high half (ops[7]).
            const src_hi: ?abi.Xmm = if (ops.len > 7) try xmm(ops[7]) else null;
            const total: usize = if (src_hi != null) 2 * @as(usize, lanes) else lanes;
            if (@as(u64, lanes) * eb == 16) if (halvingOp(kind, eb)) |opc| {
                const hi = src_hi orelse return emitHalvingReduce(xb, kind, eb, opc, dst, src, g, tx);
                try xb.copyForOp(tx, src);
                try xb.sse66(null, opc, tx, hi);
                return emitHalvingReduce(xb, kind, eb, opc, dst, tx, g, try xmm(ops[8]));
            };
            try extractLaneGpr(xb, dst, src, tx, 0, eb);
            if (sext) {
                if (eb == 1) try xb.movsx8(.w32, dst, dst) else try xb.movsx16(.w32, dst, dst);
            }
            for (1..total) |l| {
                try extractLaneGpr(xb, g, if (l < lanes) src else src_hi.?, tx, @intCast(l % lanes), eb);
                if (sext) {
                    if (eb == 1) try xb.movsx8(.w32, g, g) else try xb.movsx16(.w32, g, g);
                }
                switch (kind) {
                    .add => try xb.addGpr(w, dst, g),
                    .mul => try xb.imulGpr(w, dst, g),
                    .@"and" => try xb.andGpr(w, dst, g),
                    .@"or" => try xb.orGpr(w, dst, g),
                    .xor => try xb.xorGpr(w, dst, g),
                    .min_s, .min_u, .max_s, .max_u => {
                        try xb.cmpGpr(w, dst, g);
                        try xb.cmovcc(w, switch (kind) {
                            .min_s => .g,
                            .min_u => .a,
                            .max_s => .l,
                            else => .b,
                        }, dst, g);
                    },
                }
            }
            try canon(xb, eb * 8, dst);
        },
        .vfreduce => {
            const dst = try xmm(ops[0]);
            const src = try xmm(ops[1]);
            const tx = try xmm(ops[2]);
            const g1 = try gpr(ops[3]);
            const kind: isel.VFRedKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[5])))));
            const is64 = immOf(ops[6]) != 0;
            const fw: encoder.FpWidth = if (is64) .f64 else .f32;
            // 256-bit sources (ops[7] = accumulator temp, ops[8] = high half) fold in an accumulator so
            // the plain-def result may reuse an input register.
            const wide = ops.len > 8;
            const acc = if (wide) try xmm(ops[7]) else dst;
            const lanes: u8 = if (is64) 2 else 4;
            try xb.movdqaReg(acc, src);
            for (1..(if (wide) 2 * @as(usize, lanes) else lanes)) |l| {
                const from = if (l < lanes) src else try xmm(ops[8]);
                const ln: u8 = @intCast(l % lanes);
                if (ln == 0) try xb.movdqaReg(tx, from) else try xb.pshufd(tx, from, if (is64) 0xee else ln);
                switch (kind) {
                    .fadd => try xb.addFp(fw, acc, tx),
                    .fmul => try xb.mulFp(fw, acc, tx),
                    .fmin, .fmax => try codegen.emitStrictScalarFminMaxRegs(xb, fw, kind == .fmax, acc, tx, g1),
                }
            }
            if (wide) try xb.movdqaReg(dst, acc);
        },
        .vcanon_const => try broadcastConst(xb, try xmm(ops[0]), try gpr(ops[1]), if (immOf(ops[2]) != 0) fp_canon.canonical_f64 else canon_pair_f32),
        .vcanon => if (ops[4].kind.reg.preg.bank == .fp) {
            const dst = try xmm(ops[0]);
            const raw = try xmm(ops[1]);
            const t1 = try xmm(ops[2]);
            const t2 = try xmm(ops[3]);
            const canon_vec = try xmm(ops[4]);
            const is64 = immOf(ops[5]) != 0;
            try xb.movdqaReg(t1, raw);
            try xb.cmpPacked(if (is64) .f64 else .f32, t1, raw, 3);
            try xb.movdqaReg(t2, canon_vec);
            try xb.pand(t2, t1);
            try xb.pandn(t1, raw);
            try xb.por(t1, t2);
            try xb.movdqaReg(dst, t1);
        } else try vcanonEmit(xb, try xmm(ops[0]), try xmm(ops[1]), try xmm(ops[2]), try xmm(ops[3]), try gpr(ops[4]), immOf(ops[5]) != 0),
        .vcvtdq2ps => try xb.cvtdq2ps(try xmm(ops[0]), try xmm(ops[1])),
        .vlanecopy => {
            const dst = try xmm(ops[0]);
            const prev = try xmm(ops[1]);
            const g = try gpr(ops[4]);
            const eb = immOf(ops[8]);
            // Read the source lane before dst (which may reuse the source register) is written.
            try extractLaneGpr(xb, g, try xmm(ops[2]), try xmm(ops[3]), @intCast(immOf(ops[7])), eb);
            if (dst != prev) try xb.movdqaReg(dst, prev);
            try insertLaneGpr(xb, dst, g, try gpr(ops[5]), @intCast(immOf(ops[6])), eb);
        },
        .yshift_imm => try xb.psImm256(@fromBackingInt(@as(u4, @intCast(immOf(ops[2])))), try xmm(ops[0]), try xmm(ops[1]), @intCast(immOf(ops[3]))),
        .ybin => {
            const d = try xmm(ops[0]);
            const a = try xmm(ops[1]);
            const b = try xmm(ops[2]);
            switch (@as(isel.YBinKind, @fromBackingInt(@intCast(immOf(ops[3]))))) {
                .addps => try xb.vaddps256(d, a, b),
                .subps => try xb.vsubps256(d, a, b),
                .mulps => try xb.vmulps256(d, a, b),
                .divps => try xb.vdivps256(d, a, b),
                .addpd => try xb.vaddpd256(d, a, b),
                .subpd => try xb.vsubpd256(d, a, b),
                .mulpd => try xb.vmulpd256(d, a, b),
                .divpd => try xb.vdivpd256(d, a, b),
                .paddd => try xb.vpaddd256(d, a, b),
                .psubd => try xb.vpsubd256(d, a, b),
                .pmulld => try xb.vpmulld256(d, a, b),
                .pmuludq => try xb.vpint256(0xf4, d, a, b),
                .paddq => try xb.vpaddq256(d, a, b),
                .psubq => try xb.vpsubq256(d, a, b),
                .pand => try xb.vpand256(d, a, b),
                .pandn => try xb.vpint256(0xdf, d, a, b),
                .por => try xb.vpor256(d, a, b),
                .pxor => try xb.vpxor256(d, a, b),
                .paddb => try xb.vpint256(0xfc, d, a, b),
                .psubb => try xb.vpint256(0xf8, d, a, b),
                .paddw => try xb.vpint256(0xfd, d, a, b),
                .psubw => try xb.vpint256(0xf9, d, a, b),
                .pmullw => try xb.vpint256(0xd5, d, a, b),
                .pmaddwd => try xb.vpint256(0xf5, d, a, b),
                .psubusb => try xb.vpint256(0xd8, d, a, b),
                .psubusw => try xb.vpint256(0xd9, d, a, b),
                .packssdw => try xb.vpint256(0x6b, d, a, b),
                .packsswb => try xb.vpint256(0x63, d, a, b),
                .packuswb => try xb.vpint256(0x67, d, a, b),
                .psadbw => try xb.vpint256(0xf6, d, a, b),
                .pcmpeqb => try xb.vpint256(0x74, d, a, b),
                .pcmpeqw => try xb.vpint256(0x75, d, a, b),
                .pcmpeqd => try xb.vpint256(0x76, d, a, b),
                .pcmpeqq => try xb.vpint256Map2(0x29, d, a, b),
                .pcmpgtb => try xb.vpint256(0x64, d, a, b),
                .pcmpgtw => try xb.vpint256(0x65, d, a, b),
                .pcmpgtd => try xb.vpint256(0x66, d, a, b),
                .pcmpgtq => try xb.vpint256Map2(0x37, d, a, b),
                .pminsb => try xb.vpint256Map2(0x38, d, a, b),
                .pminsw => try xb.vpint256(0xea, d, a, b),
                .pminsd => try xb.vpint256Map2(0x39, d, a, b),
                .pminub => try xb.vpint256(0xda, d, a, b),
                .pminuw => try xb.vpint256Map2(0x3a, d, a, b),
                .pminud => try xb.vpint256Map2(0x3b, d, a, b),
                .pmaxsb => try xb.vpint256Map2(0x3c, d, a, b),
                .pmaxsw => try xb.vpint256(0xee, d, a, b),
                .pmaxsd => try xb.vpint256Map2(0x3d, d, a, b),
                .pmaxub => try xb.vpint256(0xde, d, a, b),
                .pmaxuw => try xb.vpint256Map2(0x3e, d, a, b),
                .pmaxud => try xb.vpint256Map2(0x3f, d, a, b),
            }
        },
        .vones16 => {
            const d = try xmm(ops[0]);
            if (immOf(ops[1]) != 0) {
                try xb.vpint256(0x75, d, d, d); // vpcmpeqw: all ones
                try xb.psImm256(.srlw, d, d, 15);
            } else {
                try sseOp(xb, true, false, 0x75, d, d);
                try xb.psImm(.srlw, d, 15);
            }
        },
        .vfwide => {
            const dst = try xmm(ops[0]);
            var src = try xmm(ops[1]);
            if (immOf(ops[2]) != 0) {
                try xb.pshufd(dst, src, 0xee);
                src = dst;
            }
            try xb.ssePs(0x5a, dst, src); // cvtps2pd
        },
        .vfnarrow => {
            const dst = try xmm(ops[0]);
            const t = try xmm(ops[3]);
            try xb.sse66(null, 0x5a, dst, try xmm(ops[1])); // cvtpd2ps
            try xb.sse66(null, 0x5a, t, try xmm(ops[2]));
            try xb.punpcklqdq(dst, t);
        },
        .vround => {
            const mode: u8 = @intCast(immOf(ops[2]));
            const fw: encoder.FpWidth = if (immOf(ops[3]) != 0) .f64 else .f32;
            try xb.roundPacked(fw, immOf(ops[4]) != 0, try xmm(ops[0]), try xmm(ops[1]), mode);
        },
        .ymask_reduce => {
            const dst = try gpr(ops[0]);
            try xb.vpmovmskb256(dst, try xmm(ops[1]));
            if (immOf(ops[2]) != 0) try xb.cmpImm32(.w32, dst, -1) else try xb.testGpr(.w32, dst, dst);
            try xb.setcc(if (immOf(ops[3]) != 0) .ne else .e, dst);
            try xb.movzx8(dst, dst);
        },
        .vcvtt => try xb.cvttps2dq(immOf(ops[2]) != 0, try xmm(ops[0]), try xmm(ops[1])),
        .vcmpps => {
            const dst = try xmm(ops[0]);
            try xb.copyForOp(dst, try xmm(ops[1]));
            try xb.cmpPackedPs(dst, try xmm(ops[2]), @intCast(immOf(ops[3])));
        },
        .yfcvt => try xb.vcvtPacked256(immOf(ops[2]) != 0, try xmm(ops[0]), try xmm(ops[1])),
        .ysqrt => if (immOf(ops[2]) != 0) try xb.vsqrtpd256(try xmm(ops[0]), try xmm(ops[1])) else try xb.vsqrtps256(try xmm(ops[0]), try xmm(ops[1])),
        .vzero => {
            const dst = try xmm(ops[0]);
            try xb.pxor(dst, dst); // the VEX form clears the whole ymm register
        },
        .ysplat => {
            const dst = try xmm(ops[0]);
            const eb: u8 = @intCast(immOf(ops[2]));
            if (immOf(ops[3]) != 0) return xb.vpbroadcast256(dst, try xmm(ops[1]), eb);
            try xb.movGprToXmm(if (eb == 8) .w64 else .w32, dst, try gpr(ops[1]));
            try xb.vpbroadcast256(dst, dst, eb);
        },
        .yperm => try xb.vperm2i128(try xmm(ops[0]), try xmm(ops[1]), try xmm(ops[2]), @intCast(immOf(ops[3]))),
        .yshuffle => {
            xb.l256 = true;
            defer xb.l256 = false;
            const eb: u8 = @intCast(immOf(ops[6]));
            const regs: ShuffleRegs = .{ .dst = try xmm(ops[0]), .a = try xmm(ops[1]), .b = try xmm(ops[2]), .tx = try xmm(ops[3]), .g = .rax };
            if (!try emitShuffle(xb, &regs, .{ immOf(ops[4]), immOf(ops[5]) }, eb, 16 / eb, true)) return error.UnsupportedInstruction;
        },
        .yfcmp => try xb.vcmpfp256(immOf(ops[3]) != 0, @intCast(immOf(ops[4])), try xmm(ops[0]), try xmm(ops[1]), try xmm(ops[2])),
        .ymaskmov => try xb.vpmaskmovStore256(immOf(ops[3]) != 0, try gpr(ops[2]), try xmm(ops[0]), try xmm(ops[1])),
        .yblend => try xb.vpblendvb256(try xmm(ops[0]), try xmm(ops[3]), try xmm(ops[2]), try xmm(ops[1])),
        .yfma => {
            // Same aliasing cases as the 128-bit form, with VEX.L = 1.
            const dst = try xmm(ops[0]);
            const a = try xmm(ops[1]);
            const b = try xmm(ops[2]);
            const c = try xmm(ops[3]);
            const is64 = immOf(ops[4]) != 0;
            if (dst == c and dst != a and dst != b) {
                try xb.vfmadd231(is64, true, dst, a, b);
            } else {
                const m = if (dst == b and dst != a) a else b;
                if (dst != a and dst != b) try xb.vmovdqaReg256(dst, a);
                const addend = if (dst == c and (dst == a or dst == b)) dst else c;
                if (is64) try xb.vfmadd213pd(true, dst, m, addend) else try xb.vfmadd213ps(true, dst, m, addend);
            }
        },
        .ysplit => {
            const lo = try xmm(ops[0]);
            const hi = try xmm(ops[1]);
            const src = try xmm(ops[2]);
            // Write the half whose register is the source last.
            if (hi == src) {
                if (lo != src) try xb.movdqaReg(lo, src);
                try xb.vextractf128(hi, src, 1);
            } else {
                try xb.vextractf128(hi, src, 1);
                if (lo != src) try xb.movdqaReg(lo, src);
            }
        },
        .yjoin => try xb.vinsertf128(try xmm(ops[0]), try xmm(ops[1]), try xmm(ops[2]), 1),
        .bf16_ext => {
            // bf16 -> f32 is a 16-bit shift; NaN inputs give the canonical f32 NaN (HIR §5.2).
            const dst = try xmm(ops[0]);
            const src = try gpr(ops[1]);
            const t1 = try gpr(ops[2]);
            const t2 = try gpr(ops[3]);
            try xb.movGpr(.w32, t1, src);
            try xb.shlImm(.w32, t1, 16);
            try xb.movGpr(.w32, t2, src);
            try xb.andImm32(.w32, t2, 0x7fff);
            try xb.cmpImm32(.w32, t2, 0x7f80);
            try xb.movImm64(t2, fp_canon.canonical_f32); // mov keeps the flags
            try xb.cmovcc(.w32, .a, t1, t2);
            try xb.movGprToXmm(.w32, dst, t1);
            if (immOf(ops[4]) != 0) try xb.cvtss2sd(dst, dst);
        },
        .bf16_trunc => {
            // f32 -> bf16, round to nearest even; NaN -> 0x7fc0.
            const dst = try gpr(ops[0]);
            const src = try xmm(ops[1]);
            const t = try gpr(ops[2]);
            try xb.movXmmToGpr(.w32, dst, src);
            try xb.movGpr(.w32, t, dst);
            try xb.shrImm(.w32, t, 16);
            try xb.andImm32(.w32, t, 1);
            try xb.addImm32(.w32, t, 0x7fff);
            try xb.addGpr(.w32, dst, t);
            try xb.shrImm(.w32, dst, 16);
            try xb.ucomis(.f32, src, src);
            try xb.movImm64(t, 0x7fc0);
            try xb.cmovcc(.w32, .p, dst, t);
        },
        .sat => {
            const dst = try gpr(ops[0]);
            const a = try gpr(ops[1]);
            const b = try gpr(ops[2]);
            const t1 = try gpr(ops[3]);
            const t2 = try gpr(ops[4]);
            const kind: isel.SatKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[5])))));
            const signed = immOf(ops[6]) != 0;
            const bits = immOf(ops[7]);
            if (bits < 32) {
                // Exact in 32 bits from sign/zero-extended operands, then clamped.
                if (signed) {
                    if (bits == 8) try xb.movsx8(.w32, t1, a) else try xb.movsx16(.w32, t1, a);
                    if (bits == 8) try xb.movsx8(.w32, t2, b) else try xb.movsx16(.w32, t2, b);
                } else {
                    try xb.movGpr(.w32, t1, a);
                    try xb.movGpr(.w32, t2, b);
                }
                try xb.movGpr(.w32, dst, t1);
                switch (kind) {
                    .add => try xb.addGpr(.w32, dst, t2),
                    .sub => try xb.subGpr(.w32, dst, t2),
                    .mul => try xb.imulGpr(.w32, dst, t2),
                }
                if (signed) {
                    const max: u64 = (@as(u64, 1) << @intCast(bits - 1)) - 1;
                    try xb.movImm64(t1, max);
                    try xb.cmpGpr(.w32, dst, t1);
                    try xb.cmovcc(.w32, .g, dst, t1);
                    try xb.movImm64(t1, 0xffff_ffff - max); // MIN as a 32-bit pattern
                    try xb.cmpGpr(.w32, dst, t1);
                    try xb.cmovcc(.w32, .l, dst, t1);
                } else if (kind == .sub) {
                    try xb.xorGpr(.w32, t1, t1);
                    try xb.testGpr(.w32, dst, dst);
                    try xb.cmovcc(.w32, .s, dst, t1);
                } else {
                    try xb.movImm64(t1, (@as(u64, 1) << @intCast(bits)) - 1);
                    try xb.cmpGpr(.w32, dst, t1);
                    try xb.cmovcc(.w32, .a, dst, t1);
                }
                try canon(xb, bits, dst);
                return;
            }
            const w = width(bits);
            const max: u64 = if (bits == 64) 0x7fff_ffff_ffff_ffff else 0x7fff_ffff;
            if (signed) {
                // Saturation value: MAX, or MIN when the exact result is negative.
                try xb.movGpr(.w64, t1, a);
                if (kind == .mul) try xb.xorGpr(w, t1, b);
                try xb.sarImm(w, t1, @intCast(bits - 1));
                if (w == .w32) {
                    try xb.xorImm32(.w32, t1, 0x7fff_ffff);
                } else {
                    try xb.movImm64(t2, max);
                    try xb.xorGpr(w, t1, t2);
                }
                try xb.movGpr(.w64, dst, a);
                switch (kind) {
                    .add => try xb.addGpr(w, dst, b),
                    .sub => try xb.subGpr(w, dst, b),
                    .mul => try xb.imulGpr(w, dst, b),
                }
                try xb.cmovcc(w, .o, dst, t1);
            } else switch (kind) {
                .add, .sub => {
                    if (kind == .add) try xb.movImm64(t1, if (bits == 64) ~@as(u64, 0) else 0xffff_ffff) else try xb.xorGpr(.w32, t1, t1);
                    try xb.movGpr(.w64, dst, a);
                    if (kind == .add) try xb.addGpr(w, dst, b) else try xb.subGpr(w, dst, b);
                    try xb.cmovcc(w, .b, dst, t1);
                },
                .mul => if (bits == 32) {
                    try xb.movGpr(.w32, dst, a);
                    try xb.movGpr(.w32, t2, b);
                    try xb.imulGpr(.w64, dst, t2);
                    try xb.movImm64(t1, 0xffff_ffff);
                    try xb.cmpGpr(.w64, dst, t1);
                    try xb.cmovcc(.w64, .a, dst, t1);
                } else {
                    try xb.movGpr(.w64, t1, b);
                    if (a != .rax) try xb.movGpr(.w64, .rax, a);
                    try xb.mulGpr(.w64, t1); // rdx:rax; OF/CF when the high half is non-zero
                    try xb.movGpr(.w64, dst, .rax);
                    try xb.movImm64(t1, ~@as(u64, 0));
                    try xb.cmovcc(.w64, .o, dst, t1);
                },
            }
        },
        .switch_target => {
            const dst = try gpr(ops[0]);
            const t = try gpr(ops[2]);
            ec.table_lea = try xb.leaRipLocal(t);
            try xb.movsxdMem(dst, t, .{ .reg = try gpr(ops[1]), .scale = 2 });
            try xb.addGpr(.w64, dst, t);
        },
        .sat_imm => {
            const dst = try gpr(ops[0]);
            const a = try gpr(ops[1]);
            const t = try gpr(ops[2]);
            const sub = immOf(ops[3]) != 0;
            const w = width(immOf(ops[4]));
            const c: i32 = @intCast(@as(i64, @bitCast(immOf(ops[5]))));
            const max: u64 = if (w == .w64) 0x7fff_ffff_ffff_ffff else 0x7fff_ffff;
            // The sign of the constant tells the only direction in which this overflows.
            try xb.movImm64(t, if (sub == (c < 0)) max else if (w == .w64) max + 1 else 0x8000_0000);
            try xb.movGpr(w, dst, a);
            if (sub) try xb.subImm32(w, dst, c) else try xb.addImm32(w, dst, c);
            try xb.cmovcc(w, .o, dst, t);
        },
        .fcopysign => {
            const dst = try xmm(ops[0]);
            const t1 = try xmm(ops[4]);
            const t2 = try xmm(ops[5]);
            const is64 = immOf(ops[6]) != 0;
            // The sign mask: all ones shifted to each lane's top bit.
            try xb.sse66(null, 0x76, t1, t1);
            try xb.psImm(if (is64) .sllq else .slld, t1, if (is64) 63 else 31);
            try xb.movdqaReg(t2, t1);
            try xb.pand(t2, try xmm(ops[2]));
            try xb.pandn(t1, try xmm(ops[1]));
            try xb.por(t1, t2);
            try xb.movdqaReg(dst, t1);
        },
        .fclass => {
            const dst = try gpr(ops[0]);
            const a = try xmm(ops[1]);
            const t = try gpr(ops[2]);
            const is64 = immOf(ops[4]) != 0;
            const w: encoder.Width = if (is64) .w64 else .w32;
            switch (@as(isel.FClassKind, @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[3]))))))) {
                .nan => {
                    try xb.ucomis(if (is64) .f64 else .f32, a, a);
                    try xb.setcc(.p, dst);
                },
                .signbit => {
                    try xb.movXmmToGpr(w, dst, a);
                    try xb.shrImm(w, dst, if (is64) 63 else 31);
                    return;
                },
                .inf, .finite => |k| {
                    // Shifting out the sign leaves the exponent on top: inf == all-ones exponent, zero
                    // fraction; finite == below that pattern.
                    try xb.movXmmToGpr(w, dst, a);
                    try xb.shlImm(w, dst, 1);
                    try xb.movImm64(t, if (is64) 0xffe0_0000_0000_0000 else 0xff00_0000);
                    try xb.cmpGpr(w, dst, t);
                    try xb.setcc(if (k == .inf) .e else .b, dst);
                },
            }
            try xb.movzx8(dst, dst);
        },
        .mfence => try xb.mfence(),
        .xchg_store => {
            const p = try gpr(ops[0]);
            const t = try gpr(ops[2]);
            try xb.movGpr(.w64, t, try gpr(ops[1]));
            try xb.xchgMemReg(memSize(immOf(ops[3])), p, t); // implicitly locked: seq_cst store
        },
        .rmw_simple => {
            const dst = try gpr(ops[0]);
            const p = try gpr(ops[1]);
            const v = try gpr(ops[2]);
            const kind: isel.RmwKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[3])))));
            const ms = memSize(immOf(ops[4]));
            const bits = immOf(ops[5]);
            try xb.movGpr(.w64, dst, v);
            switch (kind) {
                .xchg => try xb.xchgMemReg(ms, p, dst),
                .add => try xb.lockXaddMemReg(ms, p, dst),
                .sub => {
                    try xb.negGpr(width(bits), dst);
                    try xb.lockXaddMemReg(ms, p, dst);
                },
                else => return error.UnsupportedInstruction,
            }
            if (bits == 32) try xb.movGpr(.w32, dst, dst);
            try canon(xb, bits, dst);
        },
        .rmw_cas => {
            const dst = try gpr(ops[0]);
            const tnew = try gpr(ops[3]);
            const tp = try gpr(ops[4]);
            const tv = try gpr(ops[5]);
            const t1 = try gpr(ops[6]);
            const kind: isel.RmwKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[7])))));
            const ms = memSize(immOf(ops[8]));
            const bits = immOf(ops[9]);
            const w = width(bits);
            const signed = kind == .min_s or kind == .max_s;
            // Copy the inputs out first: either may sit in rax if this is its last use.
            try xb.movGpr(.w64, tp, try gpr(ops[1]));
            const v = try gpr(ops[2]);
            if (signed and bits == 8) try xb.movsx8(.w32, tv, v) else if (signed and bits == 16) try xb.movsx16(.w32, tv, v) else try xb.movGpr(.w64, tv, v);
            try xb.loadGpr(ms, .rax, tp, 0);
            const loop = xb.currentOffset();
            try xb.movGpr(.w64, tnew, .rax);
            switch (kind) {
                .@"and" => try xb.andGpr(w, tnew, tv),
                .@"or" => try xb.orGpr(w, tnew, tv),
                .xor => try xb.xorGpr(w, tnew, tv),
                .min_s, .max_s, .min_u, .max_u => {
                    if (signed and bits == 8) {
                        try xb.movsx8(.w32, t1, .rax);
                    } else if (signed and bits == 16) {
                        try xb.movsx16(.w32, t1, .rax);
                    } else if (bits == 8) {
                        try xb.movzx8(t1, .rax);
                    } else if (bits == 16) {
                        try xb.movzx16(t1, .rax);
                    } else {
                        try xb.movGpr(w, t1, .rax);
                    }
                    try xb.cmpGpr(w, t1, tv);
                    const cond: encoder.Cond = switch (kind) {
                        .min_s => .g,
                        .max_s => .l,
                        .min_u => .a,
                        else => .b,
                    };
                    try xb.cmovcc(w, cond, tnew, tv);
                },
                else => return error.UnsupportedInstruction,
            }
            try xb.lockCmpxchgMemReg(ms, tp, tnew);
            const retry = try xb.jccRel32LocalPlaceholder(.ne);
            xb.patchRel32At(retry, loop);
            try xb.movGpr(.w64, dst, .rax);
            if (bits == 32) try xb.movGpr(.w32, dst, dst);
            try canon(xb, bits, dst);
        },
        .cmpxchg => {
            const old = try gpr(ops[0]);
            const ok = try gpr(ops[1]);
            const tp = try gpr(ops[5]);
            const tn = try gpr(ops[6]);
            const ms = memSize(immOf(ops[7]));
            const bits = immOf(ops[8]);
            try xb.movGpr(.w64, tp, try gpr(ops[2]));
            try xb.movGpr(.w64, tn, try gpr(ops[4]));
            const e = try gpr(ops[3]);
            if (e != .rax) try xb.movGpr(.w64, .rax, e);
            try xb.lockCmpxchgMemReg(ms, tp, tn);
            // old/ok are plain defs (either may be rax): read rax before writing ok.
            try xb.setcc(.e, tn);
            try xb.movzx8(tn, tn);
            try xb.movGpr(.w64, old, .rax);
            try xb.movGpr(.w32, ok, tn);
            if (bits == 32) try xb.movGpr(.w32, old, old);
            try canon(xb, bits, old);
        },
        .int_to_fp_bits => try xb.movGprToXmm(if (immOf(ops[2]) != 0) .w64 else .w32, try xmm(ops[0]), try gpr(ops[1])),
        .fp_to_int_bits => try xb.movXmmToGpr(if (immOf(ops[2]) != 0) .w64 else .w32, try gpr(ops[0]), try xmm(ops[1])),
    }
}

/// Saves the caller's registers and makes the frame.
/// The frame as `emitPrologue` leaves it. Windows describes the prologue by what it does to `rsp`,
/// which stays put behind it; elsewhere `rbp` gives the CFA where it is set up.
fn describe(fr: Frame, win: bool, t: *unwind.Table) void {
    var off: u32 = 8;
    if (fr.base) {
        off += 8;
        t.addSave(unwind.x86_rbp, off);
    }
    for (fr.saved_gprs[0..fr.n_saved_gprs]) |r| {
        off += 8;
        t.addSave(@backingInt(r), off);
    }
    for (fr.saved_xmms[0..fr.n_saved_xmms], 0..) |x, k| t.addSave(unwind.fp_base + x, @intCast(16 - fr.xmm_save_off - @as(i32, @intCast(16 * k))));
    t.framed = if (win or !fr.base) .{ .base = t.initial.base, .off = off + fr.sub_bytes } else .{ .base = unwind.x86_rbp, .off = 16 };
    t.framed.saves = t.n_saves;
}

fn emitPrologue(xb: *encoder.X64Buffer, fr: Frame, win: bool) !void {
    const t = xb.unwind;
    var state: unwind.State = if (t) |u| u.initial else undefined;
    if (fr.base) {
        try xb.pushGpr(.rbp);
        state = .{ .base = state.base, .off = state.off + 8, .saves = 1 };
        if (t) |u| try u.set(xb.currentOffset(), state);
        try xb.movGpr(.w64, .rbp, .rsp);
        if (t != null and !win) try t.?.set(xb.currentOffset(), .{ .base = unwind.x86_rbp, .off = 16, .saves = 1 });
    }
    for (fr.saved_gprs[0..fr.n_saved_gprs]) |r| {
        try xb.pushGpr(r);
        state = .{ .base = state.base, .off = state.off + 8, .saves = state.saves + 1 };
        if (t != null and (win or !fr.base)) try t.?.set(xb.currentOffset(), state);
    }
    if (fr.sub_bytes > 0) {
        if (win and fr.sub_bytes >= 4096) {
            // Win64 guard pages must be touched in order. `rsp` waits: running out of stack in here must
            // leave a frame that can be unwound.
            try xb.movGpr(.w64, .r11, .rsp);
            try xb.movImm32(.r10, fr.sub_bytes / 4096);
            const probe = xb.currentOffset();
            try xb.subImm32(.w64, .r11, 4096);
            try xb.storeGpr(.b32, .r11, 0, .rax);
            try xb.subImm32(.w32, .r10, 1);
            const back = try xb.jccRel32LocalPlaceholder(.ne);
            xb.patchRel32At(back, probe);
        }
        try xb.subImm32(.w64, .rsp, @intCast(fr.sub_bytes));
        state.off += fr.sub_bytes;
        if (t != null and win) try t.?.set(xb.currentOffset(), state);
    }
    for (fr.saved_xmms[0..fr.n_saved_xmms], 0..) |x, k| {
        try xb.movdquStore(.rbp, fr.xmm_save_off + @as(i32, @intCast(16 * k)), @fromBackingInt(@intCast(@as(u4, @intCast(x)))));
        state.saves += 1;
        if (t != null and win) try t.?.set(xb.currentOffset(), state);
    }
    // The registers still have the caller's values, so one entry behind the last push is exact.
    if (t) |u| try u.set(xb.currentOffset(), u.framed);
}

/// Restores the caller's registers and stack pointer.
/// `al` = number of vector registers with arguments.
fn setVectorCount(xb: *encoder.X64Buffer, target_opcode: u16) !void {
    const n = target_opcode >> 8;
    if (n == 0) try xb.xorGpr(.w32, .rax, .rax) else try xb.movImm32(.rax, n);
}

fn emitEpilogue(xb: *encoder.X64Buffer, fr: Frame, uses_ymm: bool, win: bool) !void {
    if (uses_ymm) try xb.vzeroupper();
    for (fr.saved_xmms[0..fr.n_saved_xmms], 0..) |x, k| {
        try xb.movdquLoad(@fromBackingInt(@intCast(@as(u4, @intCast(x)))), .rbp, fr.xmm_save_off + @as(i32, @intCast(16 * k)));
    }
    // P6.R3: the frame size is constant, so rsp is adjusted from itself. Taking it from
    // rbp, which a callee has just popped from memory, made every return wait for
    // that load (`tak` on an i5-12450H: 394 -> 270 us).
    if (fr.sub_bytes > 0) try xb.addImm32(.w64, .rsp, @intCast(fr.sub_bytes));
    var k: u32 = fr.n_saved_gprs;
    // Popped registers are still in their places below `rsp`, which signal handlers leave alone. The
    // unwinder of Windows reads the instructions of epilogues itself.
    const t = if (win) null else xb.unwind;
    while (k > 0) : (k -= 1) {
        try xb.popGpr(fr.saved_gprs[k - 1]);
        if (t != null and !fr.base) try t.?.grow(xb.currentOffset(), -8);
    }
    if (fr.base) try xb.popGpr(.rbp);
    if (t != null and fr.base) try t.?.set(xb.currentOffset(), .{ .base = t.?.initial.base, .off = 8, .saves = t.?.framed.saves });
}

/// Whether an instruction addresses the caller's frame or a stack object, or calls (`rsp` must then
/// be aligned). Sibling calls leave the frame first.
fn needsFrameBase(mf: *const mir.MFunction) bool {
    if (mf.frame_slots.items.len > 0) return true;
    for (mf.block_order.items) |bid| for (mf.blocks.items[bid.toIndex().?].insts.items) |iid| {
        const inst = mf.insts.items[iid.toIndex().?];
        if (inst.op == .call and !inst.is_terminator) return true;
        if (inst.op == .target_op and (inst.target_opcode == @backingInt(isel.X86Op.load_in_stack) or inst.target_opcode == @backingInt(isel.X86Op.store_in_stack))) return true;
    };
    return false;
}

pub fn emitFunction(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    mod: *const module_mod.Module,
    mf: *const mir.MFunction,
    calign: code_align.CodeAlign,
    /// Target has AVX: 128-bit SSE instructions in VEX.128 form (`X64Buffer.vex128`).
    vex128: bool,
) EmitError!codegen.EmittedX64Function {
    const ri = RegInfo.forTarget(target);
    const win = target.abi == .win64;

    // Callee-saved registers named anywhere in the allocated function (allocation or scratch use).
    var gpr_used: u32 = 0;
    var xmm_used: u32 = 0;
    for (mf.operand_pool.items) |op| {
        if (op.kind != .reg or op.kind.reg != .preg) continue;
        const p = op.kind.reg.preg;
        if (p.bank == .gpr and ri.isCalleeSaved(.gpr, p.index)) gpr_used |= @as(u32, 1) << @intCast(p.index);
        if (p.bank == .fp and ri.isCalleeSaved(.fp, p.index)) xmm_used |= @as(u32, 1) << @intCast(p.index);
    }

    const slot_off = try allocator.alloc(i32, mf.frame_slots.items.len);
    defer allocator.free(slot_off);
    var fr: Frame = .{ .slot_off = slot_off };
    var i: u8 = 0;
    while (i < 16) : (i += 1) {
        if (gpr_used & (@as(u32, 1) << @intCast(i)) != 0) {
            fr.saved_gprs[fr.n_saved_gprs] = @fromBackingInt(@intCast(@as(u4, @intCast(i))));
            fr.n_saved_gprs += 1;
        }
        if (win and xmm_used & (@as(u32, 1) << @intCast(i)) != 0) {
            fr.saved_xmms[fr.n_saved_xmms] = i;
            fr.n_saved_xmms += 1;
        }
    }
    var cursor: u32 = 8 * fr.n_saved_gprs;
    if (fr.n_saved_xmms > 0) {
        cursor = alignUp(cursor + 16 * fr.n_saved_xmms, 16);
        fr.xmm_save_off = -@as(i32, @intCast(cursor));
    }
    for (mf.frame_slots.items, 0..) |slot, s_idx| {
        const a = @max(@as(u32, 1), slot.@"align");
        if (a > 16) return error.UnsupportedInstruction;
        cursor = alignUp(std.math.add(u32, cursor, slot.size) catch return error.LayoutOverflow, a);
        slot_off[s_idx] = -@as(i32, @intCast(cursor));
    }
    // Outgoing stack arguments (and Win64 home space) sit at [rsp + 0 ..].
    cursor = alignUp(std.math.add(u32, cursor, mf.outgoing_arg_bytes) catch return error.LayoutOverflow, 16);
    if (cursor > std.math.maxInt(i32)) return error.LayoutOverflow;
    // P6.R8: a leaf that keeps nothing on the stack only pushes the registers it saves.
    fr.base = cursor > alignUp(8 * fr.n_saved_gprs, 16) or needsFrameBase(mf);
    fr.sub_bytes = if (fr.base) cursor - 8 * fr.n_saved_gprs else 0;

    var xb = encoder.X64Buffer.init(allocator);
    xb.track_local = calign.short_branches;
    xb.size = calign.short_branches;
    xb.min_size = calign.min_size;
    errdefer xb.deinit();
    xb.vex128 = vex128;
    var table: unwind.Table = .init(allocator, .x86_64);
    errdefer table.deinit();
    describe(fr, win, &table);
    table.body_pushes = !win;
    xb.unwind = &table;
    // From `rsp` at a call to `rbp`; above it lie the saved `rbp` and the return address.
    const below_base = 8 * fr.n_saved_gprs + fr.sub_bytes;
    var maps: stack_map.Table = .{ .allocator = allocator, .frame_size = below_base + 16, .return_at = below_base + 8 };
    errdefer maps.deinit();
    xb.stack_map = &maps;
    var places: ?lines.Table = if (mf.has_locs) .{ .allocator = allocator } else null;
    errdefer if (places) |*l| l.deinit();
    if (places) |*l| {
        xb.lines = l;
        try l.set(0, mf.func_loc);
    }

    // Touching the guard pages takes r10 and r11, which may hold values in front of a delayed prologue.
    const probes = win and fr.sub_bytes >= 4096;
    const early = if (probes) null else try shrink_wrap.check(allocator, mf, ri.callee_gpr, ri.callee_fp, &.{ @intCast(@backingInt(isel.X86Op.load_in_stack)), @intCast(@backingInt(isel.X86Op.store_in_stack)) });
    defer if (early) |e| allocator.free(e);
    if (early == null) try emitPrologue(&xb, fr, win);
    if (places) |*l| l.body = xb.currentOffset();

    const block_offsets = try allocator.alloc(u32, mf.blocks.items.len);
    defer allocator.free(block_offsets);
    @memset(block_offsets, 0);

    var ectx: EmitCtx = .{ .mod = mod, .elf = target.object_format == .elf, .shared = mf.shared, .slot_off = slot_off, .allocator = allocator };
    defer ectx.cold.deinit(allocator);
    defer ectx.cold_minmax.deinit(allocator);
    defer ectx.cold_to_int.deinit(allocator);
    var uses_ymm = false;
    for (mf.vregs.items) |rc| {
        if (rc == .vec256) uses_ymm = true;
    }
    var table_entries: std.ArrayList(relax.TableEntry) = .empty;
    defer table_entries.deinit(allocator);
    const order = mf.block_order.items;
    const loop_heads: []bool = if (calign.loop_align > 1) try code_align.loopHeaders(allocator, mf) else &.{};
    defer if (loop_heads.len > 0) allocator.free(loop_heads);
    for (order, 0..) |bid, pos| {
        const b_idx = bid.toIndex().?;
        // M05P/P3.7: loop headers start on `loop_align` (the function starts on a multiple).
        if (loop_heads.len > 0 and loop_heads[b_idx]) try xb.nopPad(calign.loopPadding(xb.currentOffset()));
        block_offsets[b_idx] = xb.currentOffset();
        xb.flags = null; // other blocks may jump here
        ectx.asked = &.{};
        const framed = early == null or !early.?[b_idx];
        if (early != null and mir.MBlockId.eql(bid, mf.prologue_at.?)) {
            table.prologue_at = xb.currentOffset();
            try table.set(table.prologue_at, table.initial);
            try emitPrologue(&xb, fr, win);
        } else try table.set(xb.currentOffset(), if (framed) table.framed else table.initial);
        const next: ?u32 = if (pos + 1 < order.len) @intCast(order[pos + 1].toIndex().?) else null;
        var after_folded = false;
        if (xb.mem_src != null) return error.UnsupportedInstruction;
        for (mf.blocks.items[b_idx].insts.items, 0..) |iid, at| {
            const inst = mf.insts.items[iid.toIndex().?];
            const ops = mf.instOperands(iid);
            if (places) |*l| try l.inst(xb.currentOffset(), mf.locOf(iid), at == 0);
            // The instruction behind a folded load must have used its address.
            if (xb.mem_src != null and !after_folded) return error.UnsupportedInstruction;
            after_folded = inst.folded;
            if (inst.folded) {
                xb.mem_src = try foldedAddress(inst, ops, &ectx);
                ectx.asked = &.{};
                continue;
            }
            if (inst.op == .target_op and inst.target_opcode == @backingInt(isel.X86Op.select_cmp) and !(ectx.share and ectx.asksAgain(ops[4..])))
                ectx.share = ectx.sharesCompare(mf, mf.blocks.items[b_idx].insts.items[at..], xb.size);
            defer if (ectx.asked.len > 0 and !ectx.keepsAsked(inst, ops)) {
                ectx.asked = &.{};
            };
            switch (inst.op) {
                .nop => {},
                .copy => if (isFp(ops[0])) {
                    const d = try xmm(ops[0]);
                    const s = try xmm(ops[1]);
                    if (d != s) {
                        if (classOf(ops[0]) == .vec256) try xb.vmovdqaReg256(d, s) else try xb.movdqaReg(d, s);
                    }
                } else {
                    const d = try gpr(ops[0]);
                    const s = try gpr(ops[1]);
                    if (d != s) try xb.movGpr(.w64, d, s);
                },
                .const_int => {
                    const d = try gpr(ops[0]);
                    const v: u64 = if (classOf(ops[0]) == .gpr32) @as(u32, @truncate(immOf(ops[1]))) else immOf(ops[1]);
                    const small: ?i8 = if (!xb.min_size) null else if (classOf(ops[0]) == .gpr32) std.math.cast(i8, @as(i32, @bitCast(@as(u32, @truncate(v))))) else std.math.cast(i8, @as(i64, @bitCast(v)));
                    if (v == 0) try xb.xorGpr(.w32, d, d) else if (small) |b| try xb.movImm8Stack(d, b) else try xb.movImm64Flags(d, v);
                },
                .spill_store => {
                    const off = slot_off[ops[1].kind.frame_slot];
                    if (isFp(ops[0])) {
                        if (classOf(ops[0]) == .vec256) {
                            try xb.vmovdquStore256(.rbp, off, try xmm(ops[0]));
                        } else if (classOf(ops[0]) == .vec128) {
                            try xb.movdquStore(.rbp, off, try xmm(ops[0]));
                        } else try xb.storeXmm(if (classOf(ops[0]) == .fp32) .f32 else .f64, .rbp, off, try xmm(ops[0]));
                    } else {
                        try xb.storeGpr(if (classOf(ops[0]) == .gpr32) .b32 else .b64, .rbp, off, try gpr(ops[0]));
                    }
                },
                .spill_reload => {
                    const off = slot_off[ops[1].kind.frame_slot];
                    if (isFp(ops[0])) {
                        if (classOf(ops[0]) == .vec256) {
                            try xb.vmovdquLoad256(try xmm(ops[0]), .rbp, off);
                        } else if (classOf(ops[0]) == .vec128) {
                            try xb.movdquLoad(try xmm(ops[0]), .rbp, off);
                        } else try xb.loadXmm(if (classOf(ops[0]) == .fp32) .f32 else .f64, try xmm(ops[0]), .rbp, off);
                    } else {
                        try xb.loadGpr(if (classOf(ops[0]) == .gpr32) .b32 else .b64, try gpr(ops[0]), .rbp, off);
                    }
                },
                .jump => {
                    const t: u32 = @intCast(ops[0].kind.block.toIndex().?);
                    if (next == null or next.? != t) try xb.jmpRel32(t);
                },
                .branch_cond => {
                    const c = try gpr(ops[0]);
                    const t: u32 = @intCast(ops[1].kind.block.toIndex().?);
                    const e: u32 = @intCast(ops[2].kind.block.toIndex().?);
                    try xb.testFor(.w32, c, .ne);
                    if (next != null and next.? == t) {
                        try xb.jccRel32(.e, e);
                    } else {
                        try xb.jccRel32(.ne, t);
                        if (next == null or next.? != e) try xb.jmpRel32(e);
                    }
                },
                .jump_table => {
                    try xb.jmpReg(try gpr(ops[0]));
                    const t = switch_lower.tableOf(ops);
                    const start = xb.currentOffset();
                    for (t.entries) |e| {
                        const b = t.targets[@intCast(immOf(e))].kind.block;
                        try table_entries.append(allocator, .{ .at = try xb.emitI32(0), .table = start, .lea = ectx.table_lea, .block = @intCast(b.toIndex().?) });
                    }
                },
                .cmp_branch => {
                    // M05P/P3.1: [then, else, <cmp_set / cmp_set_imm operands without the def>].
                    const t: u32 = @intCast(ops[0].kind.block.toIndex().?);
                    const e: u32 = @intCast(ops[1].kind.block.toIndex().?);
                    if (inst.target_opcode == @backingInt(isel.X86Op.fcmp_eq)) {
                        const eq = try emitFcmpEq(&xb, ops[2..]);
                        const other = if (eq) e else t; // unordered or different operands
                        const same = if (eq) t else e;
                        try xb.jccRel32(.ne, other);
                        try xb.jccRel32(.p, other);
                        if (next == null or next.? != same) try xb.jmpRel32(same);
                        continue;
                    }
                    const cond = try emitCompare(&xb, @fromBackingInt(@intCast(inst.target_opcode)), ops[2..]);
                    if (next != null and next.? == t and t != e) {
                        try xb.jccRel32(invertCond(cond), e);
                    } else {
                        try xb.jccRel32(cond, t);
                        if (next == null or next.? != e) try xb.jmpRel32(e);
                    }
                },
                .ret => {
                    const clean = uses_ymm and inst.target_opcode != isel.ret_ymm;
                    if (framed) try emitEpilogue(&xb, fr, clean, win);
                    try xb.ret();
                },
                .call => if (inst.is_terminator) {
                    // P6.R3 sibling call: arguments and an indirect callee are in caller-saved registers.
                    const kind = isel.CallKind.of(inst.target_opcode);
                    const passes_ymm = kind == .plain_ymm or kind == .varargs_ymm;
                    if (framed) try emitEpilogue(&xb, fr, uses_ymm and !passes_ymm, win);
                    if (kind == .varargs or kind == .varargs_ymm) try setVectorCount(&xb, inst.target_opcode);
                    switch (ops[0].kind) {
                        .symbol => |sym| try xb.jmpSymbol(mod.symbols.resolve(sym) orelse return error.UnsupportedInstruction),
                        .reg => if (win) try xb.jmpRegLeaving(try gpr(ops[0])) else try xb.jmpReg(try gpr(ops[0])),
                        else => return error.UnsupportedInstruction,
                    }
                } else {
                    const kind = isel.CallKind.of(inst.target_opcode);
                    // Callees may run legacy SSE code: leave the upper ymm state clean (no ymm value
                    // is live across a call; the allocator treats vec256 as fully call-clobbered).
                    if (uses_ymm and kind != .plain_ymm and kind != .varargs_ymm) try xb.vzeroupper();
                    if (kind == .varargs or kind == .varargs_ymm) try setVectorCount(&xb, inst.target_opcode);
                    switch (kind) {
                        .memcpy => try xb.callRel32("memcpy"),
                        .memmove => try xb.callRel32("memmove"),
                        .memset => try xb.callRel32("memset"),
                        .tls => {
                            // Padded to the 16 bytes that linkers replace when the variable is nearer.
                            try xb.emitByte(0x66);
                            try xb.tlsRip(true, 0x8d, .rdi, mod.symbols.resolve(ops[0].kind.symbol) orelse return error.UnsupportedInstruction, .x86_64_tlsgd);
                            for ([_]u8{ 0x66, 0x66, 0x48 }) |b| try xb.emitByte(b);
                            try xb.callRel32("__tls_get_addr");
                        },
                        .plain, .varargs, .plain_ymm, .varargs_ymm => switch (ops[0].kind) {
                            .symbol => |sym| try xb.callRel32(mod.symbols.resolve(sym) orelse return error.UnsupportedInstruction),
                            .reg => try xb.callReg(try gpr(ops[0])),
                            else => return error.UnsupportedInstruction,
                        },
                    }
                    if (inst.safepoint) {
                        const first = maps.offsets.items.len;
                        for (ops) |o| if (o.kind == .frame_slot) try maps.offsets.append(allocator, @intCast(@as(i64, below_base) + slot_off[o.kind.frame_slot]));
                        try maps.points.append(allocator, .{ .at = xb.currentOffset(), .n_roots = @intCast(maps.offsets.items.len - first) });
                    }
                },
                .trap => try xb.ud2(),
                .target_op => try emitTargetOp(&xb, @fromBackingInt(@intCast(inst.target_opcode)), ops, &ectx),
                else => return error.UnsupportedInstruction,
            }
        }
    }
    try emitColdCanonBlocks(&xb, ectx.cold.items);
    try emitColdMinMaxBlocks(&xb, ectx.cold_minmax.items);
    try emitColdToIntBlocks(&xb, ectx.cold_to_int.items);
    if (calign.short_branches) try relax.run(&xb, block_offsets, table_entries.items) else xb.patchBranches(block_offsets);
    for (table_entries.items) |e| {
        xb.patchRel32At(e.lea, e.table);
        const d = @as(i64, block_offsets[e.block]) - e.table;
        std.mem.writeInt(i32, xb.bytes.items[e.at..][0..4], @intCast(d), .little);
    }

    const code = try allocator.dupe(u8, xb.bytes.items);
    errdefer allocator.free(code);
    const fixups = try allocator.dupe(encoder.SymFixup, xb.sym_fixups.items);
    xb.deinit();
    return .{ .allocator = allocator, .code = code, .fixups = fixups, .unwind = table, .lines = places, .stack_map = maps };
}

test "P6.R16d shared NaN test: one compare of the tested values, the others only in the cold part" {
    const alloc = std.testing.allocator;
    const reg = struct {
        fn one(bank: anytype, index: u8) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .preg = .{ .bank = bank, .index = index } } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
        }
        fn imm(v: u64) mir.MOperand {
            return .{ .kind = .{ .imm_u64 = v }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
        }
    };
    const Case = struct { n: u64, tested: u64, modrm: u8 };
    for ([_]Case{
        .{ .n = 1, .tested = 1, .modrm = 0xc0 }, // ucomiss %xmm0, %xmm0
        .{ .n = 2, .tested = 2, .modrm = 0xc1 }, // ucomiss %xmm1, %xmm0
        .{ .n = 2, .tested = 1, .modrm = 0xc0 },
        .{ .n = 3, .tested = 2, .modrm = 0xc1 },
    }) |c| {
        var xb = encoder.X64Buffer.init(alloc);
        defer xb.deinit();
        var ec: EmitCtx = .{ .mod = undefined, .slot_off = &.{}, .allocator = alloc };
        defer ec.cold.deinit(alloc);
        var ops: [7]mir.MOperand = undefined;
        for (0..c.n) |i| ops[i] = reg.one(.fp, @intCast(i));
        for ([_]mir.MOperand{ reg.one(.gpr, 0), reg.imm(c.n), reg.imm(c.tested), reg.imm(@backingInt(isel.CanonForm.f32_scalar)) }, 0..) |o, i| ops[c.n + i] = o;
        try emitCanonCold(&xb, ops[0 .. c.n + 4], &ec);
        try std.testing.expectEqualSlices(u8, &.{ 0x0f, 0x2e, c.modrm, 0x0f, 0x8a }, xb.bytes.items[0..5]); // jp cold
        try std.testing.expectEqual(@as(usize, 9), xb.bytes.items.len);
        try emitColdCanonBlocks(&xb, ec.cold.items);
        // Every value is looked at again there.
        var again: usize = 0;
        for (xb.bytes.items[9 .. xb.bytes.items.len - 1], xb.bytes.items[10..]) |x, y| again += @intFromBool(x == 0x0f and y == 0x2e);
        try std.testing.expectEqual(@as(usize, @intCast(c.n)), again);
    }
}
