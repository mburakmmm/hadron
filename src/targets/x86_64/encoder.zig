const std = @import("std");
const image = @import("../../object/image.zig");
const abi = @import("abi.zig");

pub const Width = enum {
    w32,
    w64,
};

pub const MemSize = enum {
    b8,
    b16,
    b32,
    b64,
};

pub const FpWidth = enum {
    f32,
    f64,
};

pub const Cond = enum(u4) {
    o = 0x0,
    no = 0x1,
    b = 0x2,
    ae = 0x3,
    e = 0x4,
    ne = 0x5,
    be = 0x6,
    a = 0x7,
    s = 0x8,
    ns = 0x9,
    p = 0xa,
    np = 0xb,
    l = 0xc,
    ge = 0xd,
    le = 0xe,
    g = 0xf,
};

pub const BranchFixupKind = enum {
    jmp32,
    jcc32,
};

pub const BranchFixup = struct {
    disp_offset: u32,
    kind: BranchFixupKind,
    target_block: u32,
    cond: Cond = .e,
};

pub const SymFixup = struct {
    offset: u32,
    kind: image.FixupKind,
    symbol_name: []const u8,
    addend: i64 = 0,
};

/// Direct x86-64 machine-code encoder buffer with branch patching and symbolic ELF fixups.
pub const X64Buffer = struct {
    allocator: std.mem.Allocator,
    bytes: std.ArrayList(u8) = .empty,
    branch_fixups: std.ArrayList(BranchFixup) = .empty,
    sym_fixups: std.ArrayList(SymFixup) = .empty,

    pub fn init(allocator: std.mem.Allocator) X64Buffer {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *X64Buffer) void {
        self.bytes.deinit(self.allocator);
        self.branch_fixups.deinit(self.allocator);
        self.sym_fixups.deinit(self.allocator);
    }

    pub fn currentOffset(self: *const X64Buffer) u32 {
        return @intCast(self.bytes.items.len);
    }

    fn emitByte(self: *X64Buffer, b: u8) !void {
        try self.bytes.append(self.allocator, b);
    }

    fn emitI32(self: *X64Buffer, v: i32) !u32 {
        const off = self.currentOffset();
        var buf: [4]u8 = undefined;
        std.mem.writeInt(i32, &buf, v, .little);
        try self.bytes.appendSlice(self.allocator, &buf);
        return off;
    }

    fn emitU64(self: *X64Buffer, v: u64) !void {
        var buf: [8]u8 = undefined;
        std.mem.writeInt(u64, &buf, v, .little);
        try self.bytes.appendSlice(self.allocator, &buf);
    }

    fn emitRex(self: *X64Buffer, w: bool, r: u4, x: u4, b: u4, force: bool) !void {
        var rex: u8 = 0x40;
        if (w) rex |= 0x08;
        if (r >= 8) rex |= 0x04;
        if (x >= 8) rex |= 0x02;
        if (b >= 8) rex |= 0x01;
        if (rex != 0x40 or force) {
            try self.emitByte(rex);
        }
    }

    fn emitModRmReg(self: *X64Buffer, reg: u4, rm: u4) !void {
        const modrm: u8 = (0b11 << 6) | (@as(u8, @as(u3, @truncate(reg))) << 3) | @as(u3, @truncate(rm));
        try self.emitByte(modrm);
    }

    fn emitModRmDisp(self: *X64Buffer, reg: u4, base: abi.Gpr, disp: i32) !void {
        const base_raw = @backingInt(base);
        const base3: u3 = @truncate(base_raw);
        const reg3: u3 = @truncate(reg);
        const needs_sib = (base3 == 4); // rsp or r12

        if (disp == 0 and base3 != 5) { // rbp / r13 cannot use mod=00 without disp
            try self.emitByte((0b00 << 6) | (@as(u8, reg3) << 3) | base3);
            if (needs_sib) try self.emitByte(0x24);
        } else if (disp >= -128 and disp <= 127) {
            try self.emitByte((0b01 << 6) | (@as(u8, reg3) << 3) | base3);
            if (needs_sib) try self.emitByte(0x24);
            try self.emitByte(@bitCast(@as(i8, @intCast(disp))));
        } else {
            try self.emitByte((0b10 << 6) | (@as(u8, reg3) << 3) | base3);
            if (needs_sib) try self.emitByte(0x24);
            _ = try self.emitI32(disp);
        }
    }

    pub fn pushGpr(self: *X64Buffer, r: abi.Gpr) !void {
        const raw = @backingInt(r);
        try self.emitRex(false, 0, 0, raw, false);
        try self.emitByte(0x50 | @as(u8, @as(u3, @truncate(raw))));
    }

    pub fn popGpr(self: *X64Buffer, r: abi.Gpr) !void {
        const raw = @backingInt(r);
        try self.emitRex(false, 0, 0, raw, false);
        try self.emitByte(0x58 | @as(u8, @as(u3, @truncate(raw))));
    }

    pub fn movGpr(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitRex(w == .w64, s, 0, d, false);
        try self.emitByte(0x89);
        try self.emitModRmReg(s, d);
    }

    pub fn movImm32(self: *X64Buffer, dst: abi.Gpr, imm: u32) !void {
        const d = @backingInt(dst);
        try self.emitRex(false, 0, 0, d, false);
        try self.emitByte(0xb8 | @as(u8, @as(u3, @truncate(d))));
        _ = try self.emitI32(@bitCast(imm));
    }

    pub fn movImm64(self: *X64Buffer, dst: abi.Gpr, imm: u64) !void {
        if (imm <= std.math.maxInt(u32)) {
            try self.movImm32(dst, @truncate(imm));
            return;
        }
        const d = @backingInt(dst);
        try self.emitRex(true, 0, 0, d, false);
        try self.emitByte(0xb8 | @as(u8, @as(u3, @truncate(d))));
        try self.emitU64(imm);
    }

    pub fn movzx8(self: *X64Buffer, dst: abi.Gpr, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitRex(false, d, 0, s, s >= 4);
        try self.emitByte(0x0f);
        try self.emitByte(0xb6);
        try self.emitModRmReg(d, s);
    }

    pub fn movzx16(self: *X64Buffer, dst: abi.Gpr, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitRex(false, d, 0, s, false);
        try self.emitByte(0x0f);
        try self.emitByte(0xb7);
        try self.emitModRmReg(d, s);
    }

    pub fn movsx8(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitRex(w == .w64, d, 0, s, s >= 4);
        try self.emitByte(0x0f);
        try self.emitByte(0xbe);
        try self.emitModRmReg(d, s);
    }

    pub fn movsx16(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitRex(w == .w64, d, 0, s, false);
        try self.emitByte(0x0f);
        try self.emitByte(0xbf);
        try self.emitModRmReg(d, s);
    }

    pub fn movsxd(self: *X64Buffer, dst: abi.Gpr, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitRex(true, d, 0, s, false);
        try self.emitByte(0x63);
        try self.emitModRmReg(d, s);
    }

    pub fn leaDisp(self: *X64Buffer, dst: abi.Gpr, base: abi.Gpr, disp: i32) !void {
        const d = @backingInt(dst);
        const b = @backingInt(base);
        try self.emitRex(true, d, 0, b, false);
        try self.emitByte(0x8d);
        try self.emitModRmDisp(d, base, disp);
    }

    pub fn leaRipRel(self: *X64Buffer, dst: abi.Gpr, symbol_name: []const u8) !void {
        const d = @backingInt(dst);
        try self.emitRex(true, d, 0, 0, false);
        try self.emitByte(0x8d);
        try self.emitByte((@as(u8, @as(u3, @truncate(d))) << 3) | 0b101); // mod=00, rm=5 ([rip+disp32])
        const disp_off = try self.emitI32(0);
        try self.sym_fixups.append(self.allocator, .{
            .offset = disp_off,
            .kind = .x86_64_pc32,
            .symbol_name = symbol_name,
            .addend = -4,
        });
    }

    pub fn loadGpr(self: *X64Buffer, sz: MemSize, dst: abi.Gpr, base: abi.Gpr, disp: i32) !void {
        const d = @backingInt(dst);
        const b = @backingInt(base);
        switch (sz) {
            .b8 => {
                // Zero-extend 8-bit load into 32-bit GPR cleanly.
                try self.emitRex(false, d, 0, b, false);
                try self.emitByte(0x0f);
                try self.emitByte(0xb6);
            },
            .b16 => {
                // Zero-extend 16-bit load into 32-bit GPR cleanly.
                try self.emitRex(false, d, 0, b, false);
                try self.emitByte(0x0f);
                try self.emitByte(0xb7);
            },
            .b32 => {
                try self.emitRex(false, d, 0, b, false);
                try self.emitByte(0x8b);
            },
            .b64 => {
                try self.emitRex(true, d, 0, b, false);
                try self.emitByte(0x8b);
            },
        }
        try self.emitModRmDisp(d, base, disp);
    }

    pub fn storeGpr(self: *X64Buffer, sz: MemSize, base: abi.Gpr, disp: i32, src: abi.Gpr) !void {
        const s = @backingInt(src);
        const b = @backingInt(base);
        switch (sz) {
            .b8 => {
                try self.emitRex(false, s, 0, b, s >= 4);
                try self.emitByte(0x88);
            },
            .b16 => {
                try self.emitByte(0x66);
                try self.emitRex(false, s, 0, b, false);
                try self.emitByte(0x89);
            },
            .b32 => {
                try self.emitRex(false, s, 0, b, false);
                try self.emitByte(0x89);
            },
            .b64 => {
                try self.emitRex(true, s, 0, b, false);
                try self.emitByte(0x89);
            },
        }
        try self.emitModRmDisp(s, base, disp);
    }

    pub fn loadXmm(self: *X64Buffer, fw: FpWidth, dst: abi.Xmm, base: abi.Gpr, disp: i32) !void {
        const d = @backingInt(dst);
        const b = @backingInt(base);
        try self.emitByte(if (fw == .f64) 0xf2 else 0xf3);
        try self.emitRex(false, d, 0, b, false);
        try self.emitByte(0x0f);
        try self.emitByte(0x10);
        try self.emitModRmDisp(d, base, disp);
    }

    pub fn storeXmm(self: *X64Buffer, fw: FpWidth, base: abi.Gpr, disp: i32, src: abi.Xmm) !void {
        const s = @backingInt(src);
        const b = @backingInt(base);
        try self.emitByte(if (fw == .f64) 0xf2 else 0xf3);
        try self.emitRex(false, s, 0, b, false);
        try self.emitByte(0x0f);
        try self.emitByte(0x11);
        try self.emitModRmDisp(s, base, disp);
    }

    fn emitAluReg(self: *X64Buffer, w: Width, opcode: u8, dst: abi.Gpr, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitRex(w == .w64, s, 0, d, false);
        try self.emitByte(opcode);
        try self.emitModRmReg(s, d);
    }

    pub fn addGpr(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        try self.emitAluReg(w, 0x01, dst, src);
    }
    pub fn adcGpr(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        try self.emitAluReg(w, 0x11, dst, src);
    }
    pub fn subGpr(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        try self.emitAluReg(w, 0x29, dst, src);
    }
    pub fn sbbGpr(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        try self.emitAluReg(w, 0x19, dst, src);
    }
    pub fn andGpr(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        try self.emitAluReg(w, 0x21, dst, src);
    }
    pub fn orGpr(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        try self.emitAluReg(w, 0x09, dst, src);
    }
    pub fn xorGpr(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        try self.emitAluReg(w, 0x31, dst, src);
    }
    pub fn cmpGpr(self: *X64Buffer, w: Width, lhs: abi.Gpr, rhs: abi.Gpr) !void {
        try self.emitAluReg(w, 0x39, lhs, rhs);
    }
    pub fn testGpr(self: *X64Buffer, w: Width, lhs: abi.Gpr, rhs: abi.Gpr) !void {
        try self.emitAluReg(w, 0x85, lhs, rhs);
    }

    fn emitAluImm32(self: *X64Buffer, w: Width, subop: u4, dst: abi.Gpr, imm: i32) !void {
        const d = @backingInt(dst);
        try self.emitRex(w == .w64, 0, 0, d, false);
        if (imm >= -128 and imm <= 127) {
            try self.emitByte(0x83);
            try self.emitModRmReg(subop, d);
            try self.emitByte(@bitCast(@as(i8, @intCast(imm))));
        } else {
            try self.emitByte(0x81);
            try self.emitModRmReg(subop, d);
            _ = try self.emitI32(imm);
        }
    }

    pub fn addImm32(self: *X64Buffer, w: Width, dst: abi.Gpr, imm: i32) !void {
        try self.emitAluImm32(w, 0, dst, imm);
    }
    pub fn subImm32(self: *X64Buffer, w: Width, dst: abi.Gpr, imm: i32) !void {
        try self.emitAluImm32(w, 5, dst, imm);
    }
    pub fn cmpImm32(self: *X64Buffer, w: Width, dst: abi.Gpr, imm: i32) !void {
        try self.emitAluImm32(w, 7, dst, imm);
    }
    pub fn andImm32(self: *X64Buffer, w: Width, dst: abi.Gpr, imm: i32) !void {
        try self.emitAluImm32(w, 4, dst, imm);
    }
    pub fn orImm32(self: *X64Buffer, w: Width, dst: abi.Gpr, imm: i32) !void {
        try self.emitAluImm32(w, 1, dst, imm);
    }
    pub fn xorImm32(self: *X64Buffer, w: Width, dst: abi.Gpr, imm: i32) !void {
        try self.emitAluImm32(w, 6, dst, imm);
    }

    fn emitShiftImm(self: *X64Buffer, w: Width, subop: u4, dst: abi.Gpr, amount: u6) !void {
        const d = @backingInt(dst);
        try self.emitRex(w == .w64, 0, 0, d, false);
        try self.emitByte(0xc1);
        try self.emitModRmReg(subop, d);
        try self.emitByte(amount);
    }
    pub fn shlImm(self: *X64Buffer, w: Width, dst: abi.Gpr, amount: u6) !void {
        try self.emitShiftImm(w, 4, dst, amount);
    }
    pub fn shrImm(self: *X64Buffer, w: Width, dst: abi.Gpr, amount: u6) !void {
        try self.emitShiftImm(w, 5, dst, amount);
    }
    pub fn sarImm(self: *X64Buffer, w: Width, dst: abi.Gpr, amount: u6) !void {
        try self.emitShiftImm(w, 7, dst, amount);
    }

    /// Unsigned `mul r/m`: rdx:rax = rax * src (CF = OF = high half nonzero).
    pub fn mulGpr(self: *X64Buffer, w: Width, src: abi.Gpr) !void {
        const d = @backingInt(src);
        try self.emitRex(w == .w64, 0, 0, d, false);
        try self.emitByte(0xf7);
        try self.emitModRmReg(4, d);
    }

    pub fn imulGpr(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitRex(w == .w64, d, 0, s, false);
        try self.emitByte(0x0f);
        try self.emitByte(0xaf);
        try self.emitModRmReg(d, s);
    }

    pub fn negGpr(self: *X64Buffer, w: Width, dst: abi.Gpr) !void {
        const d = @backingInt(dst);
        try self.emitRex(w == .w64, 0, 0, d, false);
        try self.emitByte(0xf7);
        try self.emitModRmReg(3, d);
    }

    pub fn notGpr(self: *X64Buffer, w: Width, dst: abi.Gpr) !void {
        const d = @backingInt(dst);
        try self.emitRex(w == .w64, 0, 0, d, false);
        try self.emitByte(0xf7);
        try self.emitModRmReg(2, d);
    }

    fn emitShiftCl(self: *X64Buffer, w: Width, subop: u4, dst: abi.Gpr) !void {
        const d = @backingInt(dst);
        try self.emitRex(w == .w64, 0, 0, d, false);
        try self.emitByte(0xd3);
        try self.emitModRmReg(subop, d);
    }

    pub fn shlCl(self: *X64Buffer, w: Width, dst: abi.Gpr) !void {
        try self.emitShiftCl(w, 4, dst);
    }
    pub fn shrCl(self: *X64Buffer, w: Width, dst: abi.Gpr) !void {
        try self.emitShiftCl(w, 5, dst);
    }
    pub fn sarCl(self: *X64Buffer, w: Width, dst: abi.Gpr) !void {
        try self.emitShiftCl(w, 7, dst);
    }
    pub fn rolCl(self: *X64Buffer, w: Width, dst: abi.Gpr) !void {
        try self.emitShiftCl(w, 0, dst);
    }
    pub fn rorCl(self: *X64Buffer, w: Width, dst: abi.Gpr) !void {
        try self.emitShiftCl(w, 1, dst);
    }

    /// `rol/ror ax|al, cl`: 8/16-bit rotates need the operand-sized form, a 32-bit rotate
    /// would carry bits through positions [bits, 32). Only `rax` is accepted (no REX needed).
    pub const NarrowWidth = enum { b8, b16 };
    pub fn rotNarrowRaxCl(self: *X64Buffer, nw: NarrowWidth, right: bool) !void {
        const subop: u8 = if (right) 1 else 0;
        switch (nw) {
            .b16 => {
                try self.emitByte(0x66);
                try self.emitByte(0xd3);
            },
            .b8 => try self.emitByte(0xd2),
        }
        try self.emitByte(0xc0 | (subop << 3));
    }

    /// `rol/ror r8|r16, cl` on any GPR (REX forced for spl/bpl/sil/dil byte forms).
    pub fn rotNarrowCl(self: *X64Buffer, nw: NarrowWidth, right: bool, dst: abi.Gpr) !void {
        const d = @backingInt(dst);
        const subop: u4 = if (right) 1 else 0;
        switch (nw) {
            .b16 => {
                try self.emitByte(0x66);
                try self.emitRex(false, 0, 0, d, false);
                try self.emitByte(0xd3);
            },
            .b8 => {
                try self.emitRex(false, 0, 0, d, d >= 4);
                try self.emitByte(0xd2);
            },
        }
        try self.emitModRmReg(subop, d);
    }

    /// `cmp r/m8, r8` / `cmp r/m16, r16`: operand-sized compare for 8/16-bit values.
    pub fn cmpGprNarrow(self: *X64Buffer, nw: NarrowWidth, lhs: abi.Gpr, rhs: abi.Gpr) !void {
        const l = @backingInt(lhs);
        const r = @backingInt(rhs);
        switch (nw) {
            .b16 => {
                try self.emitByte(0x66);
                try self.emitRex(false, r, 0, l, false);
                try self.emitByte(0x39);
            },
            .b8 => {
                try self.emitRex(false, r, 0, l, l >= 4 or r >= 4);
                try self.emitByte(0x38);
            },
        }
        try self.emitModRmReg(r, l);
    }

    pub fn cdq(self: *X64Buffer) !void {
        try self.emitByte(0x99);
    }
    pub fn cqo(self: *X64Buffer) !void {
        try self.emitByte(0x48);
        try self.emitByte(0x99);
    }

    pub fn idivGpr(self: *X64Buffer, w: Width, divisor: abi.Gpr) !void {
        const d = @backingInt(divisor);
        try self.emitRex(w == .w64, 0, 0, d, false);
        try self.emitByte(0xf7);
        try self.emitModRmReg(7, d);
    }

    pub fn divGpr(self: *X64Buffer, w: Width, divisor: abi.Gpr) !void {
        const d = @backingInt(divisor);
        try self.emitRex(w == .w64, 0, 0, d, false);
        try self.emitByte(0xf7);
        try self.emitModRmReg(6, d);
    }

    pub fn setcc(self: *X64Buffer, cond: Cond, dst: abi.Gpr) !void {
        const d = @backingInt(dst);
        try self.emitRex(false, 0, 0, d, d >= 4);
        try self.emitByte(0x0f);
        try self.emitByte(0x90 | @as(u8, @backingInt(cond)));
        try self.emitModRmReg(0, d);
    }

    pub fn cmovcc(self: *X64Buffer, w: Width, cond: Cond, dst: abi.Gpr, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitRex(w == .w64, d, 0, s, false);
        try self.emitByte(0x0f);
        try self.emitByte(0x40 | @as(u8, @backingInt(cond)));
        try self.emitModRmReg(d, s);
    }

    pub fn bswap(self: *X64Buffer, w: Width, dst: abi.Gpr) !void {
        const d = @backingInt(dst);
        try self.emitRex(w == .w64, 0, 0, d, false);
        try self.emitByte(0x0f);
        try self.emitByte(0xc8 | @as(u8, @as(u3, @truncate(d))));
    }

    pub fn lzcnt(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitByte(0xf3);
        try self.emitRex(w == .w64, d, 0, s, false);
        try self.emitByte(0x0f);
        try self.emitByte(0xbd);
        try self.emitModRmReg(d, s);
    }

    /// `bsr dst, src` (baseline, no LZCNT): index of the highest set bit; dst undefined if src = 0.
    pub fn bsr(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitRex(w == .w64, d, 0, s, false);
        try self.emitByte(0x0f);
        try self.emitByte(0xbd);
        try self.emitModRmReg(d, s);
    }

    /// `bsf dst, src` (baseline, no BMI1): index of the lowest set bit; dst undefined if src = 0.
    pub fn bsf(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitRex(w == .w64, d, 0, s, false);
        try self.emitByte(0x0f);
        try self.emitByte(0xbc);
        try self.emitModRmReg(d, s);
    }

    pub fn tzcnt(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitByte(0xf3);
        try self.emitRex(w == .w64, d, 0, s, false);
        try self.emitByte(0x0f);
        try self.emitByte(0xbc);
        try self.emitModRmReg(d, s);
    }

    pub fn popcnt(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitByte(0xf3);
        try self.emitRex(w == .w64, d, 0, s, false);
        try self.emitByte(0x0f);
        try self.emitByte(0xb8);
        try self.emitModRmReg(d, s);
    }

    // --- Scalar SSE2 FP ---

    fn emitSseScalar(self: *X64Buffer, fw: FpWidth, opcode: u8, dst: abi.Xmm, src: abi.Xmm) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitByte(if (fw == .f64) 0xf2 else 0xf3);
        try self.emitRex(false, d, 0, s, false);
        try self.emitByte(0x0f);
        try self.emitByte(opcode);
        try self.emitModRmReg(d, s);
    }

    pub fn movFp(self: *X64Buffer, fw: FpWidth, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSseScalar(fw, 0x10, dst, src);
    }
    pub fn addFp(self: *X64Buffer, fw: FpWidth, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSseScalar(fw, 0x58, dst, src);
    }
    pub fn subFp(self: *X64Buffer, fw: FpWidth, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSseScalar(fw, 0x5c, dst, src);
    }
    pub fn mulFp(self: *X64Buffer, fw: FpWidth, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSseScalar(fw, 0x59, dst, src);
    }
    pub fn divFp(self: *X64Buffer, fw: FpWidth, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSseScalar(fw, 0x5e, dst, src);
    }
    pub fn sqrtFp(self: *X64Buffer, fw: FpWidth, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSseScalar(fw, 0x51, dst, src);
    }

    pub fn ucomis(self: *X64Buffer, fw: FpWidth, lhs: abi.Xmm, rhs: abi.Xmm) !void {
        const l = @backingInt(lhs);
        const r = @backingInt(rhs);
        if (fw == .f64) try self.emitByte(0x66);
        try self.emitRex(false, l, 0, r, false);
        try self.emitByte(0x0f);
        try self.emitByte(0x2e);
        try self.emitModRmReg(l, r);
    }

    pub fn cvtsi2s(self: *X64Buffer, fw: FpWidth, int_w: Width, dst: abi.Xmm, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitByte(if (fw == .f64) 0xf2 else 0xf3);
        try self.emitRex(int_w == .w64, d, 0, s, false);
        try self.emitByte(0x0f);
        try self.emitByte(0x2a);
        try self.emitModRmReg(d, s);
    }

    pub fn cvttfp2si(self: *X64Buffer, int_w: Width, fw: FpWidth, dst: abi.Gpr, src: abi.Xmm) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitByte(if (fw == .f64) 0xf2 else 0xf3);
        try self.emitRex(int_w == .w64, d, 0, s, false);
        try self.emitByte(0x0f);
        try self.emitByte(0x2c);
        try self.emitModRmReg(d, s);
    }

    pub fn cvtss2sd(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSseScalar(.f32, 0x5a, dst, src);
    }

    pub fn cvtsd2ss(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSseScalar(.f64, 0x5a, dst, src);
    }

    pub fn movGprToXmm(self: *X64Buffer, w: Width, dst: abi.Xmm, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitByte(0x66);
        try self.emitRex(w == .w64, d, 0, s, false);
        try self.emitByte(0x0f);
        try self.emitByte(0x6e);
        try self.emitModRmReg(d, s);
    }

    pub fn movXmmToGpr(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Xmm) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitByte(0x66);
        try self.emitRex(w == .w64, s, 0, d, false);
        try self.emitByte(0x0f);
        try self.emitByte(0x7e);
        try self.emitModRmReg(s, d);
    }

    pub fn xorFp(self: *X64Buffer, fw: FpWidth, dst: abi.Xmm, src: abi.Xmm) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        if (fw == .f64) try self.emitByte(0x66);
        try self.emitRex(false, d, 0, s, false);
        try self.emitByte(0x0f);
        try self.emitByte(0x57);
        try self.emitModRmReg(d, s);
    }

    // --- Control / Trap ---

    pub fn jmpRel32(self: *X64Buffer, target_block: u32) !void {
        try self.emitByte(0xe9);
        const disp_off = try self.emitI32(0);
        try self.branch_fixups.append(self.allocator, .{
            .disp_offset = disp_off,
            .kind = .jmp32,
            .target_block = target_block,
        });
    }

    pub fn jccRel32(self: *X64Buffer, cond: Cond, target_block: u32) !void {
        try self.emitByte(0x0f);
        try self.emitByte(0x80 | @as(u8, @backingInt(cond)));
        const disp_off = try self.emitI32(0);
        try self.branch_fixups.append(self.allocator, .{
            .disp_offset = disp_off,
            .kind = .jcc32,
            .target_block = target_block,
            .cond = cond,
        });
    }

    pub fn jmpRel32LocalPlaceholder(self: *X64Buffer) !u32 {
        try self.emitByte(0xe9);
        return self.emitI32(0);
    }

    pub fn jccRel32LocalPlaceholder(self: *X64Buffer, cond: Cond) !u32 {
        try self.emitByte(0x0f);
        try self.emitByte(0x80 | @as(u8, @backingInt(cond)));
        return self.emitI32(0);
    }

    pub fn patchRel32At(self: *X64Buffer, disp_off: u32, target_off: u32) void {
        const next_pc: i64 = @as(i64, disp_off) + 4;
        const delta: i32 = @intCast(@as(i64, target_off) - next_pc);
        std.mem.writeInt(i32, self.bytes.items[disp_off..][0..4], delta, .little);
    }

    pub fn patchBranches(self: *X64Buffer, block_offsets: []const u32) void {
        for (self.branch_fixups.items) |bf| {
            self.patchRel32At(bf.disp_offset, block_offsets[bf.target_block]);
        }
    }

    pub fn callRel32(self: *X64Buffer, symbol_name: []const u8) !void {
        try self.emitByte(0xe8);
        const disp_off = try self.emitI32(0);
        try self.sym_fixups.append(self.allocator, .{
            .offset = disp_off,
            .kind = .x86_64_plt32,
            .symbol_name = symbol_name,
            .addend = -4,
        });
    }

    pub fn callReg(self: *X64Buffer, r: abi.Gpr) !void {
        const raw = @backingInt(r);
        try self.emitRex(false, 0, 0, raw, false);
        try self.emitByte(0xff);
        try self.emitModRmReg(2, raw);
    }

    pub fn ret(self: *X64Buffer) !void {
        try self.emitByte(0xc3);
    }

    pub fn ud2(self: *X64Buffer) !void {
        try self.emitByte(0x0f);
        try self.emitByte(0x0b);
    }

    pub fn nop(self: *X64Buffer) !void {
        try self.emitByte(0x90);
    }

    pub fn mfence(self: *X64Buffer) !void {
        try self.emitByte(0x0f);
        try self.emitByte(0xae);
        try self.emitByte(0xf0);
    }

    fn emitAtomicMemReg(self: *X64Buffer, comptime is_lock: bool, sz: MemSize, opcode_8: u8, opcode_w: u8, map0f: bool, base: abi.Gpr, reg: abi.Gpr) !void {
        const r_raw = @backingInt(reg);
        const b_raw = @backingInt(base);
        switch (sz) {
            .b8 => {
                if (is_lock) try self.emitByte(0xf0);
                try self.emitRex(false, r_raw, 0, b_raw, r_raw >= 4 or b_raw >= 4);
                if (map0f) try self.emitByte(0x0f);
                try self.emitByte(opcode_8);
            },
            .b16 => {
                try self.emitByte(0x66);
                if (is_lock) try self.emitByte(0xf0);
                try self.emitRex(false, r_raw, 0, b_raw, false);
                if (map0f) try self.emitByte(0x0f);
                try self.emitByte(opcode_w);
            },
            .b32 => {
                if (is_lock) try self.emitByte(0xf0);
                try self.emitRex(false, r_raw, 0, b_raw, false);
                if (map0f) try self.emitByte(0x0f);
                try self.emitByte(opcode_w);
            },
            .b64 => {
                if (is_lock) try self.emitByte(0xf0);
                try self.emitRex(true, r_raw, 0, b_raw, false);
                if (map0f) try self.emitByte(0x0f);
                try self.emitByte(opcode_w);
            },
        }
        try self.emitModRmDisp(r_raw, base, 0);
    }

    pub fn xchgMemReg(self: *X64Buffer, sz: MemSize, base: abi.Gpr, reg: abi.Gpr) !void {
        try self.emitAtomicMemReg(false, sz, 0x86, 0x87, false, base, reg);
    }

    pub fn lockXaddMemReg(self: *X64Buffer, sz: MemSize, base: abi.Gpr, reg: abi.Gpr) !void {
        try self.emitAtomicMemReg(true, sz, 0xc0, 0xc1, true, base, reg);
    }

    pub fn lockCmpxchgMemReg(self: *X64Buffer, sz: MemSize, base: abi.Gpr, reg: abi.Gpr) !void {
        try self.emitAtomicMemReg(true, sz, 0xb0, 0xb1, true, base, reg);
    }

    // --- SSE2 / SSE4.1 128-bit ---

    fn emitSseRegRm(self: *X64Buffer, pp: ?u8, map_byte2: ?u8, opcode: u8, reg: u4, rm: u4) !void {
        if (pp) |p| try self.emitByte(p);
        try self.emitRex(false, reg, 0, rm, false);
        try self.emitByte(0x0f);
        if (map_byte2) |m2| try self.emitByte(m2);
        try self.emitByte(opcode);
        try self.emitModRmReg(reg, rm);
    }

    /// Any 66-prefixed packed-integer or packed-FP reg,reg operation (`map_byte2` 0x38 for SSSE3/SSE4).
    pub fn sse66(self: *X64Buffer, map_byte2: ?u8, opcode: u8, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSseRegRm(0x66, map_byte2, opcode, @backingInt(dst), @backingInt(src));
    }
    /// Unprefixed packed-single reg,reg operation (0F opcode).
    pub fn ssePs(self: *X64Buffer, opcode: u8, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSseRegRm(null, null, opcode, @backingInt(dst), @backingInt(src));
    }
    /// PEXTRW r32, xmm, imm8 (SSE2): zero-extended 16-bit lane.
    pub fn pextrw(self: *X64Buffer, dst: abi.Gpr, src: abi.Xmm, lane: u8) !void {
        try self.emitSseRegRm(0x66, null, 0xc5, @backingInt(dst), @backingInt(src));
        try self.emitByte(lane);
    }
    /// PINSRW xmm, r32, imm8 (SSE2).
    pub fn pinsrw(self: *X64Buffer, dst: abi.Xmm, src: abi.Gpr, lane: u8) !void {
        try self.emitSseRegRm(0x66, null, 0xc4, @backingInt(dst), @backingInt(src));
        try self.emitByte(lane);
    }
    /// PMOVMSKB r32, xmm (SSE2).
    pub fn pmovmskb(self: *X64Buffer, dst: abi.Gpr, src: abi.Xmm) !void {
        try self.emitSseRegRm(0x66, null, 0xd7, @backingInt(dst), @backingInt(src));
    }
    pub const PackedShift = enum { srlw, sraw, sllw, srld, srad, slld, srlq, sllq, srldq, slldq };
    /// Packed shift by immediate (SSE2 66 0F 71/72/73 /n ib).
    pub fn psImm(self: *X64Buffer, kind: PackedShift, dst: abi.Xmm, amount: u8) !void {
        const op: u8, const sub: u4 = switch (kind) {
            .srlw => .{ 0x71, 2 },
            .sraw => .{ 0x71, 4 },
            .sllw => .{ 0x71, 6 },
            .srld => .{ 0x72, 2 },
            .srad => .{ 0x72, 4 },
            .slld => .{ 0x72, 6 },
            .srlq => .{ 0x73, 2 },
            .sllq => .{ 0x73, 6 },
            .srldq => .{ 0x73, 3 },
            .slldq => .{ 0x73, 7 },
        };
        try self.emitSseRegRm(0x66, null, op, sub, @backingInt(dst));
        try self.emitByte(amount);
    }
    /// CMPPS/CMPPD with an explicit predicate (0 eq, 1 lt, 2 le, 3 unord, 4 neq, 5 nlt, 6 nle, 7 ord).
    pub fn cmpPacked(self: *X64Buffer, fw: FpWidth, dst: abi.Xmm, src: abi.Xmm, pred: u8) !void {
        try self.emitSseRegRm(if (fw == .f64) 0x66 else null, null, 0xc2, @backingInt(dst), @backingInt(src));
        try self.emitByte(pred);
    }

    fn emitSsePacked(self: *X64Buffer, pp: ?u8, map_byte2: ?u8, opcode: u8, dst: abi.Xmm, src: abi.Xmm) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        if (pp) |p| try self.emitByte(p);
        try self.emitRex(false, d, 0, s, false);
        try self.emitByte(0x0f);
        if (map_byte2) |m2| try self.emitByte(m2);
        try self.emitByte(opcode);
        try self.emitModRmReg(d, s);
    }

    pub fn movdquLoad(self: *X64Buffer, dst: abi.Xmm, base: abi.Gpr, disp: i32) !void {
        const d = @backingInt(dst);
        try self.emitByte(0xf3);
        try self.emitRex(false, d, 0, @backingInt(base), false);
        try self.emitByte(0x0f);
        try self.emitByte(0x6f);
        try self.emitModRmDisp(d, base, disp);
    }

    pub fn movdquStore(self: *X64Buffer, base: abi.Gpr, disp: i32, src: abi.Xmm) !void {
        const s = @backingInt(src);
        try self.emitByte(0xf3);
        try self.emitRex(false, s, 0, @backingInt(base), false);
        try self.emitByte(0x0f);
        try self.emitByte(0x7f);
        try self.emitModRmDisp(s, base, disp);
    }

    pub fn movdqaReg(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0x6f, dst, src);
    }

    pub fn paddb(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0xfc, dst, src);
    }
    pub fn paddw(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0xfd, dst, src);
    }
    pub fn paddd(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0xfe, dst, src);
    }
    pub fn paddq(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0xd4, dst, src);
    }
    pub fn psubb(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0xf8, dst, src);
    }
    pub fn psubw(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0xf9, dst, src);
    }
    pub fn psubd(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0xfa, dst, src);
    }
    pub fn psubq(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0xfb, dst, src);
    }
    pub fn pmullw(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0xd5, dst, src);
    }
    pub fn pmulld(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, 0x38, 0x40, dst, src);
    }
    pub fn pand(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0xdb, dst, src);
    }
    /// SSE4.1 ROUNDSS/ROUNDSD with explicit rounding mode (bit 3 set: no precision exception).
    pub fn roundScalar(self: *X64Buffer, fw: FpWidth, dst: abi.Xmm, src: abi.Xmm, imm8: u8) !void {
        try self.emitSsePacked(0x66, 0x3a, if (fw == .f64) 0x0b else 0x0a, dst, src);
        try self.emitByte(imm8);
    }
    /// dst = ~dst & src
    pub fn pandn(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0xdf, dst, src);
    }
    /// CMPPS/CMPPD with predicate 3 (UNORD): lanes where either operand is NaN become all ones.
    pub fn cmpUnordPacked(self: *X64Buffer, fw: FpWidth, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(if (fw == .f64) 0x66 else null, null, 0xc2, dst, src);
        try self.emitByte(0x03);
    }
    pub fn por(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0xeb, dst, src);
    }
    pub fn pxor(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0xef, dst, src);
    }

    pub fn addps(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(null, null, 0x58, dst, src);
    }
    pub fn subps(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(null, null, 0x5c, dst, src);
    }
    pub fn mulps(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(null, null, 0x59, dst, src);
    }
    pub fn divps(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(null, null, 0x5e, dst, src);
    }
    pub fn sqrtps(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(null, null, 0x51, dst, src);
    }
    pub fn minps(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(null, null, 0x5d, dst, src);
    }
    pub fn maxps(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(null, null, 0x5f, dst, src);
    }
    pub fn addpd(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0x58, dst, src);
    }
    pub fn subpd(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0x5c, dst, src);
    }
    pub fn mulpd(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0x59, dst, src);
    }
    pub fn divpd(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0x5e, dst, src);
    }
    pub fn sqrtpd(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0x51, dst, src);
    }
    pub fn minpd(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0x5d, dst, src);
    }
    pub fn maxpd(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0x5f, dst, src);
    }
    pub fn cvtdq2ps(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(null, null, 0x5b, dst, src);
    }
    pub fn pshufd(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm, imm8: u8) !void {
        try self.emitSsePacked(0x66, null, 0x70, dst, src);
        try self.emitByte(imm8);
    }
    pub fn shufps(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm, imm8: u8) !void {
        try self.emitSsePacked(null, null, 0xc6, dst, src);
        try self.emitByte(imm8);
    }
    pub fn shufpd(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm, imm8: u8) !void {
        try self.emitSsePacked(0x66, null, 0xc6, dst, src);
        try self.emitByte(imm8);
    }
    pub fn punpcklqdq(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0x6c, dst, src);
    }
    pub fn punpckhqdq(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0x6d, dst, src);
    }

    // --- VEX (AVX / AVX2 / FMA) 128-bit & 256-bit ---

    fn emitVex(self: *X64Buffer, w: bool, l_256: bool, pp: u2, map_sel: u5, reg: u4, vvvv: u4, rm: u4) !void {
        const r_n: u8 = if (reg < 8) 1 else 0;
        const x_n: u8 = 1;
        const b_n: u8 = if (rm < 8) 1 else 0;
        const vvvv_n: u8 = @as(u4, ~vvvv);
        const l_bit: u8 = if (l_256) 1 else 0;

        if (map_sel == 1 and !w and b_n == 1) {
            try self.emitByte(0xc5);
            try self.emitByte((r_n << 7) | (vvvv_n << 3) | (l_bit << 2) | pp);
        } else {
            const w_bit: u8 = if (w) 1 else 0;
            try self.emitByte(0xc4);
            try self.emitByte((r_n << 7) | (x_n << 6) | (b_n << 5) | map_sel);
            try self.emitByte((w_bit << 7) | (vvvv_n << 3) | (l_bit << 2) | pp);
        }
    }

    pub fn vmovdquLoad256(self: *X64Buffer, dst: abi.Xmm, base: abi.Gpr, disp: i32) !void {
        const d = @backingInt(dst);
        try self.emitVex(false, true, 2, 1, d, 0, @backingInt(base));
        try self.emitByte(0x6f);
        try self.emitModRmDisp(d, base, disp);
    }

    pub fn vmovdquStore256(self: *X64Buffer, base: abi.Gpr, disp: i32, src: abi.Xmm) !void {
        const s = @backingInt(src);
        try self.emitVex(false, true, 2, 1, s, 0, @backingInt(base));
        try self.emitByte(0x7f);
        try self.emitModRmDisp(s, base, disp);
    }

    pub fn vmovdqaReg256(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitVex(false, true, 1, 1, d, 0, s);
        try self.emitByte(0x6f);
        try self.emitModRmReg(d, s);
    }

    fn emitVexReg3(self: *X64Buffer, w: bool, l_256: bool, pp: u2, map_sel: u5, opcode: u8, dst: abi.Xmm, src1: abi.Xmm, src2: abi.Xmm) !void {
        const d = @backingInt(dst);
        const s1 = @backingInt(src1);
        const s2 = @backingInt(src2);
        try self.emitVex(w, l_256, pp, map_sel, d, s1, s2);
        try self.emitByte(opcode);
        try self.emitModRmReg(d, s2);
    }

    pub fn vaddps256(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 0, 1, 0x58, dst, s1, s2);
    }
    pub fn vsubps256(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 0, 1, 0x5c, dst, s1, s2);
    }
    pub fn vmulps256(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 0, 1, 0x59, dst, s1, s2);
    }
    pub fn vdivps256(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 0, 1, 0x5e, dst, s1, s2);
    }
    pub fn vsqrtps256(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 0, 1, 0x51, dst, .xmm0, src);
    }

    pub fn vaddpd256(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 1, 0x58, dst, s1, s2);
    }
    pub fn vsubpd256(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 1, 0x5c, dst, s1, s2);
    }
    pub fn vmulpd256(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 1, 0x59, dst, s1, s2);
    }
    pub fn vdivpd256(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 1, 0x5e, dst, s1, s2);
    }
    pub fn vsqrtpd256(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 1, 0x51, dst, .xmm0, src);
    }

    pub fn vpaddd256(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 1, 0xfe, dst, s1, s2);
    }
    pub fn vpsubd256(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 1, 0xfa, dst, s1, s2);
    }
    pub fn vpmulld256(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 2, 0x40, dst, s1, s2);
    }
    pub fn vpaddq256(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 1, 0xd4, dst, s1, s2);
    }
    pub fn vpsubq256(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 1, 0xfb, dst, s1, s2);
    }
    pub fn vpand256(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 1, 0xdb, dst, s1, s2);
    }
    pub fn vpor256(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 1, 0xeb, dst, s1, s2);
    }
    pub fn vpxor256(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 1, 0xef, dst, s1, s2);
    }

    pub fn vfmadd213ps(self: *X64Buffer, l_256: bool, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, l_256, 1, 2, 0xa8, dst, s1, s2);
    }
    pub fn vfmadd213pd(self: *X64Buffer, l_256: bool, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(true, l_256, 1, 2, 0xa8, dst, s1, s2);
    }
    /// dst = s1 * s2 + dst (VFMADD231PS/PD).
    pub fn vfmadd231(self: *X64Buffer, is64: bool, l_256: bool, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(is64, l_256, 1, 2, 0xb8, dst, s1, s2);
    }

    pub fn vbroadcastss256(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 2, 0x18, dst, .xmm0, src);
    }
    pub fn vbroadcastsd256(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 2, 0x19, dst, .xmm0, src);
    }
    pub fn vpbroadcastd256(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 2, 0x58, dst, .xmm0, src);
    }
    pub fn vpbroadcastq256(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 2, 0x59, dst, .xmm0, src);
    }

    pub fn vextracti128(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm, lane: u1) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitVex(false, true, 1, 3, s, 0, d);
        try self.emitByte(0x39);
        try self.emitModRmReg(s, d);
        try self.emitByte(lane);
    }

    pub fn vinserti128(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm, lane: u1) !void {
        try self.emitVexReg3(false, true, 1, 3, 0x38, dst, s1, s2);
        try self.emitByte(lane);
    }

    pub fn vextractf128(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm, lane: u1) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        try self.emitVex(false, true, 1, 3, s, 0, d);
        try self.emitByte(0x19);
        try self.emitModRmReg(s, d);
        try self.emitByte(lane);
    }

    pub fn vinsertf128(self: *X64Buffer, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm, lane: u1) !void {
        try self.emitVexReg3(false, true, 1, 3, 0x18, dst, s1, s2);
        try self.emitByte(lane);
    }

    pub fn vzeroupper(self: *X64Buffer) !void {
        try self.emitByte(0xc5);
        try self.emitByte(0xf8);
        try self.emitByte(0x77);
    }
};

