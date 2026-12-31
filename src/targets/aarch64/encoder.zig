const std = @import("std");
const unwind = @import("../../codegen/unwind.zig");
const abi = @import("abi.zig");

pub const Width = enum(u1) {
    w32 = 0,
    x64 = 1,
};

pub const FpWidth = enum(u1) {
    s32 = 0,
    d64 = 1,
};

pub const VecSize = enum(u2) {
    b16 = 0,
    h8 = 1,
    s4 = 2,
    d2 = 3,
};

pub const MemSize = enum(u2) {
    b8 = 0,
    h16 = 1,
    w32 = 2,
    x64 = 3,
};

pub const Cond = enum(u4) {
    eq = 0x0,
    ne = 0x1,
    cs = 0x2,
    cc = 0x3,
    mi = 0x4,
    pl = 0x5,
    vs = 0x6,
    vc = 0x7,
    hi = 0x8,
    ls = 0x9,
    ge = 0xa,
    lt = 0xb,
    gt = 0xc,
    le = 0xd,
    al = 0xe,
    nv = 0xf,

    pub fn invert(self: Cond) Cond {
        return @fromBackingInt(@intCast(@backingInt(self) ^ 1));
    }

    /// Flags (N Z C V) for which the condition holds.
    pub fn flags(self: Cond) u4 {
        return switch (self) {
            .eq, .le => 0b0100,
            .cs, .hi => 0b0010,
            .mi, .lt => 0b1000,
            .vs => 0b0001,
            .ne, .cc, .pl, .vc, .ls, .ge, .gt, .al, .nv => 0,
        };
    }
};

pub const EncodeError = error{
    InvalidRegister,
    ImmediateOutOfRange,
    UnalignedOffset,
    BranchOutOfRange,
};

fn gprEnc(reg: abi.PReg, allow_sp: bool, allow_zr: bool) EncodeError!u5 {
    if (reg.bank != .gpr) return error.InvalidRegister;
    if (reg.index <= 30) return @intCast(reg.index);
    if (reg.index == abi.PReg.sp_index and allow_sp) return 31;
    if (reg.index == abi.PReg.xzr_index and allow_zr) return 31;
    return error.InvalidRegister;
}

fn fpEnc(reg: abi.PReg) EncodeError!u5 {
    if (reg.bank != .fp or reg.index > 31) return error.InvalidRegister;
    return @intCast(reg.index);
}

fn shiftCode(w: Width, shift: u6) EncodeError!u2 {
    if (shift == 0) return 0;
    if (shift == 16) return 1;
    if (w == .x64 and shift == 32) return 2;
    if (w == .x64 and shift == 48) return 3;
    return error.ImmediateOutOfRange;
}

// --- Moves / wide immediates ---

pub fn movz(w: Width, rd: abi.PReg, imm16: u16, shift: u6) EncodeError!u32 {
    const rd_e = try gprEnc(rd, false, true);
    const hw = try shiftCode(w, shift);
    return (@as(u32, @backingInt(w)) << 31) | (0b10100101 << 23) | (@as(u32, hw) << 21) | (@as(u32, imm16) << 5) | rd_e;
}

pub fn movn(w: Width, rd: abi.PReg, imm16: u16, shift: u6) EncodeError!u32 {
    const rd_e = try gprEnc(rd, false, true);
    const hw = try shiftCode(w, shift);
    return (@as(u32, @backingInt(w)) << 31) | (0b00100101 << 23) | (@as(u32, hw) << 21) | (@as(u32, imm16) << 5) | rd_e;
}

pub fn movk(w: Width, rd: abi.PReg, imm16: u16, shift: u6) EncodeError!u32 {
    const rd_e = try gprEnc(rd, false, true);
    const hw = try shiftCode(w, shift);
    return (@as(u32, @backingInt(w)) << 31) | (0b11100101 << 23) | (@as(u32, hw) << 21) | (@as(u32, imm16) << 5) | rd_e;
}

pub fn movReg(w: Width, rd: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return orrReg(w, rd, abi.PReg.xzr, rm);
}

pub fn movSp(rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return addImm(.x64, rd, rn, 0, false);
}

// --- Integer ALU (register & immediate) ---

fn encodeAddSubReg(sf: Width, op: u1, s: u1, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    const rd_e = try gprEnc(rd, false, true);
    const rn_e = try gprEnc(rn, false, true);
    const rm_e = try gprEnc(rm, false, true);
    return (@as(u32, @backingInt(sf)) << 31) |
        (@as(u32, op) << 30) |
        (@as(u32, s) << 29) |
        (0b01011 << 24) |
        (@as(u32, rm_e) << 16) |
        (@as(u32, rn_e) << 5) |
        rd_e;
}

pub fn addReg(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return encodeAddSubReg(w, 0, 0, rd, rn, rm);
}

pub fn addsReg(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return encodeAddSubReg(w, 0, 1, rd, rn, rm);
}

pub fn subReg(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return encodeAddSubReg(w, 1, 0, rd, rn, rm);
}

pub fn subsReg(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return encodeAddSubReg(w, 1, 1, rd, rn, rm);
}

/// `rn + rm + C` (`sub`: `rn - rm - !C`), setting the flags.
pub fn adcsReg(sub: bool, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    const base: u32 = if (sub) 0xFA000000 else 0xBA000000;
    return base | (@as(u32, try gprEnc(rm, false, true)) << 16) | (@as(u32, try gprEnc(rn, false, true)) << 5) | try gprEnc(rd, false, true);
}

pub fn cmpReg(w: Width, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return subsReg(w, abi.PReg.xzr, rn, rm);
}

pub fn negReg(w: Width, rd: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return subReg(w, rd, abi.PReg.xzr, rm);
}

pub fn adcReg(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    const rd_e = try gprEnc(rd, false, false);
    const rn_e = try gprEnc(rn, false, false);
    const rm_e = try gprEnc(rm, false, false);
    return (@as(u32, @backingInt(w)) << 31) |
        0x1a00_0000 |
        (@as(u32, rm_e) << 16) |
        (@as(u32, rn_e) << 5) |
        rd_e;
}

pub fn sbcReg(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    const rd_e = try gprEnc(rd, false, false);
    const rn_e = try gprEnc(rn, false, false);
    const rm_e = try gprEnc(rm, false, false);
    return (@as(u32, @backingInt(w)) << 31) |
        0x5a00_0000 |
        (@as(u32, rm_e) << 16) |
        (@as(u32, rn_e) << 5) |
        rd_e;
}

fn encodeAddSubImm(sf: Width, op: u1, s: u1, rd: abi.PReg, rn: abi.PReg, imm12: u32, shift12: bool) EncodeError!u32 {
    if (imm12 > 0xfff) return error.ImmediateOutOfRange;
    const rd_e = try gprEnc(rd, s == 0, s == 1);
    const rn_e = try gprEnc(rn, true, false);
    const sh: u32 = if (shift12) 1 else 0;
    return (@as(u32, @backingInt(sf)) << 31) |
        (@as(u32, op) << 30) |
        (@as(u32, s) << 29) |
        (0b100010 << 23) |
        (sh << 22) |
        (imm12 << 10) |
        (@as(u32, rn_e) << 5) |
        rd_e;
}

pub fn addImm(w: Width, rd: abi.PReg, rn: abi.PReg, imm12: u32, shift12: bool) EncodeError!u32 {
    return encodeAddSubImm(w, 0, 0, rd, rn, imm12, shift12);
}

pub fn subImm(w: Width, rd: abi.PReg, rn: abi.PReg, imm12: u32, shift12: bool) EncodeError!u32 {
    return encodeAddSubImm(w, 1, 0, rd, rn, imm12, shift12);
}

pub fn subsImm(w: Width, rd: abi.PReg, rn: abi.PReg, imm12: u32, shift12: bool) EncodeError!u32 {
    return encodeAddSubImm(w, 1, 1, rd, rn, imm12, shift12);
}

pub fn cmpImm(w: Width, rn: abi.PReg, imm12: u32) EncodeError!u32 {
    return subsImm(w, abi.PReg.xzr, rn, imm12, false);
}

pub fn addsImm(w: Width, rd: abi.PReg, rn: abi.PReg, imm12: u32, shift12: bool) EncodeError!u32 {
    return encodeAddSubImm(w, 0, 1, rd, rn, imm12, shift12);
}

/// `cmp rn, #imm12{, lsl #12}` (`subs xzr`).
pub fn cmpImmSh(w: Width, rn: abi.PReg, imm12: u32, shift12: bool) EncodeError!u32 {
    return subsImm(w, abi.PReg.xzr, rn, imm12, shift12);
}

/// `cmn rn, #imm12{, lsl #12}` (`adds xzr`): compares `rn` with `-imm`.
pub fn cmnImm(w: Width, rn: abi.PReg, imm12: u32, shift12: bool) EncodeError!u32 {
    return addsImm(w, abi.PReg.xzr, rn, imm12, shift12);
}

/// `add rd, rn, rm, lsl #amount` (shifted register; no SP operands).
pub fn addRegLsl(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg, amount: u6) EncodeError!u32 {
    if (w == .w32 and amount >= 32) return error.ImmediateOutOfRange;
    return (try encodeAddSubReg(w, 0, 0, rd, rn, rm)) | (@as(u32, amount) << 10);
}

pub fn madd(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg, ra: abi.PReg) EncodeError!u32 {
    const rd_e = try gprEnc(rd, false, true);
    const rn_e = try gprEnc(rn, false, true);
    const rm_e = try gprEnc(rm, false, true);
    const ra_e = try gprEnc(ra, false, true);
    return (@as(u32, @backingInt(w)) << 31) |
        (0b0011011000 << 21) |
        (@as(u32, rm_e) << 16) |
        (@as(u32, ra_e) << 10) |
        (@as(u32, rn_e) << 5) |
        rd_e;
}

pub fn msub(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg, ra: abi.PReg) EncodeError!u32 {
    const rd_e = try gprEnc(rd, false, true);
    const rn_e = try gprEnc(rn, false, true);
    const rm_e = try gprEnc(rm, false, true);
    const ra_e = try gprEnc(ra, false, true);
    return (@as(u32, @backingInt(w)) << 31) |
        (0b0011011000 << 21) |
        (@as(u32, rm_e) << 16) |
        (1 << 15) |
        (@as(u32, ra_e) << 10) |
        (@as(u32, rn_e) << 5) |
        rd_e;
}

pub fn mul(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return madd(w, rd, rn, rm, abi.PReg.xzr);
}

pub fn smulh(rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    const rd_e = try gprEnc(rd, false, true);
    const rn_e = try gprEnc(rn, false, true);
    const rm_e = try gprEnc(rm, false, true);
    return (1 << 31) |
        (0b0011011010 << 21) |
        (@as(u32, rm_e) << 16) |
        (0b11111 << 10) |
        (@as(u32, rn_e) << 5) |
        rd_e;
}

pub fn umulh(rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    const rd_e = try gprEnc(rd, false, true);
    const rn_e = try gprEnc(rn, false, true);
    const rm_e = try gprEnc(rm, false, true);
    return (1 << 31) |
        (0b0011011110 << 21) |
        (@as(u32, rm_e) << 16) |
        (0b11111 << 10) |
        (@as(u32, rn_e) << 5) |
        rd_e;
}

fn encodeData2Src(w: Width, opcode: u6, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    const rd_e = try gprEnc(rd, false, true);
    const rn_e = try gprEnc(rn, false, true);
    const rm_e = try gprEnc(rm, false, true);
    return (@as(u32, @backingInt(w)) << 31) |
        (0b0011010110 << 21) |
        (@as(u32, rm_e) << 16) |
        (@as(u32, opcode) << 10) |
        (@as(u32, rn_e) << 5) |
        rd_e;
}

pub fn udiv(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return encodeData2Src(w, 0b000010, rd, rn, rm);
}

pub fn sdiv(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return encodeData2Src(w, 0b000011, rd, rn, rm);
}

pub fn lslv(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return encodeData2Src(w, 0b001000, rd, rn, rm);
}

pub fn lsrv(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return encodeData2Src(w, 0b001001, rd, rn, rm);
}

pub fn asrv(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return encodeData2Src(w, 0b001010, rd, rn, rm);
}

pub fn rorv(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return encodeData2Src(w, 0b001011, rd, rn, rm);
}

fn encodeLogicReg(w: Width, opc: u2, n_bit: u1, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    const rd_e = try gprEnc(rd, false, true);
    const rn_e = try gprEnc(rn, false, true);
    const rm_e = try gprEnc(rm, false, true);
    return (@as(u32, @backingInt(w)) << 31) |
        (@as(u32, opc) << 29) |
        (0b01010 << 24) |
        (@as(u32, n_bit) << 21) |
        (@as(u32, rm_e) << 16) |
        (@as(u32, rn_e) << 5) |
        rd_e;
}

pub fn andReg(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return encodeLogicReg(w, 0b00, 0, rd, rn, rm);
}

pub fn orrReg(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return encodeLogicReg(w, 0b01, 0, rd, rn, rm);
}

pub fn eorReg(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return encodeLogicReg(w, 0b10, 0, rd, rn, rm);
}

pub fn mvn(w: Width, rd: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return encodeLogicReg(w, 0b01, 1, rd, abi.PReg.xzr, rm);
}

// --- M05P/A64Q: Logical bitmask immediates, shifted-register ALU, FP imm8 ---

pub const LogicalImm = struct { n: u1, immr: u6, imms: u6 };

pub fn encodeLogicalImm(w: Width, raw: u64) ?LogicalImm {
    const v: u64 = if (w == .w32) blk: {
        const v32 = raw & 0xffff_ffff;
        if (v32 == 0 or v32 == 0xffff_ffff) return null;
        break :blk v32 | (v32 << 32);
    } else blk: {
        if (raw == 0 or raw == 0xffff_ffff_ffff_ffff) return null;
        break :blk raw;
    };
    const max_size: u7 = if (w == .w32) 32 else 64;
    var size: u7 = 2;
    while (size <= max_size) : (size *= 2) {
        if (size == 64 or v == std.math.rotr(u64, v, @as(u6, @intCast(size)))) {
            const elem: u64 = if (size == 64) v else v & ((@as(u64, 1) << @intCast(size)) - 1);
            var r: u7 = 0;
            while (r < size) : (r += 1) {
                const rot_elem: u64 = if (size == 64)
                    std.math.rotr(u64, elem, @as(u6, @intCast(r)))
                else
                    ((elem >> @intCast(r)) | (elem << @intCast(size - r))) & ((@as(u64, 1) << @intCast(size)) - 1);
                if (rot_elem != 0 and (rot_elem & (rot_elem + 1)) == 0) {
                    const ones: u6 = @intCast(@popCount(rot_elem));
                    const size_tag: u6 = switch (size) {
                        64, 32 => 0,
                        16 => 0x20,
                        8 => 0x30,
                        4 => 0x38,
                        2 => 0x3c,
                        else => unreachable,
                    };
                    const immr: u6 = @intCast((size - r) % size);
                    return .{
                        .n = if (size == 64) 1 else 0,
                        .immr = immr,
                        .imms = size_tag | (ones - 1),
                    };
                }
            }
            return null;
        }
    }
    return null;
}

fn encodeLogicImm(w: Width, opc: u2, rd: abi.PReg, rn: abi.PReg, li: LogicalImm) EncodeError!u32 {
    const rd_e = try gprEnc(rd, true, false);
    const rn_e = try gprEnc(rn, false, true);
    return (@as(u32, @backingInt(w)) << 31) |
        (@as(u32, opc) << 29) |
        (0b100100 << 23) |
        (@as(u32, li.n) << 22) |
        (@as(u32, li.immr) << 16) |
        (@as(u32, li.imms) << 10) |
        (@as(u32, rn_e) << 5) |
        rd_e;
}

pub fn andImm(w: Width, rd: abi.PReg, rn: abi.PReg, li: LogicalImm) EncodeError!u32 {
    return encodeLogicImm(w, 0b00, rd, rn, li);
}
pub fn orrImm(w: Width, rd: abi.PReg, rn: abi.PReg, li: LogicalImm) EncodeError!u32 {
    return encodeLogicImm(w, 0b01, rd, rn, li);
}
pub fn eorImm(w: Width, rd: abi.PReg, rn: abi.PReg, li: LogicalImm) EncodeError!u32 {
    return encodeLogicImm(w, 0b10, rd, rn, li);
}

pub const AluShiftKind = enum(u2) { lsl = 0, lsr = 1, asr = 2 };

fn encodeAddSubRegShifted(sf: Width, op: u1, s: u1, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg, shift: AluShiftKind, amount: u6) EncodeError!u32 {
    const limit: u7 = if (sf == .x64) 64 else 32;
    if (amount >= limit) return error.ImmediateOutOfRange;
    const base = try encodeAddSubReg(sf, op, s, rd, rn, rm);
    return base | (@as(u32, @backingInt(shift)) << 22) | (@as(u32, amount) << 10);
}

fn encodeLogicRegShifted(w: Width, opc: u2, n_bit: u1, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg, shift: AluShiftKind, amount: u6) EncodeError!u32 {
    const limit: u7 = if (w == .x64) 64 else 32;
    if (amount >= limit) return error.ImmediateOutOfRange;
    const base = try encodeLogicReg(w, opc, n_bit, rd, rn, rm);
    return base | (@as(u32, @backingInt(shift)) << 22) | (@as(u32, amount) << 10);
}

pub fn addRegShifted(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg, shift: AluShiftKind, amount: u6) EncodeError!u32 {
    return encodeAddSubRegShifted(w, 0, 0, rd, rn, rm, shift, amount);
}
pub fn subRegShifted(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg, shift: AluShiftKind, amount: u6) EncodeError!u32 {
    return encodeAddSubRegShifted(w, 1, 0, rd, rn, rm, shift, amount);
}
pub fn andRegShifted(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg, shift: AluShiftKind, amount: u6) EncodeError!u32 {
    return encodeLogicRegShifted(w, 0b00, 0, rd, rn, rm, shift, amount);
}
pub fn orrRegShifted(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg, shift: AluShiftKind, amount: u6) EncodeError!u32 {
    return encodeLogicRegShifted(w, 0b01, 0, rd, rn, rm, shift, amount);
}
pub fn eorRegShifted(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg, shift: AluShiftKind, amount: u6) EncodeError!u32 {
    return encodeLogicRegShifted(w, 0b10, 0, rd, rn, rm, shift, amount);
}

