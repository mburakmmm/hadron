const std = @import("std");
const module_mod = @import("../../hir/module.zig");
const mir = @import("../../mir/mir.zig");
const switch_lower = @import("../../mir/switch_lower.zig");
const shrink_wrap = @import("../../mir/shrink_wrap.zig");
const carry_link = @import("../../mir/carry_link.zig");
const image = @import("../../object/image.zig");
const abi = @import("abi.zig");
const encoder = @import("encoder.zig");
const unwind = @import("../../codegen/unwind.zig");
const stack_map = @import("../../codegen/stack_map.zig");
const lines = @import("../../codegen/lines.zig");
const div_facts = @import("../../opt/div_facts.zig");
const frame = @import("frame.zig");
const selector = @import("selector.zig");
const code_align = @import("../../target/code_align.zig");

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
    unwind: unwind.Table,
    lines: ?lines.Table = null,
    stack_map: stack_map.Table,
    /// Start of the function in bytes that the code was laid out for.
    align_bytes: u32 = 4,

    pub fn deinit(self: *EmittedFunction) void {
        self.allocator.free(self.code);
        self.allocator.free(self.fixups);
        self.unwind.deinit();
        self.stack_map.deinit();
        if (self.lines) |*l| l.deinit();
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
fn pickFreeTempGpr(cb: *const encoder.CodeBuffer, ops: ?[]const mir.MOperand, avoid: []const abi.PReg) EmitError!abi.PReg {
    const candidates = [_]abi.PReg{ abi.gpr_scratch_regs[2], abi.gpr_scratch_regs[1], abi.gpr_scratch_regs[0] };
    outer: for (candidates[@intFromBool(cb.x15_lent)..]) |cand| {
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

/// A shuffle as permute instructions, or as a copy of one source with single lanes replaced; false
/// when no lane stays in place and no permute matches. Lane indices `>= n` select from `vb`.
fn emitShuffle(cb: *encoder.CodeBuffer, ops: []const mir.MOperand, sz_in: encoder.VecSize, dst: abi.PReg, va: abi.PReg, vb: abi.PReg, idx: [2]u64, n_in: u8) !bool {
    var m: [16]u8 = undefined;
    var n = n_in;
    var log2: u2 = @backingInt(sz_in);
    const same = abi.PReg.eql(va, vb);
    for (0..n) |i| {
        m[i] = @truncate(idx[i / 8] >> @intCast(8 * (i % 8)));
        if (same) m[i] %= n;
    }
    // Pairs of neighbours that move together are one lane of twice the width.
    widen: while (log2 < 3) {
        for (0..n / 2) |i| if (m[2 * i] % 2 != 0 or m[2 * i + 1] != m[2 * i] + 1) break :widen;
        for (0..n / 2) |i| m[i] = m[2 * i] / 2;
        n /= 2;
        log2 += 1;
    }
    const sz: encoder.VecSize = @fromBackingInt(log2);
    const eb: u8 = @as(u8, 1) << log2;
    const mask = m[0..n];
    if (std.mem.allEqual(u8, mask, mask[0])) {
        _ = try cb.emit(try encoder.dupVecElem(sz, dst, if (mask[0] < n) va else vb, mask[0] % n));
        return true;
    }
    // Every ordered pair of sources; `lane(k)` is lane k of the pair laid end to end.
    for ([_][2]u8{ .{ 0, 0 }, .{ n, n }, .{ 0, n }, .{ n, 0 } }) |base| {
        const r1 = if (base[0] == 0) va else vb;
        const r2 = if (base[1] == 0) va else vb;
        const Pair = struct {
            b: [2]u8,
            n: u8,
            fn lane(p: @This(), k: usize) u8 {
                return p.b[k / p.n] + @as(u8, @intCast(k % p.n));
            }
        };
        const p: Pair = .{ .b = base, .n = n };
        for (0..n) |start| {
            var ok = true;
            for (mask, 0..) |x, i| ok = ok and x == p.lane(start + i);
            if (!ok) continue;
            if (start == 0) {
                if (!abi.PReg.eql(dst, r1)) _ = try cb.emit(try encoder.movVec16B(dst, r1));
            } else _ = try cb.emit(try encoder.extVec(dst, r1, r2, @intCast(start * eb)));
            return true;
        }
        for ([_]encoder.VecPerm{ .zip1, .zip2, .uzp1, .uzp2, .trn1, .trn2 }) |kind| {
            var ok = true;
            for (mask, 0..) |x, i| ok = ok and x == p.lane(switch (kind) {
                .zip1 => i / 2 + (i % 2) * n,
                .zip2 => n / 2 + i / 2 + (i % 2) * n,
                .uzp1 => 2 * i,
                .uzp2 => 2 * i + 1,
                .trn1 => i - i % 2 + (i % 2) * n,
                .trn2 => i - i % 2 + 1 + (i % 2) * n,
            });
            if (!ok) continue;
            _ = try cb.emit(try encoder.permVec(kind, sz, dst, r1, r2));
            return true;
        }
        if (base[0] != base[1]) continue;
        for ([_]u8{ 2, 4, 8, 16 }) |group| {
            if (group <= eb) continue;
            const k = group / eb;
            var ok = true;
            for (mask, 0..) |x, i| ok = ok and x == base[0] + i - i % k + (k - 1 - i % k);
            if (!ok) continue;
            _ = try cb.emit(try encoder.revVec(@min(group, 8), sz, dst, r1));
            if (group == 16) _ = try cb.emit(try encoder.extVec(dst, dst, dst, 8));
            return true;
        }
    }
    // A copy of the source that keeps the most lanes in place, with the others replaced.
    var keep = [2]u8{ 0, 0 };
    for (mask, 0..) |x, i| if (x % n == i) {
        keep[x / n] += 1;
    };
    const from_b = keep[1] > keep[0];
    if (keep[@intFromBool(from_b)] == 0) return false;
    const src = if (from_b) vb else va;
    const other = if (from_b) va else vb;
    // In place only when `dst` holds the kept source and no replaced lane is read from it.
    var in_place = !abi.PReg.eql(dst, other);
    if (abi.PReg.eql(dst, src)) for (mask, 0..) |x, i| {
        if ((x >= n) == from_b and x % n != i) in_place = false;
    };
    const r = if (in_place) dst else try pickFreeTempFp(ops, &.{ dst, va, vb });
    if (!abi.PReg.eql(r, src)) _ = try cb.emit(try encoder.movVec16B(r, src));
    for (mask, 0..) |x, i| {
        if ((x >= n) == from_b and x % n == i) continue;
        _ = try cb.emit(try encoder.insVecElemToElem(sz, r, @intCast(i), if (x < n) va else vb, x % n));
    }
    if (!abi.PReg.eql(r, dst)) _ = try cb.emit(try encoder.movVec16B(dst, r));
    return true;
}

/// Instructions `emitImm64` takes for `val`.
fn immLength(w: encoder.Width, val: u64) usize {
    const n: usize = if (w == .w32) 2 else 4;
    var zeros: usize = 0;
    var ones: usize = 0;
    for (0..n) |i| {
        const chunk: u16 = @truncate(val >> @intCast(i * 16));
        zeros += @intFromBool(chunk == 0);
        ones += @intFromBool(chunk == 0xffff);
    }
    const k = @max(1, n - @max(zeros, ones));
    return if (k > 1 and encoder.encodeLogicalImm(w, val) != null) 1 else k;
}

fn emitImm64(cb: *encoder.CodeBuffer, w: encoder.Width, rd: abi.PReg, raw_val: u64) !void {
    const val: u64 = if (w == .w32) raw_val & 0xffff_ffff else raw_val;
    if (cb.use_pool and w == .x64 and immLength(w, val) == 4) return cb.loadLiteral(rd, val, 8);
    if (val == 0) {
        _ = try cb.emit(try encoder.movz(w, rd, 0, 0));
        return;
    }
    const n: usize = if (w == .w32) 2 else 4;
    var zeros: usize = 0;
    var ones: usize = 0;
    for (0..n) |i| {
        const chunk: u16 = @truncate(val >> @intCast(i * 16));
        if (chunk == 0) zeros += 1;
        if (chunk == 0xffff) ones += 1;
    }
    // `movz`/`movn` sets the halfwords that are all zeros or all ones; every other one costs a `movk`.
    if (n - @max(zeros, ones) > 1) if (encoder.encodeLogicalImm(w, val)) |li| {
        _ = try cb.emit(try encoder.orrImm(w, rd, abi.PReg.xzr, li));
        return;
    };
    const rest: u16 = if (ones > zeros) 0xffff else 0;
    var first = true;
    for (0..n) |i| {
        const shift: u6 = @intCast(i * 16);
        const chunk: u16 = @truncate(val >> shift);
        if (chunk == rest) continue;
        _ = try cb.emit(if (!first) try encoder.movk(w, rd, chunk, shift) else if (rest == 0) try encoder.movz(w, rd, chunk, shift) else try encoder.movn(w, rd, ~chunk, shift));
        first = false;
    }
    if (first) _ = try cb.emit(try encoder.movn(w, rd, 0, 0)); // all ones
}

const LdStKind = union(enum) { gpr: encoder.MemSize, fp: encoder.FpWidth, q128 };

/// Emits a load (`is_load`) or store of `rt` at the addressing mode given by the selector's
/// optional trailing operands (M05P/P3.2): none = `[base]`; one immediate = `[base, #byte_off]`;
/// register + immediate = `[base, idx{, lsl #log2(size)}]` with the immediate selecting scaling.
fn emitLdSt(cb: *encoder.CodeBuffer, kind: LdStKind, is_load: bool, rt: abi.PReg, base: abi.PReg, extra: []const mir.MOperand) !void {
    if (extra.len == 2) {
        const idx = extra[0].kind.reg.preg;
        const scaled = extra[1].kind.imm_u64 != 0;
        _ = try cb.emit(switch (kind) {
            .gpr => |ms| if (is_load) try encoder.ldrRegOffS(ms, rt, base, idx, scaled) else try encoder.strRegOffS(ms, rt, base, idx, scaled),
            .fp => |fw| if (is_load) try encoder.ldrFpRegOffS(fw, rt, base, idx, scaled) else try encoder.strFpRegOffS(fw, rt, base, idx, scaled),
            .q128 => if (is_load) try encoder.ldrQRegOff(rt, base, idx, scaled) else try encoder.strQRegOff(rt, base, idx, scaled),
        });
        return;
    }
    const off: u32 = if (extra.len == 1) std.math.cast(u32, extra[0].kind.imm_u64) orelse return error.ImmediateOutOfRange else 0;
    _ = try cb.emit(switch (kind) {
        .gpr => |ms| if (is_load) try encoder.ldrUOff(ms, rt, base, off) else try encoder.strUOff(ms, rt, base, off),
        .fp => |fw| if (is_load) try encoder.ldrFpUOff(fw, rt, base, off) else try encoder.strFpUOff(fw, rt, base, off),
        .q128 => if (is_load) try encoder.ldrQRegUOff(rt, base, off) else try encoder.strQRegUOff(rt, base, off),
    });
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
    // A loaded general-purpose register holds its own address first. Another one may hold an
    // operand reloaded just before: only x15 is sure to be free, if it was not lent.
    const base_reg = if (use_sp) abi.PReg.sp else if (rt.bank == .gpr) rt else if (cb.x15_lent) return error.ScratchExhausted else (try pickFreeTempGpr(cb, null, &.{}));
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
    const base_reg = if (use_sp) abi.PReg.sp else if (cb.x15_lent) return error.ScratchExhausted else (try pickFreeTempGpr(cb, null, &.{rt}));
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

/// M05P/P3.1: emits the flag-setting part of a compare-and-set op (`cmp_set*` operands
/// `[a, b, cond]`, `cmp_set_imm*` operands `[a, imm12, shift12, cmn, cond]`, both without the def)
/// and returns the condition that holds when the compare is true.
fn emitCompare(cb: *encoder.CodeBuffer, aop: selector.AArch64Op, ops: []const mir.MOperand) !encoder.Cond {
    switch (aop) {
        .cmp_set32, .cmp_set64 => {
            const w: encoder.Width = if (aop == .cmp_set64) .x64 else .w32;
            _ = try cb.emit(try encoder.cmpReg(w, ops[0].kind.reg.preg, ops[1].kind.reg.preg));
            return @fromBackingInt(@intCast(@as(u4, @intCast(ops[2].kind.imm_u64))));
        },
        .cmp_set_imm32, .cmp_set_imm64 => {
            const w: encoder.Width = if (aop == .cmp_set_imm64) .x64 else .w32;
            const imm12: u32 = @intCast(ops[1].kind.imm_u64);
            const sh = ops[2].kind.imm_u64 != 0;
            _ = try cb.emit(if (ops[3].kind.imm_u64 != 0)
                try encoder.cmnImm(w, ops[0].kind.reg.preg, imm12, sh)
            else
                try encoder.cmpImmSh(w, ops[0].kind.reg.preg, imm12, sh));
            return @fromBackingInt(@intCast(@as(u4, @intCast(ops[4].kind.imm_u64))));
        },
        // The conditions of `fcmp_set*` are false on unordered operands exactly when the HIR
        // compare is, and so are their inversions the other way round (`mi`/`pl`, `ls`/`hi`, ...).
        .fcmp_set32, .fcmp_set64 => {
            _ = try cb.emit(try encoder.fcmp(if (aop == .fcmp_set64) .d64 else .s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg));
            return @fromBackingInt(@intCast(@as(u4, @intCast(ops[2].kind.imm_u64))));
        },
        .cmp_chain => {
            const n = (ops.len - 2) / 2;
            var cond: encoder.Cond = .al;
            for (0..n) |k| {
                const l = selector.ChainLink.at(ops[ops.len - 2].kind.imm_u64, k);
                const a = ops[2 * k].kind.reg.preg;
                const b = ops[2 * k + 1].kind;
                const w: encoder.Width = if (l.wide) .x64 else .w32;
                const fw: encoder.FpWidth = if (l.wide) .d64 else .s32;
                const own: encoder.Cond = @fromBackingInt(l.cond);
                // `and`: compare while the links before hold, else flags that fail this one; `or`: the
                // other way round.
                const go = if (l.any) cond.invert() else cond;
                const nzcv = (if (l.any) own else own.invert()).flags();
                _ = try cb.emit(if (k == 0) (if (l.fp)
                    try encoder.fcmp(fw, a, b.reg.preg)
                else if (b == .reg)
                    try encoder.cmpReg(w, a, b.reg.preg)
                else if (l.negated)
                    try encoder.cmnImm(w, a, @intCast(b.imm_u64), false)
                else
                    try encoder.cmpImmSh(w, a, @intCast(b.imm_u64), false)) else if (l.fp)
                    try encoder.fccmp(fw, a, b.reg.preg, nzcv, go)
                else if (b == .reg)
                    try encoder.ccmpReg(w, a, b.reg.preg, nzcv, go)
                else
                    try encoder.ccmpImm(w, l.negated, a, @intCast(b.imm_u64), nzcv, go));
                cond = own;
            }
            return cond;
        },
        else => return error.UnsupportedOpcode,
    }
}

/// The compare a select, a boolean or a fused branch makes, and the registers it reads.
const FlagTest = struct {
    /// `.csel32` stands for the test of a boolean against zero.
    op: selector.AArch64Op,
    ops: []const mir.MOperand,

    fn of(aop: selector.AArch64Op, ops: []const mir.MOperand) ?FlagTest {
        return switch (aop) {
            .csel_cmp32, .csel_cmp64, .fcsel_cmp32, .fcsel_cmp64 => .{ .op = @fromBackingInt(@intCast(ops[3].kind.imm_u64 & 0xffff)), .ops = ops[4..] },
            .csel32, .csel64 => .{ .op = .csel32, .ops = ops[1..2] },
            .cmp_set32, .cmp_set64, .cmp_set_imm32, .cmp_set_imm64, .fcmp_set32, .fcmp_set64, .cmp_chain => .{ .op = aop, .ops = ops[1..] },
            else => null,
        };
    }

    fn cond(t: FlagTest) encoder.Cond {
        return if (t.op == .csel32) .ne else @fromBackingInt(@intCast(@as(u4, @intCast(t.ops[t.ops.len - 1].kind.imm_u64))));
    }

    /// Same flags: everything but the condition read from them is equal.
    fn eql(a: FlagTest, b: FlagTest) bool {
        if (a.op != b.op or a.ops.len != b.ops.len) return false;
        const n = if (a.op == .csel32) a.ops.len else a.ops.len - 1;
        for (a.ops[0..n], b.ops[0..n]) |x, y| {
            if (x.kind == .reg) {
                if (y.kind != .reg or !abi.PReg.eql(x.kind.reg.preg, y.kind.reg.preg)) return false;
            } else if (!std.meta.eql(x.kind, y.kind)) return false;
        }
        return true;
    }

    /// Whether the flags still answer the same question after `inst`.
    fn survives(t: FlagTest, inst: mir.MInst, ops: []const mir.MOperand) bool {
        const keeps = inst.op == .copy or inst.op == .const_int or (inst.op == .target_op and keep: {
            const aop: selector.AArch64Op = @fromBackingInt(@intCast(inst.target_opcode));
            break :keep switch (aop) {
                .add32, .add64, .sub32, .sub64, .mul32, .mul64, .neg32, .neg64, .mvn32, .mvn64 => true,
                .and32, .and64, .orr32, .orr64, .eor32, .eor64, .uxtb32, .uxth32, .uxtw64, .uxtw_lsl64 => true,
                .add_imm32, .add_imm64, .sub_imm32, .sub_imm64, .and_imm32, .and_imm64, .orr_imm32, .orr_imm64, .eor_imm32, .eor_imm64 => true,
                else => of(aop, ops) != null,
            };
        });
        if (!keeps) return false;
        for (t.ops) |x| if (x.kind == .reg and abi.PReg.eql(x.kind.reg.preg, ops[0].kind.reg.preg)) return false;
        return true;
    }
};

/// P6.R16b: how many low bits of each general register can be set, inside one block. An extension of
/// a register into itself that would clear bits known to be zero needs no instruction.
const KnownWidths = struct {
    bits: [31]u8 = @splat(64),
    /// Instructions of the block taken into account.
    seen: usize = 0,

    fn get(k: *const KnownWidths, o: mir.MOperand) u8 {
        return switch (o.kind) {
            .reg => |r| if (r.preg.bank == .gpr and r.preg.index < 31) k.bits[r.preg.index] else 64,
            .imm_u64 => |v| @intCast(64 - @clz(v)),
            else => 64,
        };
    }

    /// The width an extension keeps, for the three that only clear bits.
    fn extension(inst: mir.MInst) ?u8 {
        if (inst.op != .target_op) return null;
        return switch (@as(selector.AArch64Op, @fromBackingInt(@intCast(inst.target_opcode)))) {
            .uxtb32 => 8,
            .uxth32 => 16,
            .uxtw64 => 32,
            else => null,
        };
    }

    fn note(k: *KnownWidths, inst: mir.MInst, ops: []const mir.MOperand) void {
        const w = width(k, inst, ops) orelse {
            // Anything not listed may write registers its operands do not show.
            k.bits = @splat(64);
            return;
        };
        const d = ops[0].kind.reg.preg;
        if (d.bank == .gpr and d.index < 31) k.bits[d.index] = w;
        for (abi.gpr_scratch_regs) |r| k.bits[r.index] = 64;
    }

    /// Width of the only register `inst` writes; null for anything else.
    fn width(k: *const KnownWidths, inst: mir.MInst, ops: []const mir.MOperand) ?u8 {
        switch (inst.op) {
            .copy => return k.get(ops[1]),
            .const_int => {
                const v: u64 = @bitCast(ops[1].kind.imm_i64);
                return @intCast(64 - @clz(if (ops[0].constraint.any_in_class == .gpr64) v else v & 0xffff_ffff));
            },
            .target_op => {},
            else => return null,
        }
        return switch (@as(selector.AArch64Op, @fromBackingInt(@intCast(inst.target_opcode)))) {
            .uxtb32, .ldr8 => @min(8, if (extension(inst) != null) k.get(ops[1]) else 8),
            .uxth32, .ldr16 => @min(16, if (extension(inst) != null) k.get(ops[1]) else 16),
            .uxtw64 => @min(32, k.get(ops[1])),
            .cmp_set32, .cmp_set64, .cmp_set_imm32, .cmp_set_imm64, .fcmp_set32, .fcmp_set64, .cmp_chain => 1,
            .add32, .sub32, .mul32, .neg32, .mvn32, .msub32, .add_imm32, .sub_imm32, .ldr32 => 32,
            .and32, .and64 => @min(k.get(ops[1]), k.get(ops[2])),
            .orr32, .orr64, .eor32, .eor64 => @max(k.get(ops[1]), k.get(ops[2])),
            .and_imm32, .and_imm64 => @min(k.get(ops[1]), k.get(ops[2])),
            .orr_imm32, .orr_imm64, .eor_imm32, .eor_imm64 => @max(k.get(ops[1]), k.get(ops[2])),
            .csel_cmp32, .csel32 => 32,
            .uxtw_lsl64, .add64, .sub64, .mul64, .neg64, .mvn64, .msub64, .add_imm64, .sub_imm64, .ldr64, .csel64, .csel_cmp64 => 64,
            .str8, .str16, .str32, .str64 => 64,
            else => null,
        };
    }
};

/// A select: `[def, then, else, compare op, compare operands]`, or `[def, bool, then, else]`. An
/// integer arm is a register or the immediate 0 (the zero register). `combines.foldSelectArms`
/// puts a `selector.SelectElse` above bit 16 of the compare op, or in a fifth operand.
fn emitSelect(cb: *encoder.CodeBuffer, aop: selector.AArch64Op, ops: []const mir.MOperand, have_flags: bool) !void {
    const t = FlagTest.of(aop, ops).?;
    var cond = t.cond();
    if (!have_flags) {
        if (t.op == .csel32) _ = try cb.emit(try encoder.cmpImm(.w32, ops[1].kind.reg.preg, 0)) else _ = try emitCompare(cb, t.op, t.ops);
    }
    const rd = ops[0].kind.reg.preg;
    if (aop == .fcsel_cmp32 or aop == .fcsel_cmp64) {
        _ = try cb.emit(try encoder.fcsel(if (aop == .fcsel_cmp64) .d64 else .s32, rd, ops[1].kind.reg.preg, ops[2].kind.reg.preg, cond));
        return;
    }
    const w: encoder.Width = if (aop == .csel_cmp64 or aop == .csel64) .x64 else .w32;
    const fused = t.op != .csel32;
    const arms = if (fused) ops[1..3] else ops[2..4];
    const how: selector.SelectElse = @bitCast(@as(u8, @intCast(if (fused) ops[3].kind.imm_u64 >> 16 else if (ops.len > 4) ops[4].kind.imm_u64 else 0)));
    if (how.inverted) cond = cond.invert();
    const rn = if (arms[0].kind == .reg) arms[0].kind.reg.preg else abi.PReg.xzr;
    const rm = if (arms[1].kind == .reg) arms[1].kind.reg.preg else abi.PReg.xzr;
    _ = try cb.emit(switch (how.op) {
        .same => try encoder.csel(w, rd, rn, rm, cond),
        .plus_one => try encoder.csinc(w, rd, rn, rm, cond),
        .bit_not => try encoder.csinv(w, rd, rn, rm, cond),
        .negated => try encoder.csneg(w, rd, rn, rm, cond),
    });
}

/// `x == 0` / `x != 0` compares (immediate 0, eq/ne) that `cbz`/`cbnz` can test directly.
fn zeroTest(aop: selector.AArch64Op, ops: []const mir.MOperand) ?struct { eq: bool, width: encoder.Width, reg: abi.PReg } {
    if (aop != .cmp_set_imm32 and aop != .cmp_set_imm64) return null;
    if (ops[1].kind.imm_u64 != 0) return null;
    const cond: encoder.Cond = @fromBackingInt(@intCast(@as(u4, @intCast(ops[4].kind.imm_u64))));
    if (cond != .eq and cond != .ne) return null;
    return .{ .eq = cond == .eq, .width = if (aop == .cmp_set_imm64) .x64 else .w32, .reg = ops[0].kind.reg.preg };
}

/// P5.3: `x < 0` / `x >= 0` is one bit of `x`.
fn signTest(aop: selector.AArch64Op, ops: []const mir.MOperand) ?encoder.BranchFixup {
    if (aop != .cmp_set_imm32 and aop != .cmp_set_imm64) return null;
    if (ops[1].kind.imm_u64 != 0) return null;
    const cond: encoder.Cond = @fromBackingInt(@intCast(@as(u4, @intCast(ops[4].kind.imm_u64))));
    if (cond != .lt and cond != .ge) return null;
    return .{ .offset = 0, .kind = if (cond == .lt) .tbnz14 else .tbz14, .reg = ops[0].kind.reg.preg, .bit = if (aop == .cmp_set_imm64) 63 else 31, .target_block = 0 };
}

/// The branch taken when `b` is not.
fn invertedBranch(b: encoder.BranchFixup) encoder.BranchFixup {
    var r = b;
    r.kind = switch (b.kind) {
        .cbz19 => .cbnz19,
        .cbnz19 => .cbz19,
        .tbz14 => .tbnz14,
        .tbnz14 => .tbz14,
        .bcond19 => .bcond19,
        .b26 => unreachable,
    };
    r.cond = b.cond.invert();
    return r;
}

/// M05P/P3.1 two-way branch: `cond_fix` (kind/cond/width/reg; offset and target filled here) to
/// `then_blk`, otherwise `else_blk`. When `then_blk` is the next block the condition is inverted
/// and the else edge is taken instead, so only one branch is emitted; `b` is added only when the
/// remaining target is not the next block. In a function too large for the reach of a conditional
/// branch, one goes over a `b` that is taken on the opposite condition.
fn emitTwoWay(cb: *encoder.CodeBuffer, allocator: std.mem.Allocator, cond_fix: encoder.BranchFixup, then_blk: mir.MBlockId, else_blk: mir.MBlockId, next_blk_id: ?mir.MBlockId, far: bool) !void {
    const is_next = struct {
        fn f(b: mir.MBlockId, n: ?mir.MBlockId) bool {
            return n != null and mir.MBlockId.eql(b, n.?);
        }
    }.f;
    var fix = cond_fix;
    var taken = then_blk;
    var other = else_blk;
    if (is_next(then_blk, next_blk_id) and !mir.MBlockId.eql(then_blk, else_blk)) {
        fix = invertedBranch(fix);
        taken = else_blk;
        other = then_blk;
    }
    if (far) {
        const over = invertedBranch(fix);
        _ = try cb.emit(switch (over.kind) {
            .bcond19 => try encoder.bCond(over.cond, 8),
            .cbz19 => try encoder.cbz(over.width, over.reg, 8),
            .cbnz19 => try encoder.cbnz(over.width, over.reg, 8),
            .tbz14, .tbnz14, .b26 => unreachable,
        });
        fix = .{ .offset = 0, .kind = .b26, .target_block = 0 };
    }
    fix.target_block = @intCast(taken.toIndex().?);
    fix.offset = try cb.emit(switch (fix.kind) {
        .bcond19 => try encoder.bCond(fix.cond, 0),
        .cbz19 => try encoder.cbz(fix.width, fix.reg, 0),
        .cbnz19 => try encoder.cbnz(fix.width, fix.reg, 0),
        .tbz14, .tbnz14 => try encoder.tbz(fix.kind == .tbnz14, fix.reg, fix.bit, 0),
        .b26 => try encoder.b(0),
    });
    try cb.branch_fixups.append(allocator, fix);
    if (!is_next(other, next_blk_id)) {
        const off_b = try cb.emit(try encoder.b(0));
        try cb.branch_fixups.append(allocator, .{ .offset = off_b, .kind = .b26, .target_block = @intCast(other.toIndex().?) });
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

/// Emits `dst = lhs op rhs` and returns the condition that holds when the result does not fit.
/// `rhs` is a register or, for additions and subtractions of 32 and 64 bits, `[imm12, shift12]`.
/// `temps` are two instruction temps the selector requested from the register allocator
/// (early-clobber defs, distinct from every operand); additions and subtractions of 32 and 64 bits
/// use none and multiplications of these widths the first. `dst` may be `lhs` or `rhs`.
fn emitOverflowing(
    cb: *encoder.CodeBuffer,
    kind: CheckedKind,
    bits: u8,
    dst: abi.PReg,
    lhs: abi.PReg,
    rhs: union(enum) { reg: abi.PReg, imm: struct { v: u32, sh: bool } },
    temps: [2]?abi.PReg,
) !encoder.Cond {
    const w: encoder.Width = if (bits == 64) .x64 else .w32;
    if (bits >= 32) switch (kind) {
        .add_s, .add_u => {
            _ = try cb.emit(switch (rhs) {
                .reg => |r| try encoder.addsReg(w, dst, lhs, r),
                .imm => |i| try encoder.addsImm(w, dst, lhs, i.v, i.sh),
            });
            return if (kind == .add_s) .vs else .cs;
        },
        .sub_s, .sub_u => {
            _ = try cb.emit(switch (rhs) {
                .reg => |r| try encoder.subsReg(w, dst, lhs, r),
                .imm => |i| try encoder.subsImm(w, dst, lhs, i.v, i.sh),
            });
            return if (kind == .sub_s) .vs else .cc;
        },
        .mul_s, .mul_u => {},
    };
    const r = rhs.reg;
    const t = temps[0] orelse return error.InvalidOperand;
    if (bits == 64) {
        _ = try cb.emit(if (kind == .mul_s) try encoder.smulh(t, lhs, r) else try encoder.umulh(t, lhs, r));
        _ = try cb.emit(try encoder.mul(.x64, dst, lhs, r));
        _ = try cb.emit(if (kind == .mul_s) try encoder.cmpShifted(t, dst, .asr, 63) else try encoder.cmpImm(.x64, t, 0));
        return .ne;
    }
    if (bits == 32) {
        _ = try cb.emit(try encoder.mulLong(kind == .mul_s, t, lhs, r));
        _ = try cb.emit(if (kind == .mul_s) try encoder.cmpSxtw(t, t) else try encoder.cmpShifted(abi.PReg.xzr, t, .lsr, 32));
        _ = try cb.emit(try encoder.movReg(.w32, dst, t));
        return .ne;
    }

    // Sub-word (bits == 8 or 16): lhs/rhs are canonically zero-extended in [bits..31].
    const t2 = temps[1] orelse return error.InvalidOperand;
    const is_signed = (kind == .add_s or kind == .sub_s or kind == .mul_s);
    if (is_signed) {
        try signExtendSubword(cb, .x64, t, lhs, bits);
        try signExtendSubword(cb, .x64, t2, r, bits);
    } else {
        _ = try cb.emit(try encoder.movReg(.w32, t, lhs));
        _ = try cb.emit(try encoder.movReg(.w32, t2, r));
    }
    _ = try cb.emit(switch (kind) {
        .add_s, .add_u => try encoder.addReg(.x64, t, t, t2),
        .sub_s, .sub_u => try encoder.subReg(.x64, t, t, t2),
        .mul_s, .mul_u => try encoder.mul(.x64, t, t, t2),
    });
    if (is_signed) {
        try signExtendSubword(cb, .x64, t2, t, bits);
        _ = try cb.emit(try encoder.cmpReg(.x64, t, t2));
        try maskSubword(cb, dst, t, bits);
    } else {
        try maskSubword(cb, dst, t, bits);
        _ = try cb.emit(try encoder.cmpReg(.x64, t, dst));
    }
    return .ne;
}

const TrapTest = union(enum) {
    cond: encoder.Cond,
    zero: struct { encoder.Width, abi.PReg },
};

/// Traps when the test holds. The code that goes on follows directly: the check costs it one branch
/// that is not taken.
fn trapIf(cb: *encoder.CodeBuffer, when: TrapTest) !void {
    if (!cb.shared_trap) {
        const at = try cb.emit(encoder.brk(1));
        _ = try cb.emit(encoder.brk(1));
        switch (when) {
            .cond => |c| try patchLocalBCond(cb, at, @fromBackingInt(@backingInt(c) ^ 1), cb.currentOffset()),
            .zero => |z| try patchLocalCbnz(cb, at, z[0], z[1], cb.currentOffset()),
        }
        return;
    }
    const fix: encoder.BranchFixup = switch (when) {
        .cond => |c| .{ .offset = cb.currentOffset(), .kind = .bcond19, .target_block = 0, .cond = c },
        .zero => |z| .{ .offset = cb.currentOffset(), .kind = .cbz19, .target_block = 0, .width = z[0], .reg = z[1] },
    };
    _ = try cb.emit(encoder.brk(1));
    try cb.traps.append(cb.allocator, fix);
}

fn emitBf16FromF64Gpr(cb: *encoder.CodeBuffer, dst: abi.PReg, src: abi.PReg) !void {
    const t_raw = (try pickFreeTempGpr(cb, null, &.{dst}));
    const t_exp = (try pickFreeTempGpr(cb, null, &.{ dst, t_raw }));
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
        // `adr t, table` waits for the table; its register is the placeholder's.
        .switch_target => {
            const dst = ops[0].kind.reg.preg;
            const t = ops[2].kind.reg.preg;
            _ = try cb.emit(try encoder.adr(t, 0));
            _ = try cb.emit(try encoder.ldrswIndexed(dst, t, ops[1].kind.reg.preg));
            _ = try cb.emit(try encoder.addReg(.x64, dst, dst, t));
        },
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
        .add_carry => {
            const m = carry_link.Mode.of(ops);
            const d = ops[0].kind.reg.preg;
            const a = ops[2].kind.reg.preg;
            const b = if (ops[3].kind == .reg) ops[3].kind.reg.preg else abi.PReg.xzr;
            if (ops[4].kind != .reg) {
                _ = try cb.emit(if (m.sub) try encoder.subsReg(.x64, d, a, b) else try encoder.addsReg(.x64, d, a, b));
            } else {
                // The flag is the carry of an addition and the inverted borrow of a subtraction.
                const in = ops[4].kind.reg.preg;
                if (!m.from_flags) _ = try cb.emit(if (m.sub) try encoder.cmpReg(.x64, abi.PReg.xzr, in) else try encoder.cmpImm(.x64, in, 1));
                _ = try cb.emit(try encoder.adcsReg(m.sub, d, a, b));
            }
            if (ops[1].kind == .reg and m.to_reg) _ = try cb.emit(try encoder.cset(.w32, ops[1].kind.reg.preg, if (m.sub) .cc else .cs));
        },
        .smulh64 => _ = try cb.emit(try encoder.smulh(ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .umulh64 => _ = try cb.emit(try encoder.umulh(ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .shiftv64 => {
            const kind: selector.ShiftImmKind = @fromBackingInt(@intCast(@as(u8, @intCast(ops[3].kind.imm_u64))));
            const d = ops[0].kind.reg.preg;
            const x = ops[1].kind.reg.preg;
            const c = ops[2].kind.reg.preg;
            _ = try cb.emit(try switch (kind) {
                .lsl => encoder.lslv(.x64, d, x, c),
                .lsr => encoder.lsrv(.x64, d, x, c),
                .asr => encoder.asrv(.x64, d, x, c),
                .ror => encoder.rorv(.x64, d, x, c),
                .ubfx => return error.UnsupportedOpcode,
            });
        },

        .udiv32, .udiv64 => {
            const w: encoder.Width = if (aop == .udiv64) .x64 else .w32;
            const dst = ops[0].kind.reg.preg;
            const lhs = ops[1].kind.reg.preg;
            const rhs = ops[2].kind.reg.preg;
            const fact: div_facts.Fact = if (ops.len > 3) @bitCast(@as(u8, @truncate(ops[3].kind.imm_u64 >> 8))) else .{};
            if (!fact.nonzero) {
                try trapIf(cb, .{ .zero = .{ w, rhs } });
            }
            _ = try cb.emit(try encoder.udiv(w, dst, lhs, rhs));
        },

        .sdiv32, .sdiv64 => {
            const w: encoder.Width = if (aop == .sdiv64) .x64 else .w32;
            const dst = ops[0].kind.reg.preg;
            const lhs = ops[1].kind.reg.preg;
            const rhs = ops[2].kind.reg.preg;
            const bits: u8 = if (ops.len > 3) @truncate(ops[3].kind.imm_u64) else (if (w == .x64) 64 else 32);
            const fact: div_facts.Fact = if (ops.len > 3) @bitCast(@as(u8, @truncate(ops[3].kind.imm_u64 >> 8))) else .{};

            if (!fact.nonzero) {
                try trapIf(cb, .{ .zero = .{ w, rhs } });
            }

            if (!fact.no_overflow) {
                // Check INT_MIN / -1 signed division overflow trap (M05P/A64Q2: `cmn #1`).
                _ = try cb.emit(try encoder.cmnImm(w, rhs, 1, false));
                const br_not_neg1 = try cb.emit(try encoder.bCond(.ne, 0));
                const t_min = (try pickFreeTempGpr(cb, ops, &.{ lhs, rhs }));
                try emitImm64(cb, w, t_min, signedMinForBits(bits));
                _ = try cb.emit(try encoder.cmpReg(w, lhs, t_min));
                try trapIf(cb, .{ .cond = .eq });
                try patchLocalBCond(cb, br_not_neg1, .ne, cb.currentOffset());
            }

            _ = try cb.emit(try encoder.sdiv(w, dst, lhs, rhs));
        },

        .lsl32, .lsl64, .lsr32, .lsr64, .asr32, .asr64 => {
            const is64 = (aop == .lsl64 or aop == .lsr64 or aop == .asr64);
            const w: encoder.Width = if (is64) .x64 else .w32;
            const dst = ops[0].kind.reg.preg;
            const lhs = ops[1].kind.reg.preg;
            const rhs = ops[2].kind.reg.preg;
            const bits: u32 = if (ops.len > 3) @intCast(ops[3].kind.imm_u64) else (if (is64) 64 else 32);

            if (bits != 0) {
                _ = try cb.emit(try encoder.cmpImm(w, rhs, bits));
                try trapIf(cb, .{ .cond = .cs });
            }

            const word = switch (aop) {
                .lsl32, .lsl64 => try encoder.lslv(w, dst, lhs, rhs),
                .lsr32, .lsr64 => try encoder.lsrv(w, dst, lhs, rhs),
                .asr32, .asr64 => try encoder.asrv(w, dst, lhs, rhs),
                else => unreachable,
            };
            _ = try cb.emit(word);
        },

        .shift_imm => {
            const kind: selector.ShiftImmKind = @fromBackingInt(@intCast(@as(u8, @intCast(ops[2].kind.imm_u64))));
            const w: encoder.Width = if (ops[4].kind.imm_u64 != 0) .x64 else .w32;
            const amt: u6 = @truncate(ops[3].kind.imm_u64);
            _ = try cb.emit(try switch (kind) {
                .ror => encoder.rorImm(w, ops[0].kind.reg.preg, ops[1].kind.reg.preg, amt),
                .ubfx => encoder.ubfx(w, ops[0].kind.reg.preg, ops[1].kind.reg.preg, amt, @intCast(ops[3].kind.imm_u64 >> 8)),
                .lsl => encoder.lslImm(w, ops[0].kind.reg.preg, ops[1].kind.reg.preg, amt),
                .lsr => encoder.lsrImm(w, ops[0].kind.reg.preg, ops[1].kind.reg.preg, amt),
                .asr => encoder.asrImm(w, ops[0].kind.reg.preg, ops[1].kind.reg.preg, amt),
            });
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
            // M05P/A64Q2: baseline ARMv8-A AdvSIMD 4-insn popcount.
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const t_fp = (try pickFreeTempFp(ops, &.{}));
            if (aop == .popcnt32) {
                // FMOV Sd, Wn zero-extends bits [127:32] of Vd, counting only the low 32 bits.
                _ = try cb.emit(try encoder.fmovFromGpr(.s32, .w32, t_fp, src));
            } else {
                _ = try cb.emit(try encoder.fmovFromGpr(.d64, .x64, t_fp, src));
            }
            _ = try cb.emit(try encoder.cntVec8B(t_fp, t_fp));
            _ = try cb.emit(try encoder.addvVec8B(t_fp, t_fp));
            // UMOV Wd, Vn.B[0] zero-extends to 64-bit Xd.
            _ = try cb.emit(try encoder.umovGprFromVec(.b16, dst, t_fp, 0));
        },

        .cmp_set32, .cmp_set64 => {
            const w: encoder.Width = if (aop == .cmp_set64) .x64 else .w32;
            const cond: encoder.Cond = @fromBackingInt(@intCast(@as(u4, @intCast(ops[3].kind.imm_u64))));
            _ = try cb.emit(try encoder.cmpReg(w, ops[1].kind.reg.preg, ops[2].kind.reg.preg));
            _ = try cb.emit(try encoder.cset(.w32, ops[0].kind.reg.preg, cond));
        },

        .cmp_chain => {
            const cond = try emitCompare(cb, aop, ops[1..]);
            _ = try cb.emit(try encoder.cset(.w32, ops[0].kind.reg.preg, cond));
        },

        .csel_cmp32, .csel_cmp64, .fcsel_cmp32, .fcsel_cmp64, .csel32, .csel64 => try emitSelect(cb, aop, ops, false),

        .guard_trap => {
            const cond_r = ops[0].kind.reg.preg;
            try trapIf(cb, .{ .zero = .{ .w32, cond_r } });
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
            const ovf = ops[1].kind.reg.preg;
            const fails = try emitOverflowing(cb, ck, bits, ops[0].kind.reg.preg, ops[2].kind.reg.preg, .{ .reg = ops[3].kind.reg.preg }, .{ ops[5].kind.reg.preg, ovf });
            _ = try cb.emit(try encoder.cset(.w32, ovf, fails));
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
            // Temps are allocator-provided early-clobber defs, as many as `emitOverflowing` needs.
            const t: [2]?abi.PReg = .{
                if (ops.len > 4 and ops[4].kind == .reg) ops[4].kind.reg.preg else null,
                if (ops.len > 5) ops[5].kind.reg.preg else null,
            };
            const fails = if (ops[2].kind == .reg)
                try emitOverflowing(cb, ck, bits, dst, lhs, .{ .reg = ops[2].kind.reg.preg }, t)
            else
                try emitOverflowing(cb, ck, bits, dst, lhs, .{ .imm = .{ .v = @intCast(ops[2].kind.imm_u64), .sh = ops[4].kind.imm_u64 != 0 } }, .{ null, null });
            try trapIf(cb, .{ .cond = fails });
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

            // Branchless full-width add/sub: flags from `adds`/`subs`, then one conditional select.
            // Signed overflow means the exact result has `lhs`'s sign, so the saturated value is
            // `(lhs >> (bits-1)) ^ MAX` (MIN for negative `lhs`, MAX otherwise), computed into the
            // early-clobber `t_sign` before `dst` (which may alias `lhs`/`rhs`) is written.
            if ((bits == 32 or bits == 64) and ck != .mul_s and ck != .mul_u) {
                switch (ck) {
                    .add_s, .sub_s => {
                        _ = try cb.emit(try encoder.asrImm(w, t_sign, lhs, @intCast(bits - 1)));
                        _ = try cb.emit(try encoder.eorImm(w, t_sign, t_sign, encoder.encodeLogicalImm(w, signedMaxForBits(bits)).?));
                        if (ck == .add_s)
                            _ = try cb.emit(try encoder.addsReg(w, dst, lhs, rhs))
                        else
                            _ = try cb.emit(try encoder.subsReg(w, dst, lhs, rhs));
                        _ = try cb.emit(try encoder.csel(w, dst, t_sign, dst, .vs));
                    },
                    // Carry set on unsigned add overflow: all ones.
                    .add_u => {
                        _ = try cb.emit(try encoder.addsReg(w, dst, lhs, rhs));
                        _ = try cb.emit(try encoder.csinv(w, dst, dst, abi.PReg.xzr, .cc));
                    },
                    // Carry clear on unsigned borrow: zero.
                    .sub_u => {
                        _ = try cb.emit(try encoder.subsReg(w, dst, lhs, rhs));
                        _ = try cb.emit(try encoder.csel(w, dst, dst, abi.PReg.xzr, .cs));
                    },
                    else => unreachable,
                }
                return;
            }

            if (is_signed) {
                if (bits == 8 or bits == 16) {
                    try signExtendSubword(cb, .w32, t_sign, lhs, bits);
                }
            }

            // Compute sign bit flag in t_sign BEFORE emitOverflowing overwrites dst (which may equal lhs/rhs)!
            if (is_signed) {
                if (ck == .mul_s) {
                    _ = try cb.emit(try encoder.eorReg(.x64, t_sign, lhs, rhs));
                } else {
                    _ = try cb.emit(try encoder.movReg(.x64, t_sign, lhs));
                }
                try signExtendSubword(cb, .x64, t_sign, t_sign, bits);
            }

            const fails = try emitOverflowing(cb, ck, bits, dst, lhs, .{ .reg = rhs }, .{ ops[6].kind.reg.preg, t_ovf });
            _ = try cb.emit(try encoder.cset(.w32, t_ovf, fails));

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

        .fcopysign32, .fcopysign64, .vfcopysign32, .vfcopysign64 => {
            const dst = ops[0].kind.reg.preg;
            const mag = ops[1].kind.reg.preg;
            const sign = ops[2].kind.reg.preg;
            const mask = try pickFreeTempFp(ops, &.{ dst, mag, sign });
            if (aop == .fcopysign64 or aop == .vfcopysign64) {
                _ = try cb.emit(try encoder.moviZero(mask));
                _ = try cb.emit(try encoder.fnegVec(.d64, mask, mask));
            } else {
                _ = try cb.emit(try encoder.moviSign32(mask));
            }
            if (abi.PReg.eql(dst, sign)) {
                _ = try cb.emit(try encoder.bifVec16B(dst, mag, mask));
            } else {
                if (!abi.PReg.eql(dst, mag)) _ = try cb.emit(try encoder.movVec16B(dst, mag));
                _ = try cb.emit(try encoder.bitVec16B(dst, sign, mask));
            }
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
            const tmp = (try pickFreeTempGpr(cb, ops, &.{dst}));
            _ = try cb.emit(try encoder.fcmp(fw, ops[1].kind.reg.preg, ops[2].kind.reg.preg));
            _ = try cb.emit(try encoder.cset(.w32, dst, .mi));
            _ = try cb.emit(try encoder.cset(.w32, tmp, .gt));
            _ = try cb.emit(try encoder.orrReg(.w32, dst, dst, tmp));
        },

        .fcmp_ueq32, .fcmp_ueq64 => {
            const fw: encoder.FpWidth = if (aop == .fcmp_ueq64) .d64 else .s32;
            const dst = ops[0].kind.reg.preg;
            const tmp = (try pickFreeTempGpr(cb, ops, &.{dst}));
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
            const t_sh = (try pickFreeTempGpr(cb, ops, &.{dst}));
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
            const t_bits = (try pickFreeTempGpr(cb, ops, &.{dst}));
            const t_cmp = (try pickFreeTempGpr(cb, ops, &.{ dst, t_bits }));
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
        .uxtw_lsl64 => _ = try cb.emit(try encoder.uxtwLsl(ops[0].kind.reg.preg, ops[1].kind.reg.preg, @intCast(ops[2].kind.imm_u64))),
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
                const t_g = (try pickFreeTempGpr(cb, ops, &.{dst}));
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

            // P6.V2: in range means an exponent below that of the upper bound; the lower bound itself is
            // the one other value that fits. An infinity or a NaN has the largest exponent.
            if (is_signed and dst_bits >= @as(u8, if (src_bits == 64) 53 else 24)) {
                const t = (try pickFreeTempGpr(cb, ops, &.{dst}));
                const mant: u6 = if (src_bits == 64) 52 else 23;
                const bias: u32 = if (src_bits == 64) 1023 else 127;
                const low: u64 = if (src_bits == 64) @bitCast(-std.math.ldexp(@as(f64, 1.0), dst_bits - 1)) else @as(u32, @bitCast(-std.math.ldexp(@as(f32, 1.0), dst_bits - 1)));
                _ = try cb.emit(try encoder.fmovToGpr(src_w, fw, dst, src));
                _ = try cb.emit(try encoder.ubfx(src_w, t, dst, mant, if (src_bits == 64) 11 else 8));
                _ = try cb.emit(try encoder.cmpImm(.w32, t, bias + dst_bits - 1));
                try emitImm64(cb, src_w, t, low);
                _ = try cb.emit(try encoder.ccmpReg(src_w, dst, t, 0b0100, .cs));
                try trapIf(cb, .{ .cond = .ne });
                _ = try cb.emit(try encoder.fcvtzs(dst_w, fw, dst, src));
                return;
            }

            const t_int = (try pickFreeTempFp(ops, &.{src}));
            const t_bnd = (try pickFreeTempFp(ops, &.{ src, t_int }));
            const t_g = (try pickFreeTempGpr(cb, ops, &.{dst}));

            // The truncated value must lie in [min_bound, upper_excl). `lt` also holds for a NaN.
            _ = try cb.emit(try encoder.frintz(fw, t_int, src));
            const min_f: f64 = if (is_signed) -std.math.ldexp(@as(f64, 1.0), dst_bits - 1) else 0.0;
            const upper_f: f64 = if (is_signed) std.math.ldexp(@as(f64, 1.0), dst_bits - 1) else std.math.ldexp(@as(f64, 1.0), dst_bits);
            const min_bits: u64 = if (src_bits == 64) @bitCast(min_f) else @as(u32, @bitCast(@as(f32, @floatCast(min_f))));
            const upper_bits: u64 = if (src_bits == 64) @bitCast(upper_f) else @as(u32, @bitCast(@as(f32, @floatCast(upper_f))));

            try emitImm64(cb, src_w, t_g, min_bits);
            _ = try cb.emit(try encoder.fmovFromGpr(fw, src_w, t_bnd, t_g));
            _ = try cb.emit(try encoder.fcmp(fw, t_int, t_bnd));
            try trapIf(cb, .{ .cond = .lt });

            try emitImm64(cb, src_w, t_g, upper_bits);
            _ = try cb.emit(try encoder.fmovFromGpr(fw, src_w, t_bnd, t_g));
            _ = try cb.emit(try encoder.fcmp(fw, t_int, t_bnd));
            try trapIf(cb, .{ .cond = .ge });

            const word = if (is_signed) try encoder.fcvtzs(dst_w, fw, dst, src) else try encoder.fcvtzu(dst_w, fw, dst, src);
            _ = try cb.emit(word);
            if (dst_bits == 8 or dst_bits == 16) try maskSubword(cb, dst, dst, dst_bits);
        },

        .fcvt_s2d => _ = try cb.emit(try encoder.fcvtS2D(ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .fcvt_d2s => _ = try cb.emit(try encoder.fcvtD2S(ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .fcvt_h2s_gpr => {
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const t_g = (try pickFreeTempGpr(cb, ops, &.{src}));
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
            const t_g = (try pickFreeTempGpr(cb, ops, &.{src}));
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
            const t_g = (try pickFreeTempGpr(cb, ops, &.{src}));
            const t_sh = (try pickFreeTempGpr(cb, ops, &.{ src, t_g }));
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
            const t_g = (try pickFreeTempGpr(cb, ops, &.{dst}));
            const t_sh = (try pickFreeTempGpr(cb, ops, &.{ dst, t_g }));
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
            if (mod.needsGot(if (mfunc.shared) .elf else .macho, .aarch64, ops[1].kind.symbol, mfunc.shared)) {
                // It may live in a dynamic library: its address is in the GOT.
                try fixups.append(cb.allocator, .{ .offset = off_p, .kind = .aarch64_got_load_page21, .symbol_name = sym_name });
                const off_l = try cb.emit(try encoder.ldrUOff(.x64, dst, dst, 0));
                try fixups.append(cb.allocator, .{ .offset = off_l, .kind = .aarch64_got_load_pageoff12, .symbol_name = sym_name });
                return;
            }
            try fixups.append(cb.allocator, .{ .offset = off_p, .kind = .aarch64_page21, .symbol_name = sym_name });
            const off_o = try cb.emit(try encoder.addPageOff(dst, dst, 0));
            try fixups.append(cb.allocator, .{ .offset = off_o, .kind = .aarch64_pageoff12, .symbol_name = sym_name });
        },

        .addr_tls => {
            const dst = ops[0].kind.reg.preg;
            const name = mod.symbols.resolve(ops[1].kind.symbol).?;
            _ = try cb.emit(encoder.mrsTpidr(dst));
            try fixups.append(cb.allocator, .{ .offset = try cb.emit(try encoder.addImm(.x64, dst, dst, 0, true)), .kind = .aarch64_tprel_hi12, .symbol_name = name });
            try fixups.append(cb.allocator, .{ .offset = try cb.emit(try encoder.addImm(.x64, dst, dst, 0, false)), .kind = .aarch64_tprel_lo12, .symbol_name = name });
        },
        .addr_tls_extern => {
            const dst = ops[0].kind.reg.preg;
            const t = ops[2].kind.reg.preg;
            const name = mod.symbols.resolve(ops[1].kind.symbol).?;
            try fixups.append(cb.allocator, .{ .offset = try cb.emit(try encoder.adrp(dst, 0)), .kind = .aarch64_gottprel_page21, .symbol_name = name });
            try fixups.append(cb.allocator, .{ .offset = try cb.emit(try encoder.ldrUOff(.x64, dst, dst, 0)), .kind = .aarch64_gottprel_lo12, .symbol_name = name });
            _ = try cb.emit(encoder.mrsTpidr(t));
            _ = try cb.emit(try encoder.addReg(.x64, dst, t, dst));
        },

        .frame_addr => {
            const slot = mfunc.frame_slots.items[ops[1].kind.frame_slot];
            const off_u32 = std.math.cast(u32, slot.offset) orelse return error.FrameOverflow;
            try emitAddSpOffset(cb, ops[0].kind.reg.preg, abi.PReg.sp, off_u32);
        },

        .ldr8 => try emitLdSt(cb, .{ .gpr = .b8 }, true, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2..]),
        .ldr16 => try emitLdSt(cb, .{ .gpr = .h16 }, true, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2..]),
        .ldr32 => try emitLdSt(cb, .{ .gpr = .w32 }, true, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2..]),
        .ldr64 => try emitLdSt(cb, .{ .gpr = .x64 }, true, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2..]),
        .ldrf32 => try emitLdSt(cb, .{ .fp = .s32 }, true, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2..]),
        .ldrf64 => try emitLdSt(cb, .{ .fp = .d64 }, true, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2..]),

        .str8 => try emitLdSt(cb, .{ .gpr = .b8 }, false, ops[1].kind.reg.preg, ops[0].kind.reg.preg, ops[2..]),
        .str16 => try emitLdSt(cb, .{ .gpr = .h16 }, false, ops[1].kind.reg.preg, ops[0].kind.reg.preg, ops[2..]),
        .str32 => try emitLdSt(cb, .{ .gpr = .w32 }, false, ops[1].kind.reg.preg, ops[0].kind.reg.preg, ops[2..]),
        .str64 => try emitLdSt(cb, .{ .gpr = .x64 }, false, ops[1].kind.reg.preg, ops[0].kind.reg.preg, ops[2..]),
        .strf32 => try emitLdSt(cb, .{ .fp = .s32 }, false, ops[1].kind.reg.preg, ops[0].kind.reg.preg, ops[2..]),
        .strf64 => try emitLdSt(cb, .{ .fp = .d64 }, false, ops[1].kind.reg.preg, ops[0].kind.reg.preg, ops[2..]),

        .add_imm32, .add_imm64, .sub_imm32, .sub_imm64 => {
            const w: encoder.Width = if (aop == .add_imm64 or aop == .sub_imm64) .x64 else .w32;
            const imm12: u32 = @intCast(ops[2].kind.imm_u64);
            const sh = ops[3].kind.imm_u64 != 0;
            const word = if (aop == .add_imm32 or aop == .add_imm64)
                try encoder.addImm(w, ops[0].kind.reg.preg, ops[1].kind.reg.preg, imm12, sh)
            else
                try encoder.subImm(w, ops[0].kind.reg.preg, ops[1].kind.reg.preg, imm12, sh);
            _ = try cb.emit(word);
        },
        .cmp_set_imm32, .cmp_set_imm64 => {
            const w: encoder.Width = if (aop == .cmp_set_imm64) .x64 else .w32;
            const imm12: u32 = @intCast(ops[2].kind.imm_u64);
            const sh = ops[3].kind.imm_u64 != 0;
            const cond: encoder.Cond = @fromBackingInt(@intCast(@as(u4, @intCast(ops[5].kind.imm_u64))));
            _ = try cb.emit(if (ops[4].kind.imm_u64 != 0)
                try encoder.cmnImm(w, ops[1].kind.reg.preg, imm12, sh)
            else
                try encoder.cmpImmSh(w, ops[1].kind.reg.preg, imm12, sh));
            _ = try cb.emit(try encoder.cset(.w32, ops[0].kind.reg.preg, cond));
        },
        .add_lsl64 => _ = try cb.emit(try encoder.addRegLsl(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg, @intCast(ops[3].kind.imm_u64))),
        .madd32 => _ = try cb.emit(try encoder.madd(.w32, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg, ops[3].kind.reg.preg)),
        .madd64 => _ = try cb.emit(try encoder.madd(.x64, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg, ops[3].kind.reg.preg)),
        .and_imm32, .and_imm64, .orr_imm32, .orr_imm64, .eor_imm32, .eor_imm64 => {
            const w: encoder.Width = switch (aop) {
                .and_imm64, .orr_imm64, .eor_imm64 => .x64,
                else => .w32,
            };
            const li = encoder.encodeLogicalImm(w, ops[2].kind.imm_u64) orelse return error.ImmediateOutOfRange;
            const word = switch (aop) {
                .and_imm32, .and_imm64 => try encoder.andImm(w, ops[0].kind.reg.preg, ops[1].kind.reg.preg, li),
                .orr_imm32, .orr_imm64 => try encoder.orrImm(w, ops[0].kind.reg.preg, ops[1].kind.reg.preg, li),
                .eor_imm32, .eor_imm64 => try encoder.eorImm(w, ops[0].kind.reg.preg, ops[1].kind.reg.preg, li),
                else => unreachable,
            };
            _ = try cb.emit(word);
        },
        .alu_shift32, .alu_shift64 => {
            const w: encoder.Width = if (aop == .alu_shift64) .x64 else .w32;
            const sop: selector.AluShiftOp = @fromBackingInt(@intCast(@as(u8, @intCast(ops[3].kind.imm_u64))));
            const skind: encoder.AluShiftKind = @fromBackingInt(@intCast(@as(u2, @intCast(ops[4].kind.imm_u64))));
            const amt: u6 = @intCast(ops[5].kind.imm_u64);
            const word = switch (sop) {
                .add => try encoder.addRegShifted(w, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg, skind, amt),
                .sub => try encoder.subRegShifted(w, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg, skind, amt),
                .@"and" => try encoder.andRegShifted(w, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg, skind, amt),
                .orr => try encoder.orrRegShifted(w, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg, skind, amt),
                .eor => try encoder.eorRegShifted(w, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg, skind, amt),
            };
            _ = try cb.emit(word);
        },

        .load_in_stack => {
            const dst = ops[0].kind.reg.preg;
            const in_off = std.math.cast(u32, ops[1].kind.imm_u64) orelse return error.FrameOverflow;
            const byte_sz: ?u32 = if (ops.len > 2) @intCast(ops[2].kind.imm_u64) else null;
            const total_off = std.math.add(u32, layout.frame_size, in_off) catch return error.FrameOverflow;
            try emitStackLoad(cb, ops[0].constraint.any_in_class, dst, total_off, byte_sz);
        },

        .store_out_stack, .store_in_stack => {
            const src = ops[0].kind.reg.preg;
            const off = std.math.cast(u32, ops[1].kind.imm_u64) orelse return error.FrameOverflow;
            const out_off = if (aop == .store_out_stack) off else std.math.add(u32, layout.frame_size, off) catch return error.FrameOverflow;
            const byte_sz: ?u32 = if (ops.len > 2) @intCast(ops[2].kind.imm_u64) else null;
            try emitStackStore(cb, ops[0].constraint.any_in_class, src, out_off, byte_sz);
        },

        .memcpy_call, .memmove_call, .memset_call, .tls_call => unreachable,

        .ldr128 => try emitLdSt(cb, .q128, true, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2..]),
        .str128 => try emitLdSt(cb, .q128, false, ops[1].kind.reg.preg, ops[0].kind.reg.preg, ops[2..]),

        .vadd => _ = try cb.emit(try encoder.addVec(@fromBackingInt(@intCast(@as(u2, @intCast(ops[3].kind.imm_u64)))), ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .vsub => _ = try cb.emit(try encoder.subVec(@fromBackingInt(@intCast(@as(u2, @intCast(ops[3].kind.imm_u64)))), ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .vqaddsub => {
            const kind: selector.VecSat = @fromBackingInt(@intCast(@as(u8, @intCast(ops[4].kind.imm_u64))));
            _ = try cb.emit(try encoder.satAddSubVec(@fromBackingInt(@intCast(@as(u2, @intCast(ops[3].kind.imm_u64)))), kind == .sqadd or kind == .sqsub, kind == .sqsub or kind == .uqsub, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg));
        },
        .vaddlp => {
            const flags = ops[ops.len - 1].kind.imm_u64;
            const sz: encoder.VecSize = @fromBackingInt(@as(u2, @intCast(flags & 3)));
            const dst = ops[0].kind.reg.preg;
            const a = ops[1].kind.reg.preg;
            if (ops.len == 3) {
                _ = try cb.emit(try encoder.addLongPair(sz, flags >> 8 != 0, false, dst, a));
            } else {
                const acc = ops[2].kind.reg.preg;
                const t = if (abi.PReg.eql(dst, a) and !abi.PReg.eql(dst, acc)) try pickFreeTempFp(ops, &.{ dst, a, acc }) else dst;
                if (!abi.PReg.eql(t, acc)) _ = try cb.emit(try encoder.movVec16B(t, acc));
                _ = try cb.emit(try encoder.addLongPair(sz, flags >> 8 != 0, true, t, a));
                if (!abi.PReg.eql(t, dst)) _ = try cb.emit(try encoder.movVec16B(dst, t));
            }
        },
        .vmulpair => {
            const flags = ops[4].kind.imm_u64;
            const sz: encoder.VecSize = @fromBackingInt(@as(u2, @intCast(flags & 3)));
            const dst = ops[0].kind.reg.preg;
            const a = ops[1].kind.reg.preg;
            const b = ops[2].kind.reg.preg;
            const t = ops[3].kind.reg.preg;
            _ = try cb.emit(try encoder.mulLongVec(sz, flags >> 8 != 0, false, dst, a, b));
            _ = try cb.emit(try encoder.mulLongVec(sz, flags >> 8 != 0, true, t, a, b));
            _ = try cb.emit(try encoder.addpVec(@fromBackingInt(@backingInt(sz) + 1), dst, dst, t));
        },
        .vdot => {
            const signed = ops[4].kind.imm_u64 != 0;
            const dst = ops[0].kind.reg.preg;
            const a = ops[1].kind.reg.preg;
            const b = ops[2].kind.reg.preg;
            const acc = ops[3].kind.reg.preg;
            const clash = (abi.PReg.eql(dst, a) or abi.PReg.eql(dst, b)) and !abi.PReg.eql(dst, acc);
            const t = if (clash) try pickFreeTempFp(ops, &.{ dst, a, b, acc }) else dst;
            if (!abi.PReg.eql(t, acc)) _ = try cb.emit(try encoder.movVec16B(t, acc));
            _ = try cb.emit(try encoder.dotVec(signed, t, a, b));
            if (!abi.PReg.eql(t, dst)) _ = try cb.emit(try encoder.movVec16B(dst, t));
        },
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
                for ([_]u8{ 0, 1 }) |lane| {
                    _ = try cb.emit(try encoder.umovGprFromVec(.d2, t_a, lhs, lane));
                    _ = try cb.emit(try encoder.umovGprFromVec(.d2, t_b, rhs, lane));
                    _ = try cb.emit(try encoder.mul(.x64, t_a, t_a, t_b));
                    _ = try cb.emit(try encoder.insVecFromGpr(.d2, dst, lane, t_a));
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
            if (ops.len >= 3) {
                const tc = ops[2].kind.reg.preg;
                _ = try cb.emit(try encoder.fcmp(fw, src, src));
                _ = try cb.emit(try encoder.fcsel(fw, dst, tc, src, .vs));
            } else {
                const tg = (try pickFreeTempGpr(cb, ops, &.{}));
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
            }
        },
        .default_nan_on => {
            const old = ops[0].kind.reg.preg;
            const t = try pickFreeTempGpr(cb, ops, &.{});
            _ = try cb.emit(encoder.mrsFpcr(old));
            _ = try cb.emit(try encoder.orrImm(.x64, t, old, encoder.encodeLogicalImm(.x64, 1 << 25).?));
            _ = try cb.emit(encoder.msrFpcr(t));
        },
        .default_nan_off => _ = try cb.emit(encoder.msrFpcr(ops[0].kind.reg.preg)),
        .vfcanon32, .vfcanon64 => {
            // mask = (src == src) per lane; dst = mask ? src : splat(canonical qNaN)
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const is64 = aop == .vfcanon64;
            if (ops.len >= 3) {
                const tc = ops[2].kind.reg.preg;
                const fw: encoder.FpWidth = if (is64) .d64 else .s32;
                if (!abi.PReg.eql(dst, src) and !abi.PReg.eql(dst, tc)) {
                    _ = try cb.emit(try encoder.fcmeqVec(fw, dst, src, src));
                    _ = try cb.emit(try encoder.bslVec16B(dst, src, tc));
                } else if (abi.PReg.eql(dst, src) and !abi.PReg.eql(dst, tc)) {
                    const t_mask = (try pickFreeTempFp(ops, &.{ dst, src, tc }));
                    _ = try cb.emit(try encoder.fcmeqVec(fw, t_mask, src, src));
                    _ = try cb.emit(try encoder.bifVec16B(dst, tc, t_mask));
                } else {
                    const t_mask = (try pickFreeTempFp(ops, &.{ dst, src, tc }));
                    _ = try cb.emit(try encoder.fcmeqVec(fw, t_mask, src, src));
                    _ = try cb.emit(try encoder.bslVec16B(t_mask, src, tc));
                    _ = try cb.emit(try encoder.movVec16B(dst, t_mask));
                }
            } else {
                const tg = (try pickFreeTempGpr(cb, ops, &.{}));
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
            }
        },
        .vfcvtl => _ = try cb.emit(try encoder.fcvtlVec(ops[2].kind.imm_u64 != 0, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .vfcvtn => {
            _ = try cb.emit(try encoder.fcvtnVec(false, ops[0].kind.reg.preg, ops[1].kind.reg.preg));
            _ = try cb.emit(try encoder.fcvtnVec(true, ops[0].kind.reg.preg, ops[2].kind.reg.preg));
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

        .vwiden, .vmull => {
            const flags = ops[ops.len - 1].kind.imm_u64;
            const sz: encoder.VecSize = @fromBackingInt(@as(u2, @intCast(flags & 3)));
            const signed = flags >> 8 & 1 != 0;
            const high = flags >> 9 & 1 != 0;
            const a = ops[1].kind.reg.preg;
            _ = try cb.emit(if (aop == .vwiden)
                try encoder.extendVec(sz, signed, high, ops[0].kind.reg.preg, a)
            else
                try encoder.mulLongVec(sz, signed, high, ops[0].kind.reg.preg, a, ops[2].kind.reg.preg));
        },
        .vmla => {
            const flags = ops[4].kind.imm_u64;
            const sz: encoder.VecSize = @fromBackingInt(@as(u2, @intCast(flags & 3)));
            const dst = ops[0].kind.reg.preg;
            const a = ops[1].kind.reg.preg;
            const b = ops[2].kind.reg.preg;
            const acc = ops[3].kind.reg.preg;
            const clash = (abi.PReg.eql(dst, a) or abi.PReg.eql(dst, b)) and !abi.PReg.eql(dst, acc);
            const t = if (clash) try pickFreeTempFp(ops, &.{ dst, a, b, acc }) else dst;
            if (!abi.PReg.eql(t, acc)) _ = try cb.emit(try encoder.movVec16B(t, acc));
            _ = try cb.emit(if (flags >> 10 & 1 != 0)
                try encoder.mulAddLongVec(sz, flags >> 8 & 1 != 0, flags >> 9 & 1 != 0, t, a, b)
            else
                try encoder.mulAddVec(sz, flags >> 11 & 1 != 0, t, a, b));
            if (!abi.PReg.eql(t, dst)) _ = try cb.emit(try encoder.movVec16B(dst, t));
        },
        .vnarrow => {
            const flags = ops[3].kind.imm_u64;
            const sz: encoder.VecSize = @fromBackingInt(@as(u2, @intCast(flags & 3)));
            const kind: encoder.VecNarrow = @fromBackingInt(@as(u2, @intCast(flags >> 8 & 3)));
            const dst = ops[0].kind.reg.preg;
            _ = try cb.emit(try encoder.narrowVec(sz, kind, @intCast(flags >> 16), false, dst, ops[1].kind.reg.preg));
            _ = try cb.emit(try encoder.narrowVec(sz, kind, @intCast(flags >> 16), true, dst, ops[2].kind.reg.preg));
        },
        .vabd => _ = try cb.emit(try encoder.absDiffVec(@fromBackingInt(@as(u2, @intCast(ops[3].kind.imm_u64))), ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg)),
        .vabs => _ = try cb.emit(try encoder.absVec(@fromBackingInt(@as(u2, @intCast(ops[2].kind.imm_u64))), ops[0].kind.reg.preg, ops[1].kind.reg.preg)),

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
        .vec_imm => _ = try cb.emit(@as(u32, @intCast(ops[1].kind.imm_u64)) | ops[0].kind.reg.preg.index),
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
            const t_off = if (aop == .vextract_dyn_gpr) (try pickFreeTempGpr(cb, ops, &.{ dst, idx })) else (try pickFreeTempGpr(cb, ops, &.{idx}));

            _ = try cb.emit(try encoder.cmpImm(idx_w, idx, lanes));
            try trapIf(cb, .{ .cond = .cs });

            _ = try cb.emit(try encoder.subImm(.x64, abi.PReg.sp, abi.PReg.sp, 16, false));
            try cb.movedSp(16);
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
            try cb.movedSp(-16);
        },

        .vins_dyn_gpr, .vins_dyn_fp => {
            const dst = ops[0].kind.reg.preg;
            const src_v = ops[1].kind.reg.preg;
            const elem = ops[2].kind.reg.preg;
            const idx = ops[3].kind.reg.preg;
            const idx_w: encoder.Width = if (ops[3].constraint.any_in_class == .gpr64) .x64 else .w32;
            const sz: encoder.VecSize = @fromBackingInt(@intCast(@as(u2, @intCast(ops[4].kind.imm_u64))));
            const lanes: u32 = @intCast(ops[5].kind.imm_u64);
            const t_off = if (aop == .vins_dyn_gpr) (try pickFreeTempGpr(cb, ops, &.{ elem, idx })) else (try pickFreeTempGpr(cb, ops, &.{idx}));

            _ = try cb.emit(try encoder.cmpImm(idx_w, idx, lanes));
            try trapIf(cb, .{ .cond = .cs });

            _ = try cb.emit(try encoder.subImm(.x64, abi.PReg.sp, abi.PReg.sp, 16, false));
            try cb.movedSp(16);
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
            try cb.movedSp(-16);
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
            if (try emitShuffle(cb, ops, sz, dst, va, vb, .{ pack_lo, pack_hi }, n)) return;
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

        .vshift_imm => {
            const imm = ops[2].kind.imm_u64;
            const kind: selector.ShiftImmKind = @fromBackingInt(@as(u8, @truncate(imm)));
            const sz: encoder.VecSize = @fromBackingInt(@as(u2, @truncate(imm >> 8)));
            const amt: u32 = @truncate(imm >> 16);
            const ek: encoder.VecShiftKind = switch (kind) {
                .lsl => .shl,
                .lsr => .ushr,
                .asr => .sshr,
                .ror, .ubfx => return error.UnsupportedOpcode,
            };
            _ = try cb.emit(try encoder.vecShiftImm(ek, sz, ops[0].kind.reg.preg, ops[1].kind.reg.preg, amt));
        },
        .vshift_reg => {
            const imm = ops[3].kind.imm_u64;
            _ = try cb.emit(try encoder.vecShiftReg(imm >> 8 != 0, @fromBackingInt(@as(u2, @truncate(imm))), ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg));
        },
        .vminmax => {
            const imm = ops[3].kind.imm_u64;
            const kind: selector.VecMinMax = @fromBackingInt(@as(u8, @truncate(imm)));
            const sz: encoder.VecSize = @fromBackingInt(@as(u2, @truncate(imm >> 8)));
            const unsigned = kind == .umin or kind == .umax;
            const is_min = kind == .smin or kind == .umin;
            _ = try cb.emit(try encoder.minMaxVec(sz, unsigned, is_min, ops[0].kind.reg.preg, ops[1].kind.reg.preg, ops[2].kind.reg.preg));
        },

        .vbsl => {
            const dst = ops[0].kind.reg.preg;
            const m = ops[1].kind.reg.preg;
            const a = ops[2].kind.reg.preg;
            const b = ops[3].kind.reg.preg;
            if (abi.PReg.eql(dst, m)) {
                _ = try cb.emit(try encoder.bslVec16B(dst, a, b));
            } else if (abi.PReg.eql(dst, b)) {
                // dst holds b (false arm): BIT dst, a, m => dst = (m & a) | (~m & dst)
                _ = try cb.emit(try encoder.bitVec16B(dst, a, m));
            } else if (abi.PReg.eql(dst, a)) {
                // dst holds a (true arm): BIF dst, b, m => dst = (~m & b) | (m & dst)
                _ = try cb.emit(try encoder.bifVec16B(dst, b, m));
            } else {
                _ = try cb.emit(try encoder.movVec16B(dst, m));
                _ = try cb.emit(try encoder.bslVec16B(dst, a, b));
            }
        },

        .vmask_any, .vmask_all => {
            // Mask lanes are all-ones or zero: any <=> the 128 bits are non-zero,
            // all <=> both 64-bit halves are all-ones.
            const dst = ops[0].kind.reg.preg;
            const src = ops[1].kind.reg.preg;
            const t0 = (try pickFreeTempGpr(cb, ops, &.{dst}));
            const t1 = (try pickFreeTempGpr(cb, ops, &.{ dst, t0 }));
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
            const t = (try pickFreeTempGpr(cb, ops, &.{dst}));
            switch (kind) {
                .min_s, .min_u, .max_s, .max_u => if (sz != .d2) {
                    const t_fp = abi.fp_scratch_regs[0];
                    _ = try cb.emit(try encoder.minMaxAcross(sz, kind == .min_s or kind == .max_s, kind == .max_s or kind == .max_u, t_fp, src));
                    _ = try cb.emit(try encoder.umovGprFromVec(sz, dst, t_fp, 0));
                } else {
                    _ = try cb.emit(try encoder.umovGprFromVec(sz, dst, src, 0));
                    _ = try cb.emit(try encoder.umovGprFromVec(sz, t, src, 1));
                    _ = try cb.emit(try encoder.cmpReg(w, dst, t));
                    _ = try cb.emit(try encoder.csel(w, dst, dst, t, switch (kind) {
                        .min_s => .lt,
                        .min_u => .cc,
                        .max_s => .gt,
                        .max_u => .hi,
                        else => unreachable,
                    }));
                },
                .mul => {
                    var lane: u8 = 0;
                    while (lane < lanes) : (lane += 1) {
                        _ = try cb.emit(try encoder.umovGprFromVec(sz, if (lane == 0) dst else t, src, lane));
                        if (lane > 0) _ = try cb.emit(try encoder.mul(w, dst, dst, t));
                    }
                    // Narrow lanes leave a zero-extended canonical value.
                    try maskSubword(cb, dst, dst, 128 / lanes);
                },
                // The halves are combined until one lane is left.
                .and_, .or_, .xor => {
                    const fold = switch (kind) {
                        .and_ => &encoder.andRegShifted,
                        .or_ => &encoder.orrRegShifted,
                        else => &encoder.eorRegShifted,
                    };
                    _ = try cb.emit(try encoder.umovGprFromVec(.d2, dst, src, 0));
                    _ = try cb.emit(try encoder.umovGprFromVec(.d2, t, src, 1));
                    _ = try cb.emit(try fold(.x64, dst, dst, t, .lsl, 0));
                    if (sz != .d2) {
                        _ = try cb.emit(try encoder.lsrImm(.x64, t, dst, 32));
                        _ = try cb.emit(try fold(.w32, dst, dst, t, .lsl, 0));
                    }
                    if (sz == .h8 or sz == .b16) _ = try cb.emit(try fold(.w32, dst, dst, dst, .lsr, 16));
                    if (sz == .b16) _ = try cb.emit(try fold(.w32, dst, dst, dst, .lsr, 8));
                    try maskSubword(cb, dst, dst, 128 / lanes);
                },
            }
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
        .vfcvtzs32 => _ = try cb.emit(try encoder.fcvtzsVec(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .vfcvtzs64 => _ = try cb.emit(try encoder.fcvtzsVec(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .vfcvtzu32 => _ = try cb.emit(try encoder.fcvtzuVec(.s32, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),
        .vfcvtzu64 => _ = try cb.emit(try encoder.fcvtzuVec(.d64, ops[0].kind.reg.preg, ops[1].kind.reg.preg)),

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

            const lse = (meta_imm >> 12) != 0;
            const t = ops[4].kind.reg.preg;
            if (lse) {
                const op: encoder.LseOp = switch (rmw_kind) {
                    0 => .swp,
                    1, 2 => .add,
                    3 => .clr,
                    4 => .set,
                    5 => .eor,
                    6 => .smin,
                    7 => .umin,
                    8 => .smax,
                    else => .umax,
                };
                var rs = val;
                if (rmw_kind == 2 or rmw_kind == 3) {
                    rs = t;
                    _ = try cb.emit(if (rmw_kind == 2) try encoder.negReg(w, t, val) else try encoder.mvn(w, t, val));
                }
                _ = try cb.emit(try encoder.ldop(op, ms, is_acq, is_rel, rs, dst, ptr));
                return;
            }
            const status = ops[5].kind.reg.preg;
            // No memory access may separate the exclusive pair: everything lives in registers.
            const loop_off = cb.currentOffset();
            _ = try cb.emit(try encoder.ldxr(ms, is_acq, dst, ptr)); // zero-extended for subwords
            var new = t;
            switch (rmw_kind) {
                0 => new = val,
                1 => _ = try cb.emit(try encoder.addReg(w, t, dst, val)),
                2 => _ = try cb.emit(try encoder.subReg(w, t, dst, val)),
                3 => _ = try cb.emit(try encoder.andReg(w, t, dst, val)),
                4 => _ = try cb.emit(try encoder.orrReg(w, t, dst, val)),
                5 => _ = try cb.emit(try encoder.eorReg(w, t, dst, val)),
                else => { // min.s, min.u, max.s, max.u
                    const signed = rmw_kind == 6 or rmw_kind == 8;
                    var lhs = dst;
                    if (signed and sz_log2 < 2) {
                        _ = try cb.emit(if (sz_log2 == 0) try encoder.sxtb(.w32, t, dst) else try encoder.sxth(.w32, t, dst));
                        lhs = t;
                    }
                    _ = try cb.emit(try encoder.cmpExt(ms, signed, lhs, val));
                    _ = try cb.emit(try encoder.csel(w, t, dst, val, switch (rmw_kind) {
                        6 => .lt,
                        7 => .cc,
                        8 => .gt,
                        else => .hi,
                    }));
                },
            }
            _ = try cb.emit(try encoder.stxr(ms, is_rel, status, new, ptr));
            const back_delta: i32 = @intCast(@as(i64, loop_off) - @as(i64, cb.currentOffset()));
            _ = try cb.emit(try encoder.cbnz(.w32, status, back_delta));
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

            // `obs` and `ok` are early clobbers: neither aliases an input.
            if ((meta_imm >> 12) != 0) {
                _ = try cb.emit(try encoder.orrReg(w, dst_obs, abi.PReg.xzr, exp));
                _ = try cb.emit(try encoder.cas(ms, is_acq, is_rel, dst_obs, des, ptr));
                _ = try cb.emit(try encoder.cmpExt(ms, false, dst_obs, exp));
                _ = try cb.emit(try encoder.cset(.w32, dst_ok, .eq));
                return;
            }
            const loop_off = cb.currentOffset();
            _ = try cb.emit(try encoder.ldxr(ms, is_acq, dst_obs, ptr));
            _ = try cb.emit(try encoder.cmpExt(ms, false, dst_obs, exp));
            const br_mismatch = try cb.emit(try encoder.bCond(.ne, 0));
            _ = try cb.emit(try encoder.stxr(ms, is_rel, dst_ok, des, ptr));
            if (!is_weak) {
                const retry_delta: i32 = @intCast(@as(i64, loop_off) - @as(i64, cb.currentOffset()));
                _ = try cb.emit(try encoder.cbnz(.w32, dst_ok, retry_delta));
                _ = try cb.emit(try encoder.movz(.w32, dst_ok, 1, 0));
            } else {
                _ = try cb.emit(try encoder.subsReg(.w32, abi.PReg.xzr, dst_ok, abi.PReg.xzr));
                _ = try cb.emit(try encoder.cset(.w32, dst_ok, .eq));
            }
            const br_done = try cb.emit(try encoder.b(0));
            try patchLocalBCond(cb, br_mismatch, .ne, cb.currentOffset());
            _ = try cb.emit(encoder.clrex());
            _ = try cb.emit(try encoder.movz(.w32, dst_ok, 0, 0));
            try patchLocalB(cb, br_done, cb.currentOffset());
        },
    }
}

const PairWidth = enum { w32, x64, s32, d64, q128 };

const PairableMem = struct {
    is_load: bool,
    width: PairWidth,
    rt: abi.PReg,
    base: abi.PReg,
    off: i32,
};

fn pairWidthSize(w: PairWidth) i32 {
    return switch (w) {
        .w32, .s32 => 4,
        .x64, .d64 => 8,
        .q128 => 16,
    };
}

fn pairWidthFromClass(rc: mir.RegClass) ?PairWidth {
    return switch (rc) {
        .gpr32 => .w32,
        .gpr64, .flags => .x64,
        .fp32 => .s32,
        .fp64 => .d64,
        .vec128 => .q128,
        .vec256 => null,
    };
}

fn isZeroByteCopy(inst: mir.MInst, ops: []const mir.MOperand) bool {
    return inst.op == .copy and ops.len >= 2 and
        ops[0].kind == .reg and ops[1].kind == .reg and
        abi.PReg.eql(ops[0].kind.reg.preg, ops[1].kind.reg.preg);
}

fn classifyPairableMem(
    mfunc: *const mir.MFunction,
    layout: *const frame.FrameLayout,
    inst: mir.MInst,
    ops: []const mir.MOperand,
) ?PairableMem {
    switch (inst.op) {
        .spill_store, .spill_reload => {
            const slot = mfunc.frame_slots.items[ops[1].kind.frame_slot];
            const off = std.math.cast(i32, slot.offset) orelse return null;
            const w = pairWidthFromClass(ops[0].constraint.any_in_class) orelse return null;
            return .{
                .is_load = inst.op == .spill_reload,
                .width = w,
                .rt = ops[0].kind.reg.preg,
                .base = abi.PReg.sp,
                .off = off,
            };
        },
        .target_op => {
            const aop: selector.AArch64Op = @fromBackingInt(@intCast(inst.target_opcode));
            switch (aop) {
                .ldr32, .ldr64, .ldrf32, .ldrf64, .ldr128 => {
                    if (ops.len > 3) return null;
                    const off: i32 = if (ops.len == 3) std.math.cast(i32, ops[2].kind.imm_u64) orelse return null else 0;
                    return .{
                        .is_load = true,
                        .width = switch (aop) {
                            .ldr32 => .w32,
                            .ldr64 => .x64,
                            .ldrf32 => .s32,
                            .ldrf64 => .d64,
                            .ldr128 => .q128,
                            else => unreachable,
                        },
                        .rt = ops[0].kind.reg.preg,
                        .base = ops[1].kind.reg.preg,
                        .off = off,
                    };
                },
                .str32, .str64, .strf32, .strf64, .str128 => {
                    if (ops.len > 3) return null;
                    const off: i32 = if (ops.len == 3) std.math.cast(i32, ops[2].kind.imm_u64) orelse return null else 0;
                    return .{
                        .is_load = false,
                        .width = switch (aop) {
                            .str32 => .w32,
                            .str64 => .x64,
                            .strf32 => .s32,
                            .strf64 => .d64,
                            .str128 => .q128,
                            else => unreachable,
                        },
                        .rt = ops[1].kind.reg.preg,
                        .base = ops[0].kind.reg.preg,
                        .off = off,
                    };
                },
                .load_in_stack, .store_out_stack => {
                    const rc = ops[0].constraint.any_in_class;
                    const w = pairWidthFromClass(rc) orelse return null;
                    const nat_sz: u32 = @intCast(pairWidthSize(w));
                    if (ops.len > 2 and @as(u32, @intCast(ops[2].kind.imm_u64)) != nat_sz) return null;
                    const raw_off = std.math.cast(u32, ops[1].kind.imm_u64) orelse return null;
                    const total = if (aop == .load_in_stack)
                        std.math.add(u32, layout.frame_size, raw_off) catch return null
                    else
                        raw_off;
                    const off = std.math.cast(i32, total) orelse return null;
                    return .{
                        .is_load = aop == .load_in_stack,
                        .width = w,
                        .rt = ops[0].kind.reg.preg,
                        .base = abi.PReg.sp,
                        .off = off,
                    };
                },
                else => return null,
            }
        },
        else => return null,
    }
}

fn tryEmitPair(cb: *encoder.CodeBuffer, a: PairableMem, b: PairableMem) !bool {
    if (a.is_load != b.is_load or a.width != b.width or !abi.PReg.eql(a.base, b.base)) return false;
    const size = pairWidthSize(a.width);
    const min_off: i32, const r1: abi.PReg, const r2: abi.PReg = if (b.off == a.off + size)
        .{ a.off, a.rt, b.rt }
    else if (a.off == b.off + size)
        .{ b.off, b.rt, a.rt }
    else
        return false;

    if (@rem(min_off, size) != 0) return false;
    const scaled = @divExact(min_off, size);
    if (scaled < -64 or scaled > 63) return false;

    if (a.is_load) {
        if (a.rt.index == b.rt.index or abi.PReg.eql(a.rt, a.base)) return false;
    }

    const word = switch (a.width) {
        .w32 => if (a.is_load) try encoder.ldpOffW(.w32, r1, r2, a.base, min_off) else try encoder.stpOffW(.w32, r1, r2, a.base, min_off),
        .x64 => if (a.is_load) try encoder.ldpOffW(.x64, r1, r2, a.base, min_off) else try encoder.stpOffW(.x64, r1, r2, a.base, min_off),
        .s32 => if (a.is_load) try encoder.ldpFpWidthOff(.s32, r1, r2, a.base, min_off) else try encoder.stpFpWidthOff(.s32, r1, r2, a.base, min_off),
        .d64 => if (a.is_load) try encoder.ldpFpWidthOff(.d64, r1, r2, a.base, min_off) else try encoder.stpFpWidthOff(.d64, r1, r2, a.base, min_off),
        .q128 => if (a.is_load) try encoder.ldpFpWidthOff(.q128, r1, r2, a.base, min_off) else try encoder.stpFpWidthOff(.q128, r1, r2, a.base, min_off),
    };
    _ = try cb.emit(word);
    return true;
}

const IndexedMem = struct {
    kind: LdStKind,
    is_load: bool,
    rt: abi.PReg,
    base: abi.PReg,
};

fn classifyZeroOffMem(inst: mir.MInst, ops: []const mir.MOperand) ?IndexedMem {
    if (inst.op != .target_op) return null;
    const aop: selector.AArch64Op = @fromBackingInt(@intCast(inst.target_opcode));
    const is_load: bool, const kind: LdStKind = switch (aop) {
        .ldr8 => .{ true, .{ .gpr = .b8 } },
        .ldr16 => .{ true, .{ .gpr = .h16 } },
        .ldr32 => .{ true, .{ .gpr = .w32 } },
        .ldr64 => .{ true, .{ .gpr = .x64 } },
        .ldrf32 => .{ true, .{ .fp = .s32 } },
        .ldrf64 => .{ true, .{ .fp = .d64 } },
        .ldr128 => .{ true, .q128 },
        .str8 => .{ false, .{ .gpr = .b8 } },
        .str16 => .{ false, .{ .gpr = .h16 } },
        .str32 => .{ false, .{ .gpr = .w32 } },
        .str64 => .{ false, .{ .gpr = .x64 } },
        .strf32 => .{ false, .{ .fp = .s32 } },
        .strf64 => .{ false, .{ .fp = .d64 } },
        .str128 => .{ false, .q128 },
        else => return null,
    };
    if (ops.len < 2 or ops.len > 3) return null;
    if (ops.len == 3 and (ops[2].kind != .imm_u64 or ops[2].kind.imm_u64 != 0)) return null;
    const rt = if (is_load) ops[0].kind.reg.preg else ops[1].kind.reg.preg;
    const base = if (is_load) ops[1].kind.reg.preg else ops[0].kind.reg.preg;
    if (base.bank != .gpr or base.index > 30) return null;
    return .{ .kind = kind, .is_load = is_load, .rt = rt, .base = base };
}

const BaseStep = struct { base: abi.PReg, delta: i32 };

fn classifyBaseStep(inst: mir.MInst, ops: []const mir.MOperand) ?BaseStep {
    if (inst.op != .target_op or ops.len < 4) return null;
    const aop: selector.AArch64Op = @fromBackingInt(@intCast(inst.target_opcode));
    if (aop != .add_imm64 and aop != .sub_imm64) return null;
    if (ops[0].kind != .reg or ops[0].kind.reg != .preg or ops[1].kind != .reg or ops[1].kind.reg != .preg) return null;
    const dst = ops[0].kind.reg.preg;
    const src = ops[1].kind.reg.preg;
    if (dst.bank != .gpr or dst.index > 30 or !abi.PReg.eql(dst, src)) return null;
    if (ops[3].kind != .imm_u64) return null;
    if (ops[3].kind.imm_u64 != 0) return null;
    if (ops[2].kind != .imm_u64 or ops[2].kind.imm_u64 > 256) return null;
    const imm: i32 = @intCast(ops[2].kind.imm_u64);
    const delta: i32 = if (aop == .add_imm64) imm else -imm;
    if (delta == 0 or delta < -256 or delta > 255) return null;
    return .{ .base = dst, .delta = delta };
}

/// The address of a thread-local variable in x0. The linkers know these sequences and shorten them.
fn emitTlsCall(cb: *encoder.CodeBuffer, fixups: anytype, name: []const u8, elf: bool) !void {
    const x0 = abi.PReg.gpr(0);
    const x1 = abi.PReg.gpr(1);
    const kinds: [2]image.FixupKind = if (elf) .{ .aarch64_tlsdesc_page21, .aarch64_tlsdesc_ld64 } else .{ .aarch64_tlvp_page21, .aarch64_tlvp_pageoff12 };
    try fixups.append(cb.allocator, .{ .offset = try cb.emit(try encoder.adrp(x0, 0)), .kind = kinds[0], .symbol_name = name });
    try fixups.append(cb.allocator, .{ .offset = try cb.emit(try encoder.ldrUOff(.x64, if (elf) x1 else x0, x0, 0)), .kind = kinds[1], .symbol_name = name });
    if (!elf) {
        _ = try cb.emit(try encoder.ldrUOff(.x64, x1, x0, 0));
        _ = try cb.emit(try encoder.blr(x1));
        return;
    }
    try fixups.append(cb.allocator, .{ .offset = try cb.emit(try encoder.addImm(.x64, x0, x0, 0, false)), .kind = .aarch64_tlsdesc_add, .symbol_name = name });
    try fixups.append(cb.allocator, .{ .offset = try cb.emit(try encoder.blr(x1)), .kind = .aarch64_tlsdesc_call, .symbol_name = name });
    _ = try cb.emit(encoder.mrsTpidr(x1));
    _ = try cb.emit(try encoder.addReg(.x64, x0, x1, x0));
}

fn instTouchesGpr(inst: mir.MInst, ops: []const mir.MOperand, reg: abi.PReg) bool {
    if (inst.is_call or inst.is_terminator or inst.has_side_effects) return true;
    if (inst.clobber_gpr_mask != 0 and reg.index < 32 and (inst.clobber_gpr_mask & (@as(u32, 1) << @intCast(reg.index))) != 0) return true;
    if ((inst.op == .spill_store or inst.op == .spill_reload) and reg.index == abi.PReg.sp_index) return true;
    for (ops) |op| {
        if (op.kind == .reg and op.kind.reg == .preg and abi.PReg.eql(op.kind.reg.preg, reg)) return true;
    }
    return false;
}

fn emitIndexedMem(cb: *encoder.CodeBuffer, mem: IndexedMem, is_pre: bool, delta: i32) !void {
    const word = switch (mem.kind) {
        .gpr => |ms| if (mem.is_load)
            (if (is_pre) try encoder.ldrPre(ms, mem.rt, mem.base, delta) else try encoder.ldrPost(ms, mem.rt, mem.base, delta))
        else
            (if (is_pre) try encoder.strPre(ms, mem.rt, mem.base, delta) else try encoder.strPost(ms, mem.rt, mem.base, delta)),
        .fp => |fw| if (mem.is_load)
            (if (is_pre) try encoder.ldrFpPre(fw, mem.rt, mem.base, delta) else try encoder.ldrFpPost(fw, mem.rt, mem.base, delta))
        else
            (if (is_pre) try encoder.strFpPre(fw, mem.rt, mem.base, delta) else try encoder.strFpPost(fw, mem.rt, mem.base, delta)),
        .q128 => if (mem.is_load)
            (if (is_pre) try encoder.ldrQPre(mem.rt, mem.base, delta) else try encoder.ldrQPost(mem.rt, mem.base, delta))
        else
            (if (is_pre) try encoder.strQPre(mem.rt, mem.base, delta) else try encoder.strQPost(mem.rt, mem.base, delta)),
    };
    _ = try cb.emit(word);
}

fn isSkippedIdx(skip_buf: []const usize, idx: usize) bool {
    for (skip_buf) |s| if (s == idx) return true;
    return false;
}

/// A compare and select that Apple cores execute as one operation (`code_align`).
fn isPair(inst: mir.MInst, ops: []const mir.MOperand) bool {
    if (inst.op != .target_op) return false;
    return switch (@as(selector.AArch64Op, @fromBackingInt(@intCast(inst.target_opcode)))) {
        .csel_cmp32, .fcsel_cmp32, .fcsel_cmp64 => true,
        .fcanon32, .fcanon64 => ops.len > 2, // the canonical NaN is in a register: compare and select alone
        else => false,
    };
}

fn hasPairs(mfunc: *const mir.MFunction) bool {
    for (mfunc.block_order.items) |bid| for (mfunc.blocks.items[bid.toIndex().?].insts.items) |iid| {
        if (isPair(mfunc.insts.items[iid.toIndex().?], mfunc.instOperands(iid))) return true;
    };
    return false;
}

/// Emits AArch64 machine code and symbolic fixups from allocated MIR and finalized `FrameLayout`.
pub fn emitFunction(
    allocator: std.mem.Allocator,
    mod: *const module_mod.Module,
    mfunc: *const mir.MFunction,
    layout: *const frame.FrameLayout,
    calign: code_align.CodeAlign,
) EmitError!EmittedFunction {
    // Branches on one bit reach 32 KiB, the other conditional ones 1 MiB: a function too large for them is
    // emitted again without.
    var reach: Reach = if (mfunc.insts.items.len < 8192) .bit_tests else .conditional;
    while (true) {
        return emitWith(allocator, mod, mfunc, layout, calign, reach) catch |err| {
            if (err != error.BranchOutOfRange or reach == .far) return err;
            reach = @fromBackingInt(@backingInt(reach) + 1);
            continue;
        };
    }
}

/// The branches a function is emitted with.
const Reach = enum(u2) { bit_tests, conditional, far };

fn emitWith(
    allocator: std.mem.Allocator,
    mod: *const module_mod.Module,
    mfunc: *const mir.MFunction,
    layout: *const frame.FrameLayout,
    calign: code_align.CodeAlign,
    reach: Reach,
) EmitError!EmittedFunction {
    var cb = encoder.CodeBuffer.init(allocator);
    errdefer cb.deinit();
    cb.x15_lent = mfunc.third_scratch_lent;
    cb.use_pool = calign.min_size and reach != .far;
    cb.shared_trap = reach == .bit_tests;

    var sym_fixups: std.ArrayList(SymFixup) = .empty;
    errdefer sym_fixups.deinit(allocator);

    var table: unwind.Table = .init(allocator, .aarch64);
    errdefer table.deinit();
    frame.describe(layout, &table);
    cb.unwind = &table;
    var maps: stack_map.Table = .{ .allocator = allocator, .frame_size = layout.frame_size, .return_at = layout.fp_lr_offset + 8 };
    errdefer maps.deinit();
    var places: ?lines.Table = if (mfunc.has_locs) .{ .allocator = allocator } else null;
    errdefer if (places) |*l| l.deinit();

    const early = try shrink_wrap.check(allocator, mfunc, ~abi.caller_saved_gpr_mask | 1 << 30, ~abi.caller_saved_fp_mask, &.{ @intCast(@backingInt(selector.AArch64Op.load_in_stack)), @intCast(@backingInt(selector.AArch64Op.store_in_stack)) });
    defer if (early) |e| allocator.free(e);
    if (places) |*l| try l.set(0, mfunc.func_loc);
    if (early == null) try frame.emitPrologue(&cb, layout);
    if (places) |*l| l.body = cb.currentOffset();

    // P6.R9: the `adr` of the last `switch_target`, and the jump table entries to fill in.
    var table_adr: u32 = 0;
    var table_entries: std.ArrayList(struct { at: u32, table: u32, block: u32 }) = .empty;
    defer table_entries.deinit(allocator);

    const block_offsets = try allocator.alloc(u32, mfunc.blocks.items.len);
    defer allocator.free(block_offsets);
    @memset(block_offsets, 0);

    const loop_heads: []bool = if (calign.loop_align > 1) try code_align.loopHeaders(allocator, mfunc) else &.{};
    defer if (loop_heads.len > 0) allocator.free(loop_heads);
    var align_bytes = calign.function_align;
    const in_loop: []bool = if (calign.pair_line > 0 and hasPairs(mfunc)) try code_align.loopBlocks(allocator, mfunc) else &.{};
    defer allocator.free(in_loop);
    for (mfunc.block_order.items, 0..) |bid, order_idx| {
        const b_idx = bid.toIndex().?;
        // M05P/P3.7: loop headers start on `loop_align` (the function starts on a multiple).
        if (loop_heads.len > 0 and loop_heads[b_idx]) {
            var pad = calign.loopPadding(cb.currentOffset());
            while (pad >= 4) : (pad -= 4) _ = try cb.emit(encoder.nop_word);
        }
        block_offsets[b_idx] = cb.currentOffset();
        const framed = early == null or !early.?[b_idx];
        if (early != null and mir.MBlockId.eql(bid, mfunc.prologue_at.?)) {
            table.prologue_at = cb.currentOffset();
            try table.set(table.prologue_at, table.initial);
            try frame.emitPrologue(&cb, layout);
        } else try table.set(cb.currentOffset(), if (framed) table.framed else table.initial);

        const next_blk_id: ?mir.MBlockId = if (order_idx + 1 < mfunc.block_order.items.len)
            mfunc.block_order.items[order_idx + 1]
        else
            null;

        const insts = mfunc.blocks.items[b_idx].insts.items;
        var skip_buf: [8]usize = undefined;
        var skip_len: usize = 0;
        var inst_idx: usize = 0;
        var flags: ?FlagTest = null; // what the flags hold in front of the instruction
        var known: KnownWidths = .{};
        while (inst_idx < insts.len) : (inst_idx += 1) {
            if (isSkippedIdx(skip_buf[0..skip_len], inst_idx)) continue;
            const inst_id = insts[inst_idx];
            const inst = mfunc.insts.items[inst_id.toIndex().?];
            const ops = mfunc.instOperands(inst_id);
            if (places) |*l| try l.inst(cb.currentOffset(), mfunc.locOf(inst_id), inst_idx == 0);

            while (known.seen < inst_idx) : (known.seen += 1) {
                const id = insts[known.seen];
                known.note(mfunc.insts.items[id.toIndex().?], mfunc.instOperands(id));
            }
            if (KnownWidths.extension(inst)) |w| {
                if (abi.PReg.eql(ops[0].kind.reg.preg, ops[1].kind.reg.preg) and known.get(ops[1]) <= w) continue;
            }

            // P6.R16b: booleans, selects and the branch behind them that ask the same question compare once.
            const held = flags;
            const asks: ?FlagTest = if (inst.op == .target_op) FlagTest.of(@fromBackingInt(@intCast(inst.target_opcode)), ops) else null;
            const answered = asks != null and held != null and held.?.eql(asks.?);
            flags = if (asks) |t| t else held;
            if (flags) |t| if (!t.survives(inst, ops)) {
                flags = null;
            };
            if (answered) {
                if (asks.?.op == @as(selector.AArch64Op, @fromBackingInt(@intCast(inst.target_opcode))) and asks.?.op != .csel32) {
                    _ = try cb.emit(try encoder.cset(.w32, ops[0].kind.reg.preg, asks.?.cond()));
                } else try emitSelect(&cb, @fromBackingInt(@intCast(inst.target_opcode)), ops, true);
                continue;
            }

            if (in_loop.len > 0 and in_loop[b_idx] and isPair(inst, ops)) {
                align_bytes = @max(align_bytes, calign.pair_line);
                if (cb.currentOffset() % calign.pair_line == calign.pair_line - 4) _ = try cb.emit(encoder.nop_word);
            }

            // M05P/P3.3: pair adjacent compatible loads/stores into `ldp`/`stp`,
            // skipping intervening zero-byte self-copies.
            if (classifyPairableMem(mfunc, layout, inst, ops)) |mem_a| {
                var next_idx = inst_idx + 1;
                while (next_idx < insts.len) : (next_idx += 1) {
                    const n_id = insts[next_idx];
                    if (!isZeroByteCopy(mfunc.insts.items[n_id.toIndex().?], mfunc.instOperands(n_id))) break;
                }
                if (next_idx < insts.len) {
                    const n_id = insts[next_idx];
                    if (classifyPairableMem(mfunc, layout, mfunc.insts.items[n_id.toIndex().?], mfunc.instOperands(n_id))) |mem_b| {
                        if (try tryEmitPair(&cb, mem_a, mem_b)) {
                            inst_idx = next_idx;
                            continue;
                        }
                    }
                }
            }

            // M05P/P3.2: fold `add/sub base, base, #imm` + `[base]` into pre/post-index `ldr`/`str`.
            if (classifyBaseStep(inst, ops)) |step| {
                var next_idx = inst_idx + 1;
                while (next_idx < insts.len) : (next_idx += 1) {
                    if (isSkippedIdx(skip_buf[0..skip_len], next_idx)) continue;
                    const n_id = insts[next_idx];
                    if (!isZeroByteCopy(mfunc.insts.items[n_id.toIndex().?], mfunc.instOperands(n_id))) break;
                }
                if (next_idx < insts.len) {
                    const n_id = insts[next_idx];
                    if (classifyZeroOffMem(mfunc.insts.items[n_id.toIndex().?], mfunc.instOperands(n_id))) |mem| {
                        const can_index = mem.kind != .gpr or !abi.PReg.eql(mem.rt, mem.base);
                        if (abi.PReg.eql(mem.base, step.base) and can_index) {
                            try emitIndexedMem(&cb, mem, true, step.delta);
                            inst_idx = next_idx;
                            continue;
                        }
                    }
                }
            } else if (classifyZeroOffMem(inst, ops)) |mem| {
                const can_index = mem.kind != .gpr or !abi.PReg.eql(mem.rt, mem.base);
                if (can_index and skip_len < skip_buf.len) {
                    const limit = @min(insts.len, inst_idx + 9);
                    var k = inst_idx + 1;
                    var folded = false;
                    while (k < limit) : (k += 1) {
                        if (isSkippedIdx(skip_buf[0..skip_len], k)) continue;
                        const k_id = insts[k];
                        const m_k = mfunc.insts.items[k_id.toIndex().?];
                        const ops_k = mfunc.instOperands(k_id);
                        if (isZeroByteCopy(m_k, ops_k)) continue;
                        if (classifyBaseStep(m_k, ops_k)) |step| {
                            if (abi.PReg.eql(step.base, mem.base)) {
                                try emitIndexedMem(&cb, mem, false, step.delta);
                                skip_buf[skip_len] = k;
                                skip_len += 1;
                                folded = true;
                                break;
                            }
                        } else if (instTouchesGpr(m_k, ops_k, mem.base)) break;
                    }
                    if (folded) continue;
                }
            }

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
                    const raw_bits = ops[1].kind.imm_u64;
                    if (raw_bits == 0) {
                        _ = try cb.emit(try encoder.fmovFromGpr(fw, w, dst, abi.PReg.xzr));
                    } else if (encoder.encodeFpImm8(fw, raw_bits)) |imm8| {
                        _ = try cb.emit(try encoder.fmovImm(fw, dst, imm8));
                    } else if (cb.use_pool and immLength(w, raw_bits) >= @as(usize, if (w == .x64) 3 else 2)) {
                        try cb.loadLiteral(dst, raw_bits, if (w == .x64) 8 else 4);
                    } else {
                        try emitImm64(&cb, w, abi.PReg.ip0, raw_bits);
                        _ = try cb.emit(try encoder.fmovFromGpr(fw, w, dst, abi.PReg.ip0));
                    }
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
                    try emitTwoWay(&cb, allocator, .{ .offset = 0, .kind = .cbnz19, .width = .w32, .reg = cond_r, .target_block = 0 }, ops[1].kind.block, ops[2].kind.block, next_blk_id, reach == .far);
                },
                .cmp_branch => {
                    // M05P/P3.1: [then, else, <compare operands of target_opcode without its def>].
                    const aop: selector.AArch64Op = @fromBackingInt(@intCast(inst.target_opcode));
                    var fix: encoder.BranchFixup = .{ .offset = 0, .kind = .bcond19, .target_block = 0 };
                    if (zeroTest(aop, ops[2..])) |z| {
                        // Compare with zero for (in)equality: `cbz`/`cbnz`, no flags.
                        fix = .{ .offset = 0, .kind = if (z.eq) .cbz19 else .cbnz19, .width = z.width, .reg = z.reg, .target_block = 0 };
                    } else if (if (reach == .bit_tests) signTest(aop, ops[2..]) else null) |f| {
                        fix = f;
                    } else {
                        const t: FlagTest = .{ .op = aop, .ops = ops[2..] };
                        fix.cond = if (held != null and held.?.eql(t)) t.cond() else try emitCompare(&cb, aop, ops[2..]);
                    }
                    try emitTwoWay(&cb, allocator, fix, ops[0].kind.block, ops[1].kind.block, next_blk_id, reach == .far);
                },
                .call => if (inst.is_terminator) {
                    // P6.R3 sibling call: the epilogue leaves the arguments and an indirect callee alone.
                    if (framed) try frame.emitEpilogue(&cb, layout);
                    if (ops[0].kind == .reg) {
                        _ = try cb.emit(try encoder.br(ops[0].kind.reg.preg));
                    } else {
                        const off = try cb.emit(try encoder.b(0));
                        try sym_fixups.append(allocator, .{
                            .offset = off,
                            .kind = .aarch64_branch26,
                            .symbol_name = mod.symbols.resolve(ops[0].kind.symbol) orelse return error.InvalidOperand,
                        });
                    }
                } else {
                    if (inst.target_opcode == @backingInt(selector.AArch64Op.tls_call)) {
                        try emitTlsCall(&cb, &sym_fixups, mod.symbols.resolve(ops[0].kind.symbol) orelse return error.InvalidOperand, mfunc.shared);
                    } else if (inst.target_opcode != 0) {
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
                    if (inst.safepoint) {
                        const first = maps.offsets.items.len;
                        for (ops) |o| if (o.kind == .frame_slot) try maps.offsets.append(allocator, @intCast(mfunc.frame_slots.items[o.kind.frame_slot].offset));
                        try maps.points.append(allocator, .{ .at = cb.currentOffset(), .n_roots = @intCast(maps.offsets.items.len - first) });
                    }
                },
                .ret => {
                    if (framed) try frame.emitEpilogue(&cb, layout);
                    _ = try cb.emit(try encoder.ret(abi.PReg.lr_reg));
                },
                .trap => {
                    _ = try cb.emit(encoder.brk(1));
                },
                .jump_table => {
                    _ = try cb.emit(try encoder.br(ops[0].kind.reg.preg));
                    const t = switch_lower.tableOf(ops);
                    const start = cb.currentOffset();
                    const adr = std.mem.readInt(u32, cb.bytes.items[table_adr..][0..4], .little);
                    const word = try encoder.adr(abi.PReg.gpr(@intCast(adr & 31)), @intCast(start - table_adr));
                    std.mem.writeInt(u32, cb.bytes.items[table_adr..][0..4], word, .little);
                    for (t.entries) |e| {
                        const b = t.targets[@intCast(e.kind.imm_u64)].kind.block;
                        try table_entries.append(allocator, .{ .at = try cb.emit(0), .table = start, .block = @intCast(b.toIndex().?) });
                    }
                },
                .target_op => {
                    const aop: selector.AArch64Op = @fromBackingInt(@intCast(inst.target_opcode));
                    if (aop == .switch_target) table_adr = cb.currentOffset();
                    try emitTargetOp(&cb, mod, mfunc, layout, &sym_fixups, aop, ops);
                },
            }
        }
    }

    for (cb.branch_fixups.items) |fix| {
        try cb.patchBranch(fix, block_offsets[fix.target_block]);
    }
    if (cb.traps.items.len > 0) {
        // Rarely two: behind a delayed prologue the frame is another one, and a debugger reads it here.
        var left = cb.traps.items;
        while (left.len > 0) {
            const state = table.stateAt(left[0].offset);
            const at = cb.currentOffset();
            // All checks of the function trap here: the line is known if it is the same for all.
            var loc: ?u32 = null;
            var others: usize = 0;
            for (left) |fix| if (table.stateAt(fix.offset).eql(state)) {
                try cb.patchBranch(fix, at);
                if (places) |*l| {
                    const from = l.locAt(fix.offset);
                    loc = if (loc == null or loc.? == from) from else 0;
                }
            } else {
                left[others] = fix;
                others += 1;
            };
            try table.set(at, state);
            if (places) |*l| try l.set(at, loc.?);
            _ = try cb.emit(encoder.brk(1));
            left = left[0..others];
        }
    }
    try cb.placePool();
    for (table_entries.items) |e| {
        const d = @as(i64, block_offsets[e.block]) - e.table;
        std.mem.writeInt(i32, cb.bytes.items[e.at..][0..4], @intCast(d), .little);
    }

    const code = try cb.bytes.toOwnedSlice(allocator);
    cb.deinit();
    const fixups_owned = try sym_fixups.toOwnedSlice(allocator);
    return .{
        .allocator = allocator,
        .code = code,
        .fixups = fixups_owned,
        .unwind = table,
        .lines = places,
        .stack_map = maps,
        .align_bytes = align_bytes,
    };
}

test "M05P/P3.3 body ldp/stp pairing positive and negative cases" {
    const readWord = struct {
        fn at(bytes: []const u8, idx: usize) u32 {
            return std.mem.readInt(u32, bytes[idx * 4 ..][0..4], .little);
        }
    }.at;
    const x = struct {
        fn r(n: u8) abi.PReg {
            return .{ .bank = .gpr, .index = n };
        }
        fn v(n: u8) abi.PReg {
            return .{ .bank = .fp, .index = n };
        }
    };

    var cb = encoder.CodeBuffer.init(std.testing.allocator);
    defer cb.deinit();

    // Positive: w32 forward, x64 reversed, s32, d64, q128 duplicate-src stp, b.rt == base load.
    try std.testing.expect(try tryEmitPair(
        &cb,
        .{ .is_load = true, .width = .w32, .rt = x.r(0), .base = x.r(2), .off = 4 },
        .{ .is_load = true, .width = .w32, .rt = x.r(1), .base = x.r(2), .off = 8 },
    ));
    try std.testing.expectEqual(try encoder.ldpOffW(.w32, x.r(0), x.r(1), x.r(2), 4), readWord(cb.bytes.items, 0));

    try std.testing.expect(try tryEmitPair(
        &cb,
        .{ .is_load = true, .width = .x64, .rt = x.r(5), .base = x.r(2), .off = 16 },
        .{ .is_load = true, .width = .x64, .rt = x.r(4), .base = x.r(2), .off = 8 },
    ));
    try std.testing.expectEqual(try encoder.ldpOffW(.x64, x.r(4), x.r(5), x.r(2), 8), readWord(cb.bytes.items, 1));

    try std.testing.expect(try tryEmitPair(
        &cb,
        .{ .is_load = false, .width = .s32, .rt = x.v(0), .base = x.r(2), .off = 8 },
        .{ .is_load = false, .width = .s32, .rt = x.v(1), .base = x.r(2), .off = 12 },
    ));
    try std.testing.expectEqual(try encoder.stpFpWidthOff(.s32, x.v(0), x.v(1), x.r(2), 8), readWord(cb.bytes.items, 2));

    try std.testing.expect(try tryEmitPair(
        &cb,
        .{ .is_load = true, .width = .d64, .rt = x.v(2), .base = x.r(3), .off = 0 },
        .{ .is_load = true, .width = .d64, .rt = x.v(3), .base = x.r(3), .off = 8 },
    ));
    try std.testing.expectEqual(try encoder.ldpFpWidthOff(.d64, x.v(2), x.v(3), x.r(3), 0), readWord(cb.bytes.items, 3));

    try std.testing.expect(try tryEmitPair(
        &cb,
        .{ .is_load = false, .width = .q128, .rt = x.v(0), .base = x.r(6), .off = 16 },
        .{ .is_load = false, .width = .q128, .rt = x.v(0), .base = x.r(6), .off = 32 },
    ));
    try std.testing.expectEqual(try encoder.stpFpWidthOff(.q128, x.v(0), x.v(0), x.r(6), 16), readWord(cb.bytes.items, 4));

    // `b.rt == base` is legal because `a` reads base first.
    try std.testing.expect(try tryEmitPair(
        &cb,
        .{ .is_load = true, .width = .x64, .rt = x.r(0), .base = x.r(2), .off = 0 },
        .{ .is_load = true, .width = .x64, .rt = x.r(2), .base = x.r(2), .off = 8 },
    ));
    try std.testing.expectEqual(try encoder.ldpOffW(.x64, x.r(0), x.r(2), x.r(2), 0), readWord(cb.bytes.items, 5));

    // Negative cases: none may emit.
    const before = cb.bytes.items.len;
    // Duplicate ldp destination.
    try std.testing.expect(!(try tryEmitPair(
        &cb,
        .{ .is_load = true, .width = .x64, .rt = x.r(3), .base = x.r(2), .off = 0 },
        .{ .is_load = true, .width = .x64, .rt = x.r(3), .base = x.r(2), .off = 8 },
    )));
    // First load clobbers base.
    try std.testing.expect(!(try tryEmitPair(
        &cb,
        .{ .is_load = true, .width = .x64, .rt = x.r(2), .base = x.r(2), .off = 0 },
        .{ .is_load = true, .width = .x64, .rt = x.r(3), .base = x.r(2), .off = 8 },
    )));
    // Non-adjacent.
    try std.testing.expect(!(try tryEmitPair(
        &cb,
        .{ .is_load = true, .width = .x64, .rt = x.r(0), .base = x.r(2), .off = 0 },
        .{ .is_load = true, .width = .x64, .rt = x.r(1), .base = x.r(2), .off = 16 },
    )));
    // Misaligned.
    try std.testing.expect(!(try tryEmitPair(
        &cb,
        .{ .is_load = true, .width = .x64, .rt = x.r(0), .base = x.r(2), .off = 4 },
        .{ .is_load = true, .width = .x64, .rt = x.r(1), .base = x.r(2), .off = 12 },
    )));
    // Out of signed imm7*8 range.
    try std.testing.expect(!(try tryEmitPair(
        &cb,
        .{ .is_load = true, .width = .x64, .rt = x.r(0), .base = x.r(2), .off = 512 },
        .{ .is_load = true, .width = .x64, .rt = x.r(1), .base = x.r(2), .off = 520 },
    )));
    // Mixed direction.
    try std.testing.expect(!(try tryEmitPair(
        &cb,
        .{ .is_load = true, .width = .x64, .rt = x.r(0), .base = x.r(2), .off = 0 },
        .{ .is_load = false, .width = .x64, .rt = x.r(1), .base = x.r(2), .off = 8 },
    )));
    // Different base.
    try std.testing.expect(!(try tryEmitPair(
        &cb,
        .{ .is_load = true, .width = .x64, .rt = x.r(0), .base = x.r(2), .off = 0 },
        .{ .is_load = true, .width = .x64, .rt = x.r(1), .base = x.r(3), .off = 8 },
    )));
    try std.testing.expectEqual(before, cb.bytes.items.len);
}

test "M05P/P3.3 emitFunction pairs spill_store/spill_reload across zero-byte copy and rejects indexed/narrow" {
    const context = @import("../../core/context.zig");
    const diag = @import("../../core/diag.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, "hir 0.1\nmodule @p33\nfunc @f() -> i64 {\nentry:\n ret 0\n}\n", &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
    defer mf.deinit();
    const s0 = try mf.addSpillSlot(8, 8);
    const s1 = try mf.addSpillSlot(8, 8);
    mf.frame_slots.items[s0].offset = 0;
    mf.frame_slots.items[s1].offset = 8;

    const bb = try mf.createBlock();
    _ = try mf.appendInst(bb, .{ .op = .spill_store }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .frame_slot = s0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(bb, .{ .op = .copy }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(bb, .{ .op = .spill_store }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .frame_slot = s1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(bb, .{ .op = .spill_reload }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(2) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .frame_slot = s0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(bb, .{ .op = .spill_reload }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(3) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .frame_slot = s1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(bb, .{ .op = .ret, .is_terminator = true }, &.{});

    const layout: frame.FrameLayout = .{ .frame_size = 0 };
    var emitted = try emitFunction(std.testing.allocator, &mod, &mf, &layout, .{ .function_align = 4 });
    defer emitted.deinit();

    // Expected: stp x0, x1, [sp]; ldp x2, x3, [sp]; ret (3 words = 12 bytes).
    try std.testing.expectEqual(@as(usize, 12), emitted.code.len);
    try std.testing.expectEqual(try encoder.stpOff(abi.PReg.gpr(0), abi.PReg.gpr(1), abi.PReg.sp, 0), std.mem.readInt(u32, emitted.code[0..4], .little));
    try std.testing.expectEqual(try encoder.ldpOff(abi.PReg.gpr(2), abi.PReg.gpr(3), abi.PReg.sp, 0), std.mem.readInt(u32, emitted.code[4..8], .little));
    try std.testing.expectEqual(try encoder.ret(abi.PReg.lr_reg), std.mem.readInt(u32, emitted.code[8..12], .little));

    // Narrow ldr8 and indexed ldr64 must classify as null.
    const ldr8_id = try mf.createInst(.{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.ldr8) }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    try std.testing.expect(classifyPairableMem(&mf, &layout, mf.insts.items[ldr8_id.toIndex().?], mf.instOperands(ldr8_id)) == null);

    const idx_id = try mf.createInst(.{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.ldr64) }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(2) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_u64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    try std.testing.expect(classifyPairableMem(&mf, &layout, mf.insts.items[idx_id.toIndex().?], mf.instOperands(idx_id)) == null);
}

test "M05P/P3.2 emitFunction folds pre/post-index ldr/str and rejects illegal cases" {
    const context = @import("../../core/context.zig");
    const diag = @import("../../core/diag.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, "hir 0.1\nmodule @p32\nfunc @f() -> i64 {\nentry:\n ret 0\n}\n", &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    const layout: frame.FrameLayout = .{ .frame_size = 0 };

    // 1. Post-index across an independent ALU op + pre-index adjacent.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const bb = try mf.createBlock();
        _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.ldr64) }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.add64) }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(2) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(2) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.add_imm64) }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_u64 = 8 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_u64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        // Pre-index: sub x3, x3, #16 ; str q0, [x3]
        _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.sub_imm64) }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(3) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(3) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_u64 = 16 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_u64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.str128) }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(3) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.fp(0) } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
        });
        _ = try mf.appendInst(bb, .{ .op = .ret, .is_terminator = true }, &.{});
        var em = try emitFunction(std.testing.allocator, &mod, &mf, &layout, .{ .function_align = 4 });
        defer em.deinit();
        // Expect 4 words: ldr x0,[x1],#8 ; add x2,x2,x0 ; str q0,[x3,#-16]! ; ret
        try std.testing.expectEqual(@as(usize, 16), em.code.len);
        try std.testing.expectEqual(try encoder.ldrPost(.x64, abi.PReg.gpr(0), abi.PReg.gpr(1), 8), std.mem.readInt(u32, em.code[0..4], .little));
        try std.testing.expectEqual(try encoder.strQPre(abi.PReg.fp(0), abi.PReg.gpr(3), -16), std.mem.readInt(u32, em.code[8..12], .little));
    }

    // 2. Negative: rt == base GPR must NOT fold into post-index.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const bb = try mf.createBlock();
        _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.ldr64) }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.add_imm64) }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_u64 = 8 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_u64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(bb, .{ .op = .ret, .is_terminator = true }, &.{});
        var em = try emitFunction(std.testing.allocator, &mod, &mf, &layout, .{ .function_align = 4 });
        defer em.deinit();
        try std.testing.expectEqual(@as(usize, 12), em.code.len);
    }

    // 3. Negative: intervening read of base blocks post-index hoisting.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const bb = try mf.createBlock();
        _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.ldr64) }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.add64) }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(2) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(2) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.add_imm64) }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_u64 = 8 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_u64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(bb, .{ .op = .ret, .is_terminator = true }, &.{});
        var em = try emitFunction(std.testing.allocator, &mod, &mf, &layout, .{ .function_align = 4 });
        defer em.deinit();
        try std.testing.expectEqual(@as(usize, 16), em.code.len);
    }

    // 4. Negative: shift12 != 0, imm > 255, and add_imm32 rejected by classifyBaseStep.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const id_sh = try mf.createInst(.{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.add_imm64) }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_u64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_u64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        try std.testing.expect(classifyBaseStep(mf.insts.items[id_sh.toIndex().?], mf.instOperands(id_sh)) == null);

        const id_big = try mf.createInst(.{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.add_imm64) }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_u64 = 256 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_u64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        try std.testing.expect(classifyBaseStep(mf.insts.items[id_big.toIndex().?], mf.instOperands(id_big)) == null);

        const id_32 = try mf.createInst(.{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.add_imm32) }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
            .{ .kind = .{ .imm_u64 = 8 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
            .{ .kind = .{ .imm_u64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        });
        try std.testing.expect(classifyBaseStep(mf.insts.items[id_32.toIndex().?], mf.instOperands(id_32)) == null);
    }
}