test "x86-64 binary instruction-byte goldens verified against clang/objdump" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();

    try xb.pushGpr(.rbp); // 55
    try xb.movGpr(.w64, .rbp, .rsp); // 48 89 e5
    try xb.popGpr(.rbp); // 5d
    try xb.addGpr(.w64, .rdi, .rsi); // 48 01 f7
    try xb.imulGpr(.w64, .rdi, .rsi); // 48 0f af fe
    try xb.idivGpr(.w64, .rcx); // 48 f7 f9
    try xb.movFp(.f64, .xmm0, .xmm1); // f2 0f 10 c1
    try xb.addFp(.f64, .xmm0, .xmm1); // f2 0f 58 c1
    try xb.loadGpr(.b8, .rdx, .r12, 0); // 41 0f b6 14 24
    try xb.storeGpr(.b8, .rsp, 0, .rax); // 88 04 24
    try xb.leaDisp(.rdi, .rbp, -32); // 48 8d 7d e0
    try xb.leaRipRel(.rax, "sym"); // 48 8d 05 00 00 00 00
    try xb.shlCl(.w64, .rax); // 48 d3 e0
    try xb.lzcnt(.w64, .rax, .rsi); // f3 48 0f bd c6
    try xb.popcnt(.w64, .rax, .rsi); // f3 48 0f b8 c6
    try xb.bswap(.w64, .rax); // 48 0f c8
    try xb.cqo(); // 48 99
    try xb.ucomis(.f64, .xmm0, .xmm1); // 66 0f 2e c1
    try xb.cvtsi2s(.f64, .w64, .xmm0, .rax); // f2 48 0f 2a c0
    try xb.cvttfp2si(.w64, .f64, .rax, .xmm0); // f2 48 0f 2c c0
    try xb.movGprToXmm(.w64, .xmm0, .rax); // 66 48 0f 6e c0
    try xb.movXmmToGpr(.w64, .rax, .xmm0); // 66 48 0f 7e c0
    try xb.ud2(); // 0f 0b
    try xb.callReg(.r11); // 41 ff d3
    try xb.ret(); // c3

    const expected = [_]u8{
        0x55,
        0x48,
        0x89,
        0xe5,
        0x5d,
        0x48,
        0x01,
        0xf7,
        0x48,
        0x0f,
        0xaf,
        0xfe,
        0x48,
        0xf7,
        0xf9,
        0xf2,
        0x0f,
        0x10,
        0xc1,
        0xf2,
        0x0f,
        0x58,
        0xc1,
        0x41,
        0x0f,
        0xb6,
        0x14,
        0x24,
        0x88,
        0x04,
        0x24,
        0x48,
        0x8d,
        0x7d,
        0xe0,
        0x48,
        0x8d,
        0x05,
        0x00,
        0x00,
        0x00,
        0x00,
        0x48,
        0xd3,
        0xe0,
        0xf3,
        0x48,
        0x0f,
        0xbd,
        0xc6,
        0xf3,
        0x48,
        0x0f,
        0xb8,
        0xc6,
        0x48,
        0x0f,
        0xc8,
        0x48,
        0x99,
        0x66,
        0x0f,
        0x2e,
        0xc1,
        0xf2,
        0x48,
        0x0f,
        0x2a,
        0xc0,
        0xf2,
        0x48,
        0x0f,
        0x2c,
        0xc0,
        0x66,
        0x48,
        0x0f,
        0x6e,
        0xc0,
        0x66,
        0x48,
        0x0f,
        0x7e,
        0xc0,
        0x0f,
        0x0b,
        0x41,
        0xff,
        0xd3,
        0xc3,
    };
    try std.testing.expectEqualSlices(u8, &expected, xb.bytes.items);
    try std.testing.expectEqual(@as(usize, 1), xb.sym_fixups.items.len);
}

