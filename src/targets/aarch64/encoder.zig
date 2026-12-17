const std = @import("std");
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

fn encodePairGpr(mode_bits: u2, l_bit: u1, rt1: abi.PReg, rt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    if (@rem(byte_offset, 8) != 0) return error.UnalignedOffset;
    const scaled = @divExact(byte_offset, 8);
    if (scaled < -64 or scaled > 63) return error.ImmediateOutOfRange;
    const imm7: u32 = @as(u7, @bitCast(@as(i7, @intCast(scaled))));
    return (0b10 << 30) |
        (0b10100 << 25) |
        (@as(u32, mode_bits) << 23) |
        (@as(u32, l_bit) << 22) |
        (imm7 << 15) |
        (@as(u32, try gprEnc(rt2, false, true)) << 10) |
        (@as(u32, try gprEnc(rn, true, false)) << 5) |
        try gprEnc(rt1, false, true);
}

pub fn stpPre(rt1: abi.PReg, rt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairGpr(0b11, 0, rt1, rt2, rn, byte_offset);
}
pub fn ldpPost(rt1: abi.PReg, rt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairGpr(0b01, 1, rt1, rt2, rn, byte_offset);
}
pub fn stpOff(rt1: abi.PReg, rt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairGpr(0b10, 0, rt1, rt2, rn, byte_offset);
}
pub fn ldpOff(rt1: abi.PReg, rt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairGpr(0b10, 1, rt1, rt2, rn, byte_offset);
}

fn encodePairFp64(l_bit: u1, vt1: abi.PReg, vt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    if (@rem(byte_offset, 8) != 0) return error.UnalignedOffset;
    const scaled = @divExact(byte_offset, 8);
    if (scaled < -64 or scaled > 63) return error.ImmediateOutOfRange;
    const imm7: u32 = @as(u7, @bitCast(@as(i7, @intCast(scaled))));
    return (0b01 << 30) |
        (0b1011010 << 23) |
        (@as(u32, l_bit) << 22) |
        (imm7 << 15) |
        (@as(u32, try fpEnc(vt2)) << 10) |
        (@as(u32, try gprEnc(rn, true, false)) << 5) |
        try fpEnc(vt1);
}

pub fn stpFpOff(vt1: abi.PReg, vt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairFp64(0, vt1, vt2, rn, byte_offset);
}
pub fn ldpFpOff(vt1: abi.PReg, vt2: abi.PReg, rn: abi.PReg, byte_offset: i32) EncodeError!u32 {
    return encodePairFp64(1, vt1, vt2, rn, byte_offset);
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

pub fn umovGprFromVec(sz: VecSize, rd: abi.PReg, rn: abi.PReg, lane: u8) EncodeError!u32 {
    const imm5 = try vecImm5(sz, lane);
    const q_bit: u32 = if (sz == .d2) 1 << 30 else 0;
    return 0x0e00_3c00 | q_bit | (@as(u32, imm5) << 16) | (@as(u32, try fpEnc(rn)) << 5) | try gprEnc(rd, false, true);
}

pub fn addvVec(sz: VecSize, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    if (sz == .d2) return error.InvalidRegister;
    return 0x4e31_b800 | (@as(u32, @backingInt(sz)) << 22) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn addpD2(rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x5ef1_b800 | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

pub fn scvtfVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x4e21_d800 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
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

pub fn ucvtfVec(fw: FpWidth, rd: abi.PReg, rn: abi.PReg) EncodeError!u32 {
    return 0x6e21_d800 | (@as(u32, @backingInt(fw)) << 22) | (@as(u32, try fpEnc(rn)) << 5) | try fpEnc(rd);
}

// --- Atomics & Barriers (ARMv8.0-A Baseline) ---

pub fn dmb(crm: u4) u32 {
    return 0xd503_30bf | (@as(u32, crm) << 8);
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

pub const BranchFixupKind = enum {
    b26,
    bcond19,
    cbz19,
    cbnz19,
};

pub const BranchFixup = struct {
    offset: u32,
    kind: BranchFixupKind,
    target_block: u32,
    cond: Cond = .eq,
    width: Width = .x64,
    reg: abi.PReg = abi.PReg.gpr(0),
};

/// Deterministic AArch64 instruction byte buffer with checked branch patching and symbolic relocations.
pub const CodeBuffer = struct {
    allocator: std.mem.Allocator,
    bytes: std.ArrayList(u8) = .empty,
    relocs: std.ArrayList(Reloc) = .empty,
    branch_fixups: std.ArrayList(BranchFixup) = .empty,

    pub fn init(allocator: std.mem.Allocator) CodeBuffer {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *CodeBuffer) void {
        self.bytes.deinit(self.allocator);
        self.relocs.deinit(self.allocator);
        self.branch_fixups.deinit(self.allocator);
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