test "M05P/P3.5 AArch64 hoisted fcanon and vfcanon emit compact sequences" {
    const context = @import("../../core/context.zig");
    const diag = @import("../../core/diag.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, "hir 0.1\nmodule @p35\nfunc @f() -> i64 {\nentry:\n ret 0\n}\n", &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    const layout: frame.FrameLayout = .{ .frame_size = 0 };

    const Cases = [_]struct { op: selector.AArch64Op, rc: mir.RegClass, hoisted: bool, expected_bytes: usize }{
        .{ .op = .fcanon32, .rc = .fp32, .hoisted = true, .expected_bytes = 12 }, // fcmp; fcsel; ret
        .{ .op = .fcanon32, .rc = .fp32, .hoisted = false, .expected_bytes = 20 }, // movz; fmov; fcmp; fcsel; ret
        .{ .op = .fcanon64, .rc = .fp64, .hoisted = true, .expected_bytes = 12 },
        .{ .op = .fcanon64, .rc = .fp64, .hoisted = false, .expected_bytes = 20 },
        .{ .op = .vfcanon32, .rc = .vec128, .hoisted = true, .expected_bytes = 12 }, // fcmeq; bsl; ret
        .{ .op = .vfcanon32, .rc = .vec128, .hoisted = false, .expected_bytes = 24 }, // fcmeq; movz; dup; bsl; mov; ret
        .{ .op = .vfcanon64, .rc = .vec128, .hoisted = true, .expected_bytes = 12 },
        .{ .op = .vfcanon64, .rc = .vec128, .hoisted = false, .expected_bytes = 24 },
    };

    for (Cases) |c| {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const bb = try mf.createBlock();
        if (c.hoisted) {
            _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = @backingInt(c.op) }, &.{
                .{ .kind = .{ .reg = .{ .preg = abi.PReg.fp(0) } }, .role = .def, .constraint = .{ .any_in_class = c.rc } },
                .{ .kind = .{ .reg = .{ .preg = abi.PReg.fp(1) } }, .role = .use, .constraint = .{ .any_in_class = c.rc } },
                .{ .kind = .{ .reg = .{ .preg = abi.PReg.fp(2) } }, .role = .use, .constraint = .{ .any_in_class = c.rc } },
            });
        } else {
            _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = @backingInt(c.op) }, &.{
                .{ .kind = .{ .reg = .{ .preg = abi.PReg.fp(0) } }, .role = .def, .constraint = .{ .any_in_class = c.rc } },
                .{ .kind = .{ .reg = .{ .preg = abi.PReg.fp(1) } }, .role = .use, .constraint = .{ .any_in_class = c.rc } },
            });
        }
        _ = try mf.appendInst(bb, .{ .op = .ret, .is_terminator = true }, &.{});
        var em = try emitFunction(std.testing.allocator, &mod, &mf, &layout, .{ .function_align = 4 });
        defer em.deinit();
        try std.testing.expectEqual(c.expected_bytes, em.code.len);
    }
}