test "x86-64 SSE2, AVX, AVX2, and FMA instruction-byte goldens verified against clang/objdump" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();

    try xb.movdquLoad(.xmm0, .rdi, 0); // f3 0f 6f 07
    try xb.movdquStore(.rdi, 0, .xmm0); // f3 0f 7f 07
    try xb.movdquLoad(.xmm8, .rbp, -16); // f3 44 0f 6f 45 f0
    try xb.movdquStore(.rbp, -16, .xmm8); // f3 44 0f 7f 45 f0
    try xb.movdqaReg(.xmm0, .xmm1); // 66 0f 6f c1
    try xb.movdqaReg(.xmm8, .xmm9); // 66 45 0f 6f c1
    try xb.paddd(.xmm0, .xmm1); // 66 0f fe c1
    try xb.paddq(.xmm0, .xmm1); // 66 0f d4 c1
    try xb.psubd(.xmm0, .xmm1); // 66 0f fa c1
    try xb.pmulld(.xmm0, .xmm1); // 66 0f 38 40 c1
    try xb.pand(.xmm0, .xmm1); // 66 0f db c1
    try xb.por(.xmm0, .xmm1); // 66 0f eb c1
    try xb.pxor(.xmm0, .xmm1); // 66 0f ef c1
    try xb.addps(.xmm0, .xmm1); // 0f 58 c1
    try xb.subpd(.xmm0, .xmm1); // 66 0f 5c c1
    try xb.pshufd(.xmm0, .xmm1, 0xe4); // 66 0f 70 c1 e4
    try xb.cvtdq2ps(.xmm0, .xmm1); // 0f 5b c1
    try xb.vmovdquLoad256(.xmm0, .rdi, 0); // c5 fe 6f 07
    try xb.vmovdquStore256(.rdi, 0, .xmm0); // c5 fe 7f 07
    try xb.vaddps256(.xmm0, .xmm1, .xmm2); // c5 f4 58 c2
    try xb.vaddpd256(.xmm0, .xmm1, .xmm2); // c5 f5 58 c2
    try xb.vpaddd256(.xmm0, .xmm1, .xmm2); // c5 f5 fe c2
    try xb.vpmulld256(.xmm0, .xmm1, .xmm2); // c4 e2 75 40 c2
    try xb.vfmadd213ps(false, .xmm0, .xmm1, .xmm2); // c4 e2 71 a8 c2
    try xb.vfmadd213pd(true, .xmm0, .xmm1, .xmm2); // c4 e2 f5 a8 c2
    try xb.vbroadcastss256(.xmm0, .xmm1); // c4 e2 7d 18 c1
    try xb.vpbroadcastd256(.xmm0, .xmm1); // c4 e2 7d 58 c1
    try xb.vextractf128(.xmm0, .xmm1, 1); // c4 e3 7d 19 c8 01
    try xb.vinsertf128(.xmm0, .xmm1, .xmm2, 1); // c4 e3 75 18 c2 01
    try xb.vzeroupper(); // c5 f8 77
    try xb.adcGpr(.w64, .rax, .rcx); // 48 11 c8
    try xb.adcGpr(.w32, .rax, .rcx); // 11 c8
    try xb.sbbGpr(.w64, .rax, .rcx); // 48 19 c8
    try xb.sbbGpr(.w32, .rax, .rcx); // 19 c8

    const expected = [_]u8{
        0xf3, 0x0f, 0x6f, 0x07,
        0xf3, 0x0f, 0x7f, 0x07,
        0xf3, 0x44, 0x0f, 0x6f,
        0x45, 0xf0, 0xf3, 0x44,
        0x0f, 0x7f, 0x45, 0xf0,
        0x66, 0x0f, 0x6f, 0xc1,
        0x66, 0x45, 0x0f, 0x6f,
        0xc1, 0x66, 0x0f, 0xfe,
        0xc1, 0x66, 0x0f, 0xd4,
        0xc1, 0x66, 0x0f, 0xfa,
        0xc1, 0x66, 0x0f, 0x38,
        0x40, 0xc1, 0x66, 0x0f,
        0xdb, 0xc1, 0x66, 0x0f,
        0xeb, 0xc1, 0x66, 0x0f,
        0xef, 0xc1, 0x0f, 0x58,
        0xc1, 0x66, 0x0f, 0x5c,
        0xc1, 0x66, 0x0f, 0x70,
        0xc1, 0xe4, 0x0f, 0x5b,
        0xc1, 0xc5, 0xfe, 0x6f,
        0x07, 0xc5, 0xfe, 0x7f,
        0x07, 0xc5, 0xf4, 0x58,
        0xc2, 0xc5, 0xf5, 0x58,
        0xc2, 0xc5, 0xf5, 0xfe,
        0xc2, 0xc4, 0xe2, 0x75,
        0x40, 0xc2, 0xc4, 0xe2,
        0x71, 0xa8, 0xc2, 0xc4,
        0xe2, 0xf5, 0xa8, 0xc2,
        0xc4, 0xe2, 0x7d, 0x18,
        0xc1, 0xc4, 0xe2, 0x7d,
        0x58, 0xc1, 0xc4, 0xe3,
        0x7d, 0x19, 0xc8, 0x01,
        0xc4, 0xe3, 0x75, 0x18,
        0xc2, 0x01, 0xc5, 0xf8,
        0x77, 0x48, 0x11, 0xc8,
        0x11, 0xc8, 0x48, 0x19,
        0xc8, 0x19, 0xc8,
    };
    try std.testing.expectEqualSlices(u8, &expected, xb.bytes.items);
}

