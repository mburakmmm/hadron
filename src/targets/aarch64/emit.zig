const std = @import("std");
const module_mod = @import("../../hir/module.zig");
const mir = @import("../../mir/mir.zig");
const image = @import("../../object/image.zig");
const abi = @import("abi.zig");
const encoder = @import("encoder.zig");
const frame = @import("frame.zig");
const selector = @import("selector.zig");

pub const SymFixup = struct {
    offset: u32,
    kind: image.FixupKind,
    symbol_name: []const u8,
    addend: i64 = 0,
};

pub const EmittedFunction = struct {
    allocator: std.mem.Allocator,
    code: []u8,
    fixups: []SymFixup,

    pub fn deinit(self: *EmittedFunction) void {
        self.allocator.free(self.code);
        self.allocator.free(self.fixups);
    }
};

pub const EmitError = encoder.EncodeError || error{
    UnsupportedOpcode,
    InvalidOperand,
    FrameOverflow,
    OutOfMemory,
    /// An instruction needs more scratch registers than remain after the register allocator's
    /// spill reloads claimed some (structured failure instead of a compiler panic).
    ScratchExhausted,
};

/// Picks a scratch register of the bank that is neither in `avoid` nor any register operand of
/// the instruction being emitted (`ops`): the register allocator reloads spilled operands into
/// the same scratch registers, so a temp must never alias them.
fn pickFreeTempGpr(ops: ?[]const mir.MOperand, avoid: []const abi.PReg) EmitError!abi.PReg {
    const candidates = [_]abi.PReg{ abi.gpr_scratch_regs[2], abi.gpr_scratch_regs[1], abi.gpr_scratch_regs[0] };
    outer: for (candidates) |cand| {
        for (avoid) |a| {
            if (abi.PReg.eql(cand, a)) continue :outer;
        }
        if (ops) |os| for (os) |o| {
            if (o.kind == .reg and o.kind.reg == .preg and abi.PReg.eql(cand, o.kind.reg.preg)) continue :outer;
        };
        return cand;
    }
    return error.ScratchExhausted;
}

/// Picks a scratch register of the bank that is neither in `avoid` nor any register operand of
/// the instruction being emitted (`ops`): the register allocator reloads spilled operands into
/// the same scratch registers, so a temp must never alias them.
fn pickFreeTempFp(ops: ?[]const mir.MOperand, avoid: []const abi.PReg) EmitError!abi.PReg {
    const candidates = [_]abi.PReg{ abi.fp_scratch_regs[2], abi.fp_scratch_regs[1], abi.fp_scratch_regs[0] };
    outer: for (candidates) |cand| {
        for (avoid) |a| {
            if (abi.PReg.eql(cand, a)) continue :outer;
        }
        if (ops) |os| for (os) |o| {
            if (o.kind == .reg and o.kind.reg == .preg and abi.PReg.eql(cand, o.kind.reg.preg)) continue :outer;
        };
        return cand;
    }
    return error.ScratchExhausted;
}

fn emitImm64(cb: *encoder.CodeBuffer, w: encoder.Width, rd: abi.PReg, raw_val: u64) !void {
    const val: u64 = if (w == .w32) raw_val & 0xffff_ffff else raw_val;
    if (val == 0) {
        _ = try cb.emit(try encoder.movz(w, rd, 0, 0));
        return;
    }
    const max_chunks: usize = if (w == .w32) 2 else 4;
    var first = true;
    var idx: usize = 0;
    while (idx < max_chunks) : (idx += 1) {
        const shift: u6 = @intCast(idx * 16);
        const chunk: u16 = @truncate(val >> shift);
        if (chunk == 0) continue;
        if (first) {
            _ = try cb.emit(try encoder.movz(w, rd, chunk, shift));
            first = false;
        } else {
            _ = try cb.emit(try encoder.movk(w, rd, chunk, shift));
        }
    }
}

fn emitAddSpOffset(cb: *encoder.CodeBuffer, dst: abi.PReg, src: abi.PReg, offset: u32) !void {
    if (offset == 0) {
        if (!abi.PReg.eql(dst, src)) {
            _ = try cb.emit(try encoder.movSp(dst, src));
        }
        return;
    }
    var rem = offset;
    var cur_src = src;
    while (rem > 0) {
        if (rem >= 4096) {
            const chunks: u32 = @min(rem >> 12, 0xfff);
            _ = try cb.emit(try encoder.addImm(.x64, dst, cur_src, chunks, true));
            rem -= chunks << 12;
        } else {
            _ = try cb.emit(try encoder.addImm(.x64, dst, cur_src, rem, false));
            rem = 0;
        }
        cur_src = dst;
    }
}

fn emitStackLoad(cb: *encoder.CodeBuffer, rc: mir.RegClass, rt: abi.PReg, sp_off: u32, byte_size_override: ?u32) !void {
    const size_bytes: u32 = byte_size_override orelse switch (rc) {
        .gpr32, .fp32 => 4,
        .gpr64, .fp64, .flags => 8,
        .vec128 => 16,
        .vec256 => return error.UnsupportedOpcode, // x86-64 only
    };
    const max_imm_off = size_bytes * 0xfff;
    const use_sp = (sp_off <= max_imm_off and sp_off % size_bytes == 0);
    const base_reg = if (use_sp) abi.PReg.sp else (try pickFreeTempGpr(null, &.{rt}));
    const imm_off: u32 = if (use_sp) sp_off else blk: {
        try emitAddSpOffset(cb, base_reg, abi.PReg.sp, sp_off);
        break :blk 0;
    };

    switch (rc) {
        .fp32 => _ = try cb.emit(try encoder.ldrFpUOff(.s32, rt, base_reg, imm_off)),
        .fp64 => _ = try cb.emit(try encoder.ldrFpUOff(.d64, rt, base_reg, imm_off)),
        .vec128 => _ = try cb.emit(try encoder.ldrQRegUOff(rt, base_reg, imm_off)),
        .vec256 => unreachable, // rejected by the size switch above
        .gpr32 => {
            const ms: encoder.MemSize = switch (size_bytes) {
                1 => .b8,
                2 => .h16,
                else => .w32,
            };
            _ = try cb.emit(try encoder.ldrUOff(ms, rt, base_reg, imm_off));
        },
        .gpr64, .flags => _ = try cb.emit(try encoder.ldrUOff(.x64, rt, base_reg, imm_off)),
    }
}

fn emitStackStore(cb: *encoder.CodeBuffer, rc: mir.RegClass, rt: abi.PReg, sp_off: u32, byte_size_override: ?u32) !void {
    const size_bytes: u32 = byte_size_override orelse switch (rc) {
        .gpr32, .fp32 => 4,
        .gpr64, .fp64, .flags => 8,
        .vec128 => 16,
        .vec256 => return error.UnsupportedOpcode, // x86-64 only
    };
    const max_imm_off = size_bytes * 0xfff;
    const use_sp = (sp_off <= max_imm_off and sp_off % size_bytes == 0);
    const base_reg = if (use_sp) abi.PReg.sp else (try pickFreeTempGpr(null, &.{rt}));
    const imm_off: u32 = if (use_sp) sp_off else blk: {
        try emitAddSpOffset(cb, base_reg, abi.PReg.sp, sp_off);
        break :blk 0;
    };

    switch (rc) {
        .fp32 => _ = try cb.emit(try encoder.strFpUOff(.s32, rt, base_reg, imm_off)),
        .fp64 => _ = try cb.emit(try encoder.strFpUOff(.d64, rt, base_reg, imm_off)),
        .vec128 => _ = try cb.emit(try encoder.strQRegUOff(rt, base_reg, imm_off)),
        .vec256 => unreachable, // rejected by the size switch above
        .gpr32 => {
            const ms: encoder.MemSize = switch (size_bytes) {
                1 => .b8,
                2 => .h16,
                else => .w32,
            };
            _ = try cb.emit(try encoder.strUOff(ms, rt, base_reg, imm_off));
        },
        .gpr64, .flags => _ = try cb.emit(try encoder.strUOff(.x64, rt, base_reg, imm_off)),
    }
}

fn patchLocalBCond(cb: *encoder.CodeBuffer, branch_off: u32, cond: encoder.Cond, target_off: u32) !void {
    const delta: i32 = @intCast(@as(i64, target_off) - @as(i64, branch_off));
    const w = try encoder.bCond(cond, delta);
    std.mem.writeInt(u32, cb.bytes.items[branch_off..][0..4], w, .little);
}

fn patchLocalB(cb: *encoder.CodeBuffer, branch_off: u32, target_off: u32) !void {
    const delta: i32 = @intCast(@as(i64, target_off) - @as(i64, branch_off));
    const w = try encoder.b(delta);
    std.mem.writeInt(u32, cb.bytes.items[branch_off..][0..4], w, .little);
}

fn patchLocalCbnz(cb: *encoder.CodeBuffer, branch_off: u32, w: encoder.Width, reg: abi.PReg, target_off: u32) !void {
    const delta: i32 = @intCast(@as(i64, target_off) - @as(i64, branch_off));
    const word = try encoder.cbnz(w, reg, delta);
    std.mem.writeInt(u32, cb.bytes.items[branch_off..][0..4], word, .little);
}

fn patchLocalCbz(cb: *encoder.CodeBuffer, branch_off: u32, w: encoder.Width, reg: abi.PReg, target_off: u32) !void {
    const delta: i32 = @intCast(@as(i64, target_off) - @as(i64, branch_off));
    const word = try encoder.cbz(w, reg, delta);
    std.mem.writeInt(u32, cb.bytes.items[branch_off..][0..4], word, .little);
}

fn signedMinForBits(bits: u8) u64 {
    return switch (bits) {
        8 => @as(u64, @as(u32, @bitCast(@as(i32, std.math.minInt(i8))))),
        16 => @as(u64, @as(u32, @bitCast(@as(i32, std.math.minInt(i16))))),
        32 => @as(u64, @as(u32, @bitCast(@as(i32, std.math.minInt(i32))))),
        64 => @bitCast(@as(i64, std.math.minInt(i64))),
        else => unreachable,
    };
}

fn signedMaxForBits(bits: u8) u64 {
    return switch (bits) {
        8 => @intCast(std.math.maxInt(i8)),
        16 => @intCast(std.math.maxInt(i16)),
        32 => @intCast(std.math.maxInt(i32)),
        64 => @intCast(std.math.maxInt(i64)),
        else => unreachable,
    };
}

fn unsignedMaxForBits(bits: u8) u64 {
    return switch (bits) {
        8 => std.math.maxInt(u8),
        16 => std.math.maxInt(u16),
        32 => std.math.maxInt(u32),
        64 => std.math.maxInt(u64),
        else => unreachable,
    };
}

fn maskSubword(cb: *encoder.CodeBuffer, rd: abi.PReg, rn: abi.PReg, bits: u8) !void {
    if (bits == 8) {
        _ = try cb.emit(try encoder.uxtb(rd, rn));
    } else if (bits == 16) {
        _ = try cb.emit(try encoder.uxth(rd, rn));
    }
}

fn signExtendSubword(cb: *encoder.CodeBuffer, w: encoder.Width, rd: abi.PReg, rn: abi.PReg, bits: u8) !void {
    switch (bits) {
        8 => _ = try cb.emit(try encoder.sxtb(w, rd, rn)),
        16 => _ = try cb.emit(try encoder.sxth(w, rd, rn)),
        32 => if (w == .x64) {
            _ = try cb.emit(try encoder.sxtw(rd, rn));
        },
        else => {},
    }
}

const CheckedKind = enum { add_s, add_u, sub_s, sub_u, mul_s, mul_u };