test "M05P/A64Q emit const_fp imm8/+0.0 and -0.0 fallback" {
    const context = @import("../../core/context.zig");
    const diag = @import("../../core/diag.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, "hir 0.1\nmodule @a64q\nfunc @f() -> i64 {\nentry:\n ret 0\n}\n", &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    const layout: frame.FrameLayout = .{ .frame_size = 0 };

    const Cases = [_]struct { rc: mir.RegClass, bits: u64, expected_bytes: usize }{
        .{ .rc = .fp64, .bits = 0, .expected_bytes = 8 }, // fmov d0, xzr ; ret
        .{ .rc = .fp32, .bits = 0, .expected_bytes = 8 }, // fmov s0, wzr ; ret
        .{ .rc = .fp64, .bits = @as(u64, @bitCast(@as(f64, 1.0))), .expected_bytes = 8 }, // fmov d0, #1.0 ; ret
        .{ .rc = .fp64, .bits = @as(u64, @bitCast(@as(f64, 0.5))), .expected_bytes = 8 }, // fmov d0, #0.5 ; ret
        .{ .rc = .fp64, .bits = @as(u64, @bitCast(@as(f64, -0.0))), .expected_bytes = 12 }, // mov x16, #-0.0 ; fmov ; ret
        .{ .rc = .fp32, .bits = @as(u32, @bitCast(@as(f32, 3.14))), .expected_bytes = 16 }, // movz ; movk ; fmov ; ret
    };

    for (Cases) |c| {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const bb = try mf.createBlock();
        _ = try mf.appendInst(bb, .{ .op = .const_fp }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.fp(0) } }, .role = .def, .constraint = .{ .any_in_class = c.rc } },
            .{ .kind = .{ .imm_u64 = c.bits }, .role = .use, .constraint = .{ .any_in_class = c.rc } },
        });
        _ = try mf.appendInst(bb, .{ .op = .ret, .is_terminator = true }, &.{});
        var em = try emitFunction(std.testing.allocator, &mod, &mf, &layout, .{ .function_align = 4 });
        defer em.deinit();
        try std.testing.expectEqual(c.expected_bytes, em.code.len);
        if (c.bits == 0 and c.rc == .fp64) {
            try std.testing.expectEqual(@as(u32, 0x9e6703e0), std.mem.readInt(u32, em.code[0..4], .little));
        }
    }
}