test "x86-64 atomic instruction-byte goldens verified against clang/objdump" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();

    try xb.mfence(); // 0f ae f0
    try xb.xchgMemReg(.b8, .rcx, .rdx); // 86 11
    try xb.xchgMemReg(.b8, .rcx, .rsi); // 40 86 31
    try xb.xchgMemReg(.b8, .rcx, .r8); // 44 86 01
    try xb.xchgMemReg(.b16, .rcx, .rdx); // 66 87 11
    try xb.xchgMemReg(.b32, .rcx, .rdx); // 87 11
    try xb.xchgMemReg(.b64, .rcx, .rdx); // 48 87 11
    try xb.lockXaddMemReg(.b8, .rcx, .rdx); // f0 0f c0 11
    try xb.lockXaddMemReg(.b8, .rcx, .r8); // f0 44 0f c0 01
    try xb.lockXaddMemReg(.b16, .rcx, .rdx); // 66 f0 0f c1 11
    try xb.lockXaddMemReg(.b32, .rcx, .rdx); // f0 0f c1 11
    try xb.lockXaddMemReg(.b64, .rcx, .rdx); // f0 48 0f c1 11
    try xb.lockCmpxchgMemReg(.b8, .rcx, .rdx); // f0 0f b0 11
    try xb.lockCmpxchgMemReg(.b8, .rcx, .r8); // f0 44 0f b0 01
    try xb.lockCmpxchgMemReg(.b16, .rcx, .rdx); // 66 f0 0f b1 11
    try xb.lockCmpxchgMemReg(.b32, .rcx, .rdx); // f0 0f b1 11
    try xb.lockCmpxchgMemReg(.b64, .rcx, .rdx); // f0 48 0f b1 11

    const expected = [_]u8{
        0x0f, 0xae, 0xf0,
        0x86, 0x11, 0x40,
        0x86, 0x31, 0x44,
        0x86, 0x01, 0x66,
        0x87, 0x11, 0x87,
        0x11, 0x48, 0x87,
        0x11, 0xf0, 0x0f,
        0xc0, 0x11, 0xf0,
        0x44, 0x0f, 0xc0,
        0x01, 0x66, 0xf0,
        0x0f, 0xc1, 0x11,
        0xf0, 0x0f, 0xc1,
        0x11, 0xf0, 0x48,
        0x0f, 0xc1, 0x11,
        0xf0, 0x0f, 0xb0,
        0x11, 0xf0, 0x44,
        0x0f, 0xb0, 0x01,
        0x66, 0xf0, 0x0f,
        0xb1, 0x11, 0xf0,
        0x0f, 0xb1, 0x11,
        0xf0, 0x48, 0x0f,
        0xb1, 0x11,
    };
    try std.testing.expectEqualSlices(u8, &expected, xb.bytes.items);
}