pub fn encodeFpImm8(fw: FpWidth, bits: u64) ?u8 {
    return switch (fw) {
        .s32 => blk: {
            const b32: u32 = @truncate(bits);
            if ((b32 & 0x7ffff) != 0) return null;
            const exp: u32 = (b32 >> 23) & 0xff;
            if (exp < 124 or exp > 131) return null;
            const sign: u8 = @intCast((b32 >> 31) & 1);
            const b6: u8 = @intCast((~(exp >> 7)) & 1);
            const exp_lo: u8 = @intCast(exp & 3);
            const frac4: u8 = @intCast((b32 >> 19) & 0xf);
            break :blk (sign << 7) | (b6 << 6) | (exp_lo << 4) | frac4;
        },
        .d64 => blk: {
            if ((bits & 0x0_ffff_ffff_ffff) != 0) return null;
            const exp: u64 = (bits >> 52) & 0x7ff;
            if (exp < 1020 or exp > 1027) return null;
            const sign: u8 = @intCast((bits >> 63) & 1);
            const b6: u8 = @intCast((~(exp >> 10)) & 1);
            const exp_lo: u8 = @intCast(exp & 3);
            const frac4: u8 = @intCast((bits >> 48) & 0xf);
            break :blk (sign << 7) | (b6 << 6) | (exp_lo << 4) | frac4;
        },
    };
}

pub fn fmovImm(fw: FpWidth, vd: abi.PReg, imm8: u8) EncodeError!u32 {
    const vd_e = try fpEnc(vd);
    return (0b00011110 << 24) |
        (@as(u32, @backingInt(fw)) << 22) |
        (1 << 21) |
        (@as(u32, imm8) << 13) |
        (0b100 << 10) |
        vd_e;
}

fn encodeData1Src(w: Width, opcode: u6, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    const rd_e = try gprEnc(rd, false, true);
    const rn_e = try gprEnc(rn, false, true);
    return (@as(u32, @backingInt(w)) << 31) |
        (0b1011010110 << 21) |
        (@as(u32, opcode) << 10) |
        (@as(u32, rn_e) << 5) |
        rd_e;
}

pub fn rbit(w: Width, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return encodeData1Src(w, 0b000000, rd, rn);
}

pub fn rev(w: Width, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return encodeData1Src(w, if (w == .x64) 0b000011 else 0b000010, rd, rn);
}

pub fn clz(w: Width, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return encodeData1Src(w, 0b000100, rd, rn);
}

pub fn csel(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg, cond: Cond) EncodeError!u32 {
    const rd_e = try gprEnc(rd, false, true);
    const rn_e = try gprEnc(rn, false, true);
    const rm_e = try gprEnc(rm, false, true);
    return (@as(u32, @backingInt(w)) << 31) |
        (0b0011010100 << 21) |
        (@as(u32, rm_e) << 16) |
        (@as(u32, @backingInt(cond)) << 12) |
        (@as(u32, rn_e) << 5) |
        rd_e;
}

/// CSINV Rd, Rn, Rm, cond: `Rd = cond ? Rn : ~Rm`.
pub fn csinv(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg, cond: Cond) EncodeError!u32 {
    return (try csel(w, rd, rn, rm, cond)) | (1 << 30);
}

/// CSNEG Rd, Rn, Rm, cond: `Rd = cond ? Rn : -Rm`.
pub fn csneg(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg, cond: Cond) EncodeError!u32 {
    return (try csinc(w, rd, rn, rm, cond)) | (1 << 30);
}

pub fn csinc(w: Width, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg, cond: Cond) EncodeError!u32 {
    const rd_e = try gprEnc(rd, false, true);
    const rn_e = try gprEnc(rn, false, true);
    const rm_e = try gprEnc(rm, false, true);
    return (@as(u32, @backingInt(w)) << 31) |
        (0b0011010100 << 21) |
        (@as(u32, rm_e) << 16) |
        (@as(u32, @backingInt(cond)) << 12) |
        (1 << 10) |
        (@as(u32, rn_e) << 5) |
        rd_e;
}

pub fn cset(w: Width, rd: abi.PReg, cond: Cond) EncodeError!u32 {
    return csinc(w, rd, abi.PReg.xzr, abi.PReg.xzr, cond.invert());
}

/// `CCMP rn, rm, #nzcv, cond` (`negated`: `CCMN`): when `cond` holds the flags become those of
/// `rn - rm` (`rn + rm`), otherwise `nzcv`.
pub fn ccmpReg(w: Width, rn: abi.PReg, rm: abi.PReg, nzcv: u4, cond: Cond) EncodeError!u32 {
    return (@as(u32, @backingInt(w)) << 31) | 0x7a40_0000 | (@as(u32, try gprEnc(rm, false, true)) << 16) |
        (@as(u32, @backingInt(cond)) << 12) | (@as(u32, try gprEnc(rn, false, true)) << 5) | nzcv;
}

pub fn ccmpImm(w: Width, negated: bool, rn: abi.PReg, imm5: u5, nzcv: u4, cond: Cond) EncodeError!u32 {
    const base: u32 = if (negated) 0x3a40_0800 else 0x7a40_0800;
    return (@as(u32, @backingInt(w)) << 31) | base | (@as(u32, imm5) << 16) |
        (@as(u32, @backingInt(cond)) << 12) | (@as(u32, try gprEnc(rn, false, true)) << 5) | nzcv;
}

/// `FCCMP vn, vm, #nzcv, cond`.
pub fn fccmp(fw: FpWidth, vn: abi.PReg, vm: abi.PReg, nzcv: u4, cond: Cond) EncodeError!u32 {
    return 0x1e20_0400 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(vm)) << 16) |
        (@as(u32, @backingInt(cond)) << 12) | (@as(u32, try fpEnc(vn)) << 5) | nzcv;
}

fn encodeBitfield(sf: Width, opc: u2, n_bit: u1, rd: abi.PReg, rn: abi.PReg, immr: u6, imms: u6) EncodeError!u32 {
    const rd_e = try gprEnc(rd, false, true);
    const rn_e = try gprEnc(rn, false, true);
    return (@as(u32, @backingInt(sf)) << 31) |
        (@as(u32, opc) << 29) |
        (0b100110 << 23) |
        (@as(u32, n_bit) << 22) |
        (@as(u32, immr) << 16) |
        (@as(u32, imms) << 10) |
        (@as(u32, rn_e) << 5) |
        rd_e;
}

/// `LSL rd, rn, #amt` = `UBFM rd, rn, #(-amt mod width), #(width-1-amt)`.
pub fn lslImm(w: Width, rd: abi.PReg, rn: abi.PReg, amt: u6) EncodeError!u32 {
    const width: u7 = if (w == .x64) 64 else 32;
    if (amt >= width) return error.ImmediateOutOfRange;
    const immr: u6 = @intCast((width - amt) % width);
    const imms: u6 = @intCast(width - 1 - amt);
    return encodeBitfield(w, 0b10, @backingInt(w), rd, rn, immr, imms);
}

/// `LSR rd, rn, #amt` = `UBFM rd, rn, #amt, #(width-1)`.
pub fn lsrImm(w: Width, rd: abi.PReg, rn: abi.PReg, amt: u6) EncodeError!u32 {
    const width: u7 = if (w == .x64) 64 else 32;
    if (amt >= width) return error.ImmediateOutOfRange;
    return encodeBitfield(w, 0b10, @backingInt(w), rd, rn, amt, @intCast(width - 1));
}

/// `ASR rd, rn, #amt` = `SBFM rd, rn, #amt, #(width-1)`.
pub fn asrImm(w: Width, rd: abi.PReg, rn: abi.PReg, amt: u6) EncodeError!u32 {
    const width: u7 = if (w == .x64) 64 else 32;
    if (amt >= width) return error.ImmediateOutOfRange;
    return encodeBitfield(w, 0b00, @backingInt(w), rd, rn, amt, @intCast(width - 1));
}

/// `ROR rd, rn, #amt` = `EXTR rd, rn, rn, #amt`.
pub fn rorImm(w: Width, rd: abi.PReg, rn: abi.PReg, amt: u6) EncodeError!u32 {
    const width: u7 = if (w == .x64) 64 else 32;
    if (amt >= width) return error.ImmediateOutOfRange;
    const rn_e: u32 = try gprEnc(rn, false, true);
    const sf: u32 = @backingInt(w);
    return (sf << 31) | (0b00100111 << 23) | (sf << 22) | (rn_e << 16) | (@as(u32, amt) << 10) | (rn_e << 5) | try gprEnc(rd, false, true);
}

/// `UBFX rd, rn, #lsb, #width` = `UBFM rd, rn, #lsb, #(lsb+width-1)`.
pub fn ubfx(w: Width, rd: abi.PReg, rn: abi.PReg, lsb: u6, width: u7) EncodeError!u32 {
    const bits: u8 = if (w == .x64) 64 else 32;
    if (width == 0 or @as(u8, lsb) + width > bits) return error.ImmediateOutOfRange;
    return encodeBitfield(w, 0b10, @backingInt(w), rd, rn, lsb, @intCast(@as(u8, lsb) + width - 1));
}

/// `UBFIZ rd, rn, #amt, #32`: the low word of `rn`, zero-extended and shifted left.
pub fn uxtwLsl(rd: abi.PReg, rn: abi.PReg, amt: u6) EncodeError!u32 {
    if (amt == 0 or amt > 32) return error.ImmediateOutOfRange;
    return encodeBitfield(.x64, 0b10, 1, rd, rn, @intCast(64 - @as(u7, amt)), 31);
}

pub fn sxtb(w: Width, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return encodeBitfield(w, 0b00, @backingInt(w), rd, rn, 0, 7);
}

pub fn sxth(w: Width, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return encodeBitfield(w, 0b00, @backingInt(w), rd, rn, 0, 15);
}

pub fn sxtw(rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return encodeBitfield(.x64, 0b00, 1, rd, rn, 0, 31);
}

pub fn uxtb(rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return encodeBitfield(.w32, 0b10, 0, rd, rn, 0, 7);
}

pub fn uxth(rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return encodeBitfield(.w32, 0b10, 0, rd, rn, 0, 15);
}

// --- Scalar Floating Point (f32 / f64) ---

fn encodeFp2Src(fw: FpWidth, opcode: u4, vd: abi.PReg, vn: abi.PReg, vm: abi.PReg) EncodeError!u32 {
    const vd_e = try fpEnc(vd);
    const vn_e = try fpEnc(vn);
    const vm_e = try fpEnc(vm);
    return (0b00011110 << 24) |
        (@as(u32, @backingInt(fw)) << 22) |
        (1 << 21) |
        (@as(u32, vm_e) << 16) |
        (@as(u32, opcode) << 12) |
        (0b10 << 10) |
        (@as(u32, vn_e) << 5) |
        vd_e;
}

pub fn fmul(fw: FpWidth, vd: abi.PReg, vn: abi.PReg, vm: abi.PReg) EncodeError!u32 {
    return encodeFp2Src(fw, 0b0000, vd, vn, vm);
}
pub fn fdiv(fw: FpWidth, vd: abi.PReg, vn: abi.PReg, vm: abi.PReg) EncodeError!u32 {
    return encodeFp2Src(fw, 0b0001, vd, vn, vm);
}
pub fn fadd(fw: FpWidth, vd: abi.PReg, vn: abi.PReg, vm: abi.PReg) EncodeError!u32 {
    return encodeFp2Src(fw, 0b0010, vd, vn, vm);
}
pub fn fsub(fw: FpWidth, vd: abi.PReg, vn: abi.PReg, vm: abi.PReg) EncodeError!u32 {
    return encodeFp2Src(fw, 0b0011, vd, vn, vm);
}
pub fn fmax(fw: FpWidth, vd: abi.PReg, vn: abi.PReg, vm: abi.PReg) EncodeError!u32 {
    return encodeFp2Src(fw, 0b0100, vd, vn, vm);
}
pub fn fmin(fw: FpWidth, vd: abi.PReg, vn: abi.PReg, vm: abi.PReg) EncodeError!u32 {
    return encodeFp2Src(fw, 0b0101, vd, vn, vm);
}
pub fn fmaxnm(fw: FpWidth, vd: abi.PReg, vn: abi.PReg, vm: abi.PReg) EncodeError!u32 {
    return encodeFp2Src(fw, 0b0110, vd, vn, vm);
}
pub fn fminnm(fw: FpWidth, vd: abi.PReg, vn: abi.PReg, vm: abi.PReg) EncodeError!u32 {
    return encodeFp2Src(fw, 0b0111, vd, vn, vm);
}

fn encodeFp1Src(fw: FpWidth, opcode: u6, vd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    const vd_e = try fpEnc(vd);
    const vn_e = try fpEnc(vn);
    return (0b00011110 << 24) |
        (@as(u32, @backingInt(fw)) << 22) |
        (1 << 21) |
        (@as(u32, opcode) << 15) |
        (0b10000 << 10) |
        (@as(u32, vn_e) << 5) |
        vd_e;
}

pub fn fmovReg(fw: FpWidth, vd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    return encodeFp1Src(fw, 0b000000, vd, vn);
}
pub fn fabs(fw: FpWidth, vd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    return encodeFp1Src(fw, 0b000001, vd, vn);
}
pub fn fneg(fw: FpWidth, vd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    return encodeFp1Src(fw, 0b000010, vd, vn);
}
pub fn fsqrt(fw: FpWidth, vd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    return encodeFp1Src(fw, 0b000011, vd, vn);
}
pub fn fcvtS2D(vd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    return encodeFp1Src(.s32, 0b000101, vd, vn);
}
pub fn fcvtD2S(vd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    return encodeFp1Src(.d64, 0b000100, vd, vn);
}
pub fn fcvtS2H(vd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    return encodeFp1Src(.s32, 0b000111, vd, vn);
}
pub fn fcvtD2H(vd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    return encodeFp1Src(.d64, 0b000111, vd, vn);
}
pub fn fcvtH2S(vd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    const vd_e = try fpEnc(vd);
    const vn_e = try fpEnc(vn);
    return 0x1ee2_4000 | (@as(u32, vn_e) << 5) | vd_e;
}
pub fn fcvtH2D(vd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    const vd_e = try fpEnc(vd);
    const vn_e = try fpEnc(vn);
    return 0x1ee2_c000 | (@as(u32, vn_e) << 5) | vd_e;
}
pub fn frintn(fw: FpWidth, vd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    return encodeFp1Src(fw, 0b001000, vd, vn);
}
pub fn frintp(fw: FpWidth, vd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    return encodeFp1Src(fw, 0b001001, vd, vn);
}
pub fn frintm(fw: FpWidth, vd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    return encodeFp1Src(fw, 0b001010, vd, vn);
}
pub fn frintz(fw: FpWidth, vd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    return encodeFp1Src(fw, 0b001011, vd, vn);
}

pub fn fmadd(fw: FpWidth, vd: abi.PReg, vn: abi.PReg, vm: abi.PReg, va: abi.PReg) EncodeError!u32 {
    const vd_e = try fpEnc(vd);
    const vn_e = try fpEnc(vn);
    const vm_e = try fpEnc(vm);
    const va_e = try fpEnc(va);
    return (0b00011111 << 24) |
        (@as(u32, @backingInt(fw)) << 22) |
        (@as(u32, vm_e) << 16) |
        (@as(u32, va_e) << 10) |
        (@as(u32, vn_e) << 5) |
        vd_e;
}

pub fn fcmp(fw: FpWidth, vn: abi.PReg, vm: abi.PReg) EncodeError!u32 {
    const vn_e = try fpEnc(vn);
    const vm_e = try fpEnc(vm);
    return (0b00011110 << 24) |
        (@as(u32, @backingInt(fw)) << 22) |
        (1 << 21) |
        (@as(u32, vm_e) << 16) |
        (0b001000 << 10) |
        (@as(u32, vn_e) << 5);
}

pub fn fcsel(fw: FpWidth, vd: abi.PReg, vn: abi.PReg, vm: abi.PReg, cond: Cond) EncodeError!u32 {
    const vd_e = try fpEnc(vd);
    const vn_e = try fpEnc(vn);
    const vm_e = try fpEnc(vm);
    return (0b00011110 << 24) |
        (@as(u32, @backingInt(fw)) << 22) |
        (1 << 21) |
        (@as(u32, vm_e) << 16) |
        (@as(u32, @backingInt(cond)) << 12) |
        (0b11 << 10) |
        (@as(u32, vn_e) << 5) |
        vd_e;
}

fn encodeFpIntConv(sf: Width, fw: FpWidth, rmode: u2, opcode: u3, rd_or_vd: u5, rn_or_vn: u5) u32 {
    return (@as(u32, @backingInt(sf)) << 31) |
        (0b0011110 << 24) |
        (@as(u32, @backingInt(fw)) << 22) |
        (1 << 21) |
        (@as(u32, rmode) << 19) |
        (@as(u32, opcode) << 16) |
        (@as(u32, rn_or_vn) << 5) |
        rd_or_vd;
}