test "M05P/A64Q2 emit popcnt NEON, sdiv cmn, vbsl aliasing, and hoisted vfcanon" {
    const context = @import("../../core/context.zig");
    const diag = @import("../../core/diag.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, "hir 0.1\nmodule @a64q2\nfunc @f() -> i64 {\nentry:\n ret 0\n}\n", &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    const layout: frame.FrameLayout = .{ .frame_size = 0 };

    // 1. popcnt32 and popcnt64 emit 4 insns + ret = 20 bytes.
    const t_fp = abi.fp_scratch_regs[2];
    for ([_]struct { op: selector.AArch64Op, rc: mir.RegClass, fmov_word: u32 }{
        .{ .op = .popcnt32, .rc = .gpr32, .fmov_word = try encoder.fmovFromGpr(.s32, .w32, t_fp, abi.PReg.gpr(1)) },
        .{ .op = .popcnt64, .rc = .gpr64, .fmov_word = try encoder.fmovFromGpr(.d64, .x64, t_fp, abi.PReg.gpr(1)) },
    }) |c| {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const bb = try mf.createBlock();
        _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = @backingInt(c.op) }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .def, .constraint = .{ .any_in_class = c.rc } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = c.rc } },
        });
        _ = try mf.appendInst(bb, .{ .op = .ret, .is_terminator = true }, &.{});
        var em = try emitFunction(std.testing.allocator, &mod, &mf, &layout, .{ .function_align = 4 });
        defer em.deinit();
        try std.testing.expectEqual(@as(usize, 20), em.code.len);
        const w0 = std.mem.readInt(u32, em.code[0..4], .little);
        const w1 = std.mem.readInt(u32, em.code[4..8], .little);
        const w2 = std.mem.readInt(u32, em.code[8..12], .little);
        const w3 = std.mem.readInt(u32, em.code[12..16], .little);
        try std.testing.expectEqual(c.fmov_word, w0);
        try std.testing.expectEqual(try encoder.cntVec8B(t_fp, t_fp), w1);
        try std.testing.expectEqual(try encoder.addvVec8B(t_fp, t_fp), w2);
        try std.testing.expectEqual(try encoder.umovGprFromVec(.b16, abi.PReg.gpr(0), t_fp, 0), w3);
    }

    // 2. sdiv64 uses cmn x2, #1 (no 4-insn mov/movk -1 sequence).
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const bb = try mf.createBlock();
        _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.sdiv64), .has_side_effects = true }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(2) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_u64 = 64 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        });
        _ = try mf.appendInst(bb, .{ .op = .ret, .is_terminator = true }, &.{});
        var em = try emitFunction(std.testing.allocator, &mod, &mf, &layout, .{ .function_align = 4 });
        defer em.deinit();
        // cbz trap; cmn #1; b.ne; mov #-2^63; cmp; b.eq trap; sdiv; ret; trap: brk = 9 insns = 36 bytes.
        try std.testing.expectEqual(@as(usize, 36), em.code.len);
        const word = struct {
            fn at(code: []const u8, i: usize) u32 {
                return std.mem.readInt(u32, code[4 * i ..][0..4], .little);
            }
        }.at;
        try std.testing.expectEqual(try encoder.cbz(.x64, abi.PReg.gpr(2), 32), word(em.code, 0));
        try std.testing.expectEqual(try encoder.cmnImm(.x64, abi.PReg.gpr(2), 1, false), word(em.code, 1));
        try std.testing.expectEqual(try encoder.bCond(.ne, 16), word(em.code, 2));
        try std.testing.expectEqual(try encoder.bCond(.eq, 12), word(em.code, 5));
        try std.testing.expectEqual(encoder.brk(1), word(em.code, 8));
    }

    // 3. vbsl aliasing cases: dst==m (bsl), dst==b (bit), dst==a (bif), distinct (mov+bsl).
    for ([_]struct { dst: u8, m: u8, a: u8, b: u8, expected_bytes: usize, expected_w0: u32 }{
        .{ .dst = 1, .m = 1, .a = 2, .b = 3, .expected_bytes = 8, .expected_w0 = try encoder.bslVec16B(abi.PReg.fp(1), abi.PReg.fp(2), abi.PReg.fp(3)) },
        .{ .dst = 3, .m = 1, .a = 2, .b = 3, .expected_bytes = 8, .expected_w0 = try encoder.bitVec16B(abi.PReg.fp(3), abi.PReg.fp(2), abi.PReg.fp(1)) },
        .{ .dst = 2, .m = 1, .a = 2, .b = 3, .expected_bytes = 8, .expected_w0 = try encoder.bifVec16B(abi.PReg.fp(2), abi.PReg.fp(3), abi.PReg.fp(1)) },
        .{ .dst = 0, .m = 1, .a = 2, .b = 3, .expected_bytes = 12, .expected_w0 = try encoder.movVec16B(abi.PReg.fp(0), abi.PReg.fp(1)) },
    }) |c| {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const bb = try mf.createBlock();
        _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.vbsl) }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.fp(c.dst) } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.fp(c.m) } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.fp(c.a) } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.fp(c.b) } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
        });
        _ = try mf.appendInst(bb, .{ .op = .ret, .is_terminator = true }, &.{});
        var em = try emitFunction(std.testing.allocator, &mod, &mf, &layout, .{ .function_align = 4 });
        defer em.deinit();
        try std.testing.expectEqual(c.expected_bytes, em.code.len);
        try std.testing.expectEqual(c.expected_w0, std.mem.readInt(u32, em.code[0..4], .little));
    }

    // 4. Hoisted vfcanon dst==src emits 2 insns (fcmeq; bif) and dst==tc keeps 3-insn fallback.
    for ([_]struct { dst: u8, src: u8, tc: u8, expected_bytes: usize }{
        .{ .dst = 1, .src = 1, .tc = 2, .expected_bytes = 12 }, // fcmeq; bif; ret
        .{ .dst = 2, .src = 1, .tc = 2, .expected_bytes = 16 }, // fcmeq; bsl; mov; ret
    }) |c| {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const bb = try mf.createBlock();
        _ = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = @backingInt(selector.AArch64Op.vfcanon32) }, &.{
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.fp(c.dst) } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.fp(c.src) } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.fp(c.tc) } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
        });
        _ = try mf.appendInst(bb, .{ .op = .ret, .is_terminator = true }, &.{});
        var em = try emitFunction(std.testing.allocator, &mod, &mf, &layout, .{ .function_align = 4 });
        defer em.deinit();
        try std.testing.expectEqual(c.expected_bytes, em.code.len);
    }
}