test "x86-64 NaN canonicalization SSE goldens verified against clang/objdump" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.cmpUnordPacked(.f32, .xmm1, .xmm0); // cmpunordps xmm1, xmm0: 0f c2 c8 03
    try xb.cmpUnordPacked(.f64, .xmm1, .xmm0); // cmpunordpd xmm1, xmm0: 66 0f c2 c8 03
    try xb.pandn(.xmm1, .xmm0); // 66 0f df c8
    try xb.cmpUnordPacked(.f32, .xmm9, .xmm10); // 45 0f c2 ca 03
    try xb.pandn(.xmm9, .xmm10); // 66 45 0f df ca
    try xb.roundScalar(.f32, .xmm0, .xmm1, 9); // roundss xmm0, xmm1, 9: 66 0f 3a 0a c1 09
    try xb.roundScalar(.f64, .xmm0, .xmm1, 10); // roundsd: 66 0f 3a 0b c1 0a
    try xb.roundScalar(.f32, .xmm8, .xmm9, 11); // 66 45 0f 3a 0a c1 0b
    const expected = [_]u8{
        0x0f, 0xc2, 0xc8, 0x03,
        0x66, 0x0f, 0xc2, 0xc8,
        0x03, 0x66, 0x0f, 0xdf,
        0xc8, 0x45, 0x0f, 0xc2,
        0xca, 0x03, 0x66, 0x45,
        0x0f, 0xdf, 0xca, 0x66,
        0x0f, 0x3a, 0x0a, 0xc1,
        0x09, 0x66, 0x0f, 0x3a,
        0x0b, 0xc1, 0x0a, 0x66,
        0x45, 0x0f, 0x3a, 0x0a,
        0xc1, 0x0b,
    };
    try std.testing.expectEqualSlices(u8, &expected, xb.bytes.items);
}

