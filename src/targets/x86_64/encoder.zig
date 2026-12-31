const std = @import("std");
const unwind = @import("../../codegen/unwind.zig");
const lines = @import("../../codegen/lines.zig");
const stack_map = @import("../../codegen/stack_map.zig");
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
/// Index part of a memory operand: `reg * (1 << scale)` (M05P/P3.2).
pub const MemIndex = struct { reg: abi.Gpr, scale: u2 };

fn idxRaw(index: ?MemIndex) u4 {
    return if (index) |ix| @backingInt(ix.reg) else 0;
}

pub const MemSrc = struct { fp: bool, reg: u4, bytes: u8, base: abi.Gpr, index: ?MemIndex, disp: i32 };

pub const X64Buffer = struct {
    allocator: std.mem.Allocator,
    /// M05P/P4.4: emit every 128-bit SSE instruction in its VEX.128 form (targets with AVX). A
    /// legacy-SSE instruction executed while the upper half of a ymm register is dirty pays the
    /// SSE/AVX transition penalty (measured ~100x on an i5-12450H loop mixing both); VEX.128 forms
    /// have the same low-128-bit results and zero bits 255:128 of the destination, which no
    /// 128-bit value depends on.
    vex128: bool = false,
    /// P6.R8: first source of the next two-operand operation in place of its destination
    /// (`copyForOp`): VEX forms need no copy.
    first: ?abi.Xmm = null,
    /// P6.R5: register forms of `emitSse` and `psImm` work on both 128-bit columns of a ymm register.
    l256: bool = false,
    /// P6.R8: prefer the shorter of two equivalent forms (`Os`, `Oz`) to the faster one.
    size: bool = false,
    /// Oz: the shortest code whatever it costs.
    min_size: bool = false,
    /// P5.3: the next instruction reads this address in place of register `reg` of its bank.
    mem_src: ?MemSrc = null,
    /// See `noteFlags`.
    flags: ?struct { at: u32, w: Width, r: abi.Gpr, bitwise: bool } = null,
    bytes: std.ArrayList(u8) = .empty,
    branch_fixups: std.ArrayList(BranchFixup) = .empty,
    sym_fixups: std.ArrayList(SymFixup) = .empty,
    /// P6.S2: displacements of the branches that `patchRel32At` completes, kept with `track_local`.
    local_branches: std.ArrayList(u32) = .empty,
    track_local: bool = false,
    /// Records how the frame changes.
    unwind: ?*unwind.Table = null,
    lines: ?*lines.Table = null,
    stack_map: ?*stack_map.Table = null,

    pub fn init(allocator: std.mem.Allocator) X64Buffer {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *X64Buffer) void {
        self.bytes.deinit(self.allocator);
        self.branch_fixups.deinit(self.allocator);
        self.sym_fixups.deinit(self.allocator);
        self.local_branches.deinit(self.allocator);
    }

    /// Out-of-line code reached from `from` follows: the frame is as it is there.
    pub fn coldFrame(self: *X64Buffer, from: u32) !void {
        if (self.unwind) |t| try t.set(self.currentOffset(), t.stateAt(from));
        if (self.lines) |l| try l.set(self.currentOffset(), l.locAt(from));
    }

    pub fn currentOffset(self: *const X64Buffer) u32 {
        return @intCast(self.bytes.items.len);
    }

    pub fn emitByte(self: *X64Buffer, b: u8) !void {
        try self.bytes.append(self.allocator, b);
    }

    pub fn emitI32(self: *X64Buffer, v: i32) !u32 {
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

    /// ModRM + SIB for `[base + index * (1 << scale) + disp]` (M05P/P3.2); without an index this
    /// is `emitModRmDisp`. `rsp` cannot be an index register.
    fn emitModRmMem(self: *X64Buffer, reg: u4, base: abi.Gpr, index: ?MemIndex, disp: i32) !void {
        const ix = index orelse return self.emitModRmDisp(reg, base, disp);
        if (ix.reg == .rsp) return error.UnsupportedInstruction; // no SIB encoding
        const base3: u3 = @truncate(@backingInt(base));
        const idx3: u3 = @truncate(@backingInt(ix.reg));
        const reg3: u3 = @truncate(reg);
        const sib: u8 = (@as(u8, ix.scale) << 6) | (@as(u8, idx3) << 3) | base3;
        if (disp == 0 and base3 != 5) { // rbp / r13 need an explicit displacement
            try self.emitByte((0b00 << 6) | (@as(u8, reg3) << 3) | 0b100);
            try self.emitByte(sib);
        } else if (disp >= -128 and disp <= 127) {
            try self.emitByte((0b01 << 6) | (@as(u8, reg3) << 3) | 0b100);
            try self.emitByte(sib);
            try self.emitByte(@bitCast(@as(i8, @intCast(disp))));
        } else {
            try self.emitByte((0b10 << 6) | (@as(u8, reg3) << 3) | 0b100);
            try self.emitByte(sib);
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
        if (std.math.cast(i32, @as(i64, @bitCast(imm)))) |small| { // sign-extended: 7 bytes, not 10
            try self.emitRex(true, 0, 0, d, false);
            try self.emitByte(0xc7);
            try self.emitModRmReg(0, d);
            _ = try self.emitI32(small);
            return;
        }
        try self.emitRex(true, 0, 0, d, false);
        try self.emitByte(0xb8 | @as(u8, @as(u3, @truncate(d))));
        try self.emitU64(imm);
    }

    /// `movImm64` where the flags are free: at Oz some constants are built in 7 or 9 bytes, not 10.
    pub fn movImm64Flags(self: *X64Buffer, dst: abi.Gpr, imm: u64) !void {
        if (self.min_size and imm > std.math.maxInt(u32) and std.math.cast(i32, @as(i64, @bitCast(imm))) == null) {
            const low = @ctz(imm);
            if (imm & (imm +% 1) == 0) { // 2^n - 1
                try self.movImm8Stack(dst, -1);
                return self.shrImm(.w64, dst, @intCast(@clz(imm)));
            }
            if (imm >> @intCast(low) <= std.math.maxInt(u32)) {
                try self.movImm32(dst, @intCast(imm >> @intCast(low)));
                return self.shlImm(.w64, dst, @intCast(low));
            }
        }
        return self.movImm64(dst, imm);
    }

    /// P5.3: `imm` through the stack, 3 or 4 bytes instead of 5 to 7. The code below `rsp` is free: no
    /// function uses the red zone.
    pub fn movImm8Stack(self: *X64Buffer, dst: abi.Gpr, imm: i8) !void {
        try self.emitByte(0x6a);
        try self.emitByte(@bitCast(imm));
        const t = if (self.unwind) |u| (if (u.body_pushes and u.last().base == u.initial.base) u else null) else null;
        if (t) |u| try u.grow(self.currentOffset(), 8);
        try self.popGpr(dst);
        if (t) |u| try u.grow(self.currentOffset(), -8);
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
        return self.leaMem(dst, base, null, disp);
    }

    /// `lea dst, [base + index * scale + disp]` (64-bit).
    pub fn leaMem(self: *X64Buffer, dst: abi.Gpr, base: abi.Gpr, index: ?MemIndex, disp: i32) !void {
        return self.leaMemW(.w64, dst, base, index, disp);
    }

    /// `.w32` keeps the low half of the sum, zero-extended.
    pub fn leaMemW(self: *X64Buffer, w: Width, dst: abi.Gpr, base: abi.Gpr, index: ?MemIndex, disp: i32) !void {
        const d = @backingInt(dst);
        const b = @backingInt(base);
        try self.emitRex(w == .w64, d, idxRaw(index), b, false);
        try self.emitByte(0x8d);
        try self.emitModRmMem(d, base, index, disp);
    }

    /// `movslq (base,index,4), dst`.
    pub fn movsxdMem(self: *X64Buffer, dst: abi.Gpr, base: abi.Gpr, index: MemIndex) !void {
        const d = @backingInt(dst);
        try self.emitRex(true, d, idxRaw(index), @backingInt(base), false);
        try self.emitByte(0x63);
        try self.emitModRmMem(d, base, index, 0);
    }

    /// `lea dst, [rip + ?]`; returns the offset of the displacement for `patchRel32At`.
    pub fn leaRipLocal(self: *X64Buffer, dst: abi.Gpr) !u32 {
        const d = @backingInt(dst);
        try self.emitRex(true, d, 0, 0, false);
        try self.emitByte(0x8d);
        try self.emitByte((@as(u8, @as(u3, @truncate(d))) << 3) | 0b101);
        return self.emitI32(0);
    }

    /// `lea dst, [rip + symbol]`, or with `got` a load of the address from the GOT: an ELF function
    /// from a shared library has no address that a position-independent executable can compute.
    pub fn leaRipRel(self: *X64Buffer, dst: abi.Gpr, symbol_name: []const u8, got: bool) !void {
        const d = @backingInt(dst);
        try self.emitRex(true, d, 0, 0, false);
        try self.emitByte(if (got) 0x8b else 0x8d);
        try self.emitByte((@as(u8, @as(u3, @truncate(d))) << 3) | 0b101); // mod=00, rm=5 ([rip+disp32])
        const disp_off = try self.emitI32(0);
        try self.sym_fixups.append(self.allocator, .{
            .offset = disp_off,
            .kind = if (got) .x86_64_gotpcrel else .x86_64_pc32,
            .symbol_name = symbol_name,
            .addend = -4,
        });
    }

    /// `op dst, segment:[disp]` on 64 bits.
    pub fn segmentOp(self: *X64Buffer, prefix: u8, op: u8, dst: abi.Gpr, disp: i32) !void {
        const d = @backingInt(dst);
        try self.emitByte(prefix);
        try self.emitRex(true, d, 0, 0, false);
        try self.emitByte(op);
        try self.emitByte((@as(u8, @as(u3, @truncate(d))) << 3) | 0b100);
        try self.emitByte(0x25); // no base, no index
        _ = try self.emitI32(disp);
    }

    /// `op dst, [rip + symbol]`
    pub fn tlsRip(self: *X64Buffer, wide: bool, op: u8, dst: abi.Gpr, name: []const u8, kind: image.FixupKind) !void {
        const d = @backingInt(dst);
        try self.emitRex(wide, d, 0, 0, false);
        try self.emitByte(op);
        try self.emitByte((@as(u8, @as(u3, @truncate(d))) << 3) | 0b101);
        try self.sym_fixups.append(self.allocator, .{ .offset = try self.emitI32(0), .kind = kind, .symbol_name = name, .addend = -4 });
    }

    /// `lea dst, [dst + offset of symbol]`
    pub fn leaTls(self: *X64Buffer, dst: abi.Gpr, name: []const u8, kind: image.FixupKind) !void {
        const d = @backingInt(dst);
        const low: u8 = @as(u3, @truncate(d));
        try self.emitRex(true, d, 0, d, false);
        try self.emitByte(0x8d);
        try self.emitByte(0b10 << 6 | low << 3 | low);
        if (low == 4) try self.emitByte(0x24);
        try self.sym_fixups.append(self.allocator, .{ .offset = try self.emitI32(0), .kind = kind, .symbol_name = name });
    }

    pub fn shlImm64(self: *X64Buffer, dst: abi.Gpr, n: u8) !void {
        const d = @backingInt(dst);
        try self.emitRex(true, 0, 0, d, false);
        try self.emitByte(0xc1);
        try self.emitByte(0xe0 | @as(u8, @as(u3, @truncate(d))));
        try self.emitByte(n);
    }

    pub fn loadGpr(self: *X64Buffer, sz: MemSize, dst: abi.Gpr, base: abi.Gpr, disp: i32) !void {
        return self.loadGprMem(sz, dst, base, null, disp);
    }

    pub fn loadGprMem(self: *X64Buffer, sz: MemSize, dst: abi.Gpr, base: abi.Gpr, index: ?MemIndex, disp: i32) !void {
        const x = idxRaw(index);
        const d = @backingInt(dst);
        const b = @backingInt(base);
        switch (sz) {
            .b8 => {
                // Zero-extend 8-bit load into 32-bit GPR cleanly.
                try self.emitRex(false, d, x, b, false);
                try self.emitByte(0x0f);
                try self.emitByte(0xb6);
            },
            .b16 => {
                // Zero-extend 16-bit load into 32-bit GPR cleanly.
                try self.emitRex(false, d, x, b, false);
                try self.emitByte(0x0f);
                try self.emitByte(0xb7);
            },
            .b32 => {
                try self.emitRex(false, d, x, b, false);
                try self.emitByte(0x8b);
            },
            .b64 => {
                try self.emitRex(true, d, x, b, false);
                try self.emitByte(0x8b);
            },
        }
        try self.emitModRmMem(d, base, index, disp);
    }

    pub fn storeGpr(self: *X64Buffer, sz: MemSize, base: abi.Gpr, disp: i32, src: abi.Gpr) !void {
        return self.storeGprMem(sz, base, null, disp, src);
    }

    pub fn storeGprMem(self: *X64Buffer, sz: MemSize, base: abi.Gpr, index: ?MemIndex, disp: i32, src: abi.Gpr) !void {
        const x = idxRaw(index);
        const s = @backingInt(src);
        const b = @backingInt(base);
        switch (sz) {
            .b8 => {
                try self.emitRex(false, s, x, b, s >= 4);
                try self.emitByte(0x88);
            },
            .b16 => {
                try self.emitByte(0x66);
                try self.emitRex(false, s, x, b, false);
                try self.emitByte(0x89);
            },
            .b32 => {
                try self.emitRex(false, s, x, b, false);
                try self.emitByte(0x89);
            },
            .b64 => {
                try self.emitRex(true, s, x, b, false);
                try self.emitByte(0x89);
            },
        }
        try self.emitModRmMem(s, base, index, disp);
    }

    pub fn loadXmm(self: *X64Buffer, fw: FpWidth, dst: abi.Xmm, base: abi.Gpr, disp: i32) !void {
        return self.loadXmmMem(fw, dst, base, null, disp);
    }

    pub fn loadXmmMem(self: *X64Buffer, fw: FpWidth, dst: abi.Xmm, base: abi.Gpr, index: ?MemIndex, disp: i32) !void {
        try self.emitSse(if (fw == .f64) 0xf2 else 0xf3, null, 0x10, false, @backingInt(dst), .{ .mem = .{ .base = base, .index = index, .disp = disp } });
    }

    pub fn storeXmm(self: *X64Buffer, fw: FpWidth, base: abi.Gpr, disp: i32, src: abi.Xmm) !void {
        return self.storeXmmMem(fw, base, null, disp, src);
    }

    pub fn storeXmmMem(self: *X64Buffer, fw: FpWidth, base: abi.Gpr, index: ?MemIndex, disp: i32, src: abi.Xmm) !void {
        try self.emitSse(if (fw == .f64) 0xf2 else 0xf3, null, 0x11, false, @backingInt(src), .{ .mem = .{ .base = base, .index = index, .disp = disp } });
    }

    /// The address to read in place of register `r`, once.
    fn takeMem(self: *X64Buffer, fp: bool, r: u4) ?MemSrc {
        const m = self.mem_src orelse return null;
        if (m.fp != fp or m.reg != r) return null;
        self.mem_src = null;
        return m;
    }

    fn emitAluReg(self: *X64Buffer, w: Width, opcode: u8, dst: abi.Gpr, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        // `op r/m, r` has its register in ModRM.reg; opcode + 2 is `op r, r/m`.
        const from_src = self.takeMem(false, s);
        if (from_src orelse if (opcode == 0x39) self.takeMem(false, d) else null) |m| {
            const r = if (from_src != null) d else s;
            try self.emitRex(w == .w64, r, idxRaw(m.index), @backingInt(m.base), false);
            try self.emitByte(if (from_src != null) opcode + 2 else opcode);
            return self.emitModRmMem(r, m.base, m.index, m.disp);
        }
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
    /// Notes that the instruction just emitted left the flags of `r`: ZF, for bitwise ones all that
    /// `test r, r` sets.
    pub fn noteFlags(self: *X64Buffer, w: Width, r: abi.Gpr, bitwise: bool) void {
        self.flags = .{ .at = self.currentOffset(), .w = w, .r = r, .bitwise = bitwise };
    }

    /// `test r, r` for `cond`, unless the flags are there already.
    pub fn testFor(self: *X64Buffer, w: Width, r: abi.Gpr, cond: Cond) !void {
        if (!self.flagsHold(w, r, cond)) try self.testGpr(w, r, r);
    }

    /// Whether the flags noted last still answer `cond` for `r` against zero.
    pub fn flagsHold(self: *const X64Buffer, w: Width, r: abi.Gpr, cond: Cond) bool {
        const f = self.flags orelse return false;
        return f.at == self.currentOffset() and f.w == w and f.r == r and (f.bitwise or cond == .e or cond == .ne);
    }

    pub fn testGpr(self: *X64Buffer, w: Width, lhs: abi.Gpr, rhs: abi.Gpr) !void {
        try self.emitAluReg(w, 0x85, lhs, rhs);
    }

    fn emitAluImm32(self: *X64Buffer, w: Width, subop: u4, dst: abi.Gpr, imm: i32) !void {
        const d = @backingInt(dst);
        if (if (subop == 7) self.takeMem(false, d) else null) |m| {
            const short = imm >= -128 and imm <= 127;
            try self.emitRex(w == .w64, 0, idxRaw(m.index), @backingInt(m.base), false);
            try self.emitByte(if (short) 0x83 else 0x81);
            try self.emitModRmMem(subop, m.base, m.index, m.disp);
            if (short) try self.emitByte(@bitCast(@as(i8, @intCast(imm)))) else _ = try self.emitI32(imm);
            return;
        }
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
    pub fn adcImm32(self: *X64Buffer, w: Width, dst: abi.Gpr, imm: i32) !void {
        try self.emitAluImm32(w, 2, dst, imm);
    }
    /// `bt r, 0`: CF = bit 0.
    pub fn btBit0(self: *X64Buffer, r: abi.Gpr) !void {
        const d = @backingInt(r);
        try self.emitRex(false, 0, 0, d, false);
        try self.emitByte(0x0F);
        try self.emitByte(0xBA);
        try self.emitModRmReg(4, d);
        try self.emitByte(0);
    }
    pub fn sbbImm32(self: *X64Buffer, w: Width, dst: abi.Gpr, imm: i32) !void {
        try self.emitAluImm32(w, 3, dst, imm);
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
        // `D1 /n` is the one-byte-shorter shift by one.
        try self.emitByte(if (amount == 1) 0xd1 else 0xc1);
        try self.emitModRmReg(subop, d);
        if (amount != 1) try self.emitByte(amount);
    }
    pub fn rolImm(self: *X64Buffer, w: Width, dst: abi.Gpr, amount: u6) !void {
        try self.emitShiftImm(w, 0, dst, amount);
    }
    pub fn rorImm(self: *X64Buffer, w: Width, dst: abi.Gpr, amount: u6) !void {
        try self.emitShiftImm(w, 1, dst, amount);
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

    /// Signed `imul r/m`: rdx:rax = rax * src.
    pub fn imulWideGpr(self: *X64Buffer, w: Width, src: abi.Gpr) !void {
        const d = @backingInt(src);
        try self.emitRex(w == .w64, 0, 0, d, false);
        try self.emitByte(0xf7);
        try self.emitModRmReg(5, d);
    }

    pub fn imulGpr(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        if (self.takeMem(false, s)) |m| {
            try self.emitRex(w == .w64, d, idxRaw(m.index), @backingInt(m.base), false);
            try self.emitByte(0x0f);
            try self.emitByte(0xaf);
            return self.emitModRmMem(d, m.base, m.index, m.disp);
        }
        try self.emitRex(w == .w64, d, 0, s, false);
        try self.emitByte(0x0f);
        try self.emitByte(0xaf);
        try self.emitModRmReg(d, s);
    }

    /// `imul dst, src, imm`.
    pub fn imulImm(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Gpr, imm: i32) !void {
        const d = @backingInt(dst);
        const s = @backingInt(src);
        const short = std.math.cast(i8, imm);
        try self.emitRex(w == .w64, d, 0, s, false);
        try self.emitByte(if (short != null) 0x6b else 0x69);
        try self.emitModRmReg(d, s);
        if (short) |b| return self.emitByte(@bitCast(b));
        const raw: u32 = @bitCast(imm);
        for (0..4) |k| try self.emitByte(@truncate(raw >> @intCast(8 * k)));
    }

    /// `inc dst` or `dec dst`: `add` or `sub` of 1 that keeps CF.
    pub fn stepGpr(self: *X64Buffer, w: Width, dst: abi.Gpr, up: bool) !void {
        const d = @backingInt(dst);
        try self.emitRex(w == .w64, 0, 0, d, false);
        try self.emitByte(0xff);
        try self.emitModRmReg(if (up) 0 else 1, d);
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
    pub const ShiftX = enum(u2) { shl = 1, sar = 2, shr = 3 };
    /// BMI2 `shlx`/`sarx`/`shrx dst, src, count`: the count modulo the width, flags untouched.
    pub fn shiftX(self: *X64Buffer, op: ShiftX, w: Width, dst: abi.Gpr, src: abi.Gpr, count: abi.Gpr) !void {
        try self.emitVex(w == .w64, false, @backingInt(op), 2, @backingInt(dst), @backingInt(count), @backingInt(src));
        try self.emitByte(0xf7);
        try self.emitModRmReg(@backingInt(dst), @backingInt(src));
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
    /// `cmp r8/r16, imm8`.
    pub fn cmpImm8Narrow(self: *X64Buffer, nw: NarrowWidth, lhs: abi.Gpr, v: i8) !void {
        const l = @backingInt(lhs);
        if (nw == .b16) try self.emitByte(0x66);
        if (self.takeMem(false, l)) |m| {
            try self.emitRex(false, 0, idxRaw(m.index), @backingInt(m.base), false);
            try self.emitByte(if (nw == .b8) 0x80 else 0x83);
            try self.emitModRmMem(7, m.base, m.index, m.disp);
            return self.emitByte(@bitCast(v));
        }
        try self.emitRex(false, 0, 0, l, nw == .b8 and l >= 4);
        try self.emitByte(if (nw == .b8) 0x80 else 0x83);
        try self.emitModRmReg(7, l);
        try self.emitByte(@bitCast(v));
    }

    /// Stores a constant; 64-bit stores sign-extend it.
    pub fn storeImmMem(self: *X64Buffer, sz: MemSize, base: abi.Gpr, index: ?MemIndex, disp: i32, v: i32) !void {
        if (sz == .b16) try self.emitByte(0x66);
        try self.emitRex(sz == .b64, 0, idxRaw(index), @backingInt(base), false);
        try self.emitByte(if (sz == .b8) 0xc6 else 0xc7);
        try self.emitModRmMem(0, base, index, disp);
        switch (sz) {
            .b8 => try self.emitByte(@truncate(@as(u32, @bitCast(v)))),
            .b16 => for ([_]u5{ 0, 8 }) |sh| try self.emitByte(@truncate(@as(u32, @bitCast(v)) >> sh)),
            .b32, .b64 => _ = try self.emitI32(v),
        }
    }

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

    /// Register or memory r/m operand of an SSE instruction.
    const SseRm = union(enum) {
        reg: u4,
        mem: struct { base: abi.Gpr, index: ?MemIndex, disp: i32 },
    };

    /// Whether the VEX form of this legacy SSE instruction takes its first source in VEX.vvvv
    /// (two-operand `dst = dst op src` becomes `dst = dst op src`, and scalar ops that keep the
    /// destination's upper lanes take them from vvvv = dst); otherwise vvvv = 1111.
    fn sseVexNds(pp: ?u8, map2: ?u8, opcode: u8, rm_is_mem: bool) bool {
        const scalar = pp != null and (pp.? == 0xf2 or pp.? == 0xf3);
        if (map2 == null) return switch (opcode) {
            // movss/movsd: register merge keeps the destination's upper lanes; memory forms do not.
            0x10, 0x11 => scalar and !rm_is_mem,
            // cvtsi2ss/sd, sqrtss/sd, cvtss2sd/cvtsd2ss: scalar forms merge into the destination.
            0x2a => true,
            0x51, 0x5a => scalar,
            // Moves, unary ops, extracts and compares into flags.
            0x28, 0x29, 0x2c, 0x2d, 0x2e, 0x2f, 0x50, 0x5b, 0x6e, 0x6f, 0x70, 0x7e, 0x7f, 0xc5, 0xd6, 0xd7, 0xe6 => false,
            else => true,
        };
        if (map2.? == 0x38) return switch (opcode) {
            0x17, 0x1c, 0x1d, 0x1e, 0x20...0x25, 0x30...0x35 => false, // ptest, pabs, pmovsx/zx
            else => true,
        };
        return switch (opcode) { // 0F 3A
            0x08, 0x09, 0x14, 0x15, 0x16, 0x17 => false, // roundps/pd, pextrb/w/d, extractps
            else => true,
        };
    }

    /// Emits `[pp] [REX] 0F [map2] opcode modrm` or, with `vex128`, the VEX.128 form.
    fn emitSse(self: *X64Buffer, pp: ?u8, map2: ?u8, opcode: u8, w: bool, reg: u4, rm: SseRm) !void {
        const rm_base: u4 = switch (rm) {
            .reg => |r| r,
            .mem => |m| @backingInt(m.base),
        };
        const x: u4 = switch (rm) {
            .reg => 0,
            .mem => |m| idxRaw(m.index),
        };
        if (self.vex128) {
            const vpp: u2 = if (pp) |p| switch (p) {
                0x66 => 1,
                0xf3 => 2,
                0xf2 => 3,
                else => unreachable,
            } else 0;
            const map_sel: u5 = if (map2) |m| (if (m == 0x38) 2 else 3) else 1;
            const first: u4 = if (self.first) |f| @backingInt(f) else reg;
            self.first = null;
            const vvvv: u4 = if (sseVexNds(pp, map2, opcode, rm == .mem)) first else 0;
            try self.emitVexX(w, self.l256, vpp, map_sel, reg, x, vvvv, rm_base);
        } else {
            if (pp) |p| try self.emitByte(p);
            try self.emitRex(w, reg, x, rm_base, false);
            try self.emitByte(0x0f);
            if (map2) |m2| try self.emitByte(m2);
        }
        try self.emitByte(opcode);
        switch (rm) {
            .reg => |r| try self.emitModRmReg(reg, r),
            .mem => |m| try self.emitModRmMem(reg, m.base, m.index, m.disp),
        }
    }

    // --- Scalar SSE2 FP ---

    fn emitSseScalar(self: *X64Buffer, fw: FpWidth, opcode: u8, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSse(if (fw == .f64) 0xf2 else 0xf3, null, opcode, false, @backingInt(dst), self.xmmOrMem(src));
    }
    fn xmmOrMem(self: *X64Buffer, src: abi.Xmm) SseRm {
        const m = self.takeMem(true, @backingInt(src)) orelse return .{ .reg = @backingInt(src) };
        return .{ .mem = .{ .base = m.base, .index = m.index, .disp = m.disp } };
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
    /// `minss/minsd dst, src` or `maxss/maxsd`: `src` when the operands are equal or unordered.
    pub fn minMaxFp(self: *X64Buffer, fw: FpWidth, max: bool, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSseScalar(fw, if (max) 0x5f else 0x5d, dst, src);
    }
    pub fn divFp(self: *X64Buffer, fw: FpWidth, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSseScalar(fw, 0x5e, dst, src);
    }
    pub fn sqrtFp(self: *X64Buffer, fw: FpWidth, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSseScalar(fw, 0x51, dst, src);
    }

    /// `sqrts[sd]` (0x51) or `cvtss2sd`/`cvtsd2ss` (0x5a) without waiting for the old value of `dst`:
    /// these forms keep the destination's upper bits, so a loop would otherwise chain its iterations.
    /// VEX takes the upper bits from `src`; the legacy form first clears `dst` (a zeroing idiom).
    pub fn unaryFpFresh(self: *X64Buffer, fw: FpWidth, opcode: u8, dst: abi.Xmm, src: abi.Xmm) !void {
        if (dst == src and self.mem_src == null) return self.emitSseScalar(fw, opcode, dst, src);
        if (self.vex128 and self.mem_src == null) {
            try self.emitVexX(false, false, if (fw == .f64) 3 else 2, 1, @backingInt(dst), 0, @backingInt(src), @backingInt(src));
            try self.emitByte(opcode);
            return self.emitModRmReg(@backingInt(dst), @backingInt(src));
        }
        if (!self.min_size) try self.ssePs(0x57, dst, dst);
        try self.emitSseScalar(fw, opcode, dst, src);
    }

    /// `cvtsi2s[sd]` after clearing `dst` (see `unaryFpFresh`; the source is a GPR, so VEX needs it too).
    pub fn cvtsi2sFresh(self: *X64Buffer, fw: FpWidth, int_w: Width, dst: abi.Xmm, src: abi.Gpr) !void {
        if (!self.min_size) try self.ssePs(0x57, dst, dst);
        try self.cvtsi2s(fw, int_w, dst, src);
    }

    /// PSHUFLW / PSHUFHW xmm, xmm, imm8 (SSE2).
    pub fn pshufWords(self: *X64Buffer, high: bool, dst: abi.Xmm, src: abi.Xmm, imm8: u8) !void {
        try self.emitSse(if (high) 0xf3 else 0xf2, null, 0x70, false, @backingInt(dst), .{ .reg = @backingInt(src) });
        try self.emitByte(imm8);
    }

    /// BLENDPS xmm, xmm, imm8 (SSE4.1).
    pub fn blendps(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm, imm8: u8) !void {
        try self.sse66(0x3a, 0x0c, dst, src);
        try self.emitByte(imm8);
    }

    pub fn ucomis(self: *X64Buffer, fw: FpWidth, lhs: abi.Xmm, rhs: abi.Xmm) !void {
        try self.emitSse(if (fw == .f64) 0x66 else null, null, 0x2e, false, @backingInt(lhs), self.xmmOrMem(rhs));
    }

    pub fn cvtsi2s(self: *X64Buffer, fw: FpWidth, int_w: Width, dst: abi.Xmm, src: abi.Gpr) !void {
        try self.emitSse(if (fw == .f64) 0xf2 else 0xf3, null, 0x2a, int_w == .w64, @backingInt(dst), .{ .reg = @backingInt(src) });
    }

    pub fn cvttfp2si(self: *X64Buffer, int_w: Width, fw: FpWidth, dst: abi.Gpr, src: abi.Xmm) !void {
        try self.emitSse(if (fw == .f64) 0xf2 else 0xf3, null, 0x2c, int_w == .w64, @backingInt(dst), .{ .reg = @backingInt(src) });
    }

    pub fn cvtss2sd(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSseScalar(.f32, 0x5a, dst, src);
    }

    pub fn cvtsd2ss(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSseScalar(.f64, 0x5a, dst, src);
    }

    pub fn movGprToXmm(self: *X64Buffer, w: Width, dst: abi.Xmm, src: abi.Gpr) !void {
        try self.emitSse(0x66, null, 0x6e, w == .w64, @backingInt(dst), .{ .reg = @backingInt(src) });
    }

    pub fn movXmmToGpr(self: *X64Buffer, w: Width, dst: abi.Gpr, src: abi.Xmm) !void {
        try self.emitSse(0x66, null, 0x7e, w == .w64, @backingInt(src), .{ .reg = @backingInt(dst) });
    }

    pub fn xorFp(self: *X64Buffer, fw: FpWidth, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSse(if (fw == .f64) 0x66 else null, null, 0x57, false, @backingInt(dst), .{ .reg = @backingInt(src) });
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
        return self.localBranch();
    }

    pub fn jccRel32LocalPlaceholder(self: *X64Buffer, cond: Cond) !u32 {
        try self.emitByte(0x0f);
        try self.emitByte(0x80 | @as(u8, @backingInt(cond)));
        return self.localBranch();
    }

    fn localBranch(self: *X64Buffer) !u32 {
        const at = try self.emitI32(0);
        if (self.track_local) try self.local_branches.append(self.allocator, at);
        return at;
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

    /// `jmp symbol`, the direct sibling call.
    pub fn jmpSymbol(self: *X64Buffer, symbol_name: []const u8) !void {
        try self.emitByte(0xe9);
        const disp_off = try self.emitI32(0);
        try self.sym_fixups.append(self.allocator, .{ .offset = disp_off, .kind = .x86_64_plt32, .symbol_name = symbol_name, .addend = -4 });
    }

    pub fn callReg(self: *X64Buffer, r: abi.Gpr) !void {
        const raw = @backingInt(r);
        try self.emitRex(false, 0, 0, raw, false);
        try self.emitByte(0xff);
        try self.emitModRmReg(2, raw);
    }

    pub fn jmpReg(self: *X64Buffer, r: abi.Gpr) !void {
        const raw = @backingInt(r);
        try self.emitRex(false, 0, 0, raw, false);
        try self.emitByte(0xff);
        try self.emitModRmReg(4, raw);
    }

    /// The form that the unwinder of Windows knows as the end of an epilogue.
    pub fn jmpRegLeaving(self: *X64Buffer, r: abi.Gpr) !void {
        const raw = @backingInt(r);
        try self.emitRex(true, 0, 0, raw, false);
        try self.emitByte(0xff);
        try self.emitModRmReg(4, raw);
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

    /// M05P/P3.7: `n` bytes of padding as the fewest recommended multi-byte NOPs (Intel SDM
    /// "NOP" table, 1..9 bytes; longer runs are split into 9-byte NOPs plus a remainder).
    pub fn nopPad(self: *X64Buffer, n: u32) !void {
        const seqs = [_][]const u8{
            &.{0x90},
            &.{ 0x66, 0x90 },
            &.{ 0x0f, 0x1f, 0x00 },
            &.{ 0x0f, 0x1f, 0x40, 0x00 },
            &.{ 0x0f, 0x1f, 0x44, 0x00, 0x00 },
            &.{ 0x66, 0x0f, 0x1f, 0x44, 0x00, 0x00 },
            &.{ 0x0f, 0x1f, 0x80, 0x00, 0x00, 0x00, 0x00 },
            &.{ 0x0f, 0x1f, 0x84, 0x00, 0x00, 0x00, 0x00, 0x00 },
            &.{ 0x66, 0x0f, 0x1f, 0x84, 0x00, 0x00, 0x00, 0x00, 0x00 },
        };
        var left = n;
        while (left > 0) {
            const k = @min(left, 9);
            for (seqs[k - 1]) |b| try self.emitByte(b);
            left -= k;
        }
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
        try self.emitSse(pp, map_byte2, opcode, false, reg, .{ .reg = rm });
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
    /// `dst = src` for the single `dst = op(dst, ..)` instruction emitted next. That instruction reads
    /// `src` itself in its VEX form, so its other operand must not be `dst`.
    pub fn copyForOp(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        if (self.vex128) self.first = src else try self.movdqaReg(dst, src);
    }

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
        if (self.vex128) {
            // VEX.128.66.0F 71/72/73 /n ib: destination in vvvv, source in r/m.
            const src = self.first orelse dst;
            self.first = null;
            try self.emitVex(false, self.l256, 1, 1, sub, @backingInt(dst), @backingInt(src));
            try self.emitByte(op);
            try self.emitModRmReg(sub, @backingInt(src));
        } else {
            try self.emitSseRegRm(0x66, null, op, sub, @backingInt(dst));
        }
        try self.emitByte(amount);
    }
    /// AVX2 packed shift by immediate, 256-bit: `vpsll/vpsrl/vpsra{w,d,q} ymm_dst, ymm_src, imm8`
    /// (VEX.256.66.0F 71/72/73 /n ib; the destination is VEX.vvvv). M05P/P4.4.
    pub fn psImm256(self: *X64Buffer, kind: PackedShift, dst: abi.Xmm, src: abi.Xmm, amount: u8) !void {
        const op: u8, const sub: u4 = switch (kind) {
            .srlw => .{ 0x71, 2 },
            .sraw => .{ 0x71, 4 },
            .sllw => .{ 0x71, 6 },
            .srld => .{ 0x72, 2 },
            .srad => .{ 0x72, 4 },
            .slld => .{ 0x72, 6 },
            .srlq => .{ 0x73, 2 },
            .sllq => .{ 0x73, 6 },
            .srldq, .slldq => return error.UnsupportedInstruction,
        };
        try self.emitVex(false, true, 1, 1, sub, @backingInt(dst), @backingInt(src));
        try self.emitByte(op);
        try self.emitModRmReg(sub, @backingInt(src));
        try self.emitByte(amount);
    }
    /// CMPPS/CMPPD with an explicit predicate (0 eq, 1 lt, 2 le, 3 unord, 4 neq, 5 nlt, 6 nle, 7 ord).
    pub fn cmpPacked(self: *X64Buffer, fw: FpWidth, dst: abi.Xmm, src: abi.Xmm, pred: u8) !void {
        try self.emitSseRegRm(if (fw == .f64) 0x66 else null, null, 0xc2, @backingInt(dst), @backingInt(src));
        try self.emitByte(pred);
    }

    /// VEX three-operand CMPPS/CMPPD on 128 or 256 bits: dst = a <pred> b per lane.
    pub fn vcmpPacked(self: *X64Buffer, l_256: bool, fw: FpWidth, dst: abi.Xmm, a: abi.Xmm, b: abi.Xmm, pred: u8) !void {
        try self.emitVexReg3(false, l_256, if (fw == .f64) 1 else 0, 1, 0xc2, dst, a, b);
        try self.emitByte(pred);
    }

    /// MOVMSKPS: one bit per 32-bit lane sign (all-ones 64-bit lanes set two bits).
    pub fn movmskps(self: *X64Buffer, dst: abi.Gpr, src: abi.Xmm) !void {
        try self.emitSseRegRm(null, null, 0x50, @backingInt(dst), @backingInt(src));
    }

    pub fn vpmovmskb256(self: *X64Buffer, dst: abi.Gpr, src: abi.Xmm) !void {
        try self.emitVex(false, true, 1, 1, @backingInt(dst), 0, @backingInt(src));
        try self.emitByte(0xd7);
        try self.emitModRmReg(@backingInt(dst), @backingInt(src));
    }
    pub fn vmovmskps256(self: *X64Buffer, dst: abi.Gpr, src: abi.Xmm) !void {
        try self.emitVex(false, true, 0, 1, @backingInt(dst), 0, @backingInt(src));
        try self.emitByte(0x50);
        try self.emitModRmReg(@backingInt(dst), @backingInt(src));
    }

    /// AVX2 VPOR / VPXOR on 256 bits: dst = dst op src.
    pub fn vporPxor256(self: *X64Buffer, xor: bool, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 1, if (xor) 0xef else 0xeb, dst, dst, src);
    }

    fn emitSsePacked(self: *X64Buffer, pp: ?u8, map_byte2: ?u8, opcode: u8, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSse(pp, map_byte2, opcode, false, @backingInt(dst), .{ .reg = @backingInt(src) });
    }

    pub fn movdquLoad(self: *X64Buffer, dst: abi.Xmm, base: abi.Gpr, disp: i32) !void {
        return self.movdquLoadMem(dst, base, null, disp);
    }

    pub fn movdquLoadMem(self: *X64Buffer, dst: abi.Xmm, base: abi.Gpr, index: ?MemIndex, disp: i32) !void {
        // Os/Oz: `movups` does the same without the prefix; so does `movaps` below.
        try self.emitSse(if (self.size) null else 0xf3, null, if (self.size) 0x10 else 0x6f, false, @backingInt(dst), .{ .mem = .{ .base = base, .index = index, .disp = disp } });
    }

    pub fn movdquStore(self: *X64Buffer, base: abi.Gpr, disp: i32, src: abi.Xmm) !void {
        return self.movdquStoreMem(base, null, disp, src);
    }

    pub fn movdquStoreMem(self: *X64Buffer, base: abi.Gpr, index: ?MemIndex, disp: i32, src: abi.Xmm) !void {
        try self.emitSse(if (self.size) null else 0xf3, null, if (self.size) 0x11 else 0x7f, false, @backingInt(src), .{ .mem = .{ .base = base, .index = index, .disp = disp } });
    }

    pub fn movdqaReg(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(if (self.size) null else 0x66, null, if (self.size) 0x28 else 0x6f, dst, src);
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
    /// `roundps`/`roundpd`: every lane to a whole number.
    pub fn roundPacked(self: *X64Buffer, fw: FpWidth, ymm: bool, dst: abi.Xmm, src: abi.Xmm, imm8: u8) !void {
        const opc: u8 = if (fw == .f64) 0x09 else 0x08;
        if (ymm) try self.emitVexReg3(false, true, 1, 3, opc, dst, .xmm0, src) else try self.emitSsePacked(0x66, 0x3a, opc, dst, src);
        try self.emitByte(imm8);
    }
    /// `f32` lanes to `i32` toward zero; 0x80000000 for NaN and out of range.
    pub fn cvttps2dq(self: *X64Buffer, ymm: bool, dst: abi.Xmm, src: abi.Xmm) !void {
        if (ymm) try self.emitVexReg3(false, true, 2, 1, 0x5b, dst, .xmm0, src) else try self.emitSsePacked(0xf3, null, 0x5b, dst, src);
    }
    pub fn cmpPackedPs(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm, pred: u8) !void {
        try self.emitSsePacked(null, null, 0xc2, dst, src);
        try self.emitByte(pred);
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
    /// `punpckl(bw|wd|dq) dst, src` for lanes of 1, 2 or 4 bytes.
    pub fn punpckl(self: *X64Buffer, eb: u8, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, switch (eb) {
            1 => 0x60,
            2 => 0x61,
            4 => 0x62,
            else => return error.UnsupportedInstruction,
        }, dst, src);
    }
    /// SSE4.1 `pmovzxb*`/`pmovsxb*`: the low bytes of `src` extended to lanes of 2, 4 or 8 bytes.
    pub fn pmovxb(self: *X64Buffer, signed: bool, eb: u8, dst: abi.Xmm, src: abi.Xmm) !void {
        const op: u8 = switch (eb) {
            2 => 0x30,
            4 => 0x31,
            8 => 0x32,
            else => return error.UnsupportedInstruction,
        };
        try self.emitSsePacked(0x66, 0x38, if (signed) op - 0x10 else op, dst, src);
    }
    pub fn punpcklqdq(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0x6c, dst, src);
    }
    pub fn punpckhqdq(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitSsePacked(0x66, null, 0x6d, dst, src);
    }

    // --- VEX (AVX / AVX2 / FMA) 128-bit & 256-bit ---

    fn emitVex(self: *X64Buffer, w: bool, l_256: bool, pp: u2, map_sel: u5, reg: u4, vvvv: u4, rm: u4) !void {
        return self.emitVexX(w, l_256, pp, map_sel, reg, 0, vvvv, rm);
    }

    /// VEX prefix with an index register (`x`, 0 when none) for SIB memory operands.
    fn emitVexX(self: *X64Buffer, w: bool, l_256: bool, pp: u2, map_sel: u5, reg: u4, x: u4, vvvv: u4, rm: u4) !void {
        const r_n: u8 = if (reg < 8) 1 else 0;
        const x_n: u8 = if (x < 8) 1 else 0;
        const b_n: u8 = if (rm < 8) 1 else 0;
        const vvvv_n: u8 = @as(u4, ~vvvv);
        const l_bit: u8 = if (l_256) 1 else 0;

        if (map_sel == 1 and !w and b_n == 1 and x_n == 1) {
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
        return self.vmovdquLoad256Mem(dst, base, null, disp);
    }

    pub fn vmovdquLoad256Mem(self: *X64Buffer, dst: abi.Xmm, base: abi.Gpr, index: ?MemIndex, disp: i32) !void {
        const d = @backingInt(dst);
        try self.emitVexX(false, true, 2, 1, d, idxRaw(index), 0, @backingInt(base));
        try self.emitByte(0x6f);
        try self.emitModRmMem(d, base, index, disp);
    }

    pub fn vmovdquStore256(self: *X64Buffer, base: abi.Gpr, disp: i32, src: abi.Xmm) !void {
        return self.vmovdquStore256Mem(base, null, disp, src);
    }

    pub fn vmovdquStore256Mem(self: *X64Buffer, base: abi.Gpr, index: ?MemIndex, disp: i32, src: abi.Xmm) !void {
        const s = @backingInt(src);
        try self.emitVexX(false, true, 2, 1, s, idxRaw(index), 0, @backingInt(base));
        try self.emitByte(0x7f);
        try self.emitModRmMem(s, base, index, disp);
    }

    /// Writes the lanes (32 bits, or 64 with `q`) of `src` whose sign bit is set in `mask`.
    pub fn vpmaskmovStore256(self: *X64Buffer, q: bool, base: abi.Gpr, mask: abi.Xmm, src: abi.Xmm) !void {
        const s = @backingInt(src);
        try self.emitVex(q, true, 1, 2, s, @backingInt(mask), @backingInt(base));
        try self.emitByte(0x8e);
        try self.emitModRmMem(s, base, null, 0);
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

    /// `vcvtps2pd ymm, xmm` (`wide`) / `vcvtpd2ps xmm, ymm`.
    pub fn vcvtPacked256(self: *X64Buffer, wide: bool, dst: abi.Xmm, src: abi.Xmm) !void {
        try self.emitVexReg3(false, true, if (wide) 0 else 1, 1, 0x5a, dst, .xmm0, src);
    }

    /// `66 0F opc` packed-integer operation on ymm registers (`vpaddb`, `vpmaddwd`, ...).
    pub fn vpint256(self: *X64Buffer, opcode: u8, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 1, opcode, dst, s1, s2);
    }
    /// Packed integer operation of the 0F38 map.
    pub fn vpint256Map2(self: *X64Buffer, opcode: u8, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 2, opcode, dst, s1, s2);
    }
    /// `vpbroadcastb/w/d/q ymm, xmm`: the low `eb` bytes of `src` in every lane.
    pub fn vpbroadcast256(self: *X64Buffer, dst: abi.Xmm, src: abi.Xmm, eb: u8) !void {
        const opc: u8 = switch (eb) {
            1 => 0x78,
            2 => 0x79,
            4 => 0x58,
            else => 0x59,
        };
        try self.emitVexReg3(false, true, 1, 2, opc, dst, .xmm0, src);
    }
    /// `vperm2i128 dst, a, b, imm8`: each half of `dst` is one of the four halves of `a` and `b`.
    pub fn vperm2i128(self: *X64Buffer, dst: abi.Xmm, a: abi.Xmm, b: abi.Xmm, imm8: u8) !void {
        try self.emitVexReg3(false, true, 1, 3, 0x46, dst, a, b);
        try self.emitByte(imm8);
    }
    /// `vcmpps/vcmppd dst, s1, s2, pred` (VEX predicates 0..31).
    pub fn vcmpfp256(self: *X64Buffer, is64: bool, pred: u8, dst: abi.Xmm, s1: abi.Xmm, s2: abi.Xmm) !void {
        try self.emitVexReg3(false, true, if (is64) 1 else 0, 1, 0xc2, dst, s1, s2);
        try self.emitByte(pred);
    }
    /// `vpsllv/vpsrlv{d,q}` and `vpsravd` (VEX.66.0F38 47/45/46): lanes of `a` shifted by the lanes of `by`.
    pub fn vpshiftv(self: *X64Buffer, opcode: u8, is64: bool, is256: bool, dst: abi.Xmm, a: abi.Xmm, by: abi.Xmm) !void {
        try self.emitVexReg3(is64, is256, 1, 2, opcode, dst, a, by);
    }
    /// `vpblendvb dst, f, t, mask`: bytes of `t` where the mask byte is negative, else of `f`.
    pub fn vpblendvb256(self: *X64Buffer, dst: abi.Xmm, f: abi.Xmm, t: abi.Xmm, mask: abi.Xmm) !void {
        try self.emitVexReg3(false, true, 1, 3, 0x4c, dst, f, t);
        try self.emitByte(@as(u8, @backingInt(mask)) << 4);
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

test "one-operand multiplications verified against clang/objdump" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.mulGpr(.w64, .rcx); // 48 f7 e1
    try xb.imulWideGpr(.w64, .rcx); // 48 f7 e9
    try xb.imulWideGpr(.w64, .r12); // 49 f7 ec
    try std.testing.expectEqualSlices(u8, &.{ 0x48, 0xf7, 0xe1, 0x48, 0xf7, 0xe9, 0x49, 0xf7, 0xec }, xb.bytes.items);
}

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
    try xb.leaRipRel(.rax, "sym", false); // 48 8d 05 00 00 00 00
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
    try xb.vmovdquLoad256Mem(.xmm9, .rdi, .{ .reg = .r10, .scale = 2 }, 32); // c4 21 7e 6f 4c 97 20
    try xb.vmovdquStore256Mem(.r13, .{ .reg = .rax, .scale = 3 }, 0, .xmm1); // c4 c1 7e 7f 4c c5 00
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
        0x07, 0xc4, 0x21, 0x7e,
        0x6f, 0x4c, 0x97, 0x20,
        0xc4, 0xc1, 0x7e, 0x7f,
        0x4c, 0xc5, 0x00, 0xc5,
        0xf4, 0x58, 0xc2, 0xc5,
        0xf5, 0x58, 0xc2, 0xc5,
        0xf5, 0xfe, 0xc2, 0xc4,
        0xe2, 0x75, 0x40, 0xc2,
        0xc4, 0xe2, 0x71, 0xa8,
        0xc2, 0xc4, 0xe2, 0xf5,
        0xa8, 0xc2, 0xc4, 0xe2,
        0x7d, 0x18, 0xc1, 0xc4,
        0xe2, 0x7d, 0x58, 0xc1,
        0xc4, 0xe3, 0x7d, 0x19,
        0xc8, 0x01, 0xc4, 0xe3,
        0x75, 0x18, 0xc2, 0x01,
        0xc5, 0xf8, 0x77, 0x48,
        0x11, 0xc8, 0x11, 0xc8,
        0x48, 0x19, 0xc8, 0x19,
        0xc8,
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

test "M05P/P4.4 x86-64 AVX2 packed shift by immediate (VEX.256) and SSE2 word/qword forms: goldens verified against clang/objdump" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.psImm256(.slld, .xmm1, .xmm2, 5); // vpslld ymm1, ymm2, 5
    try xb.psImm256(.srld, .xmm1, .xmm2, 3); // vpsrld ymm1, ymm2, 3
    try xb.psImm256(.srad, .xmm1, .xmm2, 7); // vpsrad ymm1, ymm2, 7
    try xb.psImm256(.sllw, .xmm0, .xmm15, 15); // vpsllw ymm0, ymm15, 15
    try xb.psImm256(.srlw, .xmm8, .xmm9, 1); // vpsrlw ymm8, ymm9, 1
    try xb.psImm256(.sraw, .xmm12, .xmm3, 0); // vpsraw ymm12, ymm3, 0
    try xb.psImm256(.sllq, .xmm0, .xmm0, 63); // vpsllq ymm0, ymm0, 63
    try xb.psImm256(.srlq, .xmm15, .xmm8, 32); // vpsrlq ymm15, ymm8, 32
    try xb.psImm(.sllw, .xmm9, 4); // psllw xmm9, 4
    try xb.psImm(.srlq, .xmm1, 63); // psrlq xmm1, 63
    try std.testing.expectEqualSlices(u8, &.{
        0xc5, 0xf5, 0x72, 0xf2, 0x05, 0xc5, 0xf5, 0x72, 0xd2, 0x03, 0xc5, 0xf5, 0x72, 0xe2, 0x07,
        0xc4, 0xc1, 0x7d, 0x71, 0xf7, 0x0f, 0xc4, 0xc1, 0x3d, 0x71, 0xd1, 0x01, 0xc5, 0x9d, 0x71,
        0xe3, 0x00, 0xc5, 0xfd, 0x73, 0xf0, 0x3f, 0xc4, 0xc1, 0x05, 0x73, 0xd0, 0x20, 0x66, 0x41,
        0x0f, 0x71, 0xf1, 0x04, 0x66, 0x0f, 0x73, 0xd1, 0x3f,
    }, xb.bytes.items);
    try std.testing.expectError(error.UnsupportedInstruction, xb.psImm256(.srldq, .xmm0, .xmm1, 4));
}

test "P6.R15 x86-64 AVX2 shifts by the amounts of each lane: goldens verified against clang/objdump" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.vpshiftv(0x47, false, true, .xmm1, .xmm2, .xmm3); // vpsllvd ymm1, ymm2, ymm3
    try xb.vpshiftv(0x47, true, true, .xmm9, .xmm1, .xmm12); // vpsllvq ymm9, ymm1, ymm12
    try xb.vpshiftv(0x45, false, false, .xmm0, .xmm15, .xmm8); // vpsrlvd xmm0, xmm15, xmm8
    try xb.vpshiftv(0x45, true, true, .xmm15, .xmm8, .xmm0); // vpsrlvq ymm15, ymm8, ymm0
    try xb.vpshiftv(0x46, false, false, .xmm12, .xmm3, .xmm4); // vpsravd xmm12, xmm3, xmm4
    try std.testing.expectEqualSlices(u8, &.{
        0xc4, 0xe2, 0x6d, 0x47, 0xcb, 0xc4, 0x42, 0xf5, 0x47, 0xcc, 0xc4, 0xc2, 0x01, 0x45, 0xc0,
        0xc4, 0x62, 0xbd, 0x45, 0xf8, 0xc4, 0x62, 0x61, 0x46, 0xe4,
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
    try xb.rolImm(.w64, .r13, 13); // rolq $13, %r13: 49 c1 c5 0d
    try xb.rorImm(.w32, .r9, 7); // rorl $7, %r9d: 41 c1 c9 07
    try xb.shlImm(.w32, .rsi, 1); // shll %esi: d1 e6
    try xb.sarImm(.w64, .r12, 1); // sarq %r12: 49 d1 fc
    try xb.adcImm32(.w64, .rcx, 0); // adcq $0, %rcx: 48 83 d1 00
    try xb.btBit0(.rcx); // btl $0, %ecx: 0f ba e1 00
    try xb.btBit0(.r9); // btl $0, %r9d: 41 0f ba e1 00
    try xb.sbbImm32(.w64, .r9, 0); // sbbq $0, %r9: 49 83 d9 00
    try std.testing.expectEqualSlices(u8, &.{
        0x83, 0xe0, 0x01, 0x49, 0x81, 0xe1, 0xff, 0xff, 0xff, 0x7f, 0x41, 0x81, 0xca, 0x00, 0x01, 0x00, 0x00,
        0x83, 0xf6, 0x01, 0x49, 0xc1, 0xeb, 0x20, 0x48, 0xc1, 0xe7, 0x03, 0xc1, 0xf9, 0x10, 0x41, 0xc1, 0xe8,
        0x10, 0x48, 0xf7, 0xe1, 0x49, 0xf7, 0xe4, 0x48, 0x11, 0xc0, 0x49, 0xc1, 0xc5, 0x0d, 0x41, 0xc1, 0xc9,
        0x07, 0xd1, 0xe6, 0x49, 0xd1, 0xfc, 0x48, 0x83, 0xd1, 0x00, 0x0f, 0xba, 0xe1, 0x00, 0x41, 0x0f, 0xba,
        0xe1, 0x00, 0x49, 0x83, 0xd9, 0x00,
    }, xb.bytes.items);
}

test "P3.2 x86-64 SIB memory-operand goldens verified against clang/objdump" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.loadGprMem(.b64, .rax, .rbx, .{ .reg = .rcx, .scale = 3 }, 0); // mov rax,[rbx+rcx*8]
    try xb.loadGprMem(.b64, .rax, .r13, .{ .reg = .r12, .scale = 2 }, 0); // mov rax,[r13+r12*4]
    try xb.loadGprMem(.b32, .rax, .rbp, .{ .reg = .rsi, .scale = 0 }, 0x10); // mov eax,[rbp+rsi+0x10]
    try xb.loadGprMem(.b8, .rax, .rdi, .{ .reg = .r9, .scale = 0 }, 0x200); // movzx eax,byte [rdi+r9+0x200]
    try xb.loadGprMem(.b16, .rax, .rsi, .{ .reg = .rdx, .scale = 1 }, 0); // movzx eax,word [rsi+rdx*2]
    try xb.storeGprMem(.b64, .rax, .{ .reg = .rdx, .scale = 3 }, -8, .r10); // mov [rax+rdx*8-8],r10
    try xb.storeGprMem(.b32, .r8, .{ .reg = .rcx, .scale = 2 }, 0, .r9); // mov [r8+rcx*4],r9d
    try xb.storeGprMem(.b16, .rcx, .{ .reg = .rdx, .scale = 1 }, 0, .rax); // mov [rcx+rdx*2],ax
    try xb.storeGprMem(.b8, .rcx, .{ .reg = .rdx, .scale = 0 }, 0, .rsi); // mov [rcx+rdx],sil
    try xb.loadXmmMem(.f64, .xmm9, .r8, .{ .reg = .r11, .scale = 3 }, 0); // movsd xmm9,[r8+r11*8]
    try xb.storeXmmMem(.f32, .rsp, .{ .reg = .rax, .scale = 2 }, 0, .xmm1); // movss [rsp+rax*4],xmm1
    try xb.storeXmmMem(.f64, .rbx, .{ .reg = .rcx, .scale = 3 }, 0x400, .xmm2); // movsd [rbx+rcx*8+0x400],xmm2
    try xb.movdquLoadMem(.xmm0, .rax, .{ .reg = .rbx, .scale = 1 }, 0); // movdqu xmm0,[rax+rbx*2]
    try xb.movdquStoreMem(.r12, .{ .reg = .r15, .scale = 3 }, 0x7f, .xmm14); // movdqu [r12+r15*8+0x7f],xmm14
    try xb.leaMem(.rax, .rbx, .{ .reg = .rcx, .scale = 3 }, 0x40); // lea rax,[rbx+rcx*8+0x40]
    try xb.leaMem(.r8, .r13, .{ .reg = .rax, .scale = 0 }, 0); // lea r8,[r13+rax]
    const expected = [_]u8{
        0x48, 0x8b, 0x04, 0xcb,
        0x4b, 0x8b, 0x44, 0xa5,
        0x00, 0x8b, 0x44, 0x35,
        0x10, 0x42, 0x0f, 0xb6,
        0x84, 0x0f, 0x00, 0x02,
        0x00, 0x00, 0x0f, 0xb7,
        0x04, 0x56, 0x4c, 0x89,
        0x54, 0xd0, 0xf8, 0x45,
        0x89, 0x0c, 0x88, 0x66,
        0x89, 0x04, 0x51, 0x40,
        0x88, 0x34, 0x11, 0xf2,
        0x47, 0x0f, 0x10, 0x0c,
        0xd8, 0xf3, 0x0f, 0x11,
        0x0c, 0x84, 0xf2, 0x0f,
        0x11, 0x94, 0xcb, 0x00,
        0x04, 0x00, 0x00, 0xf3,
        0x0f, 0x6f, 0x04, 0x58,
        0xf3, 0x47, 0x0f, 0x7f,
        0x74, 0xfc, 0x7f, 0x48,
        0x8d, 0x44, 0xcb, 0x40,
        0x4d, 0x8d, 0x44, 0x05,
        0x00,
    };
    try std.testing.expectEqualSlices(u8, &expected, xb.bytes.items);
    // `rsp` has no index encoding.
    try std.testing.expectError(error.UnsupportedInstruction, xb.loadGprMem(.b64, .rax, .rbx, .{ .reg = .rsp, .scale = 0 }, 0));
}

test "P3.7 x86-64 multi-byte NOP padding verified against clang/objdump" {
    // Each 1..9-byte run is one NOP instruction (objdump: nop / nop dword ptr [rax] /
    // nop dword ptr [rax + rax] / nop word ptr [rax + rax]); longer runs are 9-byte NOPs plus one.
    const want = [_][]const u8{
        &.{0x90},
        &.{ 0x66, 0x90 },
        &.{ 0x0f, 0x1f, 0x00 },
        &.{ 0x0f, 0x1f, 0x40, 0x00 },
        &.{ 0x0f, 0x1f, 0x44, 0x00, 0x00 },
        &.{ 0x66, 0x0f, 0x1f, 0x44, 0x00, 0x00 },
        &.{ 0x0f, 0x1f, 0x80, 0x00, 0x00, 0x00, 0x00 },
        &.{ 0x0f, 0x1f, 0x84, 0x00, 0x00, 0x00, 0x00, 0x00 },
        &.{ 0x66, 0x0f, 0x1f, 0x84, 0x00, 0x00, 0x00, 0x00, 0x00 },
    };
    for (want, 1..) |w, n| {
        var xb = X64Buffer.init(std.testing.allocator);
        defer xb.deinit();
        try xb.nopPad(@intCast(n));
        try std.testing.expectEqualSlices(u8, w, xb.bytes.items);
    }
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.nopPad(0);
    try std.testing.expectEqual(@as(usize, 0), xb.bytes.items.len);
    try xb.nopPad(63);
    try std.testing.expectEqual(@as(usize, 63), xb.bytes.items.len);
    // 7 x 9-byte NOPs, nothing else.
    for (0..7) |k| try std.testing.expectEqualSlices(u8, want[8], xb.bytes.items[9 * k ..][0..9]);
    xb.bytes.clearRetainingCapacity();
    try xb.nopPad(11);
    try std.testing.expectEqualSlices(u8, want[8], xb.bytes.items[0..9]);
    try std.testing.expectEqualSlices(u8, want[1], xb.bytes.items[9..]);
}

test "M05P/P4.4 x86-64 VEX.128 forms of every SSE emitter (AVX targets) match clang -mavx encodings" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    xb.vex128 = true;
    try xb.movFp(.f64, .xmm1, .xmm2);
    try xb.addFp(.f64, .xmm9, .xmm3);
    try xb.sqrtFp(.f32, .xmm4, .xmm12);
    try xb.cvtss2sd(.xmm0, .xmm15);
    try xb.ucomis(.f64, .xmm8, .xmm1);
    try xb.ucomis(.f32, .xmm2, .xmm10);
    try xb.cvtsi2s(.f64, .w64, .xmm5, .rax);
    try xb.cvtsi2s(.f32, .w32, .xmm11, .r9);
    try xb.cvttfp2si(.w64, .f64, .r10, .xmm3);
    try xb.cvttfp2si(.w32, .f32, .rax, .xmm13);
    try xb.movGprToXmm(.w64, .xmm6, .rcx);
    try xb.movGprToXmm(.w32, .xmm14, .r8);
    try xb.movXmmToGpr(.w64, .rdx, .xmm7);
    try xb.movXmmToGpr(.w32, .r12, .xmm9);
    try xb.xorFp(.f64, .xmm1, .xmm2);
    try xb.xorFp(.f32, .xmm10, .xmm11);
    try xb.loadXmm(.f64, .xmm2, .rbp, -16);
    try xb.loadXmmMem(.f32, .xmm12, .r13, .{ .reg = .r14, .scale = 3 }, 4);
    try xb.storeXmm(.f64, .rsp, 8, .xmm3);
    try xb.storeXmmMem(.f32, .rax, .{ .reg = .r11, .scale = 2 }, 0, .xmm15);
    try xb.movdquLoad(.xmm4, .rdi, 0);
    try xb.movdquLoadMem(.xmm9, .rsi, .{ .reg = .r12, .scale = 3 }, -32);
    try xb.movdquStore(.r8, 256, .xmm1);
    try xb.movdqaReg(.xmm3, .xmm11);
    try xb.paddd(.xmm1, .xmm2);
    try xb.pmulld(.xmm8, .xmm9);
    try xb.sse66(0x38, 0x29, .xmm2, .xmm3);
    try xb.sse66(0x38, 0x39, .xmm0, .xmm1);
    try xb.roundScalar(.f64, .xmm1, .xmm2, 11);
    try xb.cmpUnordPacked(.f64, .xmm5, .xmm5);
    try xb.cmpPacked(.f32, .xmm2, .xmm3, 1);
    try xb.pshufd(.xmm3, .xmm10, 0x44);
    try xb.shufps(.xmm1, .xmm2, 0x88);
    try xb.punpcklqdq(.xmm12, .xmm12);
    try xb.sqrtpd(.xmm6, .xmm7);
    try xb.cvtdq2ps(.xmm1, .xmm9);
    try xb.pextrw(.rax, .xmm3, 5);
    try xb.pinsrw(.xmm2, .rcx, 3);
    try xb.pmovmskb(.rdx, .xmm11);
    try xb.psImm(.srld, .xmm4, 3);
    try xb.psImm(.sllq, .xmm13, 63);
    try xb.psImm(.sraw, .xmm1, 15);
    try xb.psImm(.srldq, .xmm2, 8);
    try xb.maxps(.xmm3, .xmm4);
    try xb.pandn(.xmm9, .xmm10);
    // `clang -c --target=x86_64-linux-gnu` on the matching `vmovsd xmm1, xmm1, xmm2` ... `vpandn
    // xmm9, xmm9, xmm10` (Intel syntax; destructive SSE ops take vvvv = dst). `vmovdqa xmm3,
    // xmm11` uses the 6F (load) form; clang picks 7F, both decode to the same instruction.
    const expected = [_]u8{
        0xc5, 0xf3, 0x10, 0xca, 0xc5, 0x33, 0x58, 0xcb,
        0xc4, 0xc1, 0x5a, 0x51, 0xe4, 0xc4, 0xc1, 0x7a,
        0x5a, 0xc7, 0xc5, 0x79, 0x2e, 0xc1, 0xc4, 0xc1,
        0x78, 0x2e, 0xd2, 0xc4, 0xe1, 0xd3, 0x2a, 0xe8,
        0xc4, 0x41, 0x22, 0x2a, 0xd9, 0xc4, 0x61, 0xfb,
        0x2c, 0xd3, 0xc4, 0xc1, 0x7a, 0x2c, 0xc5, 0xc4,
        0xe1, 0xf9, 0x6e, 0xf1, 0xc4, 0x41, 0x79, 0x6e,
        0xf0, 0xc4, 0xe1, 0xf9, 0x7e, 0xfa, 0xc4, 0x41,
        0x79, 0x7e, 0xcc, 0xc5, 0xf1, 0x57, 0xca, 0xc4,
        0x41, 0x28, 0x57, 0xd3, 0xc5, 0xfb, 0x10, 0x55,
        0xf0, 0xc4, 0x01, 0x7a, 0x10, 0x64, 0xf5, 0x04,
        0xc5, 0xfb, 0x11, 0x5c, 0x24, 0x08, 0xc4, 0x21,
        0x7a, 0x11, 0x3c, 0x98, 0xc5, 0xfa, 0x6f, 0x27,
        0xc4, 0x21, 0x7a, 0x6f, 0x4c, 0xe6, 0xe0, 0xc4,
        0xc1, 0x7a, 0x7f, 0x88, 0x00, 0x01, 0x00, 0x00,
        0xc4, 0xc1, 0x79, 0x6f, 0xdb, 0xc5, 0xf1, 0xfe,
        0xca, 0xc4, 0x42, 0x39, 0x40, 0xc1, 0xc4, 0xe2,
        0x69, 0x29, 0xd3, 0xc4, 0xe2, 0x79, 0x39, 0xc1,
        0xc4, 0xe3, 0x71, 0x0b, 0xca, 0x0b, 0xc5, 0xd1,
        0xc2, 0xed, 0x03, 0xc5, 0xe8, 0xc2, 0xd3, 0x01,
        0xc4, 0xc1, 0x79, 0x70, 0xda, 0x44, 0xc5, 0xf0,
        0xc6, 0xca, 0x88, 0xc4, 0x41, 0x19, 0x6c, 0xe4,
        0xc5, 0xf9, 0x51, 0xf7, 0xc4, 0xc1, 0x78, 0x5b,
        0xc9, 0xc5, 0xf9, 0xc5, 0xc3, 0x05, 0xc5, 0xe9,
        0xc4, 0xd1, 0x03, 0xc4, 0xc1, 0x79, 0xd7, 0xd3,
        0xc5, 0xd9, 0x72, 0xd4, 0x03, 0xc4, 0xc1, 0x11,
        0x73, 0xf5, 0x3f, 0xc5, 0xf1, 0x71, 0xe1, 0x0f,
        0xc5, 0xe9, 0x73, 0xda, 0x08, 0xc5, 0xe0, 0x5f,
        0xdc, 0xc4, 0x41, 0x31, 0xdf, 0xca,
    };
    try std.testing.expectEqualSlices(u8, &expected, xb.bytes.items);
}

test "P6.R2 packed NaN test encodings match LLVM" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.vcmpPacked(true, .f32, .xmm12, .xmm2, .xmm9, 3);
    try xb.vcmpPacked(false, .f64, .xmm1, .xmm10, .xmm3, 3);
    try xb.movmskps(.r10, .xmm9);
    try xb.vmovmskps256(.r10, .xmm9);
    try xb.vporPxor256(false, .xmm11, .xmm3);
    try xb.vporPxor256(true, .xmm3, .xmm12);
    try std.testing.expectEqualSlices(u8, &.{
        0xc4, 0x41, 0x6c, 0xc2, 0xe1, 0x03, // vcmpunordps %ymm9, %ymm2, %ymm12
        0xc5, 0xa9, 0xc2, 0xcb, 0x03, // vcmpunordpd %xmm3, %xmm10, %xmm1
        0x45, 0x0f, 0x50, 0xd1, // movmskps %xmm9, %r10d
        0xc4, 0x41, 0x7c, 0x50, 0xd1, // vmovmskps %ymm9, %r10d
        0xc5, 0x25, 0xeb, 0xdb, // vpor %ymm3, %ymm11, %ymm11
        0xc4, 0xc1, 0x65, 0xef, 0xdc, // vpxor %ymm12, %ymm3, %ymm3
    }, xb.bytes.items);
}

test "P6.R9 dependency-free conversions and word shuffles match clang" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.unaryFpFresh(.f32, 0x5a, .xmm9, .xmm1); // xorps xmm9, xmm9; cvtss2sd xmm9, xmm1
    try xb.cvtsi2sFresh(.f64, .w64, .xmm2, .rax); // xorps xmm2, xmm2; cvtsi2sd xmm2, rax
    try xb.pshufWords(false, .xmm0, .xmm1, 27);
    try xb.pshufWords(true, .xmm0, .xmm9, 27);
    try xb.blendps(.xmm0, .xmm1, 10);
    xb.vex128 = true;
    try xb.unaryFpFresh(.f64, 0x5a, .xmm2, .xmm3); // vcvtsd2ss xmm2, xmm3, xmm3
    try std.testing.expectEqualSlices(u8, &.{
        0x45, 0x0f, 0x57, 0xc9, 0xf3, 0x44, 0x0f, 0x5a, 0xc9, 0x0f, 0x57, 0xd2, 0xf2, 0x48, 0x0f, 0x2a, 0xd0,
        0xf2, 0x0f, 0x70, 0xc1, 0x1b, 0xf3, 0x41, 0x0f, 0x70, 0xc1, 0x1b, 0x66, 0x0f, 0x3a, 0x0c, 0xc1, 0x0a,
        0xc5, 0xe3, 0x5a, 0xd3,
    }, xb.bytes.items);
}

test "packed FP conversions match clang" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.vcvtPacked256(true, .xmm2, .xmm3);
    try xb.vcvtPacked256(false, .xmm2, .xmm3);
    try xb.ssePs(0x5a, .xmm2, .xmm3); // cvtps2pd
    try xb.sse66(null, 0x5a, .xmm2, .xmm3); // cvtpd2ps
    try std.testing.expectEqualSlices(u8, &.{ 0xc5, 0xfc, 0x5a, 0xd3, 0xc5, 0xfd, 0x5a, 0xd3, 0x0f, 0x5a, 0xd3, 0x66, 0x0f, 0x5a, 0xd3 }, xb.bytes.items);
}

test "256-bit packed word and byte operations match clang" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.vpint256(0xfc, .xmm1, .xmm2, .xmm3); // vpaddb
    try xb.vpint256(0xf9, .xmm1, .xmm2, .xmm3); // vpsubw
    try xb.vpint256(0xd5, .xmm1, .xmm2, .xmm3); // vpmullw
    try xb.vpint256(0xf5, .xmm1, .xmm2, .xmm3); // vpmaddwd
    try xb.vpint256(0xf4, .xmm1, .xmm2, .xmm3); // vpmuludq
    try std.testing.expectEqualSlices(u8, &.{ 0xc5, 0xed, 0xfc, 0xcb, 0xc5, 0xed, 0xf9, 0xcb, 0xc5, 0xed, 0xd5, 0xcb, 0xc5, 0xed, 0xf5, 0xcb, 0xc5, 0xed, 0xf4, 0xcb }, xb.bytes.items);
}

test "P6.S3 steps of one by inc and dec match clang" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.stepGpr(.w64, .rax, true); // 48 ff c0
    try xb.stepGpr(.w64, .r9, false); // 49 ff c9
    try xb.stepGpr(.w32, .rdi, true); // ff c7
    try xb.stepGpr(.w32, .r12, false); // 41 ff cc
    try std.testing.expectEqualSlices(u8, &.{ 0x48, 0xff, 0xc0, 0x49, 0xff, 0xc9, 0xff, 0xc7, 0x41, 0xff, 0xcc }, xb.bytes.items);
}

test "imul with an immediate" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.imulImm(.w64, .rdi, .rsi, 13); // 48 6b fe 0d
    try xb.imulImm(.w32, .r10, .r9, 1000); // 45 69 d1 e8 03 00 00
    try xb.imulImm(.w64, .rax, .r8, -129); // 49 69 c0 7f ff ff ff
    try std.testing.expectEqualSlices(u8, &.{ 0x48, 0x6b, 0xfe, 0x0d, 0x45, 0x69, 0xd1, 0xe8, 0x03, 0, 0, 0x49, 0x69, 0xc0, 0x7f, 0xff, 0xff, 0xff }, xb.bytes.items);
}

test "scalar min/max and lane packing match clang" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.minMaxFp(.f32, false, .xmm1, .xmm9); // minss
    try xb.minMaxFp(.f32, true, .xmm8, .xmm2); // maxss
    try xb.minMaxFp(.f64, false, .xmm1, .xmm2); // minsd
    try xb.minMaxFp(.f64, true, .xmm9, .xmm10); // maxsd
    try xb.sse66(null, 0x67, .xmm1, .xmm9); // packuswb
    try xb.sse66(null, 0x6b, .xmm8, .xmm2); // packssdw
    xb.vex128 = true;
    try xb.sse66(null, 0x67, .xmm1, .xmm9);
    try xb.minMaxFp(.f64, true, .xmm1, .xmm2);
    try std.testing.expectEqualSlices(u8, &.{
        0xf3, 0x41, 0x0f, 0x5d, 0xc9, 0xf3, 0x44, 0x0f, 0x5f, 0xc2, 0xf2, 0x0f, 0x5d, 0xca, 0xf2, 0x45, 0x0f, 0x5f, 0xca,
        0x66, 0x41, 0x0f, 0x67, 0xc9, 0x66, 0x44, 0x0f, 0x6b, 0xc2, 0xc4, 0xc1, 0x71, 0x67, 0xc9, 0xc5, 0xf3, 0x5f, 0xca,
    }, xb.bytes.items);
}

test "P6.R8 narrow compares, constant stores and 32-bit lea match clang; flags are reused only where they hold" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.cmpImm8Narrow(.b8, .rcx, -5);
    try xb.cmpImm8Narrow(.b8, .rsi, -5);
    try xb.cmpImm8Narrow(.b8, .r9, -5);
    try xb.cmpImm8Narrow(.b16, .rcx, -5);
    try xb.cmpImm8Narrow(.b16, .r9, -5);
    try xb.storeImmMem(.b8, .rdi, null, 3, -2);
    try xb.storeImmMem(.b16, .r9, .{ .reg = .r10, .scale = 2 }, 300, 0x1234);
    try xb.storeImmMem(.b32, .r12, null, 0, 7);
    try xb.storeImmMem(.b64, .r13, .{ .reg = .rax, .scale = 3 }, 0, -9);
    try xb.leaMemW(.w32, .rax, .rdi, .{ .reg = .rsi, .scale = 0 }, 0);
    try xb.leaMemW(.w32, .r9, .r10, null, -48);
    try std.testing.expectEqualSlices(u8, &.{
        0x80, 0xf9, 0xfb, 0x40, 0x80, 0xfe, 0xfb, 0x41, 0x80, 0xf9, 0xfb, 0x66, 0x83, 0xf9, 0xfb, 0x66, 0x41, 0x83, 0xf9, 0xfb, //
        0xc6, 0x47, 0x03, 0xfe, 0x66, 0x43, 0xc7, 0x84, 0x91, 0x2c, 0x01, 0,    0,    0x34, 0x12, 0x41, 0xc7, 0x04, 0x24, 7, 0, 0, 0, //
        0x49, 0xc7, 0x44, 0xc5, 0,    0xf7, 0xff, 0xff, 0xff, 0x8d, 0x04, 0x37, 0x45, 0x8d, 0x4a, 0xd0,
    }, xb.bytes.items);

    const Case = struct { w: Width, r: abi.Gpr, cond: Cond, bitwise: bool, reused: bool };
    for ([_]Case{
        .{ .w = .w32, .r = .rcx, .cond = .ne, .bitwise = false, .reused = true },
        // An addition may overflow, so its sign flag alone does not order the result against zero.
        .{ .w = .w32, .r = .rcx, .cond = .l, .bitwise = false, .reused = false },
        .{ .w = .w32, .r = .rcx, .cond = .l, .bitwise = true, .reused = true },
        .{ .w = .w64, .r = .rcx, .cond = .e, .bitwise = true, .reused = false },
        .{ .w = .w32, .r = .rdx, .cond = .e, .bitwise = true, .reused = false },
    }) |c| {
        const start = xb.currentOffset();
        xb.noteFlags(.w32, .rcx, c.bitwise);
        try xb.testFor(c.w, c.r, c.cond);
        try std.testing.expectEqual(c.reused, xb.currentOffset() == start);
    }
    xb.noteFlags(.w32, .rcx, true);
    try xb.movGpr(.w64, .rax, .rdx); // anything emitted in between ends the reuse
    const start = xb.currentOffset();
    try xb.testFor(.w32, .rcx, .e);
    try std.testing.expect(xb.currentOffset() != start);
}