pub fn scvtf(fw: FpWidth, w: Width, vd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return encodeFpIntConv(w, fw, 0b00, 0b010, try fpEnc(vd), try gprEnc(rn, false, true));
}
pub fn ucvtf(fw: FpWidth, w: Width, vd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return encodeFpIntConv(w, fw, 0b00, 0b011, try fpEnc(vd), try gprEnc(rn, false, true));
}
pub fn fcvtzs(w: Width, fw: FpWidth, rd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    return encodeFpIntConv(w, fw, 0b11, 0b000, try gprEnc(rd, false, true), try fpEnc(vn));
}
pub fn fcvtzu(w: Width, fw: FpWidth, rd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    return encodeFpIntConv(w, fw, 0b11, 0b001, try gprEnc(rd, false, true), try fpEnc(vn));
}
pub fn fmovToGpr(w: Width, fw: FpWidth, rd: abi.PReg, vn: abi.PReg) EncodeError!u32 {
    return encodeFpIntConv(w, fw, 0b00, 0b110, try gprEnc(rd, false, true), try fpEnc(vn));
}
pub fn fmovFromGpr(fw: FpWidth, w: Width, vd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return encodeFpIntConv(w, fw, 0b00, 0b111, try fpEnc(vd), try gprEnc(rn, false, true));
}

// --- Load / Store / Pair ---

pub fn ldrUOff(size: MemSize, rt: abi.PReg, rn: abi.PReg, byte_offset: u32) EncodeError!u32 {
    const scale: u32 = @as(u32, 1) << @backingInt(size);
    if (byte_offset % scale != 0) return error.UnalignedOffset;
    const scaled = byte_offset / scale;
    if (scaled > 0xfff) return error.ImmediateOutOfRange;
    return (@as(u32, @backingInt(size)) << 30) |
        (0b11100101 << 22) |
        (scaled << 10) |
        (@as(u32, try gprEnc(rn, true, false)) << 5) |
        try gprEnc(rt, false, true);
}

pub fn ldrsUOff(size: MemSize, dst_w: Width, rt: abi.PReg, rn: abi.PReg, byte_offset: u32) EncodeError!u32 {
    if (size == .x64) return error.InvalidRegister;
    const scale: u32 = @as(u32, 1) << @backingInt(size);
    if (byte_offset % scale != 0) return error.UnalignedOffset;
    const scaled = byte_offset / scale;
    if (scaled > 0xfff) return error.ImmediateOutOfRange;
    const opc: u2 = if (dst_w == .x64) 0b10 else 0b11;
    return (@as(u32, @backingInt(size)) << 30) |
        (0b111001 << 24) |
        (@as(u32, opc) << 22) |
        (scaled << 10) |
        (@as(u32, try gprEnc(rn, true, false)) << 5) |
        try gprEnc(rt, false, true);
}

pub fn strUOff(size: MemSize, rt: abi.PReg, rn: abi.PReg, byte_offset: u32) EncodeError!u32 {
    const scale: u32 = @as(u32, 1) << @backingInt(size);
    if (byte_offset % scale != 0) return error.UnalignedOffset;
    const scaled = byte_offset / scale;
    if (scaled > 0xfff) return error.ImmediateOutOfRange;
    return (@as(u32, @backingInt(size)) << 30) |
        (0b11100100 << 22) |
        (scaled << 10) |
        (@as(u32, try gprEnc(rn, true, false)) << 5) |
        try gprEnc(rt, false, true);
}

pub fn ldrFpUOff(fw: FpWidth, vt: abi.PReg, rn: abi.PReg, byte_offset: u32) EncodeError!u32 {
    const scale: u32 = if (fw == .d64) 8 else 4;
    const size_bits: u2 = if (fw == .d64) 0b11 else 0b10;
    if (byte_offset % scale != 0) return error.UnalignedOffset;
    const scaled = byte_offset / scale;
    if (scaled > 0xfff) return error.ImmediateOutOfRange;
    return (@as(u32, size_bits) << 30) |
        (0b11110101 << 22) |
        (scaled << 10) |
        (@as(u32, try gprEnc(rn, true, false)) << 5) |
        try fpEnc(vt);
}

pub fn strFpUOff(fw: FpWidth, vt: abi.PReg, rn: abi.PReg, byte_offset: u32) EncodeError!u32 {
    const scale: u32 = if (fw == .d64) 8 else 4;
    const size_bits: u2 = if (fw == .d64) 0b11 else 0b10;
    if (byte_offset % scale != 0) return error.UnalignedOffset;
    const scaled = byte_offset / scale;
    if (scaled > 0xfff) return error.ImmediateOutOfRange;
    return (@as(u32, size_bits) << 30) |
        (0b11110100 << 22) |
        (scaled << 10) |
        (@as(u32, try gprEnc(rn, true, false)) << 5) |
        try fpEnc(vt);
}

pub fn ldur(size: MemSize, rt: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    if (byte_offset < -256 or byte_offset > 255) return error.ImmediateOutOfRange;
    const imm9: u32 = @as(u9, @bitCast(@as(i9, @intCast(byte_offset))));
    return (@as(u32, @backingInt(size)) << 30) |
        (0b111000010 << 21) |
        (imm9 << 12) |
        (@as(u32, try gprEnc(rn, true, false)) << 5) |
        try gprEnc(rt, false, true);
}

pub fn stur(size: MemSize, rt: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    if (byte_offset < -256 or byte_offset > 255) return error.ImmediateOutOfRange;
    const imm9: u32 = @as(u9, @bitCast(@as(i9, @intCast(byte_offset))));
    return (@as(u32, @backingInt(size)) << 30) |
        (0b111000000 << 21) |
        (imm9 << 12) |
        (@as(u32, try gprEnc(rn, true, false)) << 5) |
        try gprEnc(rt, false, true);
}

pub const PairFpWidth = enum { s32, d64, q128 };

fn encodePairGpr(width: Width, mode_bits: u2, l_bit: u1, rt1: abi.PReg, rt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    const scale: i32 = if (width == .x64) 8 else 4;
    const opc: u32 = if (width == .x64) 0b10 else 0b00;
    if (@rem(byte_offset, scale) != 0) return error.UnalignedOffset;
    const scaled = @divExact(byte_offset, scale);
    if (scaled < -64 or scaled > 63) return error.ImmediateOutOfRange;
    const imm7: u32 = @as(u7, @bitCast(@as(i7, @intCast(scaled))));
    const r1 = try gprEnc(rt1, false, true);
    const r2 = try gprEnc(rt2, false, true);
    const rb = try gprEnc(rn, true, false);
    if (l_bit == 1 and r1 == r2) return error.InvalidRegister;
    if (mode_bits != 0b10 and l_bit == 1 and rn.index != abi.PReg.sp_index and (r1 == rb or r2 == rb)) {
        return error.InvalidRegister;
    }
    return (opc << 30) |
        (0b10100 << 25) |
        (@as(u32, mode_bits) << 23) |
        (@as(u32, l_bit) << 22) |
        (imm7 << 15) |
        (@as(u32, r2) << 10) |
        (@as(u32, rb) << 5) |
        r1;
}

pub fn stpPre(rt1: abi.PReg, rt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairGpr(.x64, 0b11, 0, rt1, rt2, rn, byte_offset);
}
pub fn ldpPost(rt1: abi.PReg, rt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairGpr(.x64, 0b01, 1, rt1, rt2, rn, byte_offset);
}
pub fn stpOff(rt1: abi.PReg, rt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairGpr(.x64, 0b10, 0, rt1, rt2, rn, byte_offset);
}
pub fn ldpOff(rt1: abi.PReg, rt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairGpr(.x64, 0b10, 1, rt1, rt2, rn, byte_offset);
}
pub fn stpOffW(width: Width, rt1: abi.PReg, rt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairGpr(width, 0b10, 0, rt1, rt2, rn, byte_offset);
}
pub fn ldpOffW(width: Width, rt1: abi.PReg, rt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairGpr(width, 0b10, 1, rt1, rt2, rn, byte_offset);
}

fn encodePairFp(width: PairFpWidth, mode_bits: u2, l_bit: u1, vt1: abi.PReg, vt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    const scale: i32 = switch (width) {
        .s32 => 4,
        .d64 => 8,
        .q128 => 16,
    };
    const opc: u32 = switch (width) {
        .s32 => 0b00,
        .d64 => 0b01,
        .q128 => 0b10,
    };
    if (@rem(byte_offset, scale) != 0) return error.UnalignedOffset;
    const scaled = @divExact(byte_offset, scale);
    if (scaled < -64 or scaled > 63) return error.ImmediateOutOfRange;
    const imm7: u32 = @as(u7, @bitCast(@as(i7, @intCast(scaled))));
    const v1 = try fpEnc(vt1);
    const v2 = try fpEnc(vt2);
    const rb = try gprEnc(rn, true, false);
    if (l_bit == 1 and v1 == v2) return error.InvalidRegister;
    return (opc << 30) |
        (0b10110 << 25) |
        (@as(u32, mode_bits) << 23) |
        (@as(u32, l_bit) << 22) |
        (imm7 << 15) |
        (@as(u32, v2) << 10) |
        (@as(u32, rb) << 5) |
        v1;
}

pub fn stpFpOff(vt1: abi.PReg, vt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairFp(.d64, 0b10, 0, vt1, vt2, rn, byte_offset);
}
pub fn ldpFpOff(vt1: abi.PReg, vt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairFp(.d64, 0b10, 1, vt1, vt2, rn, byte_offset);
}
pub fn stpFpPre(vt1: abi.PReg, vt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairFp(.d64, 0b11, 0, vt1, vt2, rn, byte_offset);
}
pub fn ldpFpPost(vt1: abi.PReg, vt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairFp(.d64, 0b01, 1, vt1, vt2, rn, byte_offset);
}
pub fn stpFpWidthOff(width: PairFpWidth, vt1: abi.PReg, vt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairFp(width, 0b10, 0, vt1, vt2, rn, byte_offset);
}
pub fn ldpFpWidthOff(width: PairFpWidth, vt1: abi.PReg, vt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairFp(width, 0b10, 1, vt1, vt2, rn, byte_offset);
}

// --- PC-relative, Branches, System ---

pub fn adrp(rd: abi.PReg, page_imm: i32) EncodeError!u32 {
    if (page_imm < -(1 << 20) or page_imm >= (1 << 20)) return error.ImmediateOutOfRange;
    const imm21: u21 = @bitCast(@as(i21, @intCast(page_imm)));
    const immlo: u32 = imm21 & 0x3;
    const immhi: u32 = (imm21 >> 2) & 0x7ffff;
    return (1 << 31) | (immlo << 29) | (0b10000 << 24) | (immhi << 5) | try gprEnc(rd, false, true);
}

pub fn addPageOff(rd: abi.PReg, rn: abi.PReg, off12: u12) EncodeError!u32 {
    return addImm(.x64, rd, rn, off12, false);
}

pub fn b(byte_offset: i32) EncodeError!u32 {
    if (@rem(byte_offset, 4) != 0) return error.UnalignedOffset;
    const word_off = @divExact(byte_offset, 4);
    if (word_off < -(1 << 25) or word_off >= (1 << 25)) return error.BranchOutOfRange;
    const imm26: u26 = @bitCast(@as(i26, @intCast(word_off)));
    return (0b000101 << 26) | @as(u32, imm26);
}

pub fn bl(byte_offset: i32) EncodeError!u32 {
    if (@rem(byte_offset, 4) != 0) return error.UnalignedOffset;
    const word_off = @divExact(byte_offset, 4);
    if (word_off < -(1 << 25) or word_off >= (1 << 25)) return error.BranchOutOfRange;
    const imm26: u26 = @bitCast(@as(i26, @intCast(word_off)));
    return (0b100101 << 26) | @as(u32, imm26);
}

pub fn bCond(cond: Cond, byte_offset: i32) EncodeError!u32 {
    if (@rem(byte_offset, 4) != 0) return error.UnalignedOffset;
    const word_off = @divExact(byte_offset, 4);
    if (word_off < -(1 << 18) or word_off >= (1 << 18)) return error.BranchOutOfRange;
    const imm19: u19 = @bitCast(@as(i19, @intCast(word_off)));
    return (0b01010100 << 24) | (@as(u32, imm19) << 5) | @backingInt(cond);
}

pub fn cbz(w: Width, rt: abi.PReg, byte_offset: i32) EncodeError!u32 {
    if (@rem(byte_offset, 4) != 0) return error.UnalignedOffset;
    const word_off = @divExact(byte_offset, 4);
    if (word_off < -(1 << 18) or word_off >= (1 << 18)) return error.BranchOutOfRange;
    const imm19: u19 = @bitCast(@as(i19, @intCast(word_off)));
    return (@as(u32, @backingInt(w)) << 31) | (0b0110100 << 24) | (@as(u32, imm19) << 5) | try gprEnc(rt, false, true);
}

pub fn cbnz(w: Width, rt: abi.PReg, byte_offset: i32) EncodeError!u32 {
    if (@rem(byte_offset, 4) != 0) return error.UnalignedOffset;
    const word_off = @divExact(byte_offset, 4);
    if (word_off < -(1 << 18) or word_off >= (1 << 18)) return error.BranchOutOfRange;
    const imm19: u19 = @bitCast(@as(i19, @intCast(word_off)));
    return (@as(u32, @backingInt(w)) << 31) | (0b0110101 << 24) | (@as(u32, imm19) << 5) | try gprEnc(rt, false, true);
}

/// `tbz`/`tbnz rt, #bit, offset`: branch on one bit, 32 KiB either way.
pub fn tbz(nonzero: bool, rt: abi.PReg, bit: u6, byte_offset: i32) EncodeError!u32 {
    if (@rem(byte_offset, 4) != 0) return error.UnalignedOffset;
    const word_off = @divExact(byte_offset, 4);
    if (word_off < -(1 << 13) or word_off >= (1 << 13)) return error.BranchOutOfRange;
    const imm14: u14 = @bitCast(@as(i14, @intCast(word_off)));
    return (@as(u32, bit >> 5) << 31) | (0b011011 << 25) | (@as(u32, @intFromBool(nonzero)) << 24) | (@as(u32, bit & 31) << 19) | (@as(u32, imm14) << 5) | try gprEnc(rt, false, true);
}

/// `adr rd, #offset`.
pub fn adr(rd: abi.PReg, offset: i32) EncodeError!u32 {
    const o = std.math.cast(i21, offset) orelse return error.BranchOutOfRange;
    const u: u32 = @as(u21, @bitCast(o));
    return ((u & 3) << 29) | (0b10000 << 24) | ((u >> 2) << 5) | try gprEnc(rd, false, false);
}

/// `ldrsw rt, [rn, rm, lsl #2]`.
pub fn ldrswIndexed(rt: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0xb8a07800 | (@as(u32, try gprEnc(rm, false, false)) << 16) | (@as(u32, try gprEnc(rn, true, false)) << 5) | try gprEnc(rt, false, false);
}

pub fn br(rn: abi.PReg) EncodeError!u32 {
    return (0b1101011000011111000000 << 10) | (@as(u32, try gprEnc(rn, false, false)) << 5);
}

pub fn blr(rn: abi.PReg) EncodeError!u32 {
    return (0b1101011000111111000000 << 10) | (@as(u32, try gprEnc(rn, false, false)) << 5);
}

pub fn ret(rn: abi.PReg) EncodeError!u32 {
    return (0b1101011001011111000000 << 10) | (@as(u32, try gprEnc(rn, false, false)) << 5);
}

pub fn brk(imm16: u16) u32 {
    return (0b11010100001 << 21) | (@as(u32, imm16) << 5);
}

pub const nop_word: u32 = 0xd503_201f;

fn vecLaneCount(sz: VecSize) u8 {
    return switch (sz) {
        .b16 => 16,
        .h8 => 8,
        .s4 => 4,
        .d2 => 2,
    };
}

fn vecImm5(sz: VecSize, lane: u8) EncodeError!u5 {
    if (lane >= vecLaneCount(sz)) return error.ImmediateOutOfRange;
    return switch (sz) {
        .b16 => @intCast((lane << 1) | 0x01),
        .h8 => @intCast((lane << 2) | 0x02),
        .s4 => @intCast((lane << 3) | 0x04),
        .d2 => @intCast((lane << 4) | 0x08),
    };
}

fn vecImm4(sz: VecSize, lane: u8) EncodeError!u4 {
    if (lane >= vecLaneCount(sz)) return error.ImmediateOutOfRange;
    return switch (sz) {
        .b16 => @intCast(lane),
        .h8 => @intCast(lane << 1),
        .s4 => @intCast(lane << 2),
        .d2 => @intCast(lane << 3),
    };
}

pub fn ldrQRegUOff(rt: abi.PReg, rn: abi.PReg, byte_offset: u32) EncodeError!u32 {
    if ((byte_offset & 15) != 0) return error.UnalignedOffset;
    const imm12 = byte_offset >> 4;
    if (imm12 > 4095) return error.ImmediateOutOfRange;
    return 0x3dc0_0000 | (imm12 << 10) | (@as(u32, try gprEnc(rn, true, false)) << 5) | try fpEnc(rt);
}

pub fn strQRegUOff(rt: abi.PReg, rn: abi.PReg, byte_offset: u32) EncodeError!u32 {
    if ((byte_offset & 15) != 0) return error.UnalignedOffset;
    const imm12 = byte_offset >> 4;
    if (imm12 > 4095) return error.ImmediateOutOfRange;
    return 0x3d80_0000 | (imm12 << 10) | (@as(u32, try gprEnc(rn, true, false)) << 5) | try fpEnc(rt);
}

pub fn ldurQ(rt: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    if (byte_offset < -256 or byte_offset > 255) return error.ImmediateOutOfRange;
    const imm9: u9 = @bitCast(@as(i9, @intCast(byte_offset)));
    return 0x3cc0_0000 | (@as(u32, imm9) << 12) | (@as(u32, try gprEnc(rn, true, false)) << 5) | try fpEnc(rt);
}

pub fn sturQ(rt: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    if (byte_offset < -256 or byte_offset > 255) return error.ImmediateOutOfRange;
    const imm9: u9 = @bitCast(@as(i9, @intCast(byte_offset)));
    return 0x3c80_0000 | (@as(u32, imm9) << 12) | (@as(u32, try gprEnc(rn, true, false)) << 5) | try fpEnc(rt);
}

pub fn movVec16B(rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    const r = try fpEnc(rn);
    return orrVec16B(rd, abi.PReg.fp(r), abi.PReg.fp(r));
}