/// Emits checked arithmetic producing `(val, ovf)` where `val` and `ovf` are guaranteed distinct
/// (enforced by regalloc) and `lhs`/`rhs` are not clobbered before being read. `t_int` is an
/// instruction temp the selector requested from the register allocator (an early-clobber def),
/// distinct from every operand, so no spilled operand can exhaust the scratch pool.
fn emitCheckedArith(
    cb: *encoder.CodeBuffer,
    kind: CheckedKind,
    bits: u8,
    dst_val: abi.PReg,
    dst_ovf: abi.PReg,
    lhs: abi.PReg,
    rhs: abi.PReg,
    t_int: abi.PReg,
) !void {
    if (bits == 64) {
        switch (kind) {
            .add_s => {
                _ = try cb.emit(try encoder.addsReg(.x64, dst_val, lhs, rhs));
                _ = try cb.emit(try encoder.cset(.w32, dst_ovf, .vs));
            },
            .add_u => {
                _ = try cb.emit(try encoder.addsReg(.x64, dst_val, lhs, rhs));
                _ = try cb.emit(try encoder.cset(.w32, dst_ovf, .cs));
            },
            .sub_s => {
                _ = try cb.emit(try encoder.subsReg(.x64, dst_val, lhs, rhs));
                _ = try cb.emit(try encoder.cset(.w32, dst_ovf, .vs));
            },
            .sub_u => {
                _ = try cb.emit(try encoder.subsReg(.x64, dst_val, lhs, rhs));
                _ = try cb.emit(try encoder.cset(.w32, dst_ovf, .cc));
            },
            .mul_s => {
                const t_hi = t_int;
                _ = try cb.emit(try encoder.smulh(t_hi, lhs, rhs));
                _ = try cb.emit(try encoder.mul(.x64, dst_val, lhs, rhs));
                _ = try cb.emit(try encoder.movz(.x64, dst_ovf, 63, 0));
                _ = try cb.emit(try encoder.asrv(.x64, dst_ovf, dst_val, dst_ovf));
                _ = try cb.emit(try encoder.cmpReg(.x64, t_hi, dst_ovf));
                _ = try cb.emit(try encoder.cset(.w32, dst_ovf, .ne));
            },
            .mul_u => {
                const t_hi = t_int;
                _ = try cb.emit(try encoder.umulh(t_hi, lhs, rhs));
                _ = try cb.emit(try encoder.mul(.x64, dst_val, lhs, rhs));
                _ = try cb.emit(try encoder.cmpImm(.x64, t_hi, 0));
                _ = try cb.emit(try encoder.cset(.w32, dst_ovf, .ne));
            },
        }
        return;
    }

    if (bits == 32) {
        switch (kind) {
            .add_s => {
                _ = try cb.emit(try encoder.addsReg(.w32, dst_val, lhs, rhs));
                _ = try cb.emit(try encoder.cset(.w32, dst_ovf, .vs));
            },
            .add_u => {
                _ = try cb.emit(try encoder.addsReg(.w32, dst_val, lhs, rhs));
                _ = try cb.emit(try encoder.cset(.w32, dst_ovf, .cs));
            },
            .sub_s => {
                _ = try cb.emit(try encoder.subsReg(.w32, dst_val, lhs, rhs));
                _ = try cb.emit(try encoder.cset(.w32, dst_ovf, .vs));
            },
            .sub_u => {
                _ = try cb.emit(try encoder.subsReg(.w32, dst_val, lhs, rhs));
                _ = try cb.emit(try encoder.cset(.w32, dst_ovf, .cc));
            },
            .mul_s => {
                const t0 = t_int;
                _ = try cb.emit(try encoder.sxtw(t0, lhs));
                _ = try cb.emit(try encoder.sxtw(dst_ovf, rhs));
                _ = try cb.emit(try encoder.mul(.x64, t0, t0, dst_ovf));
                _ = try cb.emit(try encoder.sxtw(dst_ovf, t0));
                _ = try cb.emit(try encoder.cmpReg(.x64, t0, dst_ovf));
                _ = try cb.emit(try encoder.cset(.w32, dst_ovf, .ne));
                _ = try cb.emit(try encoder.movReg(.w32, dst_val, t0));
            },
            .mul_u => {
                const t0 = t_int;
                _ = try cb.emit(try encoder.movReg(.w32, t0, lhs));
                _ = try cb.emit(try encoder.movReg(.w32, dst_ovf, rhs));
                _ = try cb.emit(try encoder.mul(.x64, t0, t0, dst_ovf));
                _ = try cb.emit(try encoder.movReg(.w32, dst_val, t0));
                _ = try cb.emit(try encoder.movz(.x64, dst_ovf, 32, 0));
                _ = try cb.emit(try encoder.lsrv(.x64, t0, t0, dst_ovf));
                _ = try cb.emit(try encoder.cmpImm(.x64, t0, 0));
                _ = try cb.emit(try encoder.cset(.w32, dst_ovf, .ne));
            },
        }
        return;
    }

    // Sub-word (bits == 8 or 16): lhs/rhs are canonically zero-extended in [bits..31].
    const t0 = t_int;
    const is_signed = (kind == .add_s or kind == .sub_s or kind == .mul_s);
    if (is_signed) {
        try signExtendSubword(cb, .x64, t0, lhs, bits);
        try signExtendSubword(cb, .x64, dst_ovf, rhs, bits);
        switch (kind) {
            .add_s => _ = try cb.emit(try encoder.addReg(.x64, t0, t0, dst_ovf)),
            .sub_s => _ = try cb.emit(try encoder.subReg(.x64, t0, t0, dst_ovf)),
            .mul_s => _ = try cb.emit(try encoder.mul(.x64, t0, t0, dst_ovf)),
            else => unreachable,
        }
        try signExtendSubword(cb, .x64, dst_ovf, t0, bits);
        _ = try cb.emit(try encoder.cmpReg(.x64, t0, dst_ovf));
        _ = try cb.emit(try encoder.cset(.w32, dst_ovf, .ne));
        try maskSubword(cb, dst_val, t0, bits);
    } else {
        _ = try cb.emit(try encoder.movReg(.w32, t0, lhs));
        _ = try cb.emit(try encoder.movReg(.w32, dst_ovf, rhs));
        switch (kind) {
            .add_u => _ = try cb.emit(try encoder.addReg(.x64, t0, t0, dst_ovf)),
            .sub_u => _ = try cb.emit(try encoder.subReg(.x64, t0, t0, dst_ovf)),
            .mul_u => _ = try cb.emit(try encoder.mul(.x64, t0, t0, dst_ovf)),
            else => unreachable,
        }
        try maskSubword(cb, dst_val, t0, bits);
        _ = try cb.emit(try encoder.cmpReg(.x64, t0, dst_val));
        _ = try cb.emit(try encoder.cset(.w32, dst_ovf, .ne));
    }
}

fn emitBf16FromF64Gpr(cb: *encoder.CodeBuffer, dst: abi.PReg, src: abi.PReg) !void {
    const t_raw = (try pickFreeTempGpr(null, &.{dst}));
    const t_exp = (try pickFreeTempGpr(null, &.{ dst, t_raw }));
    const t_u = dst;

    _ = try cb.emit(try encoder.fcmp(.d64, src, src));
    const br_nan = try cb.emit(try encoder.bCond(.vs, 0));

    _ = try cb.emit(try encoder.fmovToGpr(.x64, .d64, t_raw, src));
    _ = try cb.emit(try encoder.movz(.x64, t_u, 52, 0));
    _ = try cb.emit(try encoder.lsrv(.x64, t_exp, t_raw, t_u));
    _ = try cb.emit(try encoder.movz(.x64, t_u, 0x7ff, 0));
    _ = try cb.emit(try encoder.andReg(.x64, t_exp, t_exp, t_u));
    const br_zero_exp = try cb.emit(try encoder.cbz(.x64, t_exp, 0));

    _ = try cb.emit(try encoder.subsImm(.x64, t_exp, t_exp, 896, false));
    _ = try cb.emit(try encoder.cmpImm(.x64, t_exp, 255));
    const br_inf = try cb.emit(try encoder.bCond(.ge, 0));
    _ = try cb.emit(try encoder.cmpImm(.x64, t_exp, 0));
    const br_sub = try cb.emit(try encoder.bCond(.le, 0));

    // Normal: 1 <= exp8 <= 254
    _ = try cb.emit(try encoder.movz(.x64, t_u, 7, 0));
    _ = try cb.emit(try encoder.lslv(.x64, t_exp, t_exp, t_u));
    _ = try cb.emit(try encoder.movz(.x64, t_u, 12, 0));
    _ = try cb.emit(try encoder.lslv(.x64, t_raw, t_raw, t_u));
    _ = try cb.emit(try encoder.lsrv(.x64, t_raw, t_raw, t_u)); // t_raw = frac64
    _ = try cb.emit(try encoder.movz(.x64, t_u, 45, 0));
    _ = try cb.emit(try encoder.lsrv(.x64, t_u, t_raw, t_u)); // t_u = frac7
    _ = try cb.emit(try encoder.addReg(.x64, t_exp, t_exp, t_u));
    _ = try cb.emit(try encoder.movz(.x64, t_u, 19, 0));
    _ = try cb.emit(try encoder.lslv(.x64, t_raw, t_raw, t_u)); // bit 63 = half, bits 62..19 = sticky
    _ = try cb.emit(try encoder.cmpImm(.x64, t_raw, 0));
    const br_norm_done1 = try cb.emit(try encoder.bCond(.ge, 0));
    _ = try cb.emit(try encoder.addReg(.x64, t_raw, t_raw, t_raw));
    const br_norm_roundup = try cb.emit(try encoder.cbnz(.x64, t_raw, 0));
    _ = try cb.emit(try encoder.movz(.x64, t_u, 1, 0));
    _ = try cb.emit(try encoder.andReg(.x64, t_u, t_exp, t_u));
    const br_norm_done2 = try cb.emit(try encoder.cbz(.x64, t_u, 0));
    try patchLocalCbnz(cb, br_norm_roundup, .x64, t_raw, cb.currentOffset());
    _ = try cb.emit(try encoder.addImm(.x64, t_exp, t_exp, 1, false));
    try patchLocalBCond(cb, br_norm_done1, .ge, cb.currentOffset());
    try patchLocalCbz(cb, br_norm_done2, .x64, t_u, cb.currentOffset());
    const br_norm_to_sign = try cb.emit(try encoder.b(0));

    // Subnormal: exp8 <= 0
    try patchLocalBCond(cb, br_sub, .le, cb.currentOffset());
    _ = try cb.emit(try encoder.negReg(.x64, t_exp, t_exp));
    _ = try cb.emit(try encoder.cmpImm(.x64, t_exp, 7));
    const br_sub_zero = try cb.emit(try encoder.bCond(.gt, 0));
    _ = try cb.emit(try encoder.addImm(.x64, t_exp, t_exp, 46, false)); // shift in 46..53
    _ = try cb.emit(try encoder.movz(.x64, t_u, 12, 0));
    _ = try cb.emit(try encoder.lslv(.x64, t_raw, t_raw, t_u));
    _ = try cb.emit(try encoder.lsrv(.x64, t_raw, t_raw, t_u));
    _ = try cb.emit(try encoder.movz(.x64, t_u, 0x0010, 48)); // 1 << 52
    _ = try cb.emit(try encoder.orrReg(.x64, t_raw, t_raw, t_u)); // t_raw = sig53
    _ = try cb.emit(try encoder.subsImm(.x64, t_exp, t_exp, 1, false)); // shift - 1 in 45..52
    _ = try cb.emit(try encoder.movz(.x64, t_u, 64, 0));
    _ = try cb.emit(try encoder.subReg(.x64, t_u, t_u, t_exp));
    _ = try cb.emit(try encoder.lslv(.x64, t_u, t_raw, t_u)); // sticky bits below half
    _ = try cb.emit(try encoder.lsrv(.x64, t_raw, t_raw, t_exp)); // bit 0 = half, t_raw >> 1 = mant_sub
    _ = try cb.emit(try encoder.movz(.x64, t_exp, 1, 0));
    _ = try cb.emit(try encoder.lsrv(.x64, t_exp, t_raw, t_exp)); // mant_sub
    const br_sticky_nz = try cb.emit(try encoder.cbnz(.x64, t_u, 0));

    // sticky == 0: round up only if half == 1 and mant_sub & 1 == 1
    _ = try cb.emit(try encoder.movz(.x64, t_u, 1, 0));
    _ = try cb.emit(try encoder.andReg(.x64, t_raw, t_raw, t_u));
    const br_sub_done1 = try cb.emit(try encoder.cbz(.x64, t_raw, 0));
    _ = try cb.emit(try encoder.andReg(.x64, t_u, t_exp, t_u));
    const br_sub_done2 = try cb.emit(try encoder.cbz(.x64, t_u, 0));
    _ = try cb.emit(try encoder.addImm(.x64, t_exp, t_exp, 1, false));
    const br_sub_to_sign1 = try cb.emit(try encoder.b(0));

    // sticky != 0: round up if half == 1
    try patchLocalCbnz(cb, br_sticky_nz, .x64, t_u, cb.currentOffset());
    _ = try cb.emit(try encoder.movz(.x64, t_u, 1, 0));
    _ = try cb.emit(try encoder.andReg(.x64, t_raw, t_raw, t_u));
    const br_sub_done3 = try cb.emit(try encoder.cbz(.x64, t_raw, 0));
    _ = try cb.emit(try encoder.addImm(.x64, t_exp, t_exp, 1, false));
    const br_sub_to_sign2 = try cb.emit(try encoder.b(0));

    // zero magnitude
    try patchLocalCbz(cb, br_zero_exp, .x64, t_exp, cb.currentOffset());
    try patchLocalBCond(cb, br_sub_zero, .gt, cb.currentOffset());
    _ = try cb.emit(try encoder.movz(.x64, t_exp, 0, 0));
    const br_zero_to_sign = try cb.emit(try encoder.b(0));

    // Inf magnitude
    try patchLocalBCond(cb, br_inf, .ge, cb.currentOffset());
    _ = try cb.emit(try encoder.movz(.x64, t_exp, 0x7f80, 0));

    // Add sign bit from src
    const sign_off = cb.currentOffset();
    try patchLocalB(cb, br_norm_to_sign, sign_off);
    try patchLocalCbz(cb, br_sub_done1, .x64, t_raw, sign_off);
    try patchLocalCbz(cb, br_sub_done2, .x64, t_u, sign_off);
    try patchLocalB(cb, br_sub_to_sign1, sign_off);
    try patchLocalCbz(cb, br_sub_done3, .x64, t_raw, sign_off);
    try patchLocalB(cb, br_sub_to_sign2, sign_off);
    try patchLocalB(cb, br_zero_to_sign, sign_off);

    _ = try cb.emit(try encoder.fmovToGpr(.x64, .d64, t_raw, src));
    _ = try cb.emit(try encoder.movz(.x64, dst, 48, 0));
    _ = try cb.emit(try encoder.lsrv(.x64, t_raw, t_raw, dst));
    _ = try cb.emit(try encoder.movz(.x64, dst, 0x8000, 0));
    _ = try cb.emit(try encoder.andReg(.x64, t_raw, t_raw, dst));
    _ = try cb.emit(try encoder.orrReg(.w32, dst, t_raw, t_exp));
    const br_done = try cb.emit(try encoder.b(0));

    // NaN -> 0x7fc0
    try patchLocalBCond(cb, br_nan, .vs, cb.currentOffset());
    _ = try cb.emit(try encoder.movz(.w32, dst, 0x7fc0, 0));

    try patchLocalB(cb, br_done, cb.currentOffset());
}

