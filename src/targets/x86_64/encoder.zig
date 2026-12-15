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
    pub fn subGpr(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        try self.emitAluReg(w, 0x29, dst, src);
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