test "P6.R8 VEX operations read the first source without a copy" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    xb.vex128 = true;
    try xb.copyForOp(.xmm3, .xmm2);
    try xb.mulFp(.f64, .xmm3, .xmm1); // vmulsd xmm3, xmm2, xmm1
    try xb.copyForOp(.xmm3, .xmm9);
    try xb.psImm(.slld, .xmm3, 4); // vpslld xmm3, xmm9, 4
    try xb.sse66(null, 0xfe, .xmm3, .xmm1); // vpaddd xmm3, xmm3, xmm1
    try std.testing.expectEqualSlices(u8, &.{ 0xc5, 0xeb, 0x59, 0xd9, 0xc4, 0xc1, 0x61, 0x72, 0xf1, 0x04, 0xc5, 0xe1, 0xfe, 0xd9 }, xb.bytes.items);
}

test "P6.R5 256-bit broadcasts and column shuffles" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    xb.vex128 = true;
    try xb.vpbroadcast256(.xmm11, .xmm2, 2); // vpbroadcastw ymm11, xmm2
    try xb.vpbroadcast256(.xmm1, .xmm2, 8); // vpbroadcastq ymm1, xmm2
    try xb.vperm2i128(.xmm1, .xmm2, .xmm9, 0x31); // vperm2i128 ymm1, ymm2, ymm9, 0x31
    xb.l256 = true;
    try xb.copyForOp(.xmm8, .xmm2);
    try xb.sse66(null, 0x60, .xmm8, .xmm3); // vpunpcklbw ymm8, ymm2, ymm3
    try xb.copyForOp(.xmm1, .xmm9);
    try xb.psImm(.srlw, .xmm1, 8); // vpsrlw ymm1, ymm9, 8
    try xb.copyForOp(.xmm1, .xmm2);
    try xb.sse66(null, 0x67, .xmm1, .xmm3); // vpackuswb ymm1, ymm2, ymm3
    try std.testing.expectEqualSlices(u8, &.{
        0xc4, 0x62, 0x7d, 0x79, 0xda, 0xc4, 0xe2, 0x7d, 0x59, 0xca,
        0xc4, 0xc3, 0x6d, 0x46, 0xc9, 0x31, 0xc5, 0x6d, 0x60, 0xc3,
        0xc4, 0xc1, 0x75, 0x71, 0xd1, 0x08, 0xc5, 0xed, 0x67, 0xcb,
    }, xb.bytes.items);
}