pub fn addVec(sz: VecSize, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x4e20_8400 | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn subVec(sz: VecSize, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x6e20_8400 | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// `sqadd`/`uqadd`/`sqsub`/`uqsub` (vector): lane-wise saturating add or subtract.
pub fn satAddSubVec(sz: VecSize, signed: bool, sub: bool, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    const base: u32 = 0x4e20_0c00 | (if (signed) @as(u32, 0) else 0x2000_0000) | (if (sub) @as(u32, 0x2000) else 0);
    return base | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// `saddlp`/`uaddlp`, or with `acc` `sadalp`/`uadalp`: sums of neighbouring `sz` elements.
pub fn addLongPair(sz: VecSize, signed: bool, acc: bool, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    if (sz == .d2) return error.InvalidRegister;
    const base: u32 = 0x4e20_2800 | (if (signed) @as(u32, 0) else 0x2000_0000) | (if (acc) @as(u32, 0x4000) else 0);
    return base | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// `smull`/`umull` (`high`: `smull2`/`umull2`): full products of the low or high `sz` elements.
pub fn mulLongVec(sz: VecSize, signed: bool, high: bool, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    if (sz == .d2) return error.InvalidRegister;
    const base: u32 = 0x0e20_c000 | (if (signed) @as(u32, 0) else 0x2000_0000) | (if (high) @as(u32, 0x4000_0000) else 0);
    return base | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn addpVec(sz: VecSize, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x4e20_bc00 | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// `sdot`/`udot vd.4s, vn.16b, vm.16b` (FEAT_DotProd).
pub fn dotVec(signed: bool, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x4e80_9400 | (if (signed) @as(u32, 0) else 0x2000_0000) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// `sshll`/`ushll` (`high`: `sshll2`/`ushll2`) by 0: lanes of `sz` to lanes twice as wide.
pub fn extendVec(sz: VecSize, signed: bool, high: bool, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    if (sz == .d2) return error.InvalidRegister;
    const base: u32 = 0x0f00_a400 | (if (signed) @as(u32, 0) else 0x2000_0000) | (if (high) @as(u32, 0x4000_0000) else 0);
    return base | (@as(u32, 8) << @backingInt(sz)) << 16 | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// `smlal`/`umlal` and the `2` forms.
pub fn mulAddLongVec(sz: VecSize, signed: bool, high: bool, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return (try mulLongVec(sz, signed, high, rd, rn, rm)) ^ 0x4000;
}

/// `mla` or `mls`.
pub fn mulAddVec(sz: VecSize, sub: bool, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    if (sz == .d2) return error.InvalidRegister;
    const base: u32 = if (sub) 0x6e20_9400 else 0x4e20_9400;
    return base | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub const VecNarrow = enum(u2) { trunc, signed, signed_to_unsigned };

/// Right shift by `shift` (0: none) and narrowing of lanes twice as wide as `sz`, saturated as `kind`
/// says: `shrn`, `sqshrn`, `sqshrun`, `xtn`, `sqxtn`, `sqxtun`; `high`: the `2` forms.
pub fn narrowVec(sz: VecSize, kind: VecNarrow, shift: u8, high: bool, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    const bits = @as(u32, 8) << @backingInt(sz);
    if (sz == .d2 or shift > bits) return error.InvalidRegister;
    const q: u32 = if (high) 0x4000_0000 else 0;
    const regs = (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
    if (shift == 0) return q | regs | (@as(u32, @backingInt(sz)) << 22) | switch (kind) {
        .trunc => @as(u32, 0x0e21_2800),
        .signed => 0x0e21_4800,
        .signed_to_unsigned => 0x2e21_2800,
    };
    return q | regs | ((2 * bits - shift) << 16) | switch (kind) {
        .trunc => @as(u32, 0x0f00_8400),
        .signed => 0x0f00_9400,
        .signed_to_unsigned => 0x2f00_8400,
    };
}

/// `uabd`: absolute differences of unsigned lanes.
pub fn absDiffVec(sz: VecSize, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    if (sz == .d2) return error.InvalidRegister;
    return 0x6e20_7400 | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn absVec(sz: VecSize, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x4e20_b800 | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn mulVec(sz: VecSize, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    if (sz == .d2) return error.InvalidRegister; // AArch64 NEON has no 64-bit vector MUL.
    return 0x4e20_9c00 | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn negVec(sz: VecSize, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x6e20_b800 | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn andVec16B(rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x4e20_1c00 | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn orrVec16B(rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x4ea0_1c00 | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn eorVec16B(rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x6e20_1c00 | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn notVec16B(rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x6e20_5800 | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn bslVec16B(rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x6e60_1c00 | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn bitVec16B(rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x6ea0_1c00 | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn bifVec16B(rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x6ee0_1c00 | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// SHL Vd.T, Vn.T, #amt (0 <= amt < esize), USHR/SSHR Vd.T, Vn.T, #amt (1 <= amt <= esize),
/// 128-bit arrangement (M05P/P4.4). immh:immb = esize + amt (SHL) or 2*esize - amt (shifts right).
pub const VecShiftKind = enum { shl, ushr, sshr };
pub fn vecShiftImm(kind: VecShiftKind, sz: VecSize, rd: abi.PReg, rn: abi.PReg, amt: u32) EncodeError!u32 {
    const esize: u32 = @as(u32, 8) << @intCast(@backingInt(sz));
    const immhb: u32 = switch (kind) {
        .shl => if (amt >= esize) return error.ImmediateOutOfRange else esize + amt,
        .ushr, .sshr => if (amt == 0 or amt > esize) return error.ImmediateOutOfRange else 2 * esize - amt,
    };
    const base: u32 = switch (kind) {
        .shl => 0x4f00_5400,
        .ushr => 0x6f00_0400,
        .sshr => 0x4f00_0400,
    };
    return base | (immhb << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// SSHL/USHL Vd.T, Vn.T, Vm.T: lanes shifted left by the signed low byte of the lanes of Vm.
pub fn vecShiftReg(signed: bool, sz: VecSize, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    const base: u32 = if (signed) 0x4e20_4400 else 0x6e20_4400;
    return base | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// SMIN/SMAX/UMIN/UMAX Vd.T, Vn.T, Vm.T (.16b/.8h/.4s; NEON has no 64-bit lane form).
pub fn minMaxVec(sz: VecSize, unsigned: bool, is_min: bool, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    if (sz == .d2) return error.InvalidRegister;
    return 0x4e20_6400 | (@as(u32, @intFromBool(unsigned)) << 29) | (@as(u32, @intFromBool(is_min)) << 11) | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// FCMEQ (register, vector, 128-bit): lanes equal -> all ones; NaN lanes compare unequal.
fn vecCmpInt(base: u32, sz: VecSize, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return base | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// CMEQ Vd.T, Vn.T, Vm.T (lanes all-ones where equal).
pub fn cmeqVec(sz: VecSize, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return vecCmpInt(0x6e20_8c00, sz, rd, rn, rm);
}

/// CMGT (signed >).
pub fn cmgtVec(sz: VecSize, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return vecCmpInt(0x4e20_3400, sz, rd, rn, rm);
}

/// CMGE (signed >=).
pub fn cmgeVec(sz: VecSize, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return vecCmpInt(0x4e20_3c00, sz, rd, rn, rm);
}

/// CMHI (unsigned >).
pub fn cmhiVec(sz: VecSize, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return vecCmpInt(0x6e20_3400, sz, rd, rn, rm);
}

/// CMHS (unsigned >=).
pub fn cmhsVec(sz: VecSize, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return vecCmpInt(0x6e20_3c00, sz, rd, rn, rm);
}

/// FCMGE Vd, Vn, Vm (.4s / .2d); false for unordered lanes.
pub fn fcmgeVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x6e20_e400 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// FCMGT Vd, Vn, Vm (.4s / .2d); false for unordered lanes.
pub fn fcmgtVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x6ea0_e400 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn fcmeqVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x4e20_e400 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn faddVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x4e20_d400 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn fsubVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x4ea0_d400 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn fmulVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x6e20_dc00 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn fdivVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x6e20_fc00 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn fsqrtVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x6ea1_f800 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// `fcvtl`/`fcvtl2 vd.2d, vn.2s/4s`: the low or high two f32 lanes as f64.
pub fn fcvtlVec(high: bool, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x0e61_7800 | (if (high) @as(u32, 0x4000_0000) else 0) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// `fcvtn vd.2s` (zeroes the high half) / `fcvtn2 vd.4s` (keeps the low half), `vn.2d`.
pub fn fcvtnVec(high: bool, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x0e61_6800 | (if (high) @as(u32, 0x4000_0000) else 0) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn fnegVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x6ea0_f800 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn fabsVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x4ea0_f800 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn fmlaVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x4e20_cc00 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn fminVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x4ea0_f400 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn fmaxVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0x4e20_f400 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn dupVecGpr(sz: VecSize, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    const imm5 = try vecImm5(sz, 0);
    return 0x4e00_0c00 | (@as(u32, imm5) << 16) | (@as(u32, try gprEnc(rn, false, true)) << 5) | try fpEnc(rd);
}

pub fn dupVecElem(sz: VecSize, rd: abi.PReg, rn: abi.PReg, src_lane: u8) EncodeError!u32 {
    const imm5 = try vecImm5(sz, src_lane);
    return 0x4e00_0400 | (@as(u32, imm5) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn dupScalarFromVecElem(sz: VecSize, rd: abi.PReg, rn: abi.PReg, src_lane: u8) EncodeError!u32 {
    const imm5 = try vecImm5(sz, src_lane);
    return 0x5e00_0400 | (@as(u32, imm5) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn insVecFromGpr(sz: VecSize, rd: abi.PReg, lane: u8, rn: abi.PReg) EncodeError!u32 {
    const imm5 = try vecImm5(sz, lane);
    return 0x4e00_1c00 | (@as(u32, imm5) << 16) | (@as(u32, try gprEnc(rn, false, true)) << 5) | try fpEnc(rd);
}

pub fn insVecElemToElem(sz: VecSize, rd: abi.PReg, dst_lane: u8, rn: abi.PReg, src_lane: u8) EncodeError!u32 {
    const imm5 = try vecImm5(sz, dst_lane);
    const imm4 = try vecImm4(sz, src_lane);
    return 0x6e00_0400 | (@as(u32, imm5) << 16) | (@as(u32, imm4) << 11) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub const VecPerm = enum(u32) { zip1 = 0x4e00_3800, zip2 = 0x4e00_7800, uzp1 = 0x4e00_1800, uzp2 = 0x4e00_5800, trn1 = 0x4e00_2800, trn2 = 0x4e00_6800 };
pub fn permVec(kind: VecPerm, sz: VecSize, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return @backingInt(kind) | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// EXT Vd.16B, Vn.16B, Vm.16B, #byte: bytes `byte ..` of Vn followed by the first ones of Vm.
pub fn extVec(rd: abi.PReg, rn: abi.PReg, rm: abi.PReg, byte: u4) EncodeError!u32 {
    return 0x6e00_0000 | (@as(u32, try fpEnc(rm)) << 16) | (@as(u32, byte) << 11) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// REV64 / REV32 / REV16: reverses the `sz` lanes inside each `group`-byte group.
pub fn revVec(group: u8, sz: VecSize, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    const base: u32 = switch (group) {
        8 => 0x4e20_0800,
        4 => 0x6e20_0800,
        else => 0x4e20_1800,
    };
    return base | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// `movi Vd.4s, #0x80, lsl #24`: the sign bit of every 32-bit lane.
pub fn moviSign32(rd: abi.PReg) EncodeError!u32 {
    return 0x4f04_6400 | @as(u32, try fpEnc(rd));
}

/// `movi`, `mvni` or `fmov` filling every 64-bit half of a vector with `bits`, without the number of
/// the register (bits 0 to 4); null when none of them can.
pub fn vecImm(bits: u64) ?u32 {
    const field = struct {
        fn f(v: u8) u32 {
            return @as(u32, v >> 5) << 16 | @as(u32, v & 31) << 5;
        }
    }.f;
    if (encodeFpImm8(.d64, bits)) |i| return 0x6f00_f400 | field(i);
    const w: u32 = @truncate(bits);
    if (bits >> 32 != w) return null;
    const low: u8 = @truncate(w);
    if (w == @as(u32, low) * 0x0101_0101) return 0x4f00_e400 | field(low);
    for (0..4) |k| {
        const sh: u5 = @intCast(8 * k);
        const in_place = @as(u32, 0xff) << sh;
        if (w & ~in_place == 0) return 0x4f00_0400 | @as(u32, @intCast(k)) << 13 | field(@truncate(w >> sh));
        if (~w & ~in_place == 0) return 0x6f00_0400 | @as(u32, @intCast(k)) << 13 | field(@truncate(~w >> sh));
    }
    const h: u16 = @truncate(w);
    if (w >> 16 == h) {
        if (h >> 8 == 0) return 0x4f00_8400 | field(@truncate(h));
        if (h & 0xff == 0) return 0x4f00_a400 | field(@truncate(h >> 8));
    }
    return if (encodeFpImm8(.s32, w)) |i| 0x4f00_f400 | field(i) else null;
}

/// `movi Vd.2d, #0`.
pub fn moviZero(rd: abi.PReg) EncodeError!u32 {
    return 0x6f00_e400 | @as(u32, try fpEnc(rd));
}

pub fn umovGprFromVec(sz: VecSize, rd: abi.PReg, rn: abi.PReg, lane: u8) EncodeError!u32 {
    const imm5 = try vecImm5(sz, lane);
    const q_bit: u32 = if (sz == .d2) 1 << 30 else 0;
    return 0x0e00_3c00 | q_bit | (@as(u32, imm5) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try gprEnc(rd, false, true);
}

pub fn addvVec(sz: VecSize, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    if (sz == .d2) return error.InvalidRegister;
    return 0x4e31_b800 | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// `sminv`/`uminv`/`smaxv`/`umaxv`: the smallest or largest lane, into the scalar register `rd`.
pub fn minMaxAcross(sz: VecSize, signed: bool, max: bool, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    if (sz == .d2) return error.InvalidRegister;
    const base: u32 = (if (signed) @as(u32, 0x4e30_a800) else 0x6e30_a800) | (if (max) 0 else @as(u32, 1) << 16);
    return base | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// CNT Vd.8B, Vn.8B (M05P/A64Q2).
pub fn cntVec8B(rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x0e20_5800 | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// ADDV Bd, Vn.8B (M05P/A64Q2).
pub fn addvVec8B(rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x0e31_b800 | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn addpD2(rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x5ef1_b800 | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn scvtfVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x4e21_d800 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

/// FCVTZS Vd.T, Vn.T: toward zero, clamped, NaN is 0.
pub fn fcvtzsVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x4ea1_b800 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn fcvtzuVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x6ea1_b800 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn ldrFpRegOff(fw: FpWidth, rt: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return (@as(u32, @backingInt(fw)) << 30) | 0xbc60_6800 | (@as(u32, try gprEnc(rm, false, false)) << 16) | (@as(u32, try gprEnc(rn, true, false)) << 5) | try fpEnc(rt);
}

pub fn strFpRegOff(fw: FpWidth, rt: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return (@as(u32, @backingInt(fw)) << 30) | 0xbc20_6800 | (@as(u32, try gprEnc(rm, false, false)) << 16) | (@as(u32, try gprEnc(rn, true, false)) << 5) | try fpEnc(rt);
}

pub fn ldrRegOff(ms: MemSize, rt: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return (@as(u32, @backingInt(ms)) << 30) | 0x3860_6800 | (@as(u32, try gprEnc(rm, false, false)) << 16) | (@as(u32, try gprEnc(rn, true, false)) << 5) | try gprEnc(rt, false, true);
}

pub fn strRegOff(ms: MemSize, rt: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return (@as(u32, @backingInt(ms)) << 30) | 0x3820_6800 | (@as(u32, try gprEnc(rm, false, false)) << 16) | (@as(u32, try gprEnc(rn, true, false)) << 5) | try gprEnc(rt, false, true);
}

/// Register-offset forms `[rn, rm{, lsl #log2(size)}]` (option UXTX/LSL); `scaled` sets S.
pub fn ldrRegOffS(ms: MemSize, rt: abi.PReg, rn: abi.PReg, rm: abi.PReg, scaled: bool) EncodeError!u32 {
    return (try ldrRegOff(ms, rt, rn, rm)) | (@as(u32, @intFromBool(scaled)) << 12);
}

pub fn strRegOffS(ms: MemSize, rt: abi.PReg, rn: abi.PReg, rm: abi.PReg, scaled: bool) EncodeError!u32 {
    return (try strRegOff(ms, rt, rn, rm)) | (@as(u32, @intFromBool(scaled)) << 12);
}

pub fn ldrFpRegOffS(fw: FpWidth, rt: abi.PReg, rn: abi.PReg, rm: abi.PReg, scaled: bool) EncodeError!u32 {
    return (try ldrFpRegOff(fw, rt, rn, rm)) | (@as(u32, @intFromBool(scaled)) << 12);
}

pub fn strFpRegOffS(fw: FpWidth, rt: abi.PReg, rn: abi.PReg, rm: abi.PReg, scaled: bool) EncodeError!u32 {
    return (try strFpRegOff(fw, rt, rn, rm)) | (@as(u32, @intFromBool(scaled)) << 12);
}

/// `ldr qt, [rn, rm{, lsl #4}]`.
pub fn ldrQRegOff(rt: abi.PReg, rn: abi.PReg, rm: abi.PReg, scaled: bool) EncodeError!u32 {
    return 0x3ce0_6800 | (@as(u32, @intFromBool(scaled)) << 12) | (@as(u32, try gprEnc(rm, false, false)) << 16) | (@as(u32, try gprEnc(rn, true, false)) << 5) | try fpEnc(rt);
}

/// `str qt, [rn, rm{, lsl #4}]`.
pub fn strQRegOff(rt: abi.PReg, rn: abi.PReg, rm: abi.PReg, scaled: bool) EncodeError!u32 {
    return 0x3ca0_6800 | (@as(u32, @intFromBool(scaled)) << 12) | (@as(u32, try gprEnc(rm, false, false)) << 16) | (@as(u32, try gprEnc(rn, true, false)) << 5) | try fpEnc(rt);
}

// --- M05P/P3.2 Pre/post-index GPR, FP and Q128 loads/stores ---

fn encodeLdStIndexedGpr(size: MemSize, is_load: bool, is_pre: bool, rt: abi.PReg, rn: abi.PReg, simm9: i32) EncodeError!u32 {
    if (simm9 < -256 or simm9 > 255) return error.ImmediateOutOfRange;
    const r_t = try gprEnc(rt, false, true);
    const r_n = try gprEnc(rn, true, false);
    if (rn.index != abi.PReg.sp_index and r_t == r_n) return error.InvalidRegister;
    const imm9: u32 = @as(u9, @bitCast(@as(i9, @intCast(simm9))));
    const opc: u32 = if (is_load) 0b01 else 0b00;
    const mode: u32 = if (is_pre) 0b11 else 0b01;
    return (@as(u32, @backingInt(size)) << 30) |
        (0b111000 << 24) |
        (opc << 22) |
        (imm9 << 12) |
        (mode << 10) |
        (@as(u32, r_n) << 5) |
        r_t;
}

pub fn ldrPost(size: MemSize, rt: abi.PReg, rn: abi.PReg, simm9: i32) EncodeError!u32 {
    return encodeLdStIndexedGpr(size, true, false, rt, rn, simm9);
}
pub fn ldrPre(size: MemSize, rt: abi.PReg, rn: abi.PReg, simm9: i32) EncodeError!u32 {
    return encodeLdStIndexedGpr(size, true, true, rt, rn, simm9);
}
pub fn strPost(size: MemSize, rt: abi.PReg, rn: abi.PReg, simm9: i32) EncodeError!u32 {
    return encodeLdStIndexedGpr(size, false, false, rt, rn, simm9);
}
pub fn strPre(size: MemSize, rt: abi.PReg, rn: abi.PReg, simm9: i32) EncodeError!u32 {
    return encodeLdStIndexedGpr(size, false, true, rt, rn, simm9);
}

fn encodeLdStIndexedFp(width: PairFpWidth, is_load: bool, is_pre: bool, vt: abi.PReg, rn: abi.PReg, simm9: i32) EncodeError!u32 {
    if (simm9 < -256 or simm9 > 255) return error.ImmediateOutOfRange;
    const v_t = try fpEnc(vt);
    const r_n = try gprEnc(rn, true, false);
    const imm9: u32 = @as(u9, @bitCast(@as(i9, @intCast(simm9))));
    const sz_bits: u32, const opc: u32 = switch (width) {
        .s32 => .{ 0b10, if (is_load) @as(u32, 0b01) else @as(u32, 0b00) },
        .d64 => .{ 0b11, if (is_load) @as(u32, 0b01) else @as(u32, 0b00) },
        .q128 => .{ 0b00, if (is_load) @as(u32, 0b11) else @as(u32, 0b10) },
    };
    const mode: u32 = if (is_pre) 0b11 else 0b01;
    return (sz_bits << 30) |
        (0b111100 << 24) |
        (opc << 22) |
        (imm9 << 12) |
        (mode << 10) |
        (@as(u32, r_n) << 5) |
        v_t;
}

pub fn ldrFpPost(fw: FpWidth, vt: abi.PReg, rn: abi.PReg, simm9: i32) EncodeError!u32 {
    return encodeLdStIndexedFp(if (fw == .d64) .d64 else .s32, true, false, vt, rn, simm9);
}
pub fn ldrFpPre(fw: FpWidth, vt: abi.PReg, rn: abi.PReg, simm9: i32) EncodeError!u32 {
    return encodeLdStIndexedFp(if (fw == .d64) .d64 else .s32, true, true, vt, rn, simm9);
}
pub fn strFpPost(fw: FpWidth, vt: abi.PReg, rn: abi.PReg, simm9: i32) EncodeError!u32 {
    return encodeLdStIndexedFp(if (fw == .d64) .d64 else .s32, false, false, vt, rn, simm9);
}
pub fn strFpPre(fw: FpWidth, vt: abi.PReg, rn: abi.PReg, simm9: i32) EncodeError!u32 {
    return encodeLdStIndexedFp(if (fw == .d64) .d64 else .s32, false, true, vt, rn, simm9);
}
pub fn ldrQPost(vt: abi.PReg, rn: abi.PReg, simm9: i32) EncodeError!u32 {
    return encodeLdStIndexedFp(.q128, true, false, vt, rn, simm9);
}
pub fn ldrQPre(vt: abi.PReg, rn: abi.PReg, simm9: i32) EncodeError!u32 {
    return encodeLdStIndexedFp(.q128, true, true, vt, rn, simm9);
}
pub fn strQPost(vt: abi.PReg, rn: abi.PReg, simm9: i32) EncodeError!u32 {
    return encodeLdStIndexedFp(.q128, false, false, vt, rn, simm9);
}
pub fn strQPre(vt: abi.PReg, rn: abi.PReg, simm9: i32) EncodeError!u32 {
    return encodeLdStIndexedFp(.q128, false, true, vt, rn, simm9);
}

pub fn ucvtfVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x6e21_d800 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

// --- Atomics & Barriers (ARMv8.0-A Baseline) ---

pub fn dmb(crm: u4) u32 {
    return 0xd503_30bf | (@as(u32, crm) << 8);
}

/// `mrs xt, tpidr_el0`: the thread pointer
pub fn mrsTpidr(rt: abi.PReg) u32 {
    return 0xd53b_d040 | @as(u32, rt.index);
}

/// `mrs xt, fpcr`
pub fn mrsFpcr(rt: abi.PReg) u32 {
    return 0xd53b_4400 | @as(u32, rt.index);
}

/// `msr fpcr, xt`
pub fn msrFpcr(rt: abi.PReg) u32 {
    return 0xd51b_4400 | @as(u32, rt.index);
}

pub fn clrex() u32 {
    return 0xd503_3f5f;
}

pub fn ldar(size: MemSize, rt: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return (@as(u32, @backingInt(size)) << 30) |
        0x08df_fc00 |
        (@as(u32, try gprEnc(rn, true, false)) << 5) |
        try gprEnc(rt, false, true);
}

pub fn stlr(size: MemSize, rt: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return (@as(u32, @backingInt(size)) << 30) |
        0x089f_fc00 |
        (@as(u32, try gprEnc(rn, true, false)) << 5) |
        try gprEnc(rt, false, true);
}

pub fn ldxr(size: MemSize, acquire: bool, rt: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return (@as(u32, @backingInt(size)) << 30) |
        0x085f_7c00 |
        (@as(u32, @intFromBool(acquire)) << 15) |
        (@as(u32, try gprEnc(rn, true, false)) << 5) |
        try gprEnc(rt, false, true);
}

pub fn stxr(size: MemSize, release: bool, rs: abi.PReg, rt: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return (@as(u32, @backingInt(size)) << 30) |
        0x0800_7c00 |
        (@as(u32, @intFromBool(release)) << 15) |
        (@as(u32, try gprEnc(rs, false, true)) << 16) |
        (@as(u32, try gprEnc(rn, true, false)) << 5) |
        try gprEnc(rt, false, true);
}

/// LSE (ARMv8.1) atomic memory operations: `Rt` = old value, memory = old op `Rs`.
pub const LseOp = enum(u4) { add = 0, clr = 1, eor = 2, set = 3, smax = 4, smin = 5, umax = 6, umin = 7, swp = 8 };
pub fn ldop(op: LseOp, size: MemSize, acquire: bool, release: bool, rs: abi.PReg, rt: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return (@as(u32, @backingInt(size)) << 30) |
        0x3820_0000 |
        (@as(u32, @intFromBool(acquire)) << 23) |
        (@as(u32, @intFromBool(release)) << 22) |
        (@as(u32, try gprEnc(rs, false, true)) << 16) |
        (@as(u32, @backingInt(op)) << 12) |
        (@as(u32, try gprEnc(rn, true, false)) << 5) |
        try gprEnc(rt, false, true);
}

/// CAS{A}{L}: compares memory with `Rs`, stores `Rt` when equal; `Rs` receives the old value.
pub fn cas(size: MemSize, acquire: bool, release: bool, rs: abi.PReg, rt: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return (@as(u32, @backingInt(size)) << 30) |
        0x08a0_7c00 |
        (@as(u32, @intFromBool(acquire)) << 22) |
        (@as(u32, @intFromBool(release)) << 15) |
        (@as(u32, try gprEnc(rs, false, true)) << 16) |
        (@as(u32, try gprEnc(rn, true, false)) << 5) |
        try gprEnc(rt, false, true);
}

/// `cmp Rn, Rm` where `Rm` is first extended from the low `size` bits (`cmp wn, wm, uxtb`).
pub fn cmpExt(size: MemSize, signed: bool, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    if (size == .w32 or size == .x64) return cmpReg(if (size == .x64) .x64 else .w32, rn, rm);
    const option: u32 = @as(u32, @backingInt(size)) | (if (signed) @as(u32, 4) else 0);
    return 0x6b20_001f | (@as(u32, try gprEnc(rm, false, false)) << 16) | (option << 13) | (@as(u32, try gprEnc(rn, false, false)) << 5);
}

pub const RelocKind = enum {
    branch26,
    page21,
    pageoff12,
};

pub const Reloc = struct {
    offset: u32,
    kind: RelocKind,
    symbol_name: []const u8,
};

/// `smull`/`umull xd, wn, wm`.
pub fn mulLong(signed: bool, rd: abi.PReg, rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    const base: u32 = if (signed) 0x9b20_7c00 else 0x9ba0_7c00;
    return base | (@as(u32, try gprEnc(rm, false, true)) << 16) | (@as(u32, try gprEnc(rn, false, true)) << 5) | try gprEnc(rd, false, true);
}

/// `cmp xn, wm, sxtw`.
pub fn cmpSxtw(rn: abi.PReg, rm: abi.PReg) EncodeError!u32 {
    return 0xeb20_c01f | (@as(u32, try gprEnc(rm, false, true)) << 16) | (@as(u32, try gprEnc(rn, false, false)) << 5);
}

/// `cmp xn, xm, <shift> #amount`.
pub fn cmpShifted(rn: abi.PReg, rm: abi.PReg, shift: AluShiftKind, amount: u6) EncodeError!u32 {
    return encodeAddSubRegShifted(.x64, 1, 1, abi.PReg.xzr, rn, rm, shift, amount);
}

/// `ldr rt, <pc + offset>` of 4 or 8 bytes, general-purpose or floating-point register.
pub fn ldrLiteral(rt: abi.PReg, wide: bool, offset: i32) EncodeError!u32 {
    if (@mod(offset, 4) != 0 or offset < -(1 << 20) or offset >= 1 << 20) return error.BranchOutOfRange;
    const base: u32 = if (rt.bank == .fp) (if (wide) 0x5c00_0000 else 0x1c00_0000) else (if (wide) 0x5800_0000 else 0x1800_0000);
    const imm19: u19 = @truncate(@as(u32, @bitCast(@divExact(offset, 4))));
    return base | @as(u32, imm19) << 5 | rt.index;
}

pub const BranchFixupKind = enum {
    b26,
    bcond19,
    cbz19,
    cbnz19,
    /// One bit of `reg`, number `bit`, is 0 or is 1.
    tbz14,
    tbnz14,
};

pub const BranchFixup = struct {
    offset: u32,
    kind: BranchFixupKind,
    target_block: u32,
    cond: Cond = .eq,
    width: Width = .x64,
    reg: abi.PReg = abi.PReg.gpr(0),
    bit: u6 = 0,
};

/// Deterministic AArch64 instruction byte buffer with checked branch patching and symbolic relocations.
pub const CodeBuffer = struct {
    allocator: std.mem.Allocator,
    bytes: std.ArrayList(u8) = .empty,
    relocs: std.ArrayList(Reloc) = .empty,
    branch_fixups: std.ArrayList(BranchFixup) = .empty,
    /// `MFunction.third_scratch_lent`: x15 may hold a live value and is no temporary.
    x15_lent: bool = false,
    /// Failed checks branch to one `brk` behind the function instead of around one of their own (`emit.trapIf`).
    shared_trap: bool = false,
    traps: std.ArrayList(BranchFixup) = .empty,
    /// P5.3, Oz: long constants are read from behind the function (`loadLiteral`).
    use_pool: bool = false,
    pool: std.ArrayList(u8) = .empty,
    pool_loads: std.ArrayList(struct { at: u32, entry: u32 }) = .empty,
    /// Records how the frame changes.
    unwind: ?*unwind.Table = null,

    pub fn init(allocator: std.mem.Allocator) CodeBuffer {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *CodeBuffer) void {
        self.bytes.deinit(self.allocator);
        self.relocs.deinit(self.allocator);
        self.branch_fixups.deinit(self.allocator);
        self.pool.deinit(self.allocator);
        self.pool_loads.deinit(self.allocator);
        self.traps.deinit(self.allocator);
    }

    /// The instruction before moved `sp` down by `by` bytes.
    pub fn movedSp(self: *CodeBuffer, by: i64) !void {
        if (self.unwind) |t| try t.grow(self.currentOffset(), by);
    }

    /// The instruction before moved `sp` up by `by` bytes; the registers have their old values again.
    pub fn leftFrame(self: *CodeBuffer, by: u32) !void {
        const t = self.unwind orelse return;
        var s = t.last();
        s.off -= by;
        s.saves = 0;
        try t.set(self.currentOffset(), s);
    }

    /// Loads `rt` with the constant `val`, of 4 or 8 bytes, from the pool; equal constants share one.
    pub fn loadLiteral(self: *CodeBuffer, rt: abi.PReg, val: u64, bytes: u32) !void {
        var buf: [8]u8 = undefined;
        std.mem.writeInt(u64, &buf, val, .little);
        var entry: u32 = 0;
        while (entry + bytes <= self.pool.items.len) : (entry += 4) {
            if (std.mem.eql(u8, self.pool.items[entry..][0..bytes], buf[0..bytes])) break;
        } else {
            entry = @intCast(self.pool.items.len);
            try self.pool.appendSlice(self.allocator, buf[0..bytes]);
        }
        const at = try self.emit(try ldrLiteral(rt, bytes == 8, 0));
        try self.pool_loads.append(self.allocator, .{ .at = at, .entry = entry });
    }

    /// Appends the constants to the function and completes their loads.
    pub fn placePool(self: *CodeBuffer) !void {
        const start = self.currentOffset();
        try self.bytes.appendSlice(self.allocator, self.pool.items);
        for (self.pool_loads.items) |l| {
            const word = std.mem.readInt(u32, self.bytes.items[l.at..][0..4], .little);
            const d = try ldrLiteral(abi.PReg.gpr(0), false, @intCast(start + l.entry - l.at));
            std.mem.writeInt(u32, self.bytes.items[l.at..][0..4], word | (d & 0x00ff_ffe0), .little);
        }
    }

    pub fn currentOffset(self: *const CodeBuffer) u32 {
        return @intCast(self.bytes.items.len);
    }

    pub fn emit(self: *CodeBuffer, word: u32) !u32 {
        const off = self.currentOffset();
        var le: [4]u8 = undefined;
        std.mem.writeInt(u32, &le, word, .little);
        try self.bytes.appendSlice(self.allocator, &le);
        return off;
    }

    pub fn emitReloc(self: *CodeBuffer, word: u32, kind: RelocKind, symbol_name: []const u8) !u32 {
        const off = try self.emit(word);
        try self.relocs.append(self.allocator, .{
            .offset = off,
            .kind = kind,
            .symbol_name = symbol_name,
        });
        return off;
    }

    pub fn patchBranch(self: *CodeBuffer, fixup: BranchFixup, target_offset: u32) EncodeError!void {
        const delta_i64: i64 = @as(i64, target_offset) - @as(i64, fixup.offset);
        const delta: i32 = std.math.cast(i32, delta_i64) orelse return error.BranchOutOfRange;
        const word = switch (fixup.kind) {
            .b26 => try b(delta),
            .bcond19 => try bCond(fixup.cond, delta),
            .cbz19 => try cbz(fixup.width, fixup.reg, delta),
            .cbnz19 => try cbnz(fixup.width, fixup.reg, delta),
            .tbz14, .tbnz14 => try tbz(fixup.kind == .tbnz14, fixup.reg, fixup.bit, delta),
        };
        std.mem.writeInt(u32, self.bytes.items[fixup.offset..][0..4], word, .little);
    }
};

test "aarch64 instruction encoding goldens verified against clang/objdump" {
    const x0 = abi.PReg.gpr(0);
    const x1 = abi.PReg.gpr(1);
    const x2 = abi.PReg.gpr(2);
    const x3 = abi.PReg.gpr(3);
    const w3 = abi.PReg.gpr(3);
    const w4 = abi.PReg.gpr(4);
    const w5 = abi.PReg.gpr(5);
    const d0 = abi.PReg.fp(0);
    const d1 = abi.PReg.fp(1);
    const d2 = abi.PReg.fp(2);
    const d3 = abi.PReg.fp(3);

    try std.testing.expectEqual(@as(u32, 0xd2824680), try movz(.x64, x0, 0x1234, 0));
    try std.testing.expectEqual(@as(u32, 0x100000a1), try adr(x1, 20));
    try std.testing.expectEqual(@as(u32, 0x580000a1), try ldrLiteral(x1, true, 20));
    try std.testing.expectEqual(@as(u32, 0x18fffff3), try ldrLiteral(abi.PReg.gpr(19), false, -4));
    try std.testing.expectEqual(@as(u32, 0x5c000043), try ldrLiteral(d3, true, 8));
    try std.testing.expectEqual(@as(u32, 0x1c7fffe2), try ldrLiteral(d2, false, (1 << 20) - 4));
    try std.testing.expectError(error.BranchOutOfRange, ldrLiteral(x1, true, 1 << 20));
    for ([_]struct { u64, u32 }{
        .{ 0x0000_00ab_0000_00ab, 0x4f05_0561 }, .{ 0xab00_0000_ab00_0000, 0x4f05_6561 },
        .{ 0xffff_54ff_ffff_54ff, 0x6f05_2561 }, .{ 0xab00_ab00_ab00_ab00, 0x4f05_a561 },
        .{ 0xabab_abab_abab_abab, 0x4f05_e561 }, .{ 0x3f80_0000_3f80_0000, 0x4f03_f601 },
        .{ 0x3ff0_0000_0000_0000, 0x6f03_f601 },
    }) |c| try std.testing.expectEqual(c[1], vecImm(c[0]).? | 1);
    try std.testing.expectEqual(null, vecImm(0x0000_00ab_0000_00ac));
    try std.testing.expectEqual(null, vecImm(0x0000_1234_0000_1234));
    try std.testing.expectEqual(@as(u32, 0x4eb0a841), try minMaxAcross(.s4, true, true, abi.PReg.fp(1), d2));
    try std.testing.expectEqual(@as(u32, 0x6e70a841), try minMaxAcross(.h8, false, true, abi.PReg.fp(1), d2));
    try std.testing.expectEqual(@as(u32, 0x4e31a841), try minMaxAcross(.b16, true, false, abi.PReg.fp(1), d2));
    try std.testing.expectEqual(@as(u32, 0x6eb1a841), try minMaxAcross(.s4, false, false, abi.PReg.fp(1), d2));
    try std.testing.expectEqual(@as(u32, 0x9b237c41), try mulLong(true, x1, x2, x3));
    try std.testing.expectEqual(@as(u32, 0x9ba37c41), try mulLong(false, x1, x2, x3));
    try std.testing.expectEqual(@as(u32, 0xeb23c05f), try cmpSxtw(x2, x3));
    try std.testing.expectEqual(@as(u32, 0xeb83fc5f), try cmpShifted(x2, x3, .asr, 63));
    try std.testing.expectEqual(@as(u32, 0xeb4383ff), try cmpShifted(abi.PReg.xzr, x3, .lsr, 32));
    try std.testing.expectEqual(@as(u32, 0x70fffff2), try adr(abi.PReg.gpr(18), -1));
    try std.testing.expectEqual(@as(u32, 0xb8a37841), try ldrswIndexed(x1, x2, x3));
    try std.testing.expectEqual(@as(u32, 0xd61f0040), try br(x2));
    try std.testing.expectEqual(@as(u32, 0xf2b579a0), try movk(.x64, x0, 0xabcd, 16));
    try std.testing.expectEqual(@as(u32, 0x92800001), try movn(.x64, x1, 0, 0));
    try std.testing.expectEqual(@as(u32, 0x8b020020), try addReg(.x64, x0, x1, x2));
    try std.testing.expectEqual(@as(u32, 0x4b050083), try subReg(.w32, w3, w4, w5));
    try std.testing.expectEqual(@as(u32, 0xab020020), try addsReg(.x64, x0, x1, x2));
    try std.testing.expectEqual(@as(u32, 0xeb020020), try subsReg(.x64, x0, x1, x2));
    try std.testing.expectEqual(@as(u32, 0x91004020), try addImm(.x64, x0, x1, 16, false));
    try std.testing.expectEqual(@as(u32, 0xd10083ff), try subImm(.x64, abi.PReg.sp, abi.PReg.sp, 32, false));
    try std.testing.expectEqual(@as(u32, 0x9b027c20), try mul(.x64, x0, x1, x2));
    try std.testing.expectEqual(@as(u32, 0x9b028c20), try msub(.x64, x0, x1, x2, x3));
    try std.testing.expectEqual(@as(u32, 0x9b427c20), try smulh(x0, x1, x2));
    try std.testing.expectEqual(@as(u32, 0x9bc27c20), try umulh(x0, x1, x2));
    try std.testing.expectEqual(@as(u32, 0x9ac20c20), try sdiv(.x64, x0, x1, x2));
    try std.testing.expectEqual(@as(u32, 0x1ac20820), try udiv(.w32, x0, x1, x2));
    try std.testing.expectEqual(@as(u32, 0x8a020020), try andReg(.x64, x0, x1, x2));
    try std.testing.expectEqual(@as(u32, 0xaa020020), try orrReg(.x64, x0, x1, x2));
    try std.testing.expectEqual(@as(u32, 0xca020020), try eorReg(.x64, x0, x1, x2));
    try std.testing.expectEqual(@as(u32, 0x9ac22020), try lslv(.x64, x0, x1, x2));
    try std.testing.expectEqual(@as(u32, 0x9ac22420), try lsrv(.x64, x0, x1, x2));
    try std.testing.expectEqual(@as(u32, 0x9ac22820), try asrv(.x64, x0, x1, x2));
    try std.testing.expectEqual(@as(u32, 0x9ac22c20), try rorv(.x64, x0, x1, x2));
    try std.testing.expectEqual(@as(u32, 0xdac01020), try clz(.x64, x0, x1));
    try std.testing.expectEqual(@as(u32, 0xdac00020), try rbit(.x64, x0, x1));
    try std.testing.expectEqual(@as(u32, 0xdac00c20), try rev(.x64, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x9a82b020), try csel(.x64, x0, x1, x2, .lt));
    try std.testing.expectEqual(@as(u32, 0x1a9f17e0), try cset(.w32, x0, .eq));
    try std.testing.expectEqual(@as(u32, 0x93401c20), try sxtb(.x64, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x93403c20), try sxth(.x64, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x93407c20), try sxtw(x0, x1));
    try std.testing.expectEqual(@as(u32, 0x53001c20), try uxtb(x0, x1));
    try std.testing.expectEqual(@as(u32, 0x53003c20), try uxth(x0, x1));

    try std.testing.expectEqual(@as(u32, 0x1e622820), try fadd(.d64, d0, d1, d2));
    try std.testing.expectEqual(@as(u32, 0x1e223820), try fsub(.s32, d0, d1, d2));
    try std.testing.expectEqual(@as(u32, 0x1e620820), try fmul(.d64, d0, d1, d2));
    try std.testing.expectEqual(@as(u32, 0x1e221820), try fdiv(.s32, d0, d1, d2));
    try std.testing.expectEqual(@as(u32, 0x1e61c020), try fsqrt(.d64, d0, d1));
    try std.testing.expectEqual(@as(u32, 0x1e614020), try fneg(.d64, d0, d1));
    try std.testing.expectEqual(@as(u32, 0x1e20c020), try fabs(.s32, d0, d1));
    try std.testing.expectEqual(@as(u32, 0x1f420c20), try fmadd(.d64, d0, d1, d2, d3));
    try std.testing.expectEqual(@as(u32, 0x1e612000), try fcmp(.d64, d0, d1));
    try std.testing.expectEqual(@as(u32, 0x1e620c20), try fcsel(.d64, d0, d1, d2, .eq));
    try std.testing.expectEqual(@as(u32, 0x1e22c020), try fcvtS2D(d0, d1));
    try std.testing.expectEqual(@as(u32, 0x1e624020), try fcvtD2S(d0, d1));
    try std.testing.expectEqual(@as(u32, 0x1ee24020), try fcvtH2S(d0, d1));
    try std.testing.expectEqual(@as(u32, 0x1e23c020), try fcvtS2H(d0, d1));
    try std.testing.expectEqual(@as(u32, 0x1ee2c020), try fcvtH2D(d0, d1));
    try std.testing.expectEqual(@as(u32, 0x1e63c020), try fcvtD2H(d0, d1));
    try std.testing.expectEqual(@as(u32, 0x9a020020), try adcReg(.x64, x0, x1, x2));
    try std.testing.expectEqual(@as(u32, 0xda020020), try sbcReg(.x64, x0, x1, x2));
    try std.testing.expectEqual(@as(u32, 0x9e620020), try scvtf(.d64, .x64, d0, x1));
    try std.testing.expectEqual(@as(u32, 0x1e230020), try ucvtf(.s32, .w32, d0, x1));
    try std.testing.expectEqual(@as(u32, 0x9e780020), try fcvtzs(.x64, .d64, x0, d1));
    try std.testing.expectEqual(@as(u32, 0x1e390020), try fcvtzu(.w32, .s32, x0, d1));
    try std.testing.expectEqual(@as(u32, 0x1e654020), try frintm(.d64, d0, d1));
    try std.testing.expectEqual(@as(u32, 0x1e64c020), try frintp(.d64, d0, d1));
    try std.testing.expectEqual(@as(u32, 0x1e65c020), try frintz(.d64, d0, d1));
    try std.testing.expectEqual(@as(u32, 0x1e644020), try frintn(.d64, d0, d1));
    try std.testing.expectEqual(@as(u32, 0x1e625820), try fmin(.d64, d0, d1, d2));
    try std.testing.expectEqual(@as(u32, 0x1e624820), try fmax(.d64, d0, d1, d2));
    try std.testing.expectEqual(@as(u32, 0x1e627820), try fminnm(.d64, d0, d1, d2));
    try std.testing.expectEqual(@as(u32, 0x1e626820), try fmaxnm(.d64, d0, d1, d2));
    try std.testing.expectEqual(@as(u32, 0x9e660020), try fmovToGpr(.x64, .d64, x0, d1));
    try std.testing.expectEqual(@as(u32, 0x9e670020), try fmovFromGpr(.d64, .x64, d0, x1));

    try std.testing.expectEqual(@as(u32, 0xf9400be0), try ldrUOff(.x64, x0, abi.PReg.sp, 16));
    try std.testing.expectEqual(@as(u32, 0xf9000be0), try strUOff(.x64, x0, abi.PReg.sp, 16));
    try std.testing.expectEqual(@as(u32, 0x39400c20), try ldrUOff(.b8, x0, x1, 3));
    try std.testing.expectEqual(@as(u32, 0x39800c20), try ldrsUOff(.b8, .x64, x0, x1, 3));
    try std.testing.expectEqual(@as(u32, 0xfd400fe0), try ldrFpUOff(.d64, d0, abi.PReg.sp, 24));
    try std.testing.expectEqual(@as(u32, 0xbd000fe0), try strFpUOff(.s32, d0, abi.PReg.sp, 12));
    try std.testing.expectEqual(@as(u32, 0xa9bf7bfd), try stpPre(abi.PReg.fp_reg, abi.PReg.lr_reg, abi.PReg.sp, -16));
    try std.testing.expectEqual(@as(u32, 0xa8c17bfd), try ldpPost(abi.PReg.fp_reg, abi.PReg.lr_reg, abi.PReg.sp, 16));
    try std.testing.expectEqual(@as(u32, 0x6d0127e8), try stpFpOff(abi.PReg.fp(8), abi.PReg.fp(9), abi.PReg.sp, 16));
    try std.testing.expectEqual(@as(u32, 0x6d4127e8), try ldpFpOff(abi.PReg.fp(8), abi.PReg.fp(9), abi.PReg.sp, 16));
    try std.testing.expectEqual(@as(u32, 0xf85f83a0), try ldur(.x64, x0, abi.PReg.fp_reg, -8));
    try std.testing.expectEqual(@as(u32, 0xf81f83a0), try stur(.x64, x0, abi.PReg.fp_reg, -8));

    try std.testing.expectEqual(@as(u32, 0x90000000), try adrp(x0, 0));
    try std.testing.expectEqual(@as(u32, 0x91000000), try addPageOff(x0, x0, 0));
    try std.testing.expectEqual(@as(u32, 0x1400000a), try b(0x28));
    try std.testing.expectEqual(@as(u32, 0x94000000), try bl(0));
    try std.testing.expectEqual(@as(u32, 0x54000100), try bCond(.eq, 0x20));
    try std.testing.expectEqual(@as(u32, 0xb40000e0), try cbz(.x64, x0, 0x1c));
    try std.testing.expectEqual(@as(u32, 0x350000c1), try cbnz(.w32, x1, 0x18));
    try std.testing.expectEqual(@as(u32, 0xb6f80040), try tbz(false, x0, 63, 8));
    try std.testing.expectEqual(@as(u32, 0x37ffffe1), try tbz(true, x1, 31, -4));
    try std.testing.expectError(error.BranchOutOfRange, tbz(true, x1, 31, 1 << 15));
    try std.testing.expectEqual(@as(u32, 0xd61f0200), try br(abi.PReg.ip0));
    try std.testing.expectEqual(@as(u32, 0xd63f0100), try blr(abi.PReg.gpr(8)));
    try std.testing.expectEqual(@as(u32, 0xd65f03c0), try ret(abi.PReg.lr_reg));
    try std.testing.expectEqual(@as(u32, 0xd4200020), brk(1));
    try std.testing.expectEqual(@as(u32, 0xd503201f), nop_word);
}

test "aarch64 NEON vector encoding goldens verified against clang/objdump" {
    const x0 = abi.PReg.gpr(0);
    const x1 = abi.PReg.gpr(1);
    const v0 = abi.PReg.fp(0);
    const v1 = abi.PReg.fp(1);
    const v2 = abi.PReg.fp(2);

    try std.testing.expectEqual(@as(u32, 0x3dc007e0), try ldrQRegUOff(v0, abi.PReg.sp, 16));
    try std.testing.expectEqual(@as(u32, 0x3d8007e0), try strQRegUOff(v0, abi.PReg.sp, 16));
    try std.testing.expectEqual(@as(u32, 0x3cdf0020), try ldurQ(v0, x1, -16));
    try std.testing.expectEqual(@as(u32, 0x3c9f0020), try sturQ(v0, x1, -16));
    try std.testing.expectEqual(@as(u32, 0x4ea11c20), try movVec16B(v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4e228420), try addVec(.b16, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4e628420), try addVec(.h8, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4ea28420), try addVec(.s4, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4ee28420), try addVec(.d2, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6ea28420), try subVec(.s4, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6ee28420), try subVec(.d2, v0, v1, v2));
    // Checked against clang -c (sqadd/uqadd/sqsub/uqsub).
    try std.testing.expectEqual(@as(u32, 0x4e220c20), try satAddSubVec(.b16, true, false, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6e620c20), try satAddSubVec(.h8, false, false, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4ea22c20), try satAddSubVec(.s4, true, true, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6ee22c20), try satAddSubVec(.d2, false, true, v0, v1, v2));
    // Checked against clang -c -march=armv8.4-a.
    try std.testing.expectEqual(@as(u32, 0x4e202820), try addLongPair(.b16, true, false, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x6e602820), try addLongPair(.h8, false, false, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4ea06820), try addLongPair(.s4, true, true, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x6e206820), try addLongPair(.b16, false, true, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x0e62c020), try mulLongVec(.h8, true, false, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4ea2c020), try mulLongVec(.s4, true, true, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6e22c020), try mulLongVec(.b16, false, true, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x2ea2c020), try mulLongVec(.s4, false, false, v0, v1, v2));
    // P6.Y2; words from clang.
    try std.testing.expectEqual(@as(u32, 0x0f08a420), try extendVec(.b16, true, false, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x6f10a420), try extendVec(.h8, false, true, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x0e628020), try mulAddLongVec(.h8, true, false, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6e228020), try mulAddLongVec(.b16, false, true, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4e629420), try mulAddVec(.h8, false, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6ea29420), try mulAddVec(.s4, true, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x0f189420), try narrowVec(.h8, .signed, 8, false, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4f189420), try narrowVec(.h8, .signed, 8, true, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x2f0d8420), try narrowVec(.b16, .signed_to_unsigned, 3, false, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x0f098420), try narrowVec(.b16, .trunc, 7, false, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4f218420), try narrowVec(.s4, .trunc, 31, true, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x0e614820), try narrowVec(.h8, .signed, 0, false, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x6e212820), try narrowVec(.b16, .signed_to_unsigned, 0, true, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x6e227420), try absDiffVec(.b16, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6ea27420), try absDiffVec(.s4, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4e60b820), try absVec(.h8, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4ee0b820), try absVec(.d2, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4ea2bc20), try addpVec(.s4, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4ee2bc20), try addpVec(.d2, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4e829420), try dotVec(true, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6e829420), try dotVec(false, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4e229c20), try mulVec(.b16, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4e629c20), try mulVec(.h8, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4ea29c20), try mulVec(.s4, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6ea0b820), try negVec(.s4, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x6ee0b820), try negVec(.d2, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4e221c20), try andVec16B(v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4ea21c20), try orrVec16B(v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6e221c20), try eorVec16B(v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6e205820), try notVec16B(v0, v1));
    try std.testing.expectEqual(@as(u32, 0x6e621c20), try bslVec16B(v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4e22d420), try faddVec(.s32, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4e62d420), try faddVec(.d64, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4ea2d420), try fsubVec(.s32, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4ee2d420), try fsubVec(.d64, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6e22dc20), try fmulVec(.s32, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6e62dc20), try fmulVec(.d64, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6e22fc20), try fdivVec(.s32, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6e62fc20), try fdivVec(.d64, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6ea1f820), try fsqrtVec(.s32, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x6ee1f820), try fsqrtVec(.d64, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x0e617820), try fcvtlVec(false, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4e617820), try fcvtlVec(true, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x0e616820), try fcvtnVec(false, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4e616820), try fcvtnVec(true, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x6ea0f820), try fnegVec(.s32, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x6ee0f820), try fnegVec(.d64, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4ea0f820), try fabsVec(.s32, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4ee0f820), try fabsVec(.d64, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4e22cc20), try fmlaVec(.s32, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4e62cc20), try fmlaVec(.d64, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4ea2f420), try fminVec(.s32, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4ee2f420), try fminVec(.d64, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4e22f420), try fmaxVec(.s32, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4e62f420), try fmaxVec(.d64, v0, v1, v2));
    // clang -target arm64-apple-macos: fcmeq.4s/.2d v0, v1, v2
    try std.testing.expectEqual(@as(u32, 0x4e22e420), try fcmeqVec(.s32, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4e62e420), try fcmeqVec(.d64, v0, v1, v2));
    // clang -c -arch arm64 (H02 lane masks): cmeq/cmgt/cmge/cmhi/cmhs, fcmge/fcmgt
    try std.testing.expectEqual(@as(u32, 0x6e228c20), try cmeqVec(.b16, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6e628c20), try cmeqVec(.h8, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6ea28c20), try cmeqVec(.s4, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6ee58c83), try cmeqVec(.d2, abi.PReg.fp(3), abi.PReg.fp(4), abi.PReg.fp(5)));
    try std.testing.expectEqual(@as(u32, 0x4ea23420), try cmgtVec(.s4, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4ee23420), try cmgtVec(.d2, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x4e623c20), try cmgeVec(.h8, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6e223420), try cmhiVec(.b16, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6ee23420), try cmhiVec(.d2, v0, v1, v2));
    // M05P/P4.2 integer min/max (goldens: Apple clang assembler).
    try std.testing.expectEqual(@as(u32, 0x4ea26c20), try minMaxVec(.s4, false, true, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6ee24420), try vecShiftReg(false, .d2, v0, v1, v2)); // ushl v0.2d, v1.2d, v2.2d
    try std.testing.expectEqual(@as(u32, 0x4e224420), try vecShiftReg(true, .b16, v0, v1, v2)); // sshl v0.16b, v1.16b, v2.16b
    try std.testing.expectEqual(@as(u32, 0x6ebf47a3), try vecShiftReg(false, .s4, abi.PReg.fp(3), abi.PReg.fp(29), abi.PReg.fp(31))); // ushl v3.4s, v29.4s, v31.4s
    try std.testing.expectEqual(@as(u32, 0x4e226420), try minMaxVec(.b16, false, false, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6e626c20), try minMaxVec(.h8, true, true, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6ebf67a3), try minMaxVec(.s4, true, false, abi.PReg.fp(3), abi.PReg.fp(29), abi.PReg.fp(31)));
    try std.testing.expectEqual(@as(u32, 0x4ea26420), try minMaxVec(.s4, false, false, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6e226c20), try minMaxVec(.b16, true, true, v0, v1, v2));
    try std.testing.expectError(error.InvalidRegister, minMaxVec(.d2, false, true, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6ea23c20), try cmhsVec(.s4, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6e22e420), try fcmgeVec(.s32, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6e62e420), try fcmgeVec(.d64, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6ea2e420), try fcmgtVec(.s32, v0, v1, v2));
    try std.testing.expectEqual(@as(u32, 0x6effe7be), try fcmgtVec(.d64, abi.PReg.fp(30), abi.PReg.fp(29), abi.PReg.fp(31)));
    try std.testing.expectEqual(@as(u32, 0x4e010c20), try dupVecGpr(.b16, v0, x1));
    try std.testing.expectEqual(@as(u32, 0x4e020c20), try dupVecGpr(.h8, v0, x1));
    try std.testing.expectEqual(@as(u32, 0x4e040c20), try dupVecGpr(.s4, v0, x1));
    try std.testing.expectEqual(@as(u32, 0x4e080c20), try dupVecGpr(.d2, v0, x1));
    try std.testing.expectEqual(@as(u32, 0x4e040420), try dupVecElem(.s4, v0, v1, 0));
    try std.testing.expectEqual(@as(u32, 0x4e080420), try dupVecElem(.d2, v0, v1, 0));
    try std.testing.expectEqual(@as(u32, 0x4e071c20), try insVecFromGpr(.b16, v0, 3, x1));
    try std.testing.expectEqual(@as(u32, 0x4e0a1c20), try insVecFromGpr(.h8, v0, 2, x1));
    try std.testing.expectEqual(@as(u32, 0x4e0c1c20), try insVecFromGpr(.s4, v0, 1, x1));
    try std.testing.expectEqual(@as(u32, 0x4e181c20), try insVecFromGpr(.d2, v0, 1, x1));
    try std.testing.expectEqual(@as(u32, 0x0e073c20), try umovGprFromVec(.b16, x0, v1, 3));
    try std.testing.expectEqual(@as(u32, 0x0e0a3c20), try umovGprFromVec(.h8, x0, v1, 2));
    try std.testing.expectEqual(@as(u32, 0x0e0c3c20), try umovGprFromVec(.s4, x0, v1, 1));
    try std.testing.expectEqual(@as(u32, 0x4e183c20), try umovGprFromVec(.d2, x0, v1, 1));
    try std.testing.expectEqual(@as(u32, 0x5e140420), try dupScalarFromVecElem(.s4, v0, v1, 2));
    try std.testing.expectEqual(@as(u32, 0x5e180420), try dupScalarFromVecElem(.d2, v0, v1, 1));
    try std.testing.expectEqual(@as(u32, 0x6e071420), try insVecElemToElem(.b16, v0, 3, v1, 2));
    try std.testing.expectEqual(@as(u32, 0x6e0a1420), try insVecElemToElem(.h8, v0, 2, v1, 1));
    try std.testing.expectEqual(@as(u32, 0x6e146420), try insVecElemToElem(.s4, v0, 2, v1, 3));
    try std.testing.expectEqual(@as(u32, 0x6e184420), try insVecElemToElem(.d2, v0, 1, v1, 1));
    try std.testing.expectEqual(@as(u32, 0x4e31b820), try addvVec(.b16, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4e71b820), try addvVec(.h8, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4eb1b820), try addvVec(.s4, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x5ef1b820), try addpD2(v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4e21d820), try scvtfVec(.s32, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x6e21d820), try ucvtfVec(.s32, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4e61d820), try scvtfVec(.d64, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x6e61d820), try ucvtfVec(.d64, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4ea1b820), try fcvtzsVec(.s32, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x4ee1b820), try fcvtzsVec(.d64, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x6ea1b820), try fcvtzuVec(.s32, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x6ee1b820), try fcvtzuVec(.d64, v0, v1));
    try std.testing.expectEqual(@as(u32, 0x38616be0), try ldrRegOff(.b8, x0, abi.PReg.sp, x1));
    try std.testing.expectEqual(@as(u32, 0xf8616be0), try ldrRegOff(.x64, x0, abi.PReg.sp, x1));
    try std.testing.expectEqual(@as(u32, 0xb8216be0), try strRegOff(.w32, x0, abi.PReg.sp, x1));
    try std.testing.expectEqual(@as(u32, 0xbc616be0), try ldrFpRegOff(.s32, v0, abi.PReg.sp, x1));
    try std.testing.expectEqual(@as(u32, 0xfc216be0), try strFpRegOff(.d64, v0, abi.PReg.sp, x1));

    // ARMv8.0-A Atomics & Barriers
    const x2 = abi.PReg.gpr(2);
    try std.testing.expectEqual(@as(u32, 0xd5033bbf), dmb(0xB));
    try std.testing.expectEqual(@as(u32, 0xd50339bf), dmb(0x9));
    try std.testing.expectEqual(@as(u32, 0xd5033abf), dmb(0xA));
    try std.testing.expectEqual(@as(u32, 0xd5033f5f), clrex());
    try std.testing.expectEqual(@as(u32, 0x08dffc20), try ldar(.b8, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x48dffc20), try ldar(.h16, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x88dffc20), try ldar(.w32, x0, x1));
    try std.testing.expectEqual(@as(u32, 0xc8dffc20), try ldar(.x64, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x089ffc20), try stlr(.b8, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x489ffc20), try stlr(.h16, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x889ffc20), try stlr(.w32, x0, x1));
    try std.testing.expectEqual(@as(u32, 0xc89ffc20), try stlr(.x64, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x085f7c20), try ldxr(.b8, false, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x085ffc20), try ldxr(.b8, true, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x485f7c20), try ldxr(.h16, false, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x485ffc20), try ldxr(.h16, true, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x885f7c20), try ldxr(.w32, false, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x885ffc20), try ldxr(.w32, true, x0, x1));
    try std.testing.expectEqual(@as(u32, 0xc85f7c20), try ldxr(.x64, false, x0, x1));
    try std.testing.expectEqual(@as(u32, 0xc85ffc20), try ldxr(.x64, true, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x08027c20), try stxr(.b8, false, x2, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x0802fc20), try stxr(.b8, true, x2, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x48027c20), try stxr(.h16, false, x2, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x4802fc20), try stxr(.h16, true, x2, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x88027c20), try stxr(.w32, false, x2, x0, x1));
    try std.testing.expectEqual(@as(u32, 0x8802fc20), try stxr(.w32, true, x2, x0, x1));
    try std.testing.expectEqual(@as(u32, 0xc8027c20), try stxr(.x64, false, x2, x0, x1));
    try std.testing.expectEqual(@as(u32, 0xc802fc20), try stxr(.x64, true, x2, x0, x1));
}

test "P5.1 aarch64 csinv and branchless saturation sequence: goldens verified against llvm-mc" {
    const x0 = abi.PReg.gpr(0);
    const x3 = abi.PReg.gpr(3);
    const w3 = abi.PReg.gpr(3);
    const w4 = abi.PReg.gpr(4);
    const w5 = abi.PReg.gpr(5);
    const zr = abi.PReg.xzr;
    try std.testing.expectEqual(@as(u32, 0xda9f3000), try csinv(.x64, x0, x0, zr, .cc));
    try std.testing.expectEqual(@as(u32, 0x5a851083), try csinv(.w32, w3, w4, w5, .ne));
    try std.testing.expectEqual(@as(u32, 0x1a9f2000), try csel(.w32, x0, x0, zr, .cs));
    try std.testing.expectEqual(@as(u32, 0xd240f863), try eorImm(.x64, x3, x3, encodeLogicalImm(.x64, 0x7fffffffffffffff).?));
    try std.testing.expectEqual(@as(u32, 0x937ffc03), try asrImm(.x64, x3, x0, 63));
}

test "aarch64 encoder rejects out-of-range and unaligned forms" {
    const x0 = abi.PReg.gpr(0);
    const x1 = abi.PReg.gpr(1);
    try std.testing.expectError(error.ImmediateOutOfRange, addImm(.x64, x0, x1, 4096, false));
    try std.testing.expectError(error.UnalignedOffset, ldrUOff(.x64, x0, x1, 4));
    try std.testing.expectError(error.UnalignedOffset, stpOff(x0, x1, abi.PReg.sp, 4));
    try std.testing.expectError(error.BranchOutOfRange, bCond(.eq, 1 << 20));
    try std.testing.expectError(error.UnalignedOffset, b(2));
    try std.testing.expectError(error.InvalidRegister, addReg(.x64, abi.PReg.fp(0), x0, x1));
}

test "P3.2 aarch64 immediate, shifted-add and register-offset goldens verified against clang/objdump" {
    const x = abi.PReg.gpr;
    const v = abi.PReg.fp;
    const cases = [_]struct { got: u32, want: u32 }{
        .{ .got = try addImm(.x64, x(1), x(2), 4095, false), .want = 0x913ffc41 },
        .{ .got = try addImm(.w32, x(1), x(2), 1, true), .want = 0x11400441 },
        .{ .got = try subImm(.x64, x(3), x(4), 16, false), .want = 0xd1004083 },
        .{ .got = try subImm(.w32, x(3), x(4), 4095, true), .want = 0x517ffc83 },
        .{ .got = try cmpImmSh(.x64, x(5), 42, false), .want = 0xf100a8bf },
        .{ .got = try cmpImmSh(.w32, x(5), 1, true), .want = 0x714004bf },
        .{ .got = try cmnImm(.w32, x(6), 7, false), .want = 0x31001cdf },
        .{ .got = try cmnImm(.x64, x(6), 4095, false), .want = 0xb13ffcdf },
        .{ .got = try addRegLsl(.x64, x(1), x(0), x(2), 3), .want = 0x8b020c01 },
        .{ .got = try addRegLsl(.x64, x(1), x(0), x(2), 63), .want = 0x8b02fc01 },
        .{ .got = try addRegLsl(.w32, x(1), x(2), x(3), 31), .want = 0x0b037c41 },
        .{ .got = try madd(.x64, x(0), x(1), x(2), x(3)), .want = 0x9b020c20 },
        .{ .got = try ldrRegOffS(.x64, x(0), x(1), x(2), true), .want = 0xf8627820 },
        .{ .got = try ldrRegOffS(.x64, x(0), x(1), x(2), false), .want = 0xf8626820 },
        .{ .got = try ldrRegOffS(.b8, x(0), x(1), x(2), false), .want = 0x38626820 },
        .{ .got = try ldrRegOffS(.h16, x(0), x(1), x(2), true), .want = 0x78627820 },
        .{ .got = try ldrRegOffS(.w32, x(0), x(1), x(2), true), .want = 0xb8627820 },
        .{ .got = try strRegOffS(.x64, x(0), x(1), x(2), true), .want = 0xf8227820 },
        .{ .got = try strRegOffS(.b8, x(0), x(1), x(2), false), .want = 0x38226820 },
        .{ .got = try strRegOffS(.h16, x(5), x(6), x(7), true), .want = 0x782778c5 },
        .{ .got = try ldrFpRegOffS(.d64, v(0), x(1), x(2), true), .want = 0xfc627820 },
        .{ .got = try ldrFpRegOffS(.s32, v(0), x(1), x(2), true), .want = 0xbc627820 },
        .{ .got = try strFpRegOffS(.d64, v(30), x(1), x(2), true), .want = 0xfc22783e },
        .{ .got = try strFpRegOffS(.s32, v(1), x(1), x(2), false), .want = 0xbc226821 },
        .{ .got = try ldrQRegOff(v(0), x(1), x(2), true), .want = 0x3ce27820 },
        .{ .got = try strQRegOff(v(31), x(1), x(2), true), .want = 0x3ca2783f },
        .{ .got = try ldrQRegOff(v(0), x(1), x(2), false), .want = 0x3ce26820 },
        .{ .got = try ldrRegOffS(.x64, x(0), abi.PReg.sp, x(2), true), .want = 0xf8627be0 },
    };
    for (cases) |c| try std.testing.expectEqual(c.want, c.got);
    // Out-of-range forms fail instead of wrapping.
    try std.testing.expectError(error.ImmediateOutOfRange, addRegLsl(.w32, x(1), x(2), x(3), 32));
    try std.testing.expectError(error.ImmediateOutOfRange, addImm(.x64, x(1), x(2), 4096, false));
}

test "M05P/P4.4 aarch64 vector immediate shifts SHL/USHR/SSHR (128-bit): goldens verified against clang/objdump" {
    const V = struct {
        fn r(n: u8) abi.PReg {
            return .{ .bank = .fp, .index = n };
        }
    };
    try std.testing.expectEqual(@as(u32, 0x4f235441), try vecShiftImm(.shl, .s4, V.r(1), V.r(2), 3));
    try std.testing.expectEqual(@as(u32, 0x6f3d0441), try vecShiftImm(.ushr, .s4, V.r(1), V.r(2), 3));
    try std.testing.expectEqual(@as(u32, 0x4f3d0441), try vecShiftImm(.sshr, .s4, V.r(1), V.r(2), 3));
    try std.testing.expectEqual(@as(u32, 0x4f0f57e0), try vecShiftImm(.shl, .b16, V.r(0), V.r(31), 7));
    try std.testing.expectEqual(@as(u32, 0x6f0f07e0), try vecShiftImm(.ushr, .b16, V.r(0), V.r(31), 1));
    try std.testing.expectEqual(@as(u32, 0x4f1104c5), try vecShiftImm(.sshr, .h8, V.r(5), V.r(6), 15));
    try std.testing.expectEqual(@as(u32, 0x4f1054c5), try vecShiftImm(.shl, .h8, V.r(5), V.r(6), 0));
    try std.testing.expectEqual(@as(u32, 0x4f7f5507), try vecShiftImm(.shl, .d2, V.r(7), V.r(8), 63));
    try std.testing.expectEqual(@as(u32, 0x6f400507), try vecShiftImm(.ushr, .d2, V.r(7), V.r(8), 64));
    try std.testing.expectEqual(@as(u32, 0x4f7f0507), try vecShiftImm(.sshr, .d2, V.r(7), V.r(8), 1));
    try std.testing.expectEqual(@as(u32, 0x6f200549), try vecShiftImm(.ushr, .s4, V.r(9), V.r(10), 32));
    try std.testing.expectEqual(@as(u32, 0x4f08058b), try vecShiftImm(.sshr, .b16, V.r(11), V.r(12), 8));
    // SHL takes 0..esize-1, USHR/SSHR 1..esize.
    try std.testing.expectError(error.ImmediateOutOfRange, vecShiftImm(.shl, .s4, V.r(0), V.r(1), 32));
    try std.testing.expectError(error.ImmediateOutOfRange, vecShiftImm(.ushr, .h8, V.r(0), V.r(1), 0));
    try std.testing.expectError(error.ImmediateOutOfRange, vecShiftImm(.sshr, .b16, V.r(0), V.r(1), 9));
    try std.testing.expectError(error.InvalidRegister, vecShiftImm(.shl, .s4, .{ .bank = .gpr, .index = 0 }, V.r(1), 1));
}

test "M05P aarch64 immediate shifts (UBFM/SBFM aliases): goldens verified against clang/objdump" {
    const X = struct {
        fn r(n: u8) abi.PReg {
            return .{ .bank = .gpr, .index = n };
        }
    };
    try std.testing.expectEqual(@as(u32, 0xd374cc41), try lslImm(.x64, X.r(1), X.r(2), 12));
    try std.testing.expectEqual(@as(u32, 0xd34cfc41), try lsrImm(.x64, X.r(1), X.r(2), 12));
    try std.testing.expectEqual(@as(u32, 0x934cfc41), try asrImm(.x64, X.r(1), X.r(2), 12));
    try std.testing.expectEqual(@as(u32, 0x531b6883), try lslImm(.w32, X.r(3), X.r(4), 5));
    try std.testing.expectEqual(@as(u32, 0x531f7c83), try lsrImm(.w32, X.r(3), X.r(4), 31));
    try std.testing.expectEqual(@as(u32, 0x13017c83), try asrImm(.w32, X.r(3), X.r(4), 1));
    try std.testing.expectEqual(@as(u32, 0x93c2e441), try rorImm(.x64, X.r(1), X.r(2), 57));
    try std.testing.expectEqual(@as(u32, 0x13841483), try rorImm(.w32, X.r(3), X.r(4), 5));
    try std.testing.expectEqual(@as(u32, 0xd3483841), try ubfx(.x64, X.r(1), X.r(2), 8, 7));
    try std.testing.expectEqual(@as(u32, 0x53061c83), try ubfx(.w32, X.r(3), X.r(4), 6, 2));
    try std.testing.expectEqual(@as(u32, 0xd37ffcc5), try ubfx(.x64, X.r(5), X.r(6), 63, 1));
    try std.testing.expectEqual(@as(u32, 0x53007d07), try ubfx(.w32, X.r(7), X.r(8), 0, 32));
    try std.testing.expectError(error.ImmediateOutOfRange, rorImm(.w32, X.r(1), X.r(2), 32));
    try std.testing.expectError(error.ImmediateOutOfRange, ubfx(.w32, X.r(1), X.r(2), 30, 3));
    // `lsl #0` is the same UBFM as `lsr #0` (clang prints the latter).
    try std.testing.expectEqual(@as(u32, 0xd340fc00), try lslImm(.x64, X.r(0), X.r(0), 0));
    try std.testing.expectEqual(@as(u32, 0xd340fc00), try lsrImm(.x64, X.r(0), X.r(0), 0));
    try std.testing.expectEqual(@as(u32, 0xd37fffdd), try lsrImm(.x64, X.r(29), X.r(30), 63));
    try std.testing.expectEqual(@as(u32, 0x937ffd07), try asrImm(.x64, X.r(7), X.r(8), 63));
    try std.testing.expectEqual(@as(u32, 0x53010149), try lslImm(.w32, X.r(9), X.r(10), 31));
    try std.testing.expectEqual(@as(u32, 0xd37ff98b), try lslImm(.x64, X.r(11), X.r(12), 1));
    // Amounts must be below the register width.
    try std.testing.expectError(error.ImmediateOutOfRange, lslImm(.w32, X.r(1), X.r(2), 32));
    try std.testing.expectError(error.ImmediateOutOfRange, lsrImm(.w32, X.r(1), X.r(2), 40));
    try std.testing.expectError(error.ImmediateOutOfRange, asrImm(.w32, X.r(1), X.r(2), 63));
}

test "M05P/P3.3 ldp/stp GPR w32/x64 and FP/SIMD s32/d64/q128 golden encodings and errors" {
    const X = struct {
        fn r(n: u8) abi.PReg {
            return .{ .bank = .gpr, .index = n };
        }
        fn v(n: u8) abi.PReg {
            return .{ .bank = .fp, .index = n };
        }
    };
    // Verified against `clang -target arm64-apple-macos -c -x assembler` + `llvm-objdump -d`.
    try std.testing.expectEqual(@as(u32, 0x29408440), try ldpOffW(.w32, X.r(0), X.r(1), X.r(2), 4));
    try std.testing.expectEqual(@as(u32, 0x29010440), try stpOffW(.w32, X.r(0), X.r(1), X.r(2), 8));
    try std.testing.expectEqual(@as(u32, 0x2d408440), try ldpFpWidthOff(.s32, X.v(0), X.v(1), X.r(2), 4));
    try std.testing.expectEqual(@as(u32, 0x2d010440), try stpFpWidthOff(.s32, X.v(0), X.v(1), X.r(2), 8));
    try std.testing.expectEqual(@as(u32, 0x6dbe27e8), try stpFpPre(X.v(8), X.v(9), abi.PReg.sp, -32));
    try std.testing.expectEqual(@as(u32, 0x6cc227e8), try ldpFpPost(X.v(8), X.v(9), abi.PReg.sp, 32));
    try std.testing.expectEqual(@as(u32, 0xad408440), try ldpFpWidthOff(.q128, X.v(0), X.v(1), X.r(2), 16));
    try std.testing.expectEqual(@as(u32, 0xad010040), try stpFpWidthOff(.q128, X.v(0), X.v(0), X.r(2), 32));

    // Alignment and range checks.
    try std.testing.expectError(error.UnalignedOffset, ldpOffW(.w32, X.r(0), X.r(1), X.r(2), 2));
    try std.testing.expectError(error.UnalignedOffset, stpFpWidthOff(.q128, X.v(0), X.v(1), X.r(2), 8));
    try std.testing.expectError(error.ImmediateOutOfRange, ldpOff(X.r(0), X.r(1), X.r(2), 512));
    try std.testing.expectError(error.ImmediateOutOfRange, ldpOffW(.w32, X.r(0), X.r(1), X.r(2), 256));
    try std.testing.expectError(error.ImmediateOutOfRange, ldpFpWidthOff(.q128, X.v(0), X.v(1), X.r(2), 1024));
    // Architectural legality: LDP duplicate destination and writeback base overlap.
    try std.testing.expectError(error.InvalidRegister, ldpOff(X.r(3), X.r(3), X.r(2), 0));
    try std.testing.expectError(error.InvalidRegister, ldpFpWidthOff(.q128, X.v(4), X.v(4), X.r(2), 0));
    try std.testing.expectError(error.InvalidRegister, ldpPost(X.r(2), X.r(3), X.r(2), 16));
}

test "M05P/P3.2 AArch64 pre/post-index ldr/str GPR/FP/Q128 golden encodings and errors" {
    const X = struct {
        fn r(n: u8) abi.PReg {
            return .{ .bank = .gpr, .index = n };
        }
        fn v(n: u8) abi.PReg {
            return .{ .bank = .fp, .index = n };
        }
    };
    // Verified against `clang -target arm64-apple-macos -c -x assembler` + `llvm-objdump -d`.
    try std.testing.expectEqual(@as(u32, 0xf8408420), try ldrPost(.x64, X.r(0), X.r(1), 8));
    try std.testing.expectEqual(@as(u32, 0xf8408c20), try ldrPre(.x64, X.r(0), X.r(1), 8));
    try std.testing.expectEqual(@as(u32, 0xf81f8420), try strPost(.x64, X.r(0), X.r(1), -8));
    try std.testing.expectEqual(@as(u32, 0xb8004c62), try strPre(.w32, X.r(2), X.r(3), 4));
    try std.testing.expectEqual(@as(u32, 0x38401420), try ldrPost(.b8, X.r(0), X.r(1), 1));
    try std.testing.expectEqual(@as(u32, 0x781fec20), try strPre(.h16, X.r(0), X.r(1), -2));
    try std.testing.expectEqual(@as(u32, 0xbc404420), try ldrFpPost(.s32, X.v(0), X.r(1), 4));
    try std.testing.expectEqual(@as(u32, 0xfc008c20), try strFpPre(.d64, X.v(0), X.r(1), 8));
    try std.testing.expectEqual(@as(u32, 0x3cc10420), try ldrQPost(X.v(0), X.r(1), 16));
    try std.testing.expectEqual(@as(u32, 0x3c9f0c20), try strQPre(X.v(0), X.r(1), -16));

    // Range and writeback base-overlap checks.
    try std.testing.expectError(error.ImmediateOutOfRange, ldrPost(.x64, X.r(0), X.r(1), 256));
    try std.testing.expectError(error.ImmediateOutOfRange, strPre(.x64, X.r(0), X.r(1), -257));
    try std.testing.expectError(error.InvalidRegister, ldrPost(.x64, X.r(1), X.r(1), 8));
    try std.testing.expectError(error.InvalidRegister, strPre(.w32, X.r(3), X.r(3), -4));
}

test "M05P/A64Q encoder golden encodings for logical imm, shifted ALU, and fmov imm8" {
    const X = struct {
        fn r(n: u8) abi.PReg {
            return .{ .bank = .gpr, .index = n };
        }
        fn v(n: u8) abi.PReg {
            return .{ .bank = .fp, .index = n };
        }
    };
    // Verified against `clang -target arm64-apple-macos -c -x assembler` + `llvm-objdump -d`.
    try std.testing.expectEqual(@as(u32, 0x12000020), try andImm(.w32, X.r(0), X.r(1), encodeLogicalImm(.w32, 1).?));
    try std.testing.expectEqual(@as(u32, 0x92401c20), try andImm(.x64, X.r(0), X.r(1), encodeLogicalImm(.x64, 0xff).?));
    try std.testing.expectEqual(@as(u32, 0x321b00e8), try orrImm(.w32, X.r(8), X.r(7), encodeLogicalImm(.w32, 0x20).?));
    try std.testing.expectEqual(@as(u32, 0xb200f020), try orrImm(.x64, X.r(0), X.r(1), encodeLogicalImm(.x64, 0x5555555555555555).?));
    try std.testing.expectEqual(@as(u32, 0xd2410020), try eorImm(.x64, X.r(0), X.r(1), encodeLogicalImm(.x64, 0x8000000000000000).?));
    try std.testing.expectEqual(@as(u32, 0x92607c20), try andImm(.x64, X.r(0), X.r(1), encodeLogicalImm(.x64, 0xffffffff00000000).?));
    try std.testing.expectEqual(@as(u32, 0x52009c62), try eorImm(.w32, X.r(2), X.r(3), encodeLogicalImm(.w32, 0x00ff00ff).?));

    try std.testing.expectEqual(@as(u32, 0x8b020c20), try addRegShifted(.x64, X.r(0), X.r(1), X.r(2), .lsl, 3));
    try std.testing.expectEqual(@as(u32, 0xcb450c63), try subRegShifted(.x64, X.r(3), X.r(3), X.r(5), .lsr, 3));
    try std.testing.expectEqual(@as(u32, 0xca448484), try eorRegShifted(.x64, X.r(4), X.r(4), X.r(4), .lsr, 33));
    try std.testing.expectEqual(@as(u32, 0xca0564a5), try eorRegShifted(.x64, X.r(5), X.r(5), X.r(5), .lsl, 25));
    try std.testing.expectEqual(@as(u32, 0x2a821c20), try orrRegShifted(.w32, X.r(0), X.r(1), X.r(2), .asr, 7));
    try std.testing.expectEqual(@as(u32, 0x0a020420), try andRegShifted(.w32, X.r(0), X.r(1), X.r(2), .lsl, 1));

    try std.testing.expectEqual(@as(u32, 0x1e2e1000), try fmovImm(.s32, X.v(0), encodeFpImm8(.s32, @as(u32, @bitCast(@as(f32, 1.0)))).?));
    try std.testing.expectEqual(@as(u32, 0x1e6c1000), try fmovImm(.d64, X.v(0), encodeFpImm8(.d64, @as(u64, @bitCast(@as(f64, 0.5)))).?));
    try std.testing.expectEqual(@as(u32, 0x1e711001), try fmovImm(.d64, X.v(1), encodeFpImm8(.d64, @as(u64, @bitCast(@as(f64, -3.0)))).?));
    try std.testing.expectEqual(@as(u32, 0x1e209002), try fmovImm(.s32, X.v(2), encodeFpImm8(.s32, @as(u32, @bitCast(@as(f32, 2.5)))).?));
    try std.testing.expectEqual(@as(u32, 0x1e681003), try fmovImm(.d64, X.v(3), encodeFpImm8(.d64, @as(u64, @bitCast(@as(f64, 0.125)))).?));
    try std.testing.expectEqual(@as(u32, 0x1e67f004), try fmovImm(.d64, X.v(4), encodeFpImm8(.d64, @as(u64, @bitCast(@as(f64, 31.0)))).?));
    try std.testing.expectEqual(@as(u32, 0x9e6703e0), try fmovFromGpr(.d64, .x64, X.v(0), abi.PReg.xzr));
    try std.testing.expectEqual(@as(u32, 0x1e2703e0), try fmovFromGpr(.s32, .w32, X.v(0), abi.PReg.xzr));

    // Negative cases.
    try std.testing.expect(encodeLogicalImm(.w32, 0) == null);
    try std.testing.expect(encodeLogicalImm(.w32, 0xffff_ffff) == null);
    try std.testing.expect(encodeLogicalImm(.x64, 0) == null);
    try std.testing.expect(encodeLogicalImm(.x64, 0xffff_ffff_ffff_ffff) == null);
    try std.testing.expect(encodeLogicalImm(.w32, 0x5) == null);
    try std.testing.expect(encodeFpImm8(.d64, @as(u64, @bitCast(@as(f64, -0.0)))) == null);
    try std.testing.expect(encodeFpImm8(.d64, @as(u64, @bitCast(@as(f64, 32.0)))) == null);
    try std.testing.expect(encodeFpImm8(.s32, @as(u32, @bitCast(@as(f32, 3.14)))) == null);
    try std.testing.expectError(error.ImmediateOutOfRange, addRegShifted(.w32, X.r(0), X.r(1), X.r(2), .lsl, 32));
}

test "M05P/A64Q2 encoder golden encodings for cnt.8b, addv.8b, bit.16b, bif.16b, umov.b" {
    const X = struct {
        fn r(n: u8) abi.PReg {
            return .{ .bank = .gpr, .index = n };
        }
        fn v(n: u8) abi.PReg {
            return .{ .bank = .fp, .index = n };
        }
    };
    // Verified against `clang -target arm64-apple-macos -c` + `objdump -d`.
    try std.testing.expectEqual(@as(u32, 0x0e205820), try cntVec8B(X.v(0), X.v(1)));
    try std.testing.expectEqual(@as(u32, 0x0e31b820), try addvVec8B(X.v(0), X.v(1)));
    try std.testing.expectEqual(@as(u32, 0x6ea21c20), try bitVec16B(X.v(0), X.v(1), X.v(2)));
    try std.testing.expectEqual(@as(u32, 0x6ee21c20), try bifVec16B(X.v(0), X.v(1), X.v(2)));
    try std.testing.expectEqual(@as(u32, 0x0e013c20), try umovGprFromVec(.b16, X.r(0), X.v(1), 0));
}

test "P6.R14 additions and subtractions with carry match clang" {
    const eq = std.testing.expectEqual;
    const x = abi.PReg.gpr;
    try eq(@as(u32, 0xba020020), try adcsReg(false, x(0), x(1), x(2)));
    try eq(@as(u32, 0xba1e03f3), try adcsReg(false, x(19), abi.PReg.xzr, x(30)));
    try eq(@as(u32, 0xfa050083), try adcsReg(true, x(3), x(4), x(5)));
    try eq(@as(u32, 0xfa1f00e0), try adcsReg(true, x(0), x(7), abi.PReg.xzr));
}

test "P6.R9 permutes, sign masks and LSE atomics match clang" {
    const eq = std.testing.expectEqual;
    const v0 = abi.PReg.fp(0);
    const v1 = abi.PReg.fp(1);
    const v2 = abi.PReg.fp(2);
    const x0 = abi.PReg.gpr(0);
    const x1 = abi.PReg.gpr(1);
    const x2 = abi.PReg.gpr(2);
    try eq(@as(u32, 0x4e823820), try permVec(.zip1, .s4, v0, v1, v2));
    try eq(@as(u32, 0x4e425820), try permVec(.uzp2, .h8, v0, v1, v2));
    try eq(@as(u32, 0x4ec26820), try permVec(.trn2, .d2, v0, v1, v2));
    try eq(@as(u32, 0x6e026020), try extVec(v0, v1, v2, 12));
    try eq(@as(u32, 0x4ea00820), try revVec(8, .s4, v0, v1));
    try eq(@as(u32, 0x6e600820), try revVec(4, .h8, v0, v1));
    try eq(@as(u32, 0x4e201820), try revVec(2, .b16, v0, v1));
    try eq(@as(u32, 0x4f046400), try moviSign32(v0));
    try eq(@as(u32, 0x6f00e400), try moviZero(v0));
    try eq(@as(u32, 0xf8e20020), try ldop(.add, .x64, true, true, x2, x0, x1));
    try eq(@as(u32, 0x38a21020), try ldop(.clr, .b8, true, false, x2, x0, x1));
    try eq(@as(u32, 0x78628020), try ldop(.swp, .h16, false, true, x2, x0, x1));
    try eq(@as(u32, 0xb8227020), try ldop(.umin, .w32, false, false, x2, x0, x1));
    try eq(@as(u32, 0xc8e2fc20), try cas(.x64, true, true, x2, x0, x1));
    try eq(@as(u32, 0x08a27c20), try cas(.b8, false, false, x2, x0, x1));
    try eq(@as(u32, 0x6b21801f), try cmpExt(.b8, true, x0, x1));
    try eq(@as(u32, 0x6b21201f), try cmpExt(.h16, false, x0, x1));
}

test "P6.R16c conditional compares match clang" {
    const eq = std.testing.expectEqual;
    const gpr = abi.PReg.gpr;
    const fp = abi.PReg.fp;
    try eq(@as(u32, 0x7a421024), try ccmpReg(.w32, gpr(1), gpr(2), 4, .ne));
    try eq(@as(u32, 0xfa5f8862), try ccmpImm(.x64, false, gpr(3), 31, 2, .hi));
    try eq(@as(u32, 0x3a47b8a8), try ccmpImm(.w32, true, gpr(5), 7, 8, .lt));
    try eq(@as(u32, 0x1e22c420), try fccmp(.s32, fp(1), fp(2), 0, .gt));
    try eq(@as(u32, 0x1e64446d), try fccmp(.d64, fp(3), fp(4), 13, .mi));
}

test "P6.V2 encoder: a word extended and shifted left" {
    // Reference: Apple clang's assembler, `ubfiz x3, x7, #4, #32` and `#32, #32`.
    try std.testing.expectEqual(@as(u32, 0xd37c7ce3), try uxtwLsl(.{ .bank = .gpr, .index = 3 }, .{ .bank = .gpr, .index = 7 }, 4));
    try std.testing.expectEqual(@as(u32, 0xd3607ce3), try uxtwLsl(.{ .bank = .gpr, .index = 3 }, .{ .bank = .gpr, .index = 7 }, 32));
    try std.testing.expectError(error.ImmediateOutOfRange, uxtwLsl(.{ .bank = .gpr, .index = 3 }, .{ .bank = .gpr, .index = 7 }, 33));
}