fn emitTargetOp(
    cb: *encoder.CodeBuffer,
    mod: *const module_mod.Module,
    mfunc: *const mir.MFunction,
    layout: *const frame.FrameLayout,
    fixups: *std.ArrayList(SymFixup),
    aop: selector.AArch64Op,
    ops: []const mir.MOperand,
) !void {
    switch (aop) {
        .add32 => _ = try cb.emit(try encoder.addReg(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .add64 => _ = try cb.emit(try encoder.addReg(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .sub32 => _ = try cb.emit(try encoder.subReg(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .sub64 => _ = try cb.emit(try encoder.subReg(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .mul32 => _ = try cb.emit(try encoder.mul(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .mul64 => _ = try cb.emit(try encoder.mul(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .neg32 => _ = try cb.emit(try encoder.negReg(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .neg64 => _ = try cb.emit(try encoder.negReg(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .msub32 => _ = try cb.emit(try encoder.msub(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg, ops[3].kind.reg.preg)),
        .msub64 => _ = try cb.emit(try encoder.msub(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg, ops[3].kind.reg.preg)),

        .and32 => _ = try cb.emit(try encoder.andReg(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .and64 => _ = try cb.emit(try encoder.andReg(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .orr32 => _ = try cb.emit(try encoder.orrReg(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .orr64 => _ = try cb.emit(try encoder.orrReg(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .eor32 => _ = try cb.emit(try encoder.eorReg(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .eor64 => _ = try cb.emit(try encoder.eorReg(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .mvn32 => _ = try cb.emit(try encoder.mvn(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .mvn64 => _ = try cb.emit(try encoder.mvn(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),

        .udiv32, .udiv64 => {
            const w: encoder.Width = if (aop == .udiv64) .x64 else .w32;
            const dst = ops[0].kind.reg.preg;
            const lhs = ops[1].kind.reg.preg;
            const rhs = ops[2].kind.reg.preg;
            const br_ok = try cb.emit(try encoder.cbnz(w, rhs, 0));
            _ = try cb.emit(encoder.brk(1));
            try patchLocalCbnz(cb, br_ok, w, rhs, cb.currentOffset());
            _ = try cb.emit(try encoder.udiv(w, dst, lhs, rhs));
        },

        .sdiv32, .sdiv64 => {
            const w: encoder.Width = if (aop == .sdiv64) .x64 else .w32;
            const dst = ops[0].kind.reg.preg;
            const lhs = ops[1].kind.reg.preg;
            const rhs = ops[2].kind.reg.preg;
            const bits: u8 = if (ops.len > 3) @intCast(ops[3].kind.imm_u64) else (if (w == .x64) 64 else 32);

            const br_nz = try cb.emit(try encoder.cbnz(w, rhs, 0));
            _ = try cb.emit(encoder.brk(1));
            try patchLocalCbnz(cb, br_nz, w, rhs, cb.currentOffset());

            // Check INT_MIN / -1 signed division overflow trap.
            const t_min = (try pickFreeTempGpr(ops, &.{ lhs, rhs }));
            try emitImm64(cb, w, t_min, std.math.maxInt(u64));
            _ = try cb.emit(try encoder.cmpReg(w, rhs, t_min));
            const br_not_neg1 = try cb.emit(try encoder.bCond(.ne, 0));
            try emitImm64(cb, w, t_min, signedMinForBits(bits));
            _ = try cb.emit(try encoder.cmpReg(w, lhs, t_min));
            const br_not_min = try cb.emit(try encoder.bCond(.ne, 0));
            _ = try cb.emit(encoder.brk(1));
            const ok_off = cb.currentOffset();
            try patchLocalBCond(cb, br_not_neg1, .ne, ok_off);
            try patchLocalBCond(cb, br_not_min, .ne, ok_off);

            _ = try cb.emit(try encoder.sdiv(w, dst, lhs, rhs));
        },

        .lsl32, .lsl64, .lsr32, .lsr64, .asr32, .asr64 => {
            const is64 = (aop == .lsl64 or aop == .lsr64 or aop == .asr64);
            const w: encoder.Width = if (is64) .x64 else .w32;
            const dst = ops[0].kind.reg.preg;
            const lhs = ops[1].kind.reg.preg;
            const rhs = ops[2].kind.reg.preg;
            const bits: u32 = if (ops.len > 3) @intCast(ops[3].kind.imm_u64) else (if (is64) 64 else 32);

            _ = try cb.emit(try encoder.cmpImm(w, rhs, bits));
            const br_ok = try cb.emit(try encoder.bCond(.cc, 0));
            _ = try cb.emit(encoder.brk(1));
            try patchLocalBCond(cb, br_ok, .cc, cb.currentOffset());

            const word = switch (aop) {
                .lsl32, .lsl64 => try encoder.lslv(w, dst, lhs, rhs),
                .lsr32, .lsr64 => try encoder.lsrv(w, dst, lhs, rhs),
                .asr32, .asr64 => try encoder.asrv(w, dst, lhs, rhs),
                else => unreachable,
            };
            _ = try cb.emit(word);
        },

        .ror32 => _ = try cb.emit(try encoder.rorv(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .ror64 => _ = try cb.emit(try encoder.rorv(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .clz32 => _ = try cb.emit(try encoder.clz(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .clz64 => _ = try cb.emit(try encoder.clz(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .rbit32 => _ = try cb.emit(try encoder.rbit(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .rbit64 => _ = try cb.emit(try encoder.rbit(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .rev32 => _ = try cb.emit(try encoder.rev(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .rev64 => _ = try cb.emit(try encoder.rev(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),

        .popcnt32, .popcnt64 => {
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const t0 = dst;
            const t1 = (try pickFreeTempGpr(ops, &.{t0}));
            const t2 = (try pickFreeTempGpr(ops, &.{ t0, t1 }));

            if (aop == .popcnt32) {
                _ = try cb.emit(try encoder.movReg(.w32, t0, src));
            } else if (!abi.PReg.eql(t0, src)) {
                _ = try cb.emit(try encoder.movReg(.x64, t0, src));
            }
            // x = x - ((x >> 1) & 0x5555...)
            _ = try cb.emit(try encoder.movz(.x64, t2, 1, 0));
            _ = try cb.emit(try encoder.lsrv(.x64, t1, t0, t2));
            try emitImm64(cb, .x64, t2, 0x5555_5555_5555_5555);
            _ = try cb.emit(try encoder.andReg(.x64, t1, t1, t2));
            _ = try cb.emit(try encoder.subReg(.x64, t0, t0, t1));
            // x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
            _ = try cb.emit(try encoder.movz(.x64, t2, 2, 0));
            _ = try cb.emit(try encoder.lsrv(.x64, t1, t0, t2));
            try emitImm64(cb, .x64, t2, 0x3333_3333_3333_3333);
            _ = try cb.emit(try encoder.andReg(.x64, t0, t0, t2));
            _ = try cb.emit(try encoder.andReg(.x64, t1, t1, t2));
            _ = try cb.emit(try encoder.addReg(.x64, t0, t0, t1));
            // x = (x + (x >> 4)) & 0x0f0f...
            _ = try cb.emit(try encoder.movz(.x64, t2, 4, 0));
            _ = try cb.emit(try encoder.lsrv(.x64, t1, t0, t2));
            _ = try cb.emit(try encoder.addReg(.x64, t0, t0, t1));
            try emitImm64(cb, .x64, t2, 0x0f0f_0f0f_0f0f_0f0f);
            _ = try cb.emit(try encoder.andReg(.x64, t0, t0, t2));
            // res = (x * 0x0101...) >> 56
            try emitImm64(cb, .x64, t1, 0x0101_0101_0101_0101);
            _ = try cb.emit(try encoder.mul(.x64, t0, t0, t1));
            _ = try cb.emit(try encoder.movz(.x64, t2, 56, 0));
            _ = try cb.emit(try encoder.lsrv(.x64, dst, t0, t2));
        },

        .cmp_set32, .cmp_set64 => {
            const w: encoder.Width = if (aop == .cmp_set64) .x64 else .w32;
            const cond: encoder.Cond = @fromBackingInt(@intCast(@as(u4, @intCast(ops[3].kind.imm_u64))));
            _ = try cb.emit(try encoder.cmpReg(w, ops[1].kind.reg.preg, ops[2].kind.reg.preg));
            _ = try cb.emit(try encoder.cset(.w32, ops[0].kind.reg.preg, cond));
        },

        .csel32, .csel64 => {
            const w: encoder.Width = if (aop == .csel64) .x64 else .w32;
            _ = try cb.emit(try encoder.cmpImm(.w32, ops[1].kind.reg.preg, 0));
            _ = try cb.emit(try encoder.csel(w, ops[0].kind.reg.preg, ops[2].kind.reg.preg, ops[3].kind.reg.preg, .ne));
        },

        .guard_trap => {
            const cond_r = ops[0].kind.reg.preg;
            const br_ok = try cb.emit(try encoder.cbnz(.w32, cond_r, 0));
            _ = try cb.emit(encoder.brk(1));
            try patchLocalCbnz(cb, br_ok, .w32, cond_r, cb.currentOffset());
        },

        .add_checked_s32,
        .add_checked_s64,
        .add_checked_u32,
        .add_checked_u64,
        .sub_checked_s32,
        .sub_checked_s64,
        .sub_checked_u32,
        .sub_checked_u64,
        .mul_checked_s32,
        .mul_checked_s64,
        .mul_checked_u32,
        .mul_checked_u64,
        => {
            const bits: u8 = @intCast(ops[4].kind.imm_u64);
            const ck: CheckedKind = switch (aop) {
                .add_checked_s32, .add_checked_s64 => .add_s,
                .add_checked_u32, .add_checked_u64 => .add_u,
                .sub_checked_s32, .sub_checked_s64 => .sub_s,
                .sub_checked_u32, .sub_checked_u64 => .sub_u,
                .mul_checked_s32, .mul_checked_s64 => .mul_s,
                .mul_checked_u32, .mul_checked_u64 => .mul_u,
                else => unreachable,
            };
            try emitCheckedArith(cb, ck, bits, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg, ops[3].kind.reg.preg, ops[5].kind.reg.preg);
        },

        .add_trap_s32,
        .add_trap_s64,
        .add_trap_u32,
        .add_trap_u64,
        .sub_trap_s32,
        .sub_trap_s64,
        .sub_trap_u32,
        .sub_trap_u64,
        .mul_trap_s32,
        .mul_trap_s64,
        .mul_trap_u32,
        .mul_trap_u64,
        => {
            const dst = ops[0].kind.reg.preg;
            const lhs = ops[1].kind.reg.preg;
            const rhs = ops[2].kind.reg.preg;
            const bits: u8 = @intCast(ops[3].kind.imm_u64);
            const ck: CheckedKind = switch (aop) {
                .add_trap_s32, .add_trap_s64 => .add_s,
                .add_trap_u32, .add_trap_u64 => .add_u,
                .sub_trap_s32, .sub_trap_s64 => .sub_s,
                .sub_trap_u32, .sub_trap_u64 => .sub_u,
                .mul_trap_s32, .mul_trap_s64 => .mul_s,
                .mul_trap_u32, .mul_trap_u64 => .mul_u,
                else => unreachable,
            };
            // Temps are allocator-provided early-clobber defs (ops[4], ops[5]).
            const t_ovf = ops[4].kind.reg.preg;
            try emitCheckedArith(cb, ck, bits, dst, t_ovf, lhs, rhs, ops[5].kind.reg.preg);
            const br_ok = try cb.emit(try encoder.cbz(.w32, t_ovf, 0));
            _ = try cb.emit(encoder.brk(1));
            try patchLocalCbz(cb, br_ok, .w32, t_ovf, cb.currentOffset());
        },

        .add_sat_s32,
        .add_sat_s64,
        .add_sat_u32,
        .add_sat_u64,
        .sub_sat_s32,
        .sub_sat_s64,
        .sub_sat_u32,
        .sub_sat_u64,
        .mul_sat_s32,
        .mul_sat_s64,
        .mul_sat_u32,
        .mul_sat_u64,
        => {
            const dst = ops[0].kind.reg.preg;
            const lhs = ops[1].kind.reg.preg;
            const rhs = ops[2].kind.reg.preg;
            const bits: u8 = @intCast(ops[3].kind.imm_u64);
            const w: encoder.Width = if (bits == 64) .x64 else .w32;
            const ck: CheckedKind = switch (aop) {
                .add_sat_s32, .add_sat_s64 => .add_s,
                .add_sat_u32, .add_sat_u64 => .add_u,
                .sub_sat_s32, .sub_sat_s64 => .sub_s,
                .sub_sat_u32, .sub_sat_u64 => .sub_u,
                .mul_sat_s32, .mul_sat_s64 => .mul_s,
                .mul_sat_u32, .mul_sat_u64 => .mul_u,
                else => unreachable,
            };
            const is_signed = (ck == .add_s or ck == .sub_s or ck == .mul_s);
            // Temps are allocator-provided early-clobber defs (ops[4..7]).
            const t_ovf = ops[4].kind.reg.preg;
            const t_sign = ops[5].kind.reg.preg;

            if (is_signed) {
                if (bits == 8 or bits == 16) {
                    try signExtendSubword(cb, .w32, t_sign, lhs, bits);
                }
            }

            // Compute sign bit flag in t_sign BEFORE emitCheckedArith overwrites dst (which may equal lhs/rhs)!
            if (is_signed) {
                if (ck == .mul_s) {
                    _ = try cb.emit(try encoder.eorReg(.x64, t_sign, lhs, rhs));
                } else {
                    _ = try cb.emit(try encoder.movReg(.x64, t_sign, lhs));
                }
                try signExtendSubword(cb, .x64, t_sign, t_sign, bits);
            }

            try emitCheckedArith(cb, ck, bits, dst, t_ovf, lhs, rhs, ops[6].kind.reg.preg);

            const br_ok = try cb.emit(try encoder.cbz(.w32, t_ovf, 0));
            if (is_signed) {
                _ = try cb.emit(try encoder.cmpImm(.x64, t_sign, 0));
                const br_neg = try cb.emit(try encoder.bCond(.lt, 0));
                try emitImm64(cb, w, dst, signedMaxForBits(bits));
                const br_done = try cb.emit(try encoder.b(0));
                try patchLocalBCond(cb, br_neg, .lt, cb.currentOffset());
                try emitImm64(cb, w, dst, signedMinForBits(bits) & unsignedMaxForBits(bits));
                try patchLocalB(cb, br_done, cb.currentOffset());
            } else {
                const sat_imm: u64 = if (ck == .sub_u) 0 else unsignedMaxForBits(bits);
                try emitImm64(cb, w, dst, sat_imm);
            }
            try patchLocalCbz(cb, br_ok, .w32, t_ovf, cb.currentOffset());
        },

        .fadd32 => _ = try cb.emit(try encoder.fadd(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .fadd64 => _ = try cb.emit(try encoder.fadd(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .fsub32 => _ = try cb.emit(try encoder.fsub(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .fsub64 => _ = try cb.emit(try encoder.fsub(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .fmul32 => _ = try cb.emit(try encoder.fmul(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .fmul64 => _ = try cb.emit(try encoder.fmul(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .fdiv32 => _ = try cb.emit(try encoder.fdiv(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .fdiv64 => _ = try cb.emit(try encoder.fdiv(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .fsqrt32 => _ = try cb.emit(try encoder.fsqrt(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .fsqrt64 => _ = try cb.emit(try encoder.fsqrt(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .fneg32 => _ = try cb.emit(try encoder.fneg(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .fneg64 => _ = try cb.emit(try encoder.fneg(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .fabs32 => _ = try cb.emit(try encoder.fabs(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .fabs64 => _ = try cb.emit(try encoder.fabs(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .fmadd32 => _ = try cb.emit(try encoder.fmadd(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg, ops[3].kind.reg.preg)),
        .fmadd64 => _ = try cb.emit(try encoder.fmadd(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg, ops[3].kind.reg.preg)),
        .fmin32 => _ = try cb.emit(try encoder.fmin(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .fmin64 => _ = try cb.emit(try encoder.fmin(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .fmax32 => _ = try cb.emit(try encoder.fmax(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .fmax64 => _ = try cb.emit(try encoder.fmax(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .fminnm32, .fminnm64, .fmaxnm32, .fmaxnm64 => {
            // HIR fminnum/fmaxnum: exactly one NaN (quiet *or signaling*) selects the numeric
            // operand. FMINNM/FMAXNM return NaN for a signaling input, so pick explicitly:
            // t = op(a, b); a NaN -> t = b; b NaN -> t = a (both NaN stays NaN, canonicalized later).
            const dst = ops[0].kind.reg.preg;
            const a = ops[1].kind.reg.preg;
            const b = ops[2].kind.reg.preg;
            const fw: encoder.FpWidth = if (aop == .fminnm64 or aop == .fmaxnm64) .d64 else .s32;
            const t = (try pickFreeTempFp(ops, &.{ dst, a, b }));
            if (aop == .fminnm32 or aop == .fminnm64) {
                _ = try cb.emit(try encoder.fminnm(fw, t, a, b));
            } else {
                _ = try cb.emit(try encoder.fmaxnm(fw, t, a, b));
            }
            _ = try cb.emit(try encoder.fcmp(fw, a, a));
            _ = try cb.emit(try encoder.fcsel(fw, t, b, t, .vs));
            _ = try cb.emit(try encoder.fcmp(fw, b, b));
            _ = try cb.emit(try encoder.fcsel(fw, dst, a, t, .vs));
        },
        .frintm32 => _ = try cb.emit(try encoder.frintm(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .frintm64 => _ = try cb.emit(try encoder.frintm(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .frintp32 => _ = try cb.emit(try encoder.frintp(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .frintp64 => _ = try cb.emit(try encoder.frintp(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .frintz32 => _ = try cb.emit(try encoder.frintz(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .frintz64 => _ = try cb.emit(try encoder.frintz(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .frintn32 => _ = try cb.emit(try encoder.frintn(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .frintn64 => _ = try cb.emit(try encoder.frintn(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),

        .fcopysign32, .fcopysign64 => {
            const is64 = (aop == .fcopysign64);
            const fw: encoder.FpWidth = if (is64) .d64 else .s32;
            const w: encoder.Width = if (is64) .x64 else .w32;
            const t_mag = abi.gpr_scratch_regs[0];
            const t_sign = abi.gpr_scratch_regs[1];
            const t_mask = abi.gpr_scratch_regs[2];
            const sign_mask: u64 = if (is64) 0x8000_0000_0000_0000 else 0x8000_0000;
            const mag_mask: u64 = if (is64) 0x7fff_ffff_ffff_ffff else 0x7fff_ffff;
            _ = try cb.emit(try encoder.fmovToGpr(w, fw, t_mag, ops[1].kind.reg.preg));
            _ = try cb.emit(try encoder.fmovToGpr(w, fw, t_sign, ops[2].kind.reg.preg));
            try emitImm64(cb, w, t_mask, mag_mask);
            _ = try cb.emit(try encoder.andReg(w, t_mag, t_mag, t_mask));
            try emitImm64(cb, w, t_mask, sign_mask);
            _ = try cb.emit(try encoder.andReg(w, t_sign, t_sign, t_mask));
            _ = try cb.emit(try encoder.orrReg(w, t_mag, t_mag, t_sign));
            _ = try cb.emit(try encoder.fmovFromGpr(fw, w, ops[0].kind.reg.preg, t_mag));
        },

        .fcmp_set32, .fcmp_set64 => {
            const fw: encoder.FpWidth = if (aop == .fcmp_set64) .d64 else .s32;
            const cond: encoder.Cond = @fromBackingInt(@intCast(@as(u4, @intCast(ops[3].kind.imm_u64))));
            _ = try cb.emit(try encoder.fcmp(fw, ops[1].kind.reg.preg, ops[2].kind.reg.preg));
            _ = try cb.emit(try encoder.cset(.w32, ops[0].kind.reg.preg, cond));
        },

        .fcmp_one32, .fcmp_one64 => {
            const fw: encoder.FpWidth = if (aop == .fcmp_one64) .d64 else .s32;
            const dst = ops[0].kind.reg.preg;
            const tmp = (try pickFreeTempGpr(ops, &.{dst}));
            _ = try cb.emit(try encoder.fcmp(fw, ops[1].kind.reg.preg, ops[2].kind.reg.preg));
            _ = try cb.emit(try encoder.cset(.w32, dst, .mi));
            _ = try cb.emit(try encoder.cset(.w32, tmp, .gt));
            _ = try cb.emit(try encoder.orrReg(.w32, dst, dst, tmp));
        },

        .fcmp_ueq32, .fcmp_ueq64 => {
            const fw: encoder.FpWidth = if (aop == .fcmp_ueq64) .d64 else .s32;
            const dst = ops[0].kind.reg.preg;
            const tmp = (try pickFreeTempGpr(ops, &.{dst}));
            _ = try cb.emit(try encoder.fcmp(fw, ops[1].kind.reg.preg, ops[2].kind.reg.preg));
            _ = try cb.emit(try encoder.cset(.w32, dst, .eq));
            _ = try cb.emit(try encoder.cset(.w32, tmp, .vs));
            _ = try cb.emit(try encoder.orrReg(.w32, dst, dst, tmp));
        },

        .fcsel32, .fcsel64 => {
            const fw: encoder.FpWidth = if (aop == .fcsel64) .d64 else .s32;
            _ = try cb.emit(try encoder.cmpImm(.w32, ops[1].kind.reg.preg, 0));
            _ = try cb.emit(try encoder.fcsel(fw, ops[0].kind.reg.preg, ops[2].kind.reg.preg, ops[3].kind.reg.preg, .ne));
        },

        .fisnan32 => {
            const s = ops[1].kind.reg.preg;
            _ = try cb.emit(try encoder.fcmp(.s32, s, s));
            _ = try cb.emit(try encoder.cset(.w32, ops[0].kind.reg.preg, .vs));
        },
        .fisnan64 => {
            const d = ops[1].kind.reg.preg;
            _ = try cb.emit(try encoder.fcmp(.d64, d, d));
            _ = try cb.emit(try encoder.cset(.w32, ops[0].kind.reg.preg, .vs));
        },
        .fsignbit32, .fsignbit64 => {
            const is64 = (aop == .fsignbit64);
            const w: encoder.Width = if (is64) .x64 else .w32;
            const fw: encoder.FpWidth = if (is64) .d64 else .s32;
            const dst = ops[0].kind.reg.preg;
            const t_sh = (try pickFreeTempGpr(ops, &.{dst}));
            _ = try cb.emit(try encoder.fmovToGpr(w, fw, dst, ops[1].kind.reg.preg));
            _ = try cb.emit(try encoder.movz(w, t_sh, if (is64) 63 else 31, 0));
            _ = try cb.emit(try encoder.lsrv(w, dst, dst, t_sh));
        },
        .fisinf32, .fisinf64, .fisfinite32, .fisfinite64 => {
            const is64 = (aop == .fisinf64 or aop == .fisfinite64);
            const is_inf_check = (aop == .fisinf32 or aop == .fisinf64);
            const w: encoder.Width = if (is64) .x64 else .w32;
            const fw: encoder.FpWidth = if (is64) .d64 else .s32;
            const dst = ops[0].kind.reg.preg;
            const t_bits = (try pickFreeTempGpr(ops, &.{dst}));
            const t_cmp = (try pickFreeTempGpr(ops, &.{ dst, t_bits }));
            const inf_shl1: u64 = if (is64) 0xffe0_0000_0000_0000 else 0xff00_0000;
            _ = try cb.emit(try encoder.fmovToGpr(w, fw, t_bits, ops[1].kind.reg.preg));
            _ = try cb.emit(try encoder.addReg(w, t_bits, t_bits, t_bits)); // strip sign bit via shl 1
            try emitImm64(cb, w, t_cmp, inf_shl1);
            _ = try cb.emit(try encoder.cmpReg(w, t_bits, t_cmp));
            _ = try cb.emit(try encoder.cset(.w32, dst, if (is_inf_check) .eq else .cc));
        },

        .sxtb32 => _ = try cb.emit(try encoder.sxtb(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .sxth32 => _ = try cb.emit(try encoder.sxth(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .sxtb64 => _ = try cb.emit(try encoder.sxtb(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .sxth64 => _ = try cb.emit(try encoder.sxth(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .sxtw64 => _ = try cb.emit(try encoder.sxtw(ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .uxtb32 => _ = try cb.emit(try encoder.uxtb(ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .uxth32 => _ = try cb.emit(try encoder.uxth(ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .uxtw64 => _ = try cb.emit(try encoder.movReg(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),

        .scvtf32 => _ = try cb.emit(try encoder.scvtf(.s32, .w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .scvtf64 => _ = try cb.emit(try encoder.scvtf(.d64, .x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .ucvtf32 => _ = try cb.emit(try encoder.ucvtf(.s32, .w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .ucvtf64 => _ = try cb.emit(try encoder.ucvtf(.d64, .x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .scvtf32_x => _ = try cb.emit(try encoder.scvtf(.s32, .x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .ucvtf32_x => _ = try cb.emit(try encoder.ucvtf(.s32, .x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .scvtf64_w => _ = try cb.emit(try encoder.scvtf(.d64, .w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .ucvtf64_w => _ = try cb.emit(try encoder.ucvtf(.d64, .w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),

        .fcvtzs_sat32, .fcvtzs_sat64, .fcvtzu_sat32, .fcvtzu_sat64 => {
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const dst_bits: u8 = @intCast(ops[2].kind.imm_u64);
            const src_bits: u8 = @intCast(ops[3].kind.imm_u64);
            const fw: encoder.FpWidth = if (src_bits == 64) .d64 else .s32;
            const w: encoder.Width = if (aop == .fcvtzs_sat64 or aop == .fcvtzu_sat64) .x64 else .w32;
            const is_signed = (aop == .fcvtzs_sat32 or aop == .fcvtzs_sat64);

            if (dst_bits == 8 or dst_bits == 16) {
                const t_flt = (try pickFreeTempFp(ops, &.{src}));
                const t_bnd = (try pickFreeTempFp(ops, &.{ src, t_flt }));
                const t_g = (try pickFreeTempGpr(ops, &.{dst}));
                // Check NaN -> 0
                _ = try cb.emit(try encoder.fcmp(fw, src, src));
                const br_not_nan = try cb.emit(try encoder.bCond(.vc, 0));
                _ = try cb.emit(try encoder.movz(.w32, dst, 0, 0));
                const br_done = try cb.emit(try encoder.b(0));
                try patchLocalBCond(cb, br_not_nan, .vc, cb.currentOffset());

                _ = try cb.emit(try encoder.frintz(fw, t_flt, src));
                if (is_signed) {
                    const lo_f: f64 = if (dst_bits == 8) -128.0 else -32768.0;
                    const hi_f: f64 = if (dst_bits == 8) 127.0 else 32767.0;
                    const lo_bits: u64 = if (src_bits == 64) @bitCast(lo_f) else @as(u32, @bitCast(@as(f32, @floatCast(lo_f))));
                    const hi_bits: u64 = if (src_bits == 64) @bitCast(hi_f) else @as(u32, @bitCast(@as(f32, @floatCast(hi_f))));
                    try emitImm64(cb, if (src_bits == 64) .x64 else .w32, t_g, lo_bits);
                    _ = try cb.emit(try encoder.fmovFromGpr(fw, if (src_bits == 64) .x64 else .w32, t_bnd, t_g));
                    _ = try cb.emit(try encoder.fcmp(fw, t_flt, t_bnd));
                    const br_ge_min = try cb.emit(try encoder.bCond(.ge, 0));
                    try emitImm64(cb, .w32, dst, signedMinForBits(dst_bits) & unsignedMaxForBits(dst_bits));
                    const br_d1 = try cb.emit(try encoder.b(0));
                    try patchLocalBCond(cb, br_ge_min, .ge, cb.currentOffset());

                    try emitImm64(cb, if (src_bits == 64) .x64 else .w32, t_g, hi_bits);
                    _ = try cb.emit(try encoder.fmovFromGpr(fw, if (src_bits == 64) .x64 else .w32, t_bnd, t_g));
                    _ = try cb.emit(try encoder.fcmp(fw, t_flt, t_bnd));
                    const br_le_max = try cb.emit(try encoder.bCond(.le, 0));
                    try emitImm64(cb, .w32, dst, signedMaxForBits(dst_bits));
                    const br_d2 = try cb.emit(try encoder.b(0));
                    try patchLocalBCond(cb, br_le_max, .le, cb.currentOffset());

                    _ = try cb.emit(try encoder.fcvtzs(.w32, fw, dst, src));
                    try maskSubword(cb, dst, dst, dst_bits);
                    const end_off = cb.currentOffset();
                    try patchLocalB(cb, br_d1, end_off);
                    try patchLocalB(cb, br_d2, end_off);
                } else {
                    const hi_f: f64 = if (dst_bits == 8) 255.0 else 65535.0;
                    const hi_bits: u64 = if (src_bits == 64) @bitCast(hi_f) else @as(u32, @bitCast(@as(f32, @floatCast(hi_f))));
                    try emitImm64(cb, if (src_bits == 64) .x64 else .w32, t_g, 0);
                    _ = try cb.emit(try encoder.fmovFromGpr(fw, if (src_bits == 64) .x64 else .w32, t_bnd, t_g));
                    _ = try cb.emit(try encoder.fcmp(fw, t_flt, t_bnd));
                    const br_ge0 = try cb.emit(try encoder.bCond(.ge, 0));
                    _ = try cb.emit(try encoder.movz(.w32, dst, 0, 0));
                    const br_d1 = try cb.emit(try encoder.b(0));
                    try patchLocalBCond(cb, br_ge0, .ge, cb.currentOffset());

                    try emitImm64(cb, if (src_bits == 64) .x64 else .w32, t_g, hi_bits);
                    _ = try cb.emit(try encoder.fmovFromGpr(fw, if (src_bits == 64) .x64 else .w32, t_bnd, t_g));
                    _ = try cb.emit(try encoder.fcmp(fw, t_flt, t_bnd));
                    const br_le_max = try cb.emit(try encoder.bCond(.le, 0));
                    try emitImm64(cb, .w32, dst, unsignedMaxForBits(dst_bits));
                    const br_d2 = try cb.emit(try encoder.b(0));
                    try patchLocalBCond(cb, br_le_max, .le, cb.currentOffset());

                    _ = try cb.emit(try encoder.fcvtzu(.w32, fw, dst, src));
                    try maskSubword(cb, dst, dst, dst_bits);
                    const end_off = cb.currentOffset();
                    try patchLocalB(cb, br_d1, end_off);
                    try patchLocalB(cb, br_d2, end_off);
                }
                try patchLocalB(cb, br_done, cb.currentOffset());
            } else {
                const word = if (is_signed) try encoder.fcvtzs(w, fw, dst, src) else try encoder.fcvtzu(w, fw, dst, src);
                _ = try cb.emit(word);
            }
        },

        .fcvtzs32, .fcvtzs64, .fcvtzu32, .fcvtzu64 => {
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const dst_bits: u8 = @intCast(ops[2].kind.imm_u64);
            const src_bits: u8 = @intCast(ops[3].kind.imm_u64);
            const fw: encoder.FpWidth = if (src_bits == 64) .d64 else .s32;
            const src_w: encoder.Width = if (src_bits == 64) .x64 else .w32;
            const dst_w: encoder.Width = if (aop == .fcvtzs64 or aop == .fcvtzu64) .x64 else .w32;
            const is_signed = (aop == .fcvtzs32 or aop == .fcvtzs64);

            const t_trunc = (try pickFreeTempFp(ops, &.{src}));
            const t_bnd = (try pickFreeTempFp(ops, &.{ src, t_trunc }));
            const t_g = (try pickFreeTempGpr(ops, &.{dst}));

            // 1. NaN check
            _ = try cb.emit(try encoder.fcmp(fw, src, src));
            const br_ord = try cb.emit(try encoder.bCond(.vc, 0));
            _ = try cb.emit(encoder.brk(1));
            try patchLocalBCond(cb, br_ord, .vc, cb.currentOffset());

            // 2. Truncated range bounds check against [min_bound, upper_excl)
            _ = try cb.emit(try encoder.frintz(fw, t_trunc, src));
            const min_f: f64 = if (is_signed) -std.math.ldexp(@as(f64, 1.0), dst_bits - 1) else 0.0;
            const upper_f: f64 = if (is_signed) std.math.ldexp(@as(f64, 1.0), dst_bits - 1) else std.math.ldexp(@as(f64, 1.0), dst_bits);
            const min_bits: u64 = if (src_bits == 64) @bitCast(min_f) else @as(u32, @bitCast(@as(f32, @floatCast(min_f))));
            const upper_bits: u64 = if (src_bits == 64) @bitCast(upper_f) else @as(u32, @bitCast(@as(f32, @floatCast(upper_f))));

            try emitImm64(cb, src_w, t_g, min_bits);
            _ = try cb.emit(try encoder.fmovFromGpr(fw, src_w, t_bnd, t_g));
            _ = try cb.emit(try encoder.fcmp(fw, t_trunc, t_bnd));
            const br_ge_min = try cb.emit(try encoder.bCond(.ge, 0));
            _ = try cb.emit(encoder.brk(1));
            try patchLocalBCond(cb, br_ge_min, .ge, cb.currentOffset());

            try emitImm64(cb, src_w, t_g, upper_bits);
            _ = try cb.emit(try encoder.fmovFromGpr(fw, src_w, t_bnd, t_g));
            _ = try cb.emit(try encoder.fcmp(fw, t_trunc, t_bnd));
            const br_lt_max = try cb.emit(try encoder.bCond(.lt, 0));
            _ = try cb.emit(encoder.brk(1));
            try patchLocalBCond(cb, br_lt_max, .lt, cb.currentOffset());

            const word = if (is_signed) try encoder.fcvtzs(dst_w, fw, dst, src) else try encoder.fcvtzu(dst_w, fw, dst, src);
            _ = try cb.emit(word);
            if (dst_bits == 8 or dst_bits == 16) try maskSubword(cb, dst, dst, dst_bits);
        },

        .fcvt_s2d => _ = try cb.emit(try encoder.fcvtS2D(ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .fcvt_d2s => _ = try cb.emit(try encoder.fcvtD2S(ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .fcvt_h2s_gpr => {
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const t_g = (try pickFreeTempGpr(ops, &.{src}));
            _ = try cb.emit(try encoder.fmovFromGpr(.s32, .w32, dst, src));
            _ = try cb.emit(try encoder.fcvtH2S(dst, dst));
            _ = try cb.emit(try encoder.fcmp(.s32, dst, dst));
            const br_ok = try cb.emit(try encoder.bCond(.vc, 0));
            try emitImm64(cb, .w32, t_g, 0x7fc0_0000);
            _ = try cb.emit(try encoder.fmovFromGpr(.s32, .w32, dst, t_g));
            try patchLocalBCond(cb, br_ok, .vc, cb.currentOffset());
        },
        .fcvt_h2d_gpr => {
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const t_g = (try pickFreeTempGpr(ops, &.{src}));
            _ = try cb.emit(try encoder.fmovFromGpr(.s32, .w32, dst, src));
            _ = try cb.emit(try encoder.fcvtH2D(dst, dst));
            _ = try cb.emit(try encoder.fcmp(.d64, dst, dst));
            const br_ok = try cb.emit(try encoder.bCond(.vc, 0));
            try emitImm64(cb, .x64, t_g, 0x7ff8_0000_0000_0000);
            _ = try cb.emit(try encoder.fmovFromGpr(.d64, .x64, dst, t_g));
            try patchLocalBCond(cb, br_ok, .vc, cb.currentOffset());
        },
        .fcvt_s2h_gpr => {
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const t_f = (try pickFreeTempFp(ops, &.{src}));
            _ = try cb.emit(try encoder.fcmp(.s32, src, src));
            const br_nan = try cb.emit(try encoder.bCond(.vs, 0));
            _ = try cb.emit(try encoder.fcvtS2H(t_f, src));
            _ = try cb.emit(try encoder.fmovToGpr(.w32, .s32, dst, t_f));
            _ = try cb.emit(try encoder.uxth(dst, dst));
            const br_done = try cb.emit(try encoder.b(0));
            try patchLocalBCond(cb, br_nan, .vs, cb.currentOffset());
            try emitImm64(cb, .w32, dst, 0x7e00);
            try patchLocalB(cb, br_done, cb.currentOffset());
        },
        .fcvt_d2h_gpr => {
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const t_f = (try pickFreeTempFp(ops, &.{src}));
            _ = try cb.emit(try encoder.fcmp(.d64, src, src));
            const br_nan = try cb.emit(try encoder.bCond(.vs, 0));
            _ = try cb.emit(try encoder.fcvtD2H(t_f, src));
            _ = try cb.emit(try encoder.fmovToGpr(.w32, .s32, dst, t_f));
            _ = try cb.emit(try encoder.uxth(dst, dst));
            const br_done = try cb.emit(try encoder.b(0));
            try patchLocalBCond(cb, br_nan, .vs, cb.currentOffset());
            try emitImm64(cb, .w32, dst, 0x7e00);
            try patchLocalB(cb, br_done, cb.currentOffset());
        },
        .bf16_to_f32_gpr => {
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const t_g = (try pickFreeTempGpr(ops, &.{src}));
            const t_sh = (try pickFreeTempGpr(ops, &.{ src, t_g }));
            _ = try cb.emit(try encoder.uxth(t_g, src));
            _ = try cb.emit(try encoder.movz(.w32, t_sh, 16, 0));
            _ = try cb.emit(try encoder.lslv(.w32, t_g, t_g, t_sh));
            _ = try cb.emit(try encoder.fmovFromGpr(.s32, .w32, dst, t_g));
            _ = try cb.emit(try encoder.fcmp(.s32, dst, dst));
            const br_ok = try cb.emit(try encoder.bCond(.vc, 0));
            try emitImm64(cb, .w32, t_g, 0x7fc0_0000);
            _ = try cb.emit(try encoder.fmovFromGpr(.s32, .w32, dst, t_g));
            try patchLocalBCond(cb, br_ok, .vc, cb.currentOffset());
        },
        .f32_to_bf16_gpr => {
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const t_g = (try pickFreeTempGpr(ops, &.{dst}));
            const t_sh = (try pickFreeTempGpr(ops, &.{ dst, t_g }));
            _ = try cb.emit(try encoder.fcmp(.s32, src, src));
            const br_nan = try cb.emit(try encoder.bCond(.vs, 0));
            _ = try cb.emit(try encoder.fmovToGpr(.w32, .s32, dst, src));
            _ = try cb.emit(try encoder.movz(.w32, t_sh, 16, 0));
            _ = try cb.emit(try encoder.lsrv(.w32, t_g, dst, t_sh));
            _ = try cb.emit(try encoder.movz(.w32, t_sh, 1, 0));
            _ = try cb.emit(try encoder.andReg(.w32, t_g, t_g, t_sh));
            try emitImm64(cb, .w32, t_sh, 0x7fff);
            _ = try cb.emit(try encoder.addReg(.w32, t_g, t_g, t_sh));
            _ = try cb.emit(try encoder.addReg(.w32, dst, dst, t_g));
            _ = try cb.emit(try encoder.movz(.w32, t_sh, 16, 0));
            _ = try cb.emit(try encoder.lsrv(.w32, dst, dst, t_sh));
            const br_done = try cb.emit(try encoder.b(0));
            try patchLocalBCond(cb, br_nan, .vs, cb.currentOffset());
            try emitImm64(cb, .w32, dst, 0x7fc0);
            try patchLocalB(cb, br_done, cb.currentOffset());
        },
        .f64_to_bf16_gpr => try emitBf16FromF64Gpr(cb, ops[0].kind.reg.preg, ops[1].kind.reg.preg),
        .fmov_gpr_to_fp32 => _ = try cb.emit(try encoder.fmovFromGpr(.s32, .w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .fmov_gpr_to_fp64 => _ = try cb.emit(try encoder.fmovFromGpr(.d64, .x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .fmov_fp_to_gpr32 => _ = try cb.emit(try encoder.fmovToGpr(.w32, .s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .fmov_fp_to_gpr64 => _ = try cb.emit(try encoder.fmovToGpr(.x64, .d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),

        .addr_sym => {
            const dst = ops[0].kind.reg.preg;
            const sym_name = mod.symbols.resolve(ops[1].kind.symbol).?;
            const off_p = try cb.emit(try encoder.adrp(dst, 0));
            try fixups.append(cb.allocator, .{ .offset = off_p, .kind = .aarch64_page21, .symbol_name = sym_name });
            const off_o = try cb.emit(try encoder.addPageOff(dst, dst, 0));
            try fixups.append(cb.allocator, .{ .offset = off_o, .kind = .aarch64_pageoff12, .symbol_name = sym_name });
        },

        .frame_addr => {
            const slot = mfunc.frame_slots.items[ops[1].kind.frame_slot];
            const off_u32 = std.math.cast(u32, slot.offset) orelse return error.FrameOverflow;
            try emitAddSpOffset(cb, ops[0].kind.reg.preg, abi.PReg.sp, off_u32);
        },

        .ldr8 => _ = try cb.emit(try encoder.ldrUOff(.b8, ops[0].kind.reg.preg, ops[1].kind.reg.preg, 0)),
        .ldr16 => _ = try cb.emit(try encoder.ldrUOff(.h16, ops[0].kind.reg.preg, ops[1].kind.reg.preg, 0)),
        .ldr32 => _ = try cb.emit(try encoder.ldrUOff(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, 0)),
        .ldr64 => _ = try cb.emit(try encoder.ldrUOff(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, 0)),
        .ldrf32 => _ = try cb.emit(try encoder.ldrFpUOff(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, 0)),
        .ldrf64 => _ = try cb.emit(try encoder.ldrFpUOff(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, 0)),

        .str8 => _ = try cb.emit(try encoder.strUOff(.b8, ops[1].kind.reg.preg, ops[0].kind.reg.preg, 0)),
        .str16 => _ = try cb.emit(try encoder.strUOff(.h16, ops[1].kind.reg.preg, ops[0].kind.reg.preg, 0)),
        .str32 => _ = try cb.emit(try encoder.strUOff(.w32, ops[1].kind.reg.preg, ops[0].kind.reg.preg, 0)),
        .str64 => _ = try cb.emit(try encoder.strUOff(.x64, ops[1].kind.reg.preg, ops[0].kind.reg.preg, 0)),
        .strf32 => _ = try cb.emit(try encoder.strFpUOff(.s32, ops[1].kind.reg.preg, ops[0].kind.reg.preg, 0)),
        .strf64 => _ = try cb.emit(try encoder.strFpUOff(.d64, ops[1].kind.reg.preg, ops[0].kind.reg.preg, 0)),

        .load_in_stack => {
            const dst = ops[0].kind.reg.preg;
            const in_off = std.math.cast(u32, ops[1].kind.imm_u64) orelse return error.FrameOverflow;
            const byte_sz: ?u32 = if (ops.len > 2) @intCast(ops[2].kind.imm_u64) else null;
            const total_off = std.math.add(u32, layout.frame_size, in_off) catch return error.FrameOverflow;
            try emitStackLoad(cb, ops[0].constraint.any_in_class, dst, total_off, byte_sz);
        },

        .store_out_stack => {
            const src = ops[0].kind.reg.preg;
            const out_off = std.math.cast(u32, ops[1].kind.imm_u64) orelse return error.FrameOverflow;
            const byte_sz: ?u32 = if (ops.len > 2) @intCast(ops[2].kind.imm_u64) else null;
            try emitStackStore(cb, ops[0].constraint.any_in_class, src, out_off, byte_sz);
        },

        .memcpy_call, .memmove_call, .memset_call => unreachable,

        .ldr128 => _ = try cb.emit(try encoder.ldrQRegUOff(ops[0].kind.reg.preg, ops[1].kind.reg.preg, 0)),
        .str128 => _ = try cb.emit(try encoder.strQRegUOff(ops[1].kind.reg.preg, ops[0].kind.reg.preg, 0)),

        .vadd => _ = try cb.emit(try encoder.addVec(@fromBackingInt(@intCast(@as(u2, @intCast(ops[3].kind.imm_u64)))), ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .vsub => _ = try cb.emit(try encoder.subVec(@fromBackingInt(@intCast(@as(u2, @intCast(ops[3].kind.imm_u64)))), ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .vmul => {
            const sz: encoder.VecSize = @fromBackingInt(@intCast(@as(u2, @intCast(ops[3].kind.imm_u64))));
            const dst = ops[0].kind.reg.preg;
            const lhs = ops[1].kind.reg.preg;
            const rhs = ops[2].kind.reg.preg;
            if (sz != .d2) {
                _ = try cb.emit(try encoder.mulVec(sz, dst, lhs, rhs));
            } else {
                // NEON lacks 64-bit integer vector multiply (`mul.2d`); execute lane-by-lane in GPR scratch regs.
                const t_a = abi.gpr_scratch_regs[0];
                const t_b = abi.gpr_scratch_regs[1];
                const t_p = abi.gpr_scratch_regs[2];
                for ([_]u8{ 0, 1 }) |lane| {
                    _ = try cb.emit(try encoder.umovGprFromVec(.d2, t_a, lhs, lane));
                    _ = try cb.emit(try encoder.umovGprFromVec(.d2, t_b, rhs, lane));
                    _ = try cb.emit(try encoder.mul(.x64, t_p, t_a, t_b));
                    _ = try cb.emit(try encoder.insVecFromGpr(.d2, dst, lane, t_p));
                }
            }
        },
        .vneg => _ = try cb.emit(try encoder.negVec(@fromBackingInt(@intCast(@as(u2, @intCast(ops[2].kind.imm_u64)))), ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .vand => _ = try cb.emit(try encoder.andVec16B(ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .vorr => _ = try cb.emit(try encoder.orrVec16B(ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .veor => _ = try cb.emit(try encoder.eorVec16B(ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .vnot => _ = try cb.emit(try encoder.notVec16B(ops[0].kind.reg.preg, ops[1].kind.reg.preg)),

        .vfadd32 => _ = try cb.emit(try encoder.faddVec(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .vfadd64 => _ = try cb.emit(try encoder.faddVec(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .vfsub32 => _ = try cb.emit(try encoder.fsubVec(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .vfsub64 => _ = try cb.emit(try encoder.fsubVec(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .vfmul32 => _ = try cb.emit(try encoder.fmulVec(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .vfmul64 => _ = try cb.emit(try encoder.fmulVec(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .vfdiv32 => _ = try cb.emit(try encoder.fdivVec(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .vfdiv64 => _ = try cb.emit(try encoder.fdivVec(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .fcanon32, .fcanon64 => {
            // dst = isnan(src) ? canonical qNaN : src   (HIR §5.2; FPCR.DN is not assumed)
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const is64 = aop == .fcanon64;
            const fw: encoder.FpWidth = if (is64) .d64 else .s32;
            const tg = (try pickFreeTempGpr(ops, &.{}));
            const tf = (try pickFreeTempFp(ops, &.{ dst, src }));
            if (is64) {
                _ = try cb.emit(try encoder.movz(.x64, tg, 0x7ff8, 48));
                _ = try cb.emit(try encoder.fmovFromGpr(.d64, .x64, tf, tg));
            } else {
                _ = try cb.emit(try encoder.movz(.w32, tg, 0x7fc0, 16));
                _ = try cb.emit(try encoder.fmovFromGpr(.s32, .w32, tf, tg));
            }
            _ = try cb.emit(try encoder.fcmp(fw, src, src));
            _ = try cb.emit(try encoder.fcsel(fw, dst, tf, src, .vs));
        },
        .vfcanon32, .vfcanon64 => {
            // mask = (src == src) per lane; dst = mask ? src : splat(canonical qNaN)
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const is64 = aop == .vfcanon64;
            const tg = (try pickFreeTempGpr(ops, &.{}));
            const t_mask = (try pickFreeTempFp(ops, &.{ dst, src }));
            const t_canon = (try pickFreeTempFp(ops, &.{ dst, src, t_mask }));
            _ = try cb.emit(try encoder.fcmeqVec(if (is64) .d64 else .s32, t_mask, src, src));
            if (is64) {
                _ = try cb.emit(try encoder.movz(.x64, tg, 0x7ff8, 48));
                _ = try cb.emit(try encoder.dupVecGpr(.d2, t_canon, tg));
            } else {
                _ = try cb.emit(try encoder.movz(.w32, tg, 0x7fc0, 16));
                _ = try cb.emit(try encoder.dupVecGpr(.s4, t_canon, tg));
            }
            _ = try cb.emit(try encoder.bslVec16B(t_mask, src, t_canon));
            _ = try cb.emit(try encoder.movVec16B(dst, t_mask));
        },
        .vfsqrt32 => _ = try cb.emit(try encoder.fsqrtVec(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .vfsqrt64 => _ = try cb.emit(try encoder.fsqrtVec(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .vfneg32 => _ = try cb.emit(try encoder.fnegVec(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .vfneg64 => _ = try cb.emit(try encoder.fnegVec(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .vfabs32 => _ = try cb.emit(try encoder.fabsVec(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .vfabs64 => _ = try cb.emit(try encoder.fabsVec(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .vfmin32 => _ = try cb.emit(try encoder.fminVec(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .vfmin64 => _ = try cb.emit(try encoder.fminVec(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .vfmax32 => _ = try cb.emit(try encoder.fmaxVec(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .vfmax64 => _ = try cb.emit(try encoder.fmaxVec(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),

        .vfmla32, .vfmla64 => {
            const fw: encoder.FpWidth = if (aop == .vfmla64) .d64 else .s32;
            const dst = ops[0].kind.reg.preg;
            const a = ops[1].kind.reg.preg;
            const b = ops[2].kind.reg.preg;
            const c = ops[3].kind.reg.preg;
            if (!abi.PReg.eql(dst, a) and !abi.PReg.eql(dst, b)) {
                if (!abi.PReg.eql(dst, c)) _ = try cb.emit(try encoder.movVec16B(dst, c));
                _ = try cb.emit(try encoder.fmlaVec(fw, dst, a, b));
            } else {
                const t = (try pickFreeTempFp(ops, &.{ dst, a, b }));
                if (!abi.PReg.eql(t, c)) _ = try cb.emit(try encoder.movVec16B(t, c));
                _ = try cb.emit(try encoder.fmlaVec(fw, t, a, b));
                _ = try cb.emit(try encoder.movVec16B(dst, t));
            }
        },

        .vdup_gpr => {
            const sz: encoder.VecSize = @fromBackingInt(@intCast(@as(u2, @intCast(ops[2].kind.imm_u64))));
            _ = try cb.emit(try encoder.dupVecGpr(sz, ops[0].kind.reg.preg, ops[1].kind.reg.preg));
        },
        .vdup_fp => {
            const sz: encoder.VecSize = @fromBackingInt(@intCast(@as(u2, @intCast(ops[2].kind.imm_u64))));
            _ = try cb.emit(try encoder.dupVecElem(sz, ops[0].kind.reg.preg, ops[1].kind.reg.preg, 0));
        },
        .vins_gpr => {
            const dst = ops[0].kind.reg.preg;
            const src_v = ops[1].kind.reg.preg;
            const elem = ops[2].kind.reg.preg;
            const sz: encoder.VecSize = @fromBackingInt(@intCast(@as(u2, @intCast(ops[3].kind.imm_u64))));
            const lane: u8 = @intCast(ops[4].kind.imm_u64);
            if (!abi.PReg.eql(dst, src_v)) _ = try cb.emit(try encoder.movVec16B(dst, src_v));
            _ = try cb.emit(try encoder.insVecFromGpr(sz, dst, lane, elem));
        },
        .vins_fp => {
            const dst = ops[0].kind.reg.preg;
            const src_v = ops[1].kind.reg.preg;
            const elem = ops[2].kind.reg.preg;
            const sz: encoder.VecSize = @fromBackingInt(@intCast(@as(u2, @intCast(ops[3].kind.imm_u64))));
            const lane: u8 = @intCast(ops[4].kind.imm_u64);
            if (abi.PReg.eql(dst, elem) and !abi.PReg.eql(dst, src_v)) {
                const t = (try pickFreeTempFp(ops, &.{ dst, src_v }));
                _ = try cb.emit(try encoder.movVec16B(t, src_v));
                _ = try cb.emit(try encoder.insVecElemToElem(sz, t, lane, elem, 0));
                _ = try cb.emit(try encoder.movVec16B(dst, t));
            } else {
                if (!abi.PReg.eql(dst, src_v)) _ = try cb.emit(try encoder.movVec16B(dst, src_v));
                _ = try cb.emit(try encoder.insVecElemToElem(sz, dst, lane, elem, 0));
            }
        },
        .vextract_gpr => {
            const sz: encoder.VecSize = @fromBackingInt(@intCast(@as(u2, @intCast(ops[2].kind.imm_u64))));
            const lane: u8 = @intCast(ops[3].kind.imm_u64);
            _ = try cb.emit(try encoder.umovGprFromVec(sz, ops[0].kind.reg.preg, ops[1].kind.reg.preg, lane));
        },
        .vextract_fp => {
            const sz: encoder.VecSize = @fromBackingInt(@intCast(@as(u2, @intCast(ops[2].kind.imm_u64))));
            const lane: u8 = @intCast(ops[3].kind.imm_u64);
            _ = try cb.emit(try encoder.dupScalarFromVecElem(sz, ops[0].kind.reg.preg, ops[1].kind.reg.preg, lane));
        },

        .vextract_dyn_gpr, .vextract_dyn_fp => {
            const dst = ops[0].kind.reg.preg;
            const src_v = ops[1].kind.reg.preg;
            const idx = ops[2].kind.reg.preg;
            const idx_w: encoder.Width = if (ops[2].constraint.any_in_class == .gpr64) .x64 else .w32;
            const sz: encoder.VecSize = @fromBackingInt(@intCast(@as(u2, @intCast(ops[3].kind.imm_u64))));
            const lanes: u32 = @intCast(ops[4].kind.imm_u64);
            const t_off = if (aop == .vextract_dyn_gpr) (try pickFreeTempGpr(ops, &.{ dst, idx })) else (try pickFreeTempGpr(ops, &.{idx}));

            _ = try cb.emit(try encoder.cmpImm(idx_w, idx, lanes));
            const br_ok = try cb.emit(try encoder.bCond(.cc, 0));
            _ = try cb.emit(encoder.brk(1));
            try patchLocalBCond(cb, br_ok, .cc, cb.currentOffset());

            _ = try cb.emit(try encoder.subImm(.x64, abi.PReg.sp, abi.PReg.sp, 16, false));
            _ = try cb.emit(try encoder.strQRegUOff(src_v, abi.PReg.sp, 0));
            _ = try cb.emit(try encoder.movReg(idx_w, t_off, idx));
            var sh: u8 = 0;
            while (sh < @backingInt(sz)) : (sh += 1) {
                _ = try cb.emit(try encoder.addReg(.x64, t_off, t_off, t_off));
            }
            if (aop == .vextract_dyn_gpr) {
                const ms: encoder.MemSize = @fromBackingInt(@intCast(@backingInt(sz)));
                _ = try cb.emit(try encoder.ldrRegOff(ms, dst, abi.PReg.sp, t_off));
            } else {
                const fw: encoder.FpWidth = if (sz == .d2) .d64 else .s32;
                _ = try cb.emit(try encoder.ldrFpRegOff(fw, dst, abi.PReg.sp, t_off));
            }
            _ = try cb.emit(try encoder.addImm(.x64, abi.PReg.sp, abi.PReg.sp, 16, false));
        },

        .vins_dyn_gpr, .vins_dyn_fp => {
            const dst = ops[0].kind.reg.preg;
            const src_v = ops[1].kind.reg.preg;
            const elem = ops[2].kind.reg.preg;
            const idx = ops[3].kind.reg.preg;
            const idx_w: encoder.Width = if (ops[3].constraint.any_in_class == .gpr64) .x64 else .w32;
            const sz: encoder.VecSize = @fromBackingInt(@intCast(@as(u2, @intCast(ops[4].kind.imm_u64))));
            const lanes: u32 = @intCast(ops[5].kind.imm_u64);
            const t_off = if (aop == .vins_dyn_gpr) (try pickFreeTempGpr(ops, &.{ elem, idx })) else (try pickFreeTempGpr(ops, &.{idx}));

            _ = try cb.emit(try encoder.cmpImm(idx_w, idx, lanes));
            const br_ok = try cb.emit(try encoder.bCond(.cc, 0));
            _ = try cb.emit(encoder.brk(1));
            try patchLocalBCond(cb, br_ok, .cc, cb.currentOffset());

            _ = try cb.emit(try encoder.subImm(.x64, abi.PReg.sp, abi.PReg.sp, 16, false));
            _ = try cb.emit(try encoder.strQRegUOff(src_v, abi.PReg.sp, 0));
            _ = try cb.emit(try encoder.movReg(idx_w, t_off, idx));
            var sh: u8 = 0;
            while (sh < @backingInt(sz)) : (sh += 1) {
                _ = try cb.emit(try encoder.addReg(.x64, t_off, t_off, t_off));
            }
            if (aop == .vins_dyn_gpr) {
                const ms: encoder.MemSize = @fromBackingInt(@intCast(@backingInt(sz)));
                _ = try cb.emit(try encoder.strRegOff(ms, elem, abi.PReg.sp, t_off));
            } else {
                const fw: encoder.FpWidth = if (sz == .d2) .d64 else .s32;
                _ = try cb.emit(try encoder.strFpRegOff(fw, elem, abi.PReg.sp, t_off));
            }
            _ = try cb.emit(try encoder.ldrQRegUOff(dst, abi.PReg.sp, 0));
            _ = try cb.emit(try encoder.addImm(.x64, abi.PReg.sp, abi.PReg.sp, 16, false));
        },

        .vshuffle128 => {
            const dst = ops[0].kind.reg.preg;
            const va = ops[1].kind.reg.preg;
            const vb = ops[2].kind.reg.preg;
            const sz: encoder.VecSize = @fromBackingInt(@intCast(@as(u2, @intCast(ops[3].kind.imm_u64))));
            const pack_lo = ops[4].kind.imm_u64;
            const pack_hi = ops[5].kind.imm_u64;
            const n: u8 = switch (sz) {
                .b16 => 16,
                .h8 => 8,
                .s4 => 4,
                .d2 => 2,
            };
            const use_tmp = abi.PReg.eql(dst, va) or abi.PReg.eql(dst, vb);
            const target_r = if (use_tmp) (try pickFreeTempFp(ops, &.{ dst, va, vb })) else dst;
            var i: u8 = 0;
            while (i < n) : (i += 1) {
                const idx_val: u8 = if (i < 8)
                    @truncate(pack_lo >> @intCast(i * 8))
                else
                    @truncate(pack_hi >> @intCast((i - 8) * 8));
                const src_r = if (idx_val < n) va else vb;
                const src_lane: u8 = if (idx_val < n) idx_val else idx_val - n;
                _ = try cb.emit(try encoder.insVecElemToElem(sz, target_r, i, src_r, src_lane));
            }
            if (use_tmp) {
                _ = try cb.emit(try encoder.movVec16B(dst, target_r));
            }
        },

        .vcmp => {
            const dst = ops[0].kind.reg.preg;
            const a = ops[1].kind.reg.preg;
            const b = ops[2].kind.reg.preg;
            const imm = ops[3].kind.imm_u64;
            const kind: selector.VecCmp = @fromBackingInt(@as(u8, @truncate(imm)));
            const sz: encoder.VecSize = @fromBackingInt(@as(u2, @truncate(imm >> 8)));
            const fw: encoder.FpWidth = if (sz == .d2) .d64 else .s32;
            const t1 = (try pickFreeTempFp(ops, &.{ dst, a, b }));
            const t2 = (try pickFreeTempFp(ops, &.{ dst, a, b, t1 }));
            switch (kind) {
                .eq => _ = try cb.emit(try encoder.cmeqVec(sz, dst, a, b)),
                .ne => {
                    _ = try cb.emit(try encoder.cmeqVec(sz, t1, a, b));
                    _ = try cb.emit(try encoder.notVec16B(dst, t1));
                },
                .sgt => _ = try cb.emit(try encoder.cmgtVec(sz, dst, a, b)),
                .sge => _ = try cb.emit(try encoder.cmgeVec(sz, dst, a, b)),
                .slt => _ = try cb.emit(try encoder.cmgtVec(sz, dst, b, a)),
                .sle => _ = try cb.emit(try encoder.cmgeVec(sz, dst, b, a)),
                .ugt => _ = try cb.emit(try encoder.cmhiVec(sz, dst, a, b)),
                .uge => _ = try cb.emit(try encoder.cmhsVec(sz, dst, a, b)),
                .ult => _ = try cb.emit(try encoder.cmhiVec(sz, dst, b, a)),
                .ule => _ = try cb.emit(try encoder.cmhsVec(sz, dst, b, a)),
                .oeq => _ = try cb.emit(try encoder.fcmeqVec(fw, dst, a, b)),
                .ogt => _ = try cb.emit(try encoder.fcmgtVec(fw, dst, a, b)),
                .oge => _ = try cb.emit(try encoder.fcmgeVec(fw, dst, a, b)),
                .olt => _ = try cb.emit(try encoder.fcmgtVec(fw, dst, b, a)),
                .ole => _ = try cb.emit(try encoder.fcmgeVec(fw, dst, b, a)),
                // one = a<b | a>b; ord = a>=b | b>a (false only when a lane is NaN).
                .one, .ueq, .ord, .uno => {
                    if (kind == .one or kind == .ueq) {
                        _ = try cb.emit(try encoder.fcmgtVec(fw, t1, a, b));
                    } else {
                        _ = try cb.emit(try encoder.fcmgeVec(fw, t1, a, b));
                    }
                    _ = try cb.emit(try encoder.fcmgtVec(fw, t2, b, a));
                    if (kind == .one or kind == .ord) {
                        _ = try cb.emit(try encoder.orrVec16B(dst, t1, t2));
                    } else {
                        _ = try cb.emit(try encoder.orrVec16B(t1, t1, t2));
                        _ = try cb.emit(try encoder.notVec16B(dst, t1));
                    }
                },
                // Unordered predicates are the complements of the ordered opposites.
                .une, .ugt_u, .uge_u, .ult_u, .ule_u => {
                    switch (kind) {
                        .une => _ = try cb.emit(try encoder.fcmeqVec(fw, t1, a, b)),
                        .ugt_u => _ = try cb.emit(try encoder.fcmgeVec(fw, t1, b, a)), // !(a <= b)
                        .uge_u => _ = try cb.emit(try encoder.fcmgtVec(fw, t1, b, a)), // !(a < b)
                        .ult_u => _ = try cb.emit(try encoder.fcmgeVec(fw, t1, a, b)), // !(a >= b)
                        .ule_u => _ = try cb.emit(try encoder.fcmgtVec(fw, t1, a, b)), // !(a > b)
                        else => unreachable,
                    }
                    _ = try cb.emit(try encoder.notVec16B(dst, t1));
                },
            }
        },

        .vbsl => {
            const dst = ops[0].kind.reg.preg;
            const m = ops[1].kind.reg.preg;
            const a = ops[2].kind.reg.preg;
            const b = ops[3].kind.reg.preg;
            const t = (try pickFreeTempFp(ops, &.{ dst, m, a, b }));
            _ = try cb.emit(try encoder.movVec16B(t, m));
            _ = try cb.emit(try encoder.bslVec16B(t, a, b));
            _ = try cb.emit(try encoder.movVec16B(dst, t));
        },

        .vmask_any, .vmask_all => {
            // Mask lanes are all-ones or zero: any <=> the 128 bits are non-zero,
            // all <=> both 64-bit halves are all-ones.
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const t0 = (try pickFreeTempGpr(ops, &.{dst}));
            const t1 = (try pickFreeTempGpr(ops, &.{ dst, t0 }));
            _ = try cb.emit(try encoder.umovGprFromVec(.d2, t0, src, 0));
            _ = try cb.emit(try encoder.umovGprFromVec(.d2, t1, src, 1));
            if (aop == .vmask_any) {
                _ = try cb.emit(try encoder.orrReg(.x64, t0, t0, t1));
                _ = try cb.emit(try encoder.cmpImm(.x64, t0, 0));
                _ = try cb.emit(try encoder.cset(.w32, dst, .ne));
            } else {
                _ = try cb.emit(try encoder.andReg(.x64, t0, t0, t1));
                _ = try cb.emit(try encoder.mvn(.x64, t0, t0));
                _ = try cb.emit(try encoder.cmpImm(.x64, t0, 0));
                _ = try cb.emit(try encoder.cset(.w32, dst, .eq));
            }
        },

        .vreduce_int => {
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const imm = ops[2].kind.imm_u64;
            const kind: selector.VecIntReduce = @fromBackingInt(@as(u8, @truncate(imm)));
            const sz: encoder.VecSize = @fromBackingInt(@as(u2, @truncate(imm >> 8)));
            const w: encoder.Width = if (sz == .d2) .x64 else .w32;
            const lanes: u8 = switch (sz) {
                .b16 => 16,
                .h8 => 8,
                .s4 => 4,
                .d2 => 2,
            };
            const signed = kind == .min_s or kind == .max_s;
            const t = (try pickFreeTempGpr(ops, &.{dst}));
            var lane: u8 = 0;
            while (lane < lanes) : (lane += 1) {
                const r = if (lane == 0) dst else t;
                _ = try cb.emit(try encoder.umovGprFromVec(sz, r, src, lane));
                if (signed and sz == .b16) _ = try cb.emit(try encoder.sxtb(.w32, r, r));
                if (signed and sz == .h8) _ = try cb.emit(try encoder.sxth(.w32, r, r));
                if (lane == 0) continue;
                switch (kind) {
                    .and_ => _ = try cb.emit(try encoder.andReg(w, dst, dst, t)),
                    .or_ => _ = try cb.emit(try encoder.orrReg(w, dst, dst, t)),
                    .xor => _ = try cb.emit(try encoder.eorReg(w, dst, dst, t)),
                    .mul => _ = try cb.emit(try encoder.mul(w, dst, dst, t)),
                    .min_s, .min_u, .max_s, .max_u => {
                        _ = try cb.emit(try encoder.cmpReg(w, dst, t));
                        const keep: encoder.Cond = switch (kind) {
                            .min_s => .lt,
                            .min_u => .cc,
                            .max_s => .gt,
                            .max_u => .hi,
                            else => unreachable,
                        };
                        _ = try cb.emit(try encoder.csel(w, dst, dst, t, keep));
                    },
                }
            }
            // Narrow lanes leave a zero-extended canonical value.
            if (sz == .b16) _ = try cb.emit(try encoder.uxtb(dst, dst));
            if (sz == .h8) _ = try cb.emit(try encoder.uxth(dst, dst));
        },

        .vreduce_add => {
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const sz: encoder.VecSize = @fromBackingInt(@intCast(@as(u2, @intCast(ops[2].kind.imm_u64))));
            const t_fp = abi.fp_scratch_regs[0];
            if (sz == .d2) {
                _ = try cb.emit(try encoder.addpD2(t_fp, src));
                _ = try cb.emit(try encoder.fmovToGpr(.x64, .d64, dst, t_fp));
            } else {
                _ = try cb.emit(try encoder.addvVec(sz, t_fp, src));
                _ = try cb.emit(try encoder.umovGprFromVec(sz, dst, t_fp, 0));
            }
        },

        .vreduce_fstrict => {
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const is64_elem = (ops[2].kind.imm_u64 != 0);
            const kind = ops[3].kind.imm_u64;
            const sz: encoder.VecSize = if (is64_elem) .d2 else .s4;
            const fw: encoder.FpWidth = if (is64_elem) .d64 else .s32;
            const lanes: u8 = if (is64_elem) 2 else 4;
            const same = abi.PReg.eql(dst, src);
            const t_acc = if (same) (try pickFreeTempFp(ops, &.{src})) else dst;
            const t_lane = (try pickFreeTempFp(ops, &.{ src, t_acc }));

            _ = try cb.emit(try encoder.dupScalarFromVecElem(sz, t_acc, src, 0));
            var lane: u8 = 1;
            while (lane < lanes) : (lane += 1) {
                _ = try cb.emit(try encoder.dupScalarFromVecElem(sz, t_lane, src, lane));
                const word = switch (kind) {
                    0 => try encoder.fadd(fw, t_acc, t_acc, t_lane),
                    1 => try encoder.fmul(fw, t_acc, t_acc, t_lane),
                    2 => try encoder.fmin(fw, t_acc, t_acc, t_lane),
                    else => try encoder.fmax(fw, t_acc, t_acc, t_lane),
                };
                _ = try cb.emit(word);
            }
            if (same) {
                _ = try cb.emit(try encoder.fmovReg(fw, dst, t_acc));
            }
        },

        .vscvtf32 => _ = try cb.emit(try encoder.scvtfVec(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .vucvtf32 => _ = try cb.emit(try encoder.ucvtfVec(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .vscvtf64 => _ = try cb.emit(try encoder.scvtfVec(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .vucvtf64 => _ = try cb.emit(try encoder.ucvtfVec(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),

        .fence => {
            const ord: module_mod.AtomicOrder = @fromBackingInt(@intCast(ops[0].kind.imm_u64));
            const crm: u4 = if (ord == .acquire) 0x9 else 0xB;
            _ = try cb.emit(encoder.dmb(crm));
        },

        .atomic_load => {
            const dst = ops[0].kind.reg.preg;
            const ptr = ops[1].kind.reg.preg;
            const meta_imm = ops[2].kind.imm_u64;
            const sz_log2: u2 = @intCast(meta_imm & 0x3);
            const ord: module_mod.AtomicOrder = @fromBackingInt(@intCast((meta_imm >> 4) & 0xf));
            const ms: encoder.MemSize = @fromBackingInt(sz_log2);
            if (ord == .relaxed) {
                _ = try cb.emit(try encoder.ldrUOff(ms, dst, ptr, 0));
            } else {
                _ = try cb.emit(try encoder.ldar(ms, dst, ptr));
            }
        },

        .atomic_store => {
            const ptr = ops[0].kind.reg.preg;
            const val = ops[1].kind.reg.preg;
            const meta_imm = ops[2].kind.imm_u64;
            const sz_log2: u2 = @intCast(meta_imm & 0x3);
            const ord: module_mod.AtomicOrder = @fromBackingInt(@intCast((meta_imm >> 4) & 0xf));
            const ms: encoder.MemSize = @fromBackingInt(sz_log2);
            if (ord == .relaxed) {
                _ = try cb.emit(try encoder.strUOff(ms, val, ptr, 0));
            } else {
                _ = try cb.emit(try encoder.stlr(ms, val, ptr));
            }
        },

        .atomic_rmw => {
            const dst = ops[0].kind.reg.preg;
            const ptr = ops[1].kind.reg.preg;
            const val = ops[2].kind.reg.preg;
            const meta_imm = ops[3].kind.imm_u64;
            const rmw_kind: u4 = @intCast(meta_imm & 0xf);
            const sz_log2: u2 = @intCast((meta_imm >> 4) & 0x3);
            const ord: module_mod.AtomicOrder = @fromBackingInt(@intCast((meta_imm >> 8) & 0xf));
            const ms: encoder.MemSize = @fromBackingInt(sz_log2);
            const is64 = (sz_log2 == 3);
            const w: encoder.Width = if (is64) .x64 else .w32;
            const is_acq = (ord == .acquire or ord == .acq_rel or ord == .seq_cst);
            const is_rel = (ord == .release or ord == .acq_rel or ord == .seq_cst);

            // Preserve inputs and save x9..x13 outside the LL/SC window so register aliasing never clobbers loop invariants.
            const x9 = abi.PReg.gpr(9);
            const x10 = abi.PReg.gpr(10);
            const x11 = abi.PReg.gpr(11);
            const x12 = abi.PReg.gpr(12);
            const x13 = abi.PReg.gpr(13);
            const x14 = abi.PReg.gpr(14);
            const sp = abi.PReg.sp;
            const xzr = abi.PReg.xzr;

            _ = try cb.emit(try encoder.stpPre(ptr, val, sp, -16));
            _ = try cb.emit(try encoder.stpPre(x9, x10, sp, -16));
            _ = try cb.emit(try encoder.stpPre(x11, x12, sp, -16));
            _ = try cb.emit(try encoder.stpPre(x13, x14, sp, -16));
            _ = try cb.emit(try encoder.ldpOff(x9, x10, sp, 48)); // x9 = ptr, x10 = rhs

            const loop_off = cb.currentOffset();
            _ = try cb.emit(try encoder.ldxr(ms, is_acq, x11, x9)); // x11 = old (zero-extended for subword)
            switch (rmw_kind) {
                0 => _ = try cb.emit(try encoder.orrReg(w, x12, xzr, x10)), // xchg
                1 => _ = try cb.emit(try encoder.addReg(w, x12, x11, x10)), // add
                2 => _ = try cb.emit(try encoder.subReg(w, x12, x11, x10)), // sub
                3 => _ = try cb.emit(try encoder.andReg(w, x12, x11, x10)), // and
                4 => _ = try cb.emit(try encoder.orrReg(w, x12, x11, x10)), // or
                5 => _ = try cb.emit(try encoder.eorReg(w, x12, x11, x10)), // xor
                6, 8 => { // min.s / max.s
                    if (sz_log2 == 0) {
                        _ = try cb.emit(try encoder.sxtb(.w32, x13, x11));
                        _ = try cb.emit(try encoder.sxtb(.w32, x14, x10));
                    } else if (sz_log2 == 1) {
                        _ = try cb.emit(try encoder.sxth(.w32, x13, x11));
                        _ = try cb.emit(try encoder.sxth(.w32, x14, x10));
                    } else {
                        _ = try cb.emit(try encoder.orrReg(w, x13, xzr, x11));
                        _ = try cb.emit(try encoder.orrReg(w, x14, xzr, x10));
                    }
                    _ = try cb.emit(try encoder.subsReg(w, xzr, x13, x14));
                    const cond: encoder.Cond = if (rmw_kind == 6) .lt else .gt;
                    _ = try cb.emit(try encoder.csel(w, x12, x11, x10, cond));
                },
                else => { // min.u (7) / max.u (9)
                    _ = try cb.emit(try encoder.orrReg(w, x13, xzr, x11));
                    if (sz_log2 == 0) {
                        _ = try cb.emit(try encoder.uxtb(x14, x10));
                    } else if (sz_log2 == 1) {
                        _ = try cb.emit(try encoder.uxth(x14, x10));
                    } else {
                        _ = try cb.emit(try encoder.orrReg(w, x14, xzr, x10));
                    }
                    _ = try cb.emit(try encoder.subsReg(w, xzr, x13, x14));
                    const cond: encoder.Cond = if (rmw_kind == 7) .cc else .hi;
                    _ = try cb.emit(try encoder.csel(w, x12, x11, x10, cond));
                },
            }
            _ = try cb.emit(try encoder.stxr(ms, is_rel, x13, x12, x9));
            const back_delta: i32 = @intCast(@as(i64, loop_off) - @as(i64, cb.currentOffset()));
            _ = try cb.emit(try encoder.cbnz(.w32, x13, back_delta));

            _ = try cb.emit(try encoder.strUOff(.x64, x11, sp, 48));
            _ = try cb.emit(try encoder.ldpPost(x13, x14, sp, 16));
            _ = try cb.emit(try encoder.ldpPost(x11, x12, sp, 16));
            _ = try cb.emit(try encoder.ldpPost(x9, x10, sp, 16));
            _ = try cb.emit(try encoder.ldrUOff(.x64, dst, sp, 0));
            _ = try cb.emit(try encoder.addImm(.x64, sp, sp, 16, false));
        },

        .atomic_cmpxchg => {
            const dst_obs = ops[0].kind.reg.preg;
            const dst_ok = ops[1].kind.reg.preg;
            const ptr = ops[2].kind.reg.preg;
            const exp = ops[3].kind.reg.preg;
            const des = ops[4].kind.reg.preg;
            const meta_imm = ops[5].kind.imm_u64;
            const is_weak = (meta_imm & 0x1) != 0;
            const sz_log2: u2 = @intCast((meta_imm >> 1) & 0x3);
            const succ: module_mod.AtomicOrder = @fromBackingInt(@intCast((meta_imm >> 4) & 0xf));
            const fail: module_mod.AtomicOrder = @fromBackingInt(@intCast((meta_imm >> 8) & 0xf));
            const ms: encoder.MemSize = @fromBackingInt(sz_log2);
            const is64 = (sz_log2 == 3);
            const w: encoder.Width = if (is64) .x64 else .w32;
            const is_acq = (succ == .acquire or succ == .acq_rel or succ == .seq_cst or fail == .acquire or fail == .seq_cst);
            const is_rel = (succ == .release or succ == .acq_rel or succ == .seq_cst);

            const x9 = abi.PReg.gpr(9);
            const x10 = abi.PReg.gpr(10);
            const x11 = abi.PReg.gpr(11);
            const x12 = abi.PReg.gpr(12);
            const x13 = abi.PReg.gpr(13);
            const x14 = abi.PReg.gpr(14);
            const sp = abi.PReg.sp;
            const xzr = abi.PReg.xzr;

            // Stack layout at sp during loop: [x13,x14] @ +0, [x11,x12] @ +16, [x9,x10] @ +32, [des,xzr] @ +48, [ptr,exp] @ +64
            _ = try cb.emit(try encoder.stpPre(ptr, exp, sp, -16));
            _ = try cb.emit(try encoder.stpPre(des, xzr, sp, -16));
            _ = try cb.emit(try encoder.stpPre(x9, x10, sp, -16));
            _ = try cb.emit(try encoder.stpPre(x11, x12, sp, -16));
            _ = try cb.emit(try encoder.stpPre(x13, x14, sp, -16));
            _ = try cb.emit(try encoder.ldpOff(x9, x10, sp, 64)); // x9 = ptr, x10 = exp
            _ = try cb.emit(try encoder.ldrUOff(.x64, x11, sp, 48)); // x11 = des
            if (sz_log2 == 0) {
                _ = try cb.emit(try encoder.uxtb(x10, x10));
            } else if (sz_log2 == 1) {
                _ = try cb.emit(try encoder.uxth(x10, x10));
            }

            const loop_off = cb.currentOffset();
            _ = try cb.emit(try encoder.ldxr(ms, is_acq, x12, x9)); // x12 = obs
            _ = try cb.emit(try encoder.subsReg(w, xzr, x12, x10));
            const br_mismatch = try cb.emit(try encoder.bCond(.ne, 0));
            _ = try cb.emit(try encoder.stxr(ms, is_rel, x14, x11, x9));
            if (!is_weak) {
                const retry_delta: i32 = @intCast(@as(i64, loop_off) - @as(i64, cb.currentOffset()));
                _ = try cb.emit(try encoder.cbnz(.w32, x14, retry_delta));
                _ = try cb.emit(try encoder.movz(.w32, x13, 1, 0));
            } else {
                _ = try cb.emit(try encoder.subsReg(.w32, xzr, x14, xzr));
                _ = try cb.emit(try encoder.cset(.w32, x13, .eq));
            }
            const br_done = try cb.emit(try encoder.b(0));

            const mismatch_off = cb.currentOffset();
            try patchLocalBCond(cb, br_mismatch, .ne, mismatch_off);
            _ = try cb.emit(encoder.clrex());
            _ = try cb.emit(try encoder.movz(.w32, x13, 0, 0));

            const done_off = cb.currentOffset();
            try patchLocalB(cb, br_done, done_off);

            _ = try cb.emit(try encoder.stpOff(x12, x13, sp, 64));
            _ = try cb.emit(try encoder.ldpPost(x13, x14, sp, 16));
            _ = try cb.emit(try encoder.ldpPost(x11, x12, sp, 16));
            _ = try cb.emit(try encoder.ldpPost(x9, x10, sp, 16));
            _ = try cb.emit(try encoder.addImm(.x64, sp, sp, 16, false));
            if (abi.PReg.eql(dst_obs, dst_ok)) {
                _ = try cb.emit(try encoder.ldrUOff(.x64, dst_obs, sp, 0));
                _ = try cb.emit(try encoder.addImm(.x64, sp, sp, 16, false));
            } else {
                _ = try cb.emit(try encoder.ldpPost(dst_obs, dst_ok, sp, 16));
            }
        },
    }
}

/// Emits AArch64 machine code and symbolic fixups from allocated MIR and finalized `FrameLayout`.
pub fn emitFunction(
    allocator: std.mem.Allocator,
    mod: *const module_mod.Module,
    mfunc: *const mir.MFunction,
    layout: *const frame.FrameLayout,
) EmitError!EmittedFunction {
    var cb = encoder.CodeBuffer.init(allocator);
    errdefer cb.deinit();

    var sym_fixups: std.ArrayList(SymFixup) = .empty;
    errdefer sym_fixups.deinit(allocator);

    try frame.emitPrologue(&cb, layout);

    const block_offsets = try allocator.alloc(u32, mfunc.blocks.items.len);
    defer allocator.free(block_offsets);
    @memset(block_offsets, 0);

    for (mfunc.block_order.items, 0..) |bid, order_idx| {
        const b_idx = bid.toIndex().?;
        block_offsets[b_idx] = cb.currentOffset();

        const next_blk_id: ?mir.MBlockId = if (order_idx + 1 < mfunc.block_order.items.len)
            mfunc.block_order.items[order_idx + 1]
        else
            null;

        const insts = mfunc.blocks.items[b_idx].insts.items;
        for (insts) |inst_id| {
            const inst = mfunc.insts.items[inst_id.toIndex().?];
            const ops = mfunc.instOperands(inst_id);

            switch (inst.op) {
                .nop => _ = try cb.emit(encoder.nop_word),
                .copy => {
                    const dst = ops[0].kind.reg.preg;
                    const src = ops[1].kind.reg.preg;
                    if (!abi.PReg.eql(dst, src)) {
                        const rc = ops[0].constraint.any_in_class;
                        const word = switch (rc) {
                            .gpr32 => try encoder.movReg(.w32, dst, src),
                            .gpr64, .flags => try encoder.movReg(.x64, dst, src),
                            .fp32 => try encoder.fmovReg(.s32, dst, src),
                            .fp64 => try encoder.fmovReg(.d64, dst, src),
                            .vec128 => try encoder.movVec16B(dst, src),
                            .vec256 => return error.UnsupportedOpcode, // x86-64 only
                        };
                        _ = try cb.emit(word);
                    }
                },
                .const_int => {
                    const dst = ops[0].kind.reg.preg;
                    const rc = ops[0].constraint.any_in_class;
                    const w: encoder.Width = if (rc == .gpr64) .x64 else .w32;
                    try emitImm64(&cb, w, dst, @bitCast(ops[1].kind.imm_i64));
                },
                .const_fp => {
                    const dst = ops[0].kind.reg.preg;
                    const rc = ops[0].constraint.any_in_class;
                    const w: encoder.Width = if (rc == .fp64) .x64 else .w32;
                    const fw: encoder.FpWidth = if (rc == .fp64) .d64 else .s32;
                    try emitImm64(&cb, w, abi.PReg.ip0, ops[1].kind.imm_u64);
                    _ = try cb.emit(try encoder.fmovFromGpr(fw, w, dst, abi.PReg.ip0));
                },
                .spill_store => {
                    const slot = mfunc.frame_slots.items[ops[1].kind.frame_slot];
                    const off_u32 = std.math.cast(u32, slot.offset) orelse return error.FrameOverflow;
                    try emitStackStore(&cb, ops[0].constraint.any_in_class, ops[0].kind.reg.preg, off_u32, null);
                },
                .spill_reload => {
                    const slot = mfunc.frame_slots.items[ops[1].kind.frame_slot];
                    const off_u32 = std.math.cast(u32, slot.offset) orelse return error.FrameOverflow;
                    try emitStackLoad(&cb, ops[0].constraint.any_in_class, ops[0].kind.reg.preg, off_u32, null);
                },
                .jump => {
                    const target_blk = ops[0].kind.block;
                    const fallthrough = next_blk_id != null and mir.MBlockId.eql(target_blk, next_blk_id.?);
                    if (!fallthrough) {
                        const off = try cb.emit(try encoder.b(0));
                        try cb.branch_fixups.append(allocator, .{
                            .offset = off,
                            .kind = .b26,
                            .target_block = @intCast(target_blk.toIndex().?),
                        });
                    }
                },
                .branch_cond => {
                    const cond_r = ops[0].kind.reg.preg;
                    const then_blk = ops[1].kind.block;
                    const else_blk = ops[2].kind.block;

                    const off_cbnz = try cb.emit(try encoder.cbnz(.w32, cond_r, 0));
                    try cb.branch_fixups.append(allocator, .{
                        .offset = off_cbnz,
                        .kind = .cbnz19,
                        .width = .w32,
                        .reg = cond_r,
                        .target_block = @intCast(then_blk.toIndex().?),
                    });

                    const else_fallthrough = next_blk_id != null and mir.MBlockId.eql(else_blk, next_blk_id.?);
                    if (!else_fallthrough) {
                        const off_b = try cb.emit(try encoder.b(0));
                        try cb.branch_fixups.append(allocator, .{
                            .offset = off_b,
                            .kind = .b26,
                            .target_block = @intCast(else_blk.toIndex().?),
                        });
                    }
                },
                .call => {
                    if (inst.target_opcode != 0) {
                        const aop: selector.AArch64Op = @fromBackingInt(@intCast(inst.target_opcode));
                        const helper_name: []const u8 = switch (aop) {
                            .memcpy_call => "memcpy",
                            .memmove_call => "memmove",
                            .memset_call => "memset",
                            else => return error.UnsupportedOpcode,
                        };
                        const off = try cb.emit(try encoder.bl(0));
                        try sym_fixups.append(allocator, .{
                            .offset = off,
                            .kind = .aarch64_branch26,
                            .symbol_name = helper_name,
                        });
                    } else if (ops[0].kind == .reg) {
                        _ = try cb.emit(try encoder.blr(ops[0].kind.reg.preg));
                    } else if (ops[0].kind == .symbol) {
                        const sym_name = mod.symbols.resolve(ops[0].kind.symbol) orelse return error.InvalidOperand;
                        const off = try cb.emit(try encoder.bl(0));
                        try sym_fixups.append(allocator, .{
                            .offset = off,
                            .kind = .aarch64_branch26,
                            .symbol_name = sym_name,
                        });
                    } else {
                        return error.InvalidOperand;
                    }
                },
                .ret => {
                    try frame.emitEpilogue(&cb, layout);
                    _ = try cb.emit(try encoder.ret(abi.PReg.lr_reg));
                },
                .trap => {
                    _ = try cb.emit(encoder.brk(1));
                },
                .target_op => {
                    const aop: selector.AArch64Op = @fromBackingInt(@intCast(inst.target_opcode));
                    try emitTargetOp(&cb, mod, mfunc, layout, &sym_fixups, aop, ops);
                },
            }
        }
    }

    for (cb.branch_fixups.items) |fix| {
        try cb.patchBranch(fix, block_offsets[fix.target_block]);
    }

    const code = try cb.bytes.toOwnedSlice(allocator);
    cb.deinit();
    const fixups_owned = try sym_fixups.toOwnedSlice(allocator);
    return .{
        .allocator = allocator,
        .code = code,
        .fixups = fixups_owned,
    };
}