test "P6.R5 256-bit compares and blends" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.vpint256Map2(0x37, .xmm1, .xmm2, .xmm9); // vpcmpgtq ymm1, ymm2, ymm9
    try xb.vcmpfp256(false, 0x11, .xmm8, .xmm2, .xmm3); // vcmpltps ymm8, ymm2, ymm3 (0x11: quiet)
    try xb.vcmpfp256(true, 0x04, .xmm1, .xmm2, .xmm3); // vcmpneqpd ymm1, ymm2, ymm3
    try xb.vpblendvb256(.xmm1, .xmm2, .xmm3, .xmm12); // vpblendvb ymm1, ymm2, ymm3, ymm12
    try std.testing.expectEqualSlices(u8, &.{
        0xc4, 0xc2, 0x6d, 0x37, 0xc9, 0xc5, 0x6c, 0xc2, 0xc3, 0x11,
        0xc5, 0xed, 0xc2, 0xcb, 0x04, 0xc4, 0xe3, 0x6d, 0x4c, 0xcb,
        0xc0,
    }, xb.bytes.items);
}

test "P6.Z2 masked 256-bit stores" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.vpmaskmovStore256(false, .rdi, .xmm1, .xmm0);
    try xb.vpmaskmovStore256(true, .r13, .xmm1, .xmm9);
    try std.testing.expectEqualSlices(u8, &.{ 0xc4, 0xe2, 0x75, 0x8e, 0x07, 0xc4, 0x42, 0xf5, 0x8e, 0x4d, 0x00 }, xb.bytes.items);
}