test "x86-64 narrow rotate goldens verified against clang/objdump (H02 fuzz regression)" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.rotNarrowRaxCl(.b16, false); // rolw %cl, %ax: 66 d3 c0
    try xb.rotNarrowRaxCl(.b16, true); // rorw %cl, %ax: 66 d3 c8
    try xb.rotNarrowRaxCl(.b8, false); // rolb %cl, %al: d2 c0
    try xb.rotNarrowRaxCl(.b8, true); // rorb %cl, %al: d2 c8
    try std.testing.expectEqualSlices(u8, &.{ 0x66, 0xd3, 0xc0, 0x66, 0xd3, 0xc8, 0xd2, 0xc0, 0xd2, 0xc8 }, xb.bytes.items);
}

test "x86-64 bsr/bsf goldens verified against clang/objdump (baseline clz/ctz)" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.bsr(.w32, .rax, .r10); // bsr %r10d, %eax: 41 0f bd c2
    try xb.bsr(.w64, .rax, .r10); // bsr %r10, %rax: 49 0f bd c2
    try xb.bsf(.w32, .rax, .r10); // bsf %r10d, %eax: 41 0f bc c2
    try xb.bsf(.w64, .rax, .r10); // bsf %r10, %rax: 49 0f bc c2
    try xb.bsr(.w32, .r9, .rax); // bsr %eax, %r9d: 44 0f bd c8
    try std.testing.expectEqualSlices(u8, &.{
        0x41, 0x0f, 0xbd, 0xc2, 0x49, 0x0f, 0xbd, 0xc2, 0x41, 0x0f, 0xbc, 0xc2, 0x49, 0x0f, 0xbc, 0xc2, 0x44, 0x0f, 0xbd, 0xc8,
    }, xb.bytes.items);
}