test "M06/N04 a two-way branch out of the reach of a conditional one goes over a `b`" {
    const allocator = std.testing.allocator;
    const x3 = abi.PReg.gpr(3);
    const Case = struct { fix: encoder.BranchFixup, over: u32, next: u32, taken: u32 };
    for ([_]Case{
        .{ .fix = .{ .offset = 0, .kind = .bcond19, .cond = .lt, .target_block = 0 }, .over = try encoder.bCond(.ge, 8), .next = 2, .taken = 1 },
        .{ .fix = .{ .offset = 0, .kind = .cbz19, .width = .x64, .reg = x3, .target_block = 0 }, .over = try encoder.cbnz(.x64, x3, 8), .next = 2, .taken = 1 },
        // The first target comes next: the branch goes to the other one, on the opposite condition.
        .{ .fix = .{ .offset = 0, .kind = .cbnz19, .width = .x64, .reg = x3, .target_block = 0 }, .over = try encoder.cbnz(.x64, x3, 8), .next = 1, .taken = 2 },
    }) |c| {
        var cb = encoder.CodeBuffer.init(allocator);
        defer cb.deinit();
        try emitTwoWay(&cb, allocator, c.fix, @fromBackingInt(1), @fromBackingInt(2), @fromBackingInt(c.next), true);
        try std.testing.expectEqual(@as(u32, 8), cb.currentOffset());
        try std.testing.expectEqual(c.over, std.mem.readInt(u32, cb.bytes.items[0..4], .little));
        try std.testing.expectEqual(@as(usize, 1), cb.branch_fixups.items.len);
        const fix = cb.branch_fixups.items[0];
        try std.testing.expectEqual(c.taken, fix.target_block);
        // 100 MB away.
        try cb.patchBranch(fix, 100 << 20);
        try std.testing.expectEqual(try encoder.b((100 << 20) - 4), std.mem.readInt(u32, cb.bytes.items[4..8], .little));
    }
}