test "P6.U1 shifts by a register, whole-vector rounding and byte extension match clang" {
    var xb = X64Buffer.init(std.testing.allocator);
    defer xb.deinit();
    try xb.shiftX(.shl, .w64, .r11, .r10, .r9);
    try xb.shiftX(.sar, .w32, .r8, .rdx, .rcx);
    try xb.shiftX(.shr, .w64, .r15, .rbx, .rax);
    try xb.roundPacked(.f64, true, .xmm3, .xmm9, 11);
    try xb.roundPacked(.f32, true, .xmm12, .xmm2, 9);
    try xb.roundPacked(.f64, false, .xmm3, .xmm9, 10);
    try xb.roundPacked(.f32, false, .xmm11, .xmm1, 8);
    try xb.cvttps2dq(true, .xmm3, .xmm9);
    try xb.cvttps2dq(false, .xmm3, .xmm9);
    try xb.cmpPackedPs(.xmm3, .xmm9, 2);
    try xb.vpmovmskb256(.r10, .xmm9);
    try xb.punpckl(1, .xmm3, .xmm9);
    try xb.punpckl(2, .xmm12, .xmm1);
    try xb.punpckl(4, .xmm2, .xmm1);
    try xb.pmovxb(false, 8, .xmm3, .xmm9);
    try xb.pmovxb(true, 4, .xmm12, .xmm1);
    try xb.pmovxb(false, 2, .xmm2, .xmm1);
    try std.testing.expectEqualSlices(u8, &.{
        0xc4, 0x42, 0xb1, 0xf7, 0xda, // shlxq %r9, %r10, %r11
        0xc4, 0x62, 0x72, 0xf7, 0xc2, // sarxl %ecx, %edx, %r8d
        0xc4, 0x62, 0xfb, 0xf7, 0xfb, // shrxq %rax, %rbx, %r15
        0xc4, 0xc3, 0x7d, 0x09, 0xd9, 0x0b, // vroundpd $0xb, %ymm9, %ymm3
        0xc4, 0x63, 0x7d, 0x08, 0xe2, 0x09, // vroundps $0x9, %ymm2, %ymm12
        0x66, 0x41, 0x0f, 0x3a, 0x09, 0xd9, 0x0a, // roundpd $0xa, %xmm9, %xmm3
        0x66, 0x44, 0x0f, 0x3a, 0x08, 0xd9, 0x08, // roundps $0x8, %xmm1, %xmm11
        0xc4, 0xc1, 0x7e, 0x5b, 0xd9, // vcvttps2dq %ymm9, %ymm3
        0xf3, 0x41, 0x0f, 0x5b, 0xd9, // cvttps2dq %xmm9, %xmm3
        0x41, 0x0f, 0xc2, 0xd9, 0x02, // cmpleps %xmm9, %xmm3
        0xc4, 0x41, 0x7d, 0xd7, 0xd1, // vpmovmskb %ymm9, %r10d
        0x66, 0x41, 0x0f, 0x60, 0xd9, // punpcklbw %xmm9, %xmm3
        0x66, 0x44, 0x0f, 0x61, 0xe1, // punpcklwd %xmm1, %xmm12
        0x66, 0x0f, 0x62, 0xd1, // punpckldq %xmm1, %xmm2
        0x66, 0x41, 0x0f, 0x38, 0x32, 0xd9, // pmovzxbq %xmm9, %xmm3
        0x66, 0x44, 0x0f, 0x38, 0x21, 0xe1, // pmovsxbd %xmm1, %xmm12
        0x66, 0x0f, 0x38, 0x30, 0xd1, // pmovzxbw %xmm1, %xmm2
    }, xb.bytes.items);
}