test "x86-64 narrow compare and any-register narrow rotate goldens verified against clang/objdump" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.cmpGprNarrow(.b8, .rsi, .rdi); // cmpb %dil, %sil: 40 38 fe
    try xb.cmpGprNarrow(.b8, .r8, .rax); // cmpb %al, %r8b: 41 38 c0
    try xb.cmpGprNarrow(.b16, .rcx, .rdx); // cmpw %dx, %cx: 66 39 d1
    try xb.rotNarrowCl(.b8, false, .r9); // rolb %cl, %r9b: 41 d2 c1
    try xb.rotNarrowCl(.b16, true, .rsi); // rorw %cl, %si: 66 d3 ce
    try xb.rotNarrowCl(.b8, false, .rdi); // rolb %cl, %dil: 40 d2 c7
    try xb.cmpGprNarrow(.b16, .r9, .r12); // cmpw %r12w, %r9w: 66 45 39 e1
    try xb.rotNarrowCl(.b8, true, .rbx); // rorb %cl, %bl: d2 cb
    try std.testing.expectEqualSlices(u8, &.{
        0x40, 0x38, 0xfe, 0x41, 0x38, 0xc0, 0x66, 0x39, 0xd1, 0x41, 0xd2, 0xc1, 0x66, 0xd3, 0xce,
        0x40, 0xd2, 0xc7, 0x66, 0x45, 0x39, 0xe1, 0xd2, 0xcb,
    }, xb.bytes.items);
}

test "x86-64 SSE2 lane, mask, packed-shift and compare goldens verified against clang/objdump" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.pextrw(.rax, .xmm1, 3); // pextrw eax, xmm1, 3
    try xb.pextrw(.r9, .xmm12, 7); // pextrw r9d, xmm12, 7
    try xb.pinsrw(.xmm2, .rcx, 5); // pinsrw xmm2, ecx, 5
    try xb.pinsrw(.xmm13, .r10, 0); // pinsrw xmm13, r10d, 0
    try xb.pmovmskb(.rdx, .xmm9); // pmovmskb edx, xmm9
    try xb.psImm(.srlw, .xmm3, 8); // psrlw xmm3, 8
    try xb.psImm(.sllq, .xmm11, 32); // psllq xmm11, 32
    try xb.psImm(.srad, .xmm0, 31); // psrad xmm0, 31
    try xb.psImm(.srldq, .xmm8, 4); // psrldq xmm8, 4
    try xb.cmpPacked(.f32, .xmm1, .xmm2, 1); // cmpltps xmm1, xmm2
    try xb.cmpPacked(.f64, .xmm10, .xmm4, 7); // cmpordpd xmm10, xmm4
    try xb.sse66(null, 0x66, .xmm5, .xmm14); // pcmpgtd xmm5, xmm14
    try xb.sse66(0x38, 0x29, .xmm1, .xmm2); // pcmpeqq xmm1, xmm2
    try xb.sse66(null, 0xf4, .xmm9, .xmm1); // pmuludq xmm9, xmm1
    try xb.ssePs(0x5d, .xmm2, .xmm3); // minps xmm2, xmm3
    try xb.vfmadd231(false, false, .xmm1, .xmm2, .xmm3); // vfmadd231ps xmm1, xmm2, xmm3
    try xb.vfmadd231(true, false, .xmm9, .xmm12, .xmm4); // vfmadd231pd xmm9, xmm12, xmm4
    try std.testing.expectEqualSlices(u8, &.{
        0x66, 0x0f, 0xc5, 0xc1, 0x03, 0x66, 0x45, 0x0f, 0xc5, 0xcc, 0x07, 0x66, 0x0f, 0xc4, 0xd1, 0x05,
        0x66, 0x45, 0x0f, 0xc4, 0xea, 0x00, 0x66, 0x41, 0x0f, 0xd7, 0xd1, 0x66, 0x0f, 0x71, 0xd3, 0x08,
        0x66, 0x41, 0x0f, 0x73, 0xf3, 0x20, 0x66, 0x0f, 0x72, 0xe0, 0x1f, 0x66, 0x41, 0x0f, 0x73, 0xd8,
        0x04, 0x0f, 0xc2, 0xca, 0x01, 0x66, 0x44, 0x0f, 0xc2, 0xd4, 0x07, 0x66, 0x41, 0x0f, 0x66, 0xee,
        0x66, 0x0f, 0x38, 0x29, 0xca, 0x66, 0x44, 0x0f, 0xf4, 0xc9, 0x0f, 0x5d, 0xd3, 0xc4, 0xe2, 0x69,
        0xb8, 0xcb, 0xc4, 0x62, 0x99, 0xb8, 0xcc,
    }, xb.bytes.items);
}

test "x86-64 immediate ALU, immediate shift and unsigned mul goldens verified against clang/objdump" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.andImm32(.w32, .rax, 1); // andl $1, %eax: 83 e0 01
    try xb.andImm32(.w64, .r9, 0x7fffffff); // andq $0x7fffffff, %r9: 49 81 e1 ff ff ff 7f
    try xb.orImm32(.w32, .r10, 0x100); // orl $0x100, %r10d: 41 81 ca 00 01 00 00
    try xb.xorImm32(.w32, .rsi, 1); // xorl $1, %esi: 83 f6 01
    try xb.shrImm(.w64, .r11, 32); // shrq $32, %r11: 49 c1 eb 20
    try xb.shlImm(.w64, .rdi, 3); // shlq $3, %rdi: 48 c1 e7 03
    try xb.sarImm(.w32, .rcx, 16); // sarl $16, %ecx: c1 f9 10
    try xb.shrImm(.w32, .r8, 16); // shrl $16, %r8d: 41 c1 e8 10
    try xb.mulGpr(.w64, .rcx); // mulq %rcx: 48 f7 e1
    try xb.mulGpr(.w64, .r12); // mulq %r12: 49 f7 e4
    try xb.adcGpr(.w64, .rax, .rax); // adcq %rax, %rax: 48 11 c0
    try std.testing.expectEqualSlices(u8, &.{
        0x83, 0xe0, 0x01, 0x49, 0x81, 0xe1, 0xff, 0xff, 0xff, 0x7f, 0x41, 0x81, 0xca, 0x00, 0x01, 0x00, 0x00,
        0x83, 0xf6, 0x01, 0x49, 0xc1, 0xeb, 0x20, 0x48, 0xc1, 0xe7, 0x03, 0xc1, 0xf9, 0x10, 0x41, 0xc1, 0xe8,
        0x10, 0x48, 0xf7, 0xe1, 0x49, 0xf7, 0xe4, 0x48, 0x11, 0xc0,
    }, xb.bytes.items);
}
