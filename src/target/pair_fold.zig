//! P6.R5 target-independent recognition, for the native selectors, of vector operations that change
//! the lane width: widening pairwise sums, and FP conversions in halves.
//!
//! HIR has no widening vector operation (HIR §8 leaves integer dot products to a later extension).
//! The loop vectorizer writes them with same-width vectors: a vector of `M`-bit lanes, read as
//! `2M`-bit lanes, holds an even and an odd element per lane:
//!
//! ```
//! even(x) = ashr (shl x, M), M    (signed)     and  x, 2^M - 1  (unsigned)
//! odd(x)  = ashr x, M             (signed)     lshr x, M        (unsigned)
//! ```
//!
//! This module finds, at HIR level and with exactly equal results in every lane:
//! - `pair`:    `even(x) + odd(x)`                                  AArch64 `saddlp`/`uaddlp`,
//!              with an accumulator `sadalp`/`uadalp`; x86-64 `pmaddwd x, 1`
//! - `mulpair`: `even(a) * even(b) + odd(a) * odd(b)`               AArch64 `smull` + `smull2` + `addp`;
//!              x86-64 `pmaddwd` (signed 16-bit elements)
//! - `dot8`:    the two-level sum of four 8-bit products per lane   AArch64 `sdot`/`udot`
//! - `fp_wide`:   `fpext.vec<2, f64>` of lanes 0-1 or 2-3 of a `vec<4, f32>`  AArch64 `fcvtl`/`fcvtl2`;
//!                (the half is a `shuffle`)                                    x86-64 `cvtps2pd`
//! - `fp_narrow`: two `fptrunc.vec<2, f32>` joined by a `shuffle`              AArch64 `fcvtn`, `fcvtn2`;
//!                                                                            x86-64 `cvtpd2ps`
//! The last two have no plain form: no register class holds a `vec<2, f32>`.
//! - `mulhi` (P6.R10): `trunc.i64 (lshr.i128 (mul.i128 (ext a), (ext b)), 64)`, both `zext` or both
//!                `sext` of 64-bit values: AArch64 `umulh`/`smulh`, x86-64 one-operand `mul`/`imul`
//! - `masked_shift` (P6.R11): `shl|lshr|ashr x, (and y, c)` of 8 to 64 bits with `c` below the width:
//!                the amount `a` cannot trap; `y` itself for 32 and 64 bits and `c = width - 1`
//! - `carry` (P6.R14): 64-bit `a + b + c` or `a - b - c` with `c` 0 or 1, and the carry or borrow out as
//!                0 or 1. The root is the last `add` or `sub`; the carry is written as
//!                `or (a + b <u b), (a + b + c <u c)`, or `(a <u b) or (a - b <u c)`; without `c` one
//!                comparison is enough: AArch64 `adcs`/`sbcs`, x86-64 `adc`/`sbb`
//! Instructions that only feed a match are not selected. Without a match the plain operations are.
const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const opcodes = @import("../hir/opcodes.zig");
const addr_fold = @import("addr_fold.zig");

const Func = module_mod.Function;

pub const Kind = enum { pair, mulpair, dot8, fp_wide, fp_narrow, mulhi, masked_shift, carry };

pub const Match = struct {
    kind: Kind,
    signed: bool,
    /// Bits of one source element (`M`); the result lanes have `2M` (`dot8`: `4M`).
    bits: u16,
    a: ids.ValueId,
    /// Second factor; invalid for `pair`.
    b: ids.ValueId = .invalid,
    /// Value added to the sum; invalid when there is none. `carry`: the carry in.
    acc: ids.ValueId = .invalid,
    /// `fp_wide`: the upper two lanes.
    high: bool = false,
    /// `mulhi`, `carry`: the second operand when it is a constant without a 64-bit register; `b` is invalid.
    b_const: u64 = 0,
    /// `fp_narrow`: the two converted halves, which have no register of their own.
    halves: [2]ids.ValueId = .{ .invalid, .invalid },
    /// `carry`: a subtraction; and the value that holds the carry out, invalid when nobody reads it.
    sub: bool = false,
    out: ids.ValueId = .invalid,
    /// `carry`: `out` has one reader.
    once: bool = false,
};

pub const Isa = union(enum) {
    aarch64: struct { dotprod: bool },
    /// Only `pmaddwd`: `mulpair` with 16-bit signed elements; `b` is invalid for a factor of 1.
    x86_64,
};

pub const Folds = struct {
    /// Root instruction index -> match.
    roots: std.AutoHashMapUnmanaged(u32, Match) = .empty,
    /// Instructions no selected instruction reads any more.
    skip: std.AutoHashMapUnmanaged(u32, void) = .empty,

    /// Whether `def` is an instruction that a match replaces.
    pub fn absorbs(self: *const Folds, d: module_mod.ValueDef) bool {
        return d == .inst_result and self.skip.contains(@intCast(d.inst_result.inst.toIndex() orelse return false));
    }

    /// Whether the result of an instruction needs a canonical NaN: `fp_canon.plan` marks the halves
    /// of `fp_narrow`, not the `shuffle` that stands for them.
    pub fn needsCanon(_: *const Folds, fold: ?Match, nan_plan: []const bool, result: ids.ValueId) bool {
        if (nan_plan[result.toIndex().?]) return true;
        const m = fold orelse return false;
        return m.kind == .fp_narrow and (nan_plan[m.halves[0].toIndex().?] or nan_plan[m.halves[1].toIndex().?]);
    }

    pub fn deinit(self: *Folds, allocator: std.mem.Allocator) void {
        self.roots.deinit(allocator);
        self.skip.deinit(allocator);
    }
};

const Def = struct { op: opcodes.Opcode, ops: [2]module_mod.Operand = undefined, n: usize = 0 };
const Half = struct { x: ids.ValueId, signed: bool };
const Range = struct { lo: i64, hi: i64 };

const Matcher = struct {
    func: *const module_mod.Function,
    pool: *const types.TypePool,
    /// The parameter `isBit` is looking at: inside a loop it may be passed to itself.
    bit_param: ?ids.ValueId = null,

    fn def(self: Matcher, v: ids.ValueId) ?Def {
        const d = self.func.values.items[v.toIndex() orelse return null].def;
        if (d != .inst_result) return null;
        const inst = self.func.insts.items[d.inst_result.inst.toIndex() orelse return null];
        if (!inst.alive) return null;
        var out: Def = .{ .op = opcodes.fromId(inst.opcode) orelse return null };
        var buf: [2]module_mod.Operand = undefined;
        const ops = addr_fold.instOps(self.func, d.inst_result.inst, &buf) orelse return null;
        if (ops.len > 2) return null;
        @memcpy(out.ops[0..ops.len], ops);
        out.n = ops.len;
        return out;
    }

    /// The two values of a two-operand instruction `op` that defines `v`.
    fn binary(self: Matcher, v: ids.ValueId, op: opcodes.Opcode) ?[2]ids.ValueId {
        const d = self.def(v) orelse return null;
        if (d.op != op or d.n != 2 or d.ops[0] != .value or d.ops[1] != .value) return null;
        return .{ d.ops[0].value, d.ops[1].value };
    }

    /// Lane bits of a fixed vector of integers.
    fn laneBits(self: Matcher, v: ids.ValueId) ?u16 {
        const d = self.pool.get(self.func.values.items[v.toIndex() orelse return null].ty) orelse return null;
        if (d != .vec) return null;
        return switch (self.pool.get(d.vec.elem) orelse return null) {
            .i8 => 8,
            .i16 => 16,
            .i32 => 32,
            .i64, .isize => 64,
            else => null,
        };
    }

    /// The integer vector behind `bitcast`s; it is in the same register.
    fn peel(self: Matcher, v: ids.ValueId) ids.ValueId {
        var cur = v;
        while (self.def(cur)) |d| {
            if (d.op != .bitcast or d.n != 1 or d.ops[0] != .value or self.laneBits(d.ops[0].value) == null) break;
            cur = d.ops[0].value;
        }
        return cur;
    }

    /// `v = x <op> splat(amount)`.
    fn shiftBy(self: Matcher, v: ids.ValueId, op: opcodes.Opcode, amount: u16) ?ids.ValueId {
        const d = self.def(v) orelse return null;
        if (d.op != op or d.n != 2 or d.ops[0] != .value) return null;
        const c = addr_fold.splatIntConstOf(self.func, d.ops[1]) orelse return null;
        return if (c == amount) d.ops[0].value else null;
    }

    fn odd(self: Matcher, v: ids.ValueId, bits: u16) ?Half {
        if (self.shiftBy(v, .ashr, bits)) |x| return .{ .x = self.peel(x), .signed = true };
        if (self.shiftBy(v, .lshr, bits)) |x| return .{ .x = self.peel(x), .signed = false };
        return null;
    }

    fn even(self: Matcher, v: ids.ValueId, bits: u16) ?Half {
        if (self.shiftBy(v, .ashr, bits)) |s| {
            const x = self.shiftBy(s, .shl, bits) orelse return null;
            return .{ .x = self.peel(x), .signed = true };
        }
        const d = self.def(v) orelse return null;
        if (d.op != .bit_and or d.n != 2) return null;
        const mask = (@as(i128, 1) << @intCast(bits)) - 1;
        for (0..2) |i| {
            const c = addr_fold.splatIntConstOf(self.func, d.ops[i]) orelse continue;
            if (c & ((@as(i128, 1) << @intCast(2 * bits)) - 1) != mask or d.ops[1 - i] != .value) return null;
            return .{ .x = self.peel(d.ops[1 - i].value), .signed = false };
        }
        return null;
    }

    fn sameHalf(a: Half, b: Half) bool {
        return a.signed == b.signed and ids.ValueId.eql(a.x, b.x);
    }

    /// `even(x) + odd(x)`.
    fn pair(self: Matcher, v: ids.ValueId) ?Match {
        const bits = (self.laneBits(v) orelse return null) / 2;
        if (bits < 8) return null;
        const t = self.binary(v, .add) orelse return null;
        for (0..2) |i| {
            const e = self.even(t[i], bits) orelse continue;
            const o = self.odd(t[1 - i], bits) orelse continue;
            if (sameHalf(e, o)) return .{ .kind = .pair, .signed = e.signed, .bits = bits, .a = e.x };
        }
        return null;
    }

    /// Factors of `half(a) * half(b)`, both of one signedness.
    fn product(self: Matcher, v: ids.ValueId, bits: u16, comptime half: fn (Matcher, ids.ValueId, u16) ?Half) ?struct { a: Half, b: Half } {
        const f = self.binary(v, .mul) orelse return null;
        const a = half(self, f[0], bits) orelse return null;
        const b = half(self, f[1], bits) orelse return null;
        return if (a.signed == b.signed) .{ .a = a, .b = b } else null;
    }

    /// `(even(a) * even(b), odd(a) * odd(b))` in either order.
    fn productPair(self: Matcher, x: ids.ValueId, y: ids.ValueId, bits: u16) ?Match {
        inline for (.{ .{ x, y }, .{ y, x } }) |t| {
            if (self.product(t[0], bits, even)) |e| if (self.product(t[1], bits, odd)) |o| {
                if ((sameHalf(e.a, o.a) and sameHalf(e.b, o.b)) or (sameHalf(e.a, o.b) and sameHalf(e.b, o.a)))
                    return .{ .kind = .mulpair, .signed = e.a.signed, .bits = bits, .a = e.a.x, .b = e.b.x };
            };
        }
        return null;
    }

    fn mulpair(self: Matcher, v: ids.ValueId) ?Match {
        const bits = (self.laneBits(v) orelse return null) / 2;
        if (bits < 8) return null;
        const t = self.binary(v, .add) orelse return null;
        return self.productPair(t[0], t[1], bits);
    }

    /// `acc + (pair(even(a) * even(b)) + pair(odd(a) * odd(b)))` over 8-bit elements.
    fn dot8(self: Matcher, v: ids.ValueId) ?Match {
        if (self.laneBits(v) != 32) return null;
        const t = self.binary(v, .add) orelse return null;
        for (0..2) |i| {
            const s = self.binary(t[i], .add) orelse continue;
            const p = self.pair(s[0]) orelse continue;
            const q = self.pair(s[1]) orelse continue;
            var m = self.productPair(p.a, q.a, 8) orelse continue;
            if (p.signed != m.signed or q.signed != m.signed) continue;
            m.kind = .dot8;
            m.acc = t[1 - i];
            return m;
        }
        return null;
    }

    /// Bounds of the lanes of `v` read as signed `bits`-bit integers.
    fn range(self: Matcher, v: ids.ValueId, bits: u16, depth: u8) Range {
        const min = -(@as(i64, 1) << @intCast(bits - 1));
        const full: Range = .{ .lo = min, .hi = -min - 1 };
        if (depth == 0 or self.laneBits(v) != bits) return full;
        const d = self.def(v) orelse return full;
        if (d.n != 2) return full;
        const c = addr_fold.splatIntConstOf(self.func, d.ops[1]);
        switch (d.op) {
            .ashr, .lshr => {
                const amt = c orelse return full;
                if (amt <= 0 or amt >= bits) return full;
                const k: u6 = @intCast(amt);
                return if (d.op == .ashr) .{ .lo = min >> k, .hi = full.hi >> k } else .{ .lo = 0, .hi = ((@as(i64, 1) << @intCast(bits)) - 1) >> k };
            },
            .bit_and => {
                const m = c orelse addr_fold.splatIntConstOf(self.func, d.ops[0]) orelse return full;
                return if (m >= 0 and m <= full.hi) .{ .lo = 0, .hi = @intCast(m) } else full;
            },
            .add => {
                if (d.ops[0] != .value or d.ops[1] != .value) return full;
                const a = self.range(d.ops[0].value, bits, depth - 1);
                const b = self.range(d.ops[1].value, bits, depth - 1);
                const r: Range = .{ .lo = a.lo + b.lo, .hi = a.hi + b.hi };
                return if (r.lo >= full.lo and r.hi <= full.hi) r else full;
            },
            else => return full,
        }
    }

    /// The match in the form of `pmaddwd a, b` (`b` invalid: 1), which multiplies signed words and
    /// adds neighbours as doublewords; null when the values might not fit.
    fn asMaddwd(self: Matcher, m: Match) ?Match {
        if (m.bits != 16) return null;
        if (m.kind == .mulpair) return if (m.signed) m else null;
        if (self.binary(m.a, .mul)) |f| if (self.laneBits(m.a) == 16) {
            const a = self.range(f[0], 16, 3);
            const b = self.range(f[1], 16, 3);
            const c = [4]i64{ a.lo * b.lo, a.lo * b.hi, a.hi * b.lo, a.hi * b.hi };
            const lo = std.mem.min(i64, &c);
            const hi = std.mem.max(i64, &c);
            // The 16-bit product must hold the exact value in the signedness the sum reads it with.
            const fits = if (m.signed) lo >= -32768 and hi <= 32767 else lo >= 0 and hi <= 65535;
            if (fits) return .{ .kind = .mulpair, .signed = true, .bits = 16, .a = self.peel(f[0]), .b = self.peel(f[1]) };
        };
        if (m.signed or self.range(m.a, 16, 3).lo >= 0) return .{ .kind = .mulpair, .signed = true, .bits = 16, .a = m.a };
        return null;
    }

    /// The instruction defining `v` when it is an `op`.
    fn defOf(self: Matcher, v: ids.ValueId, op: opcodes.Opcode) ?ids.InstId {
        const d = self.func.values.items[v.toIndex() orelse return null].def;
        if (d != .inst_result) return null;
        const inst = self.func.insts.items[d.inst_result.inst.toIndex() orelse return null];
        return if (inst.alive and opcodes.fromId(inst.opcode) == op) d.inst_result.inst else null;
    }

    fn isVec(self: Matcher, v: ids.ValueId, lanes: u32, elem: ids.TypeId) bool {
        const d = self.pool.get(self.func.values.items[v.toIndex() orelse return false].ty) orelse return false;
        return d == .vec and d.vec.lanes == lanes and ids.TypeId.eql(d.vec.elem, elem);
    }

    /// Inputs and lane list of the `shuffle` defining `v`.
    fn shuffleOf(self: Matcher, v: ids.ValueId) ?struct { ops: [2]ids.ValueId, mask: []const u32 } {
        const iid = self.defOf(v, .shuffle) orelse return null;
        const extra = self.func.instExtra(iid) orelse return null;
        var buf: [2]module_mod.Operand = undefined;
        const ops = addr_fold.instOps(self.func, iid, &buf) orelse return null;
        if (extra != .shuffle_mask or ops.len != 2 or ops[0] != .value or ops[1] != .value) return null;
        return .{ .ops = .{ ops[0].value, ops[1].value }, .mask = extra.shuffle_mask.slice(u32, self.func.shuffle_indices.items) };
    }

    fn fpWide(self: Matcher, v: ids.ValueId) ?Match {
        if (!self.isVec(v, 2, types.TypePool.f64_id)) return null;
        const d = self.def(v) orelse return null;
        if (d.op != .fpext or d.n != 1 or d.ops[0] != .value) return null;
        const s = self.shuffleOf(d.ops[0].value) orelse return null;
        if (s.mask.len != 2 or s.mask[1] != s.mask[0] + 1 or s.mask[0] % 2 != 0) return null;
        const src = s.ops[s.mask[0] / 4];
        if (!self.isVec(src, 4, types.TypePool.f32_id)) return null;
        return .{ .kind = .fp_wide, .signed = false, .bits = 32, .a = src, .high = s.mask[0] % 4 == 2 };
    }

    fn fpNarrow(self: Matcher, v: ids.ValueId) ?Match {
        if (!self.isVec(v, 4, types.TypePool.f32_id)) return null;
        const s = self.shuffleOf(v) orelse return null;
        if (!std.mem.eql(u32, s.mask, &.{ 0, 1, 2, 3 })) return null;
        var src: [2]ids.ValueId = undefined;
        for (s.ops, &src) |h, *x| {
            const d = self.def(h) orelse return null;
            if (d.op != .fptrunc or d.n != 1 or d.ops[0] != .value or !self.isVec(d.ops[0].value, 2, types.TypePool.f64_id)) return null;
            x.* = d.ops[0].value;
        }
        return .{ .kind = .fp_narrow, .signed = false, .bits = 64, .a = src[0], .b = src[1], .halves = s.ops };
    }

    /// One factor of a `mulhi`: a 64-bit value extended to 128 bits, or a constant.
    fn factor(self: Matcher, op: module_mod.Operand, sign: bool) ?union(enum) { reg: ids.ValueId, int: u64 } {
        if (addr_fold.intConstOf(self.func, op)) |c| {
            const fits = if (sign) c == @as(i64, @truncate(c)) else c >= 0 and c <= std.math.maxInt(u64);
            return if (fits) .{ .int = @truncate(@as(u128, @bitCast(c))) } else null;
        }
        const d = self.def(op.value) orelse return null;
        if (d.op != (if (sign) opcodes.Opcode.sext else .zext) or d.n != 1 or d.ops[0] != .value) return null;
        const from = self.pool.get(self.func.values.items[d.ops[0].value.toIndex().?].ty) orelse return null;
        return if (from == .i64) .{ .reg = d.ops[0].value } else null;
    }

    fn mulHigh(self: Matcher, v: ids.ValueId) ?Match {
        if ((self.pool.get(self.func.values.items[v.toIndex().?].ty) orelse return null) != .i64) return null;
        const t = self.def(v) orelse return null;
        if (t.op != .trunc or t.n != 1 or t.ops[0] != .value) return null;
        const h = self.def(t.ops[0].value) orelse return null;
        if ((h.op != .lshr and h.op != .ashr) or h.n != 2 or h.ops[0] != .value or addr_fold.intConstOf(self.func, h.ops[1]) != 64) return null;
        const p = self.def(h.ops[0].value) orelse return null;
        if (p.op != .mul or p.n != 2) return null;
        for ([_]bool{ false, true }) |sign| {
            const x = self.factor(p.ops[0], sign) orelse continue;
            const y = self.factor(p.ops[1], sign) orelse continue;
            var out: Match = .{ .kind = .mulhi, .signed = sign, .bits = 64, .a = .invalid };
            switch (x) {
                .reg => |a| {
                    out.a = a;
                    switch (y) {
                        .reg => |b| out.b = b,
                        .int => |c| out.b_const = c,
                    }
                },
                .int => |c| {
                    if (y != .reg) return null;
                    out.a = y.reg;
                    out.b_const = c;
                },
            }
            return out;
        }
        return null;
    }

    fn maskedShift(self: Matcher, v: ids.ValueId, d: Def) ?Match {
        const bits: u16 = switch (self.pool.get(self.func.values.items[v.toIndex().?].ty) orelse return null) {
            .i8 => 8,
            .i16 => 16,
            .i32 => 32,
            .i64, .isize => 64,
            else => return null,
        };
        if (d.n != 2) return null;
        const m = addr_fold.maskedAmount(self.func, d.ops[1], bits) orelse return null;
        // Machine shifts take the amount modulo 32 or 64.
        const a = if (bits >= 32) m.y orelse m.amount else m.amount;
        return .{ .kind = .masked_shift, .signed = d.op == .ashr, .bits = bits, .a = a, .b = if (d.ops[0] == .value) d.ops[0].value else .invalid };
    }

    fn is64(self: Matcher, v: ids.ValueId) bool {
        const d = self.pool.get(self.func.values.items[v.toIndex() orelse return false].ty) orelse return false;
        return d == .i64 or d == .isize;
    }

    fn blockOf(self: Matcher, v: ids.ValueId) ?ids.BlockId {
        const d = self.func.values.items[v.toIndex() orelse return null].def;
        if (d != .inst_result) return null;
        return self.func.insts.items[d.inst_result.inst.toIndex() orelse return null].block;
    }

    /// Whether `o` is 0 or 1 in every execution. A block parameter is when everything passed to it is.
    fn isBit(self: Matcher, o: module_mod.Operand, depth: u8) bool {
        if (addr_fold.intConstOf(self.func, o)) |c| return c == 0 or c == 1;
        if (o != .value or depth == 0) return false;
        const vi = o.value.toIndex() orelse return false;
        switch (self.func.values.items[vi].def) {
            .inst_result => {
                const d = self.def(o.value) orelse return false;
                return switch (d.op) {
                    .booltoint => true,
                    .bit_or, .bit_xor => self.isBit(d.ops[0], depth - 1) and self.isBit(d.ops[1], depth - 1),
                    .bit_and => self.isBit(d.ops[0], depth - 1) or self.isBit(d.ops[1], depth - 1),
                    else => false,
                };
            },
            .block_param => |bp| {
                if (self.bit_param) |p| if (ids.ValueId.eql(p, o.value)) return true;
                if (self.bit_param != null) return false;
                var inner = self;
                inner.bit_param = o.value;
                var found = false;
                for (self.func.block_order.items) |bid| {
                    const blk = &self.func.blocks.items[bid.toIndex().?];
                    if (!blk.alive or blk.insts.items.len == 0) continue;
                    const none: module_mod.Edge = .{ .target = .invalid, .args = .empty };
                    const edges: [2]module_mod.Edge = switch (self.func.instExtra(blk.insts.items[blk.insts.items.len - 1]) orelse continue) {
                        .jump => |e| .{ e, none },
                        .branch => |br| .{ br.then_edge, br.else_edge },
                        .switch_data => return false,
                        else => continue,
                    };
                    for (edges) |e| if (ids.BlockId.eql(e.target, bp.block)) {
                        const args = e.args.slice(module_mod.Operand, self.func.edge_arg_pool.items);
                        if (bp.index >= args.len or !inner.isBit(args[bp.index], depth - 1)) return false;
                        found = true;
                    };
                }
                return found;
            },
            else => return false,
        }
    }

    /// `x <u y` behind a `booltoint` that nobody else reads the comparison of.
    fn below(self: Matcher, v: ids.ValueId, uses: []const u32) ?[2]module_mod.Operand {
        const z = self.def(v) orelse return null;
        if (z.op != .booltoint or z.n != 1 or z.ops[0] != .value or uses[z.ops[0].value.toIndex().?] != 1) return null;
        const c = self.def(z.ops[0].value) orelse return null;
        return switch (c.op) {
            .icmp_ult => c.ops,
            .icmp_ugt => .{ c.ops[1], c.ops[0] },
            else => null,
        };
    }

    const Sum = struct { v: ids.ValueId, d: Def };
    /// The 64-bit `op` that defines `o`.
    fn sumOf(self: Matcher, o: module_mod.Operand, op: opcodes.Opcode) ?Sum {
        if (o != .value or !self.is64(o.value)) return null;
        const d = self.def(o.value) orelse return null;
        return if (d.op == op and d.n == 2) .{ .v = o.value, .d = d } else null;
    }

    /// The `sub x, y` in front of `at`, at most a few instructions away.
    fn subBefore(self: Matcher, at: ids.ValueId, x: module_mod.Operand, y: module_mod.Operand) ?Sum {
        const bid = self.blockOf(at) orelse return null;
        const insts = self.func.blocks.items[bid.toIndex().?].insts.items;
        const from = self.func.values.items[at.toIndex().?].def.inst_result.inst;
        const pos = std.mem.indexOfScalar(ids.InstId, insts, from) orelse return null;
        var k = pos;
        while (k > 0 and pos - k < 16) {
            k -= 1;
            const r = self.func.instResults(insts[k]) orelse continue;
            if (r.len != 1) continue;
            const s = self.sumOf(.{ .value = r[0] }, .sub) orelse continue;
            if (sameOperand(s.d.ops[0], x) and sameOperand(s.d.ops[1], y)) return s;
        }
        return null;
    }

    fn carryMatch(sub: bool, a: module_mod.Operand, b: module_mod.Operand, in: ids.ValueId, out: ids.ValueId) ?Match {
        var x = a;
        var y = b;
        if (!sub and x != .value) std.mem.swap(module_mod.Operand, &x, &y);
        if (x != .value) return null;
        var m: Match = .{ .kind = .carry, .signed = false, .bits = 64, .a = x.value, .acc = in, .sub = sub, .out = out };
        switch (y) {
            .value => |v| m.b = v,
            .literal => |lit| {
                if (lit != .int) return null;
                m.b_const = @truncate(@as(u128, @bitCast(lit.int)));
            },
        }
        return m;
    }

    const Carry = struct { root: ids.ValueId, m: Match };

    /// The addition or subtraction that `out`, an `or` or a `booltoint`, is the carry of.
    fn carryOut(self: Matcher, out: ids.ValueId, uses: []const u32) ?Carry {
        const d = self.def(out) orelse return null;
        if (!self.is64(out)) return null;
        const home = self.blockOf(out) orelse return null;
        const zero: module_mod.Operand = .{ .literal = .{ .int = 0 } };
        if (d.op == .booltoint) {
            const c = self.below(out, uses) orelse return null;
            if (self.sumOf(c[0], .add)) |s| {
                const here = ids.BlockId.eql(self.blockOf(s.v).?, home);
                for (0..2) |i| if (here and sameOperand(c[1], s.d.ops[i])) {
                    // `x + c`, where `c` is a carry itself: it goes in as one.
                    for (0..2) |j| if (s.d.ops[j] == .value and self.isCarry(s.d.ops[j].value, home))
                        return .{ .root = s.v, .m = carryMatch(false, s.d.ops[1 - j], zero, s.d.ops[j].value, out) orelse return null };
                    return .{ .root = s.v, .m = carryMatch(false, s.d.ops[0], s.d.ops[1], .invalid, out) orelse return null };
                };
            }
            for ([_]module_mod.Operand{ c[0], c[1] }) |o| if (o == .value and !self.is64(o.value)) return null;
            const s = self.subBefore(out, c[0], c[1]) orelse return null;
            if (c[1] == .value and self.isCarry(c[1].value, home)) return .{ .root = s.v, .m = carryMatch(true, c[0], zero, c[1].value, out) orelse return null };
            return .{ .root = s.v, .m = carryMatch(true, c[0], c[1], .invalid, out) orelse return null };
        }
        if ((d.op != .bit_or and d.op != .bit_xor and d.op != .add) or d.n != 2 or d.ops[0] != .value or d.ops[1] != .value) return null;
        for (d.ops[0..2]) |o| if (uses[o.value.toIndex().?] != 1) return null;
        for (0..2) |i| {
            const first = self.below(d.ops[i].value, uses) orelse return null;
            const last = self.below(d.ops[1 - i].value, uses) orelse return null;
            // a + b + c: `first` is `s <u a|b`, `last` is `r <u c` or `r <u s`, `r = s + c`.
            if (self.sumOf(last[0], .add)) |r| for (0..2) |k| {
                const s = self.sumOf(r.d.ops[k], .add) orelse continue;
                const c = r.d.ops[1 - k];
                if (c != .value or !(sameOperand(last[1], c) or sameOperand(last[1], r.d.ops[k]))) continue;
                if (!sameOperand(first[0], r.d.ops[k]) or !(sameOperand(first[1], s.d.ops[0]) or sameOperand(first[1], s.d.ops[1]))) continue;
                if (uses[s.v.toIndex().?] != 2 + @as(u32, @intFromBool(!sameOperand(last[1], c))) or !self.isBit(c, 4)) continue;
                if (!ids.BlockId.eql(self.blockOf(r.v).?, home) or !ids.BlockId.eql(self.blockOf(s.v).?, home)) continue;
                return .{ .root = r.v, .m = carryMatch(false, s.d.ops[0], s.d.ops[1], c.value, out) orelse continue };
            };
            // a - b - c: `first` is `a <u b`, `last` is `s <u c` with `s = a - b`.
            const s = self.sumOf(last[0], .sub) orelse continue;
            if (!sameOperand(first[0], s.d.ops[0]) or !sameOperand(first[1], s.d.ops[1])) continue;
            if (last[1] != .value or uses[s.v.toIndex().?] != 2 or !self.isBit(last[1], 4)) continue;
            const r = self.subBefore(out, last[0], last[1]) orelse continue;
            if (!ids.BlockId.eql(self.blockOf(s.v).?, home)) continue;
            return .{ .root = r.v, .m = carryMatch(true, s.d.ops[0], s.d.ops[1], last[1].value, out) orelse continue };
        }
        return null;
    }

    /// Whether `v` looks like the carry out of an operation of block `home`.
    fn isCarry(self: Matcher, v: ids.ValueId, home: ids.BlockId) bool {
        const b = self.blockOf(v) orelse return false;
        const d = self.def(v) orelse return false;
        if (!ids.BlockId.eql(b, home) or (d.op != .booltoint and d.op != .bit_or and d.op != .bit_xor) or !self.isBit(.{ .value = v }, 4)) return false;
        return d.op != .booltoint or d.ops[0] == .value and if (self.def(d.ops[0].value)) |c| c.op == .icmp_ult or c.op == .icmp_ugt else false;
    }

    /// The last addition of a chain, whose own carry nobody reads: `(a + b) + c`, `(a - b) - c`, `a + c`.
    fn carryLast(self: Matcher, v: ids.ValueId, d: Def, uses: []const u32) ?Match {
        if (!self.is64(v) or d.n != 2) return null;
        const home = self.blockOf(v) orelse return null;
        const sub = d.op == .sub;
        for (0..2) |i| {
            if (sub and i == 0) continue;
            const c = d.ops[i];
            if (c != .value or uses[c.value.toIndex().?] != 1 or !self.isCarry(c.value, home)) continue;
            const into = self.carryOut(c.value, uses) orelse continue;
            if (into.m.sub != sub) continue;
            if (self.sumOf(d.ops[1 - i], d.op)) |s| if (uses[s.v.toIndex().?] == 1 and ids.BlockId.eql(self.blockOf(s.v).?, home) and !ids.ValueId.eql(s.v, into.root))
                return carryMatch(sub, s.d.ops[0], s.d.ops[1], c.value, .invalid);
            return carryMatch(sub, d.ops[1 - i], .{ .literal = .{ .int = 0 } }, c.value, .invalid);
        }
        return null;
    }

    fn root(self: Matcher, v: ids.ValueId, isa: Isa) ?Match {
        if (self.def(v)) |d| switch (d.op) {
            .trunc => return self.mulHigh(v),
            .shl, .lshr, .ashr => return self.maskedShift(v, d),
            else => {},
        };
        if (self.fpWide(v) orelse self.fpNarrow(v)) |m| return m;
        switch (isa) {
            .x86_64 => return self.asMaddwd(self.mulpair(v) orelse self.pair(v) orelse return null),
            .aarch64 => |a| {
                if (self.pair(v) orelse self.mulpair(v)) |m| return m;
                if (a.dotprod) if (self.dot8(v)) |m| return m;
                const t = self.binary(v, .add) orelse return null;
                for (0..2) |i| if (self.pair(t[1 - i])) |p| {
                    var m = p;
                    m.acc = t[i];
                    return m;
                };
                return null;
            },
        }
    }
};

fn sameOperand(a: module_mod.Operand, b: module_mod.Operand) bool {
    return switch (a) {
        .value => |v| b == .value and ids.ValueId.eql(v, b.value),
        .literal => |l| l == .int and b == .literal and b.literal == .int and l.int == b.literal.int,
    };
}

/// True for the pure operations a match is made of.
fn removable(op: opcodes.Opcode) bool {
    return switch (op) {
        .add, .mul, .shl, .ashr, .lshr, .bit_and, .bitcast, .splat, .const_op, .shuffle, .fptrunc, .zext, .sext, .sub, .booltoint, .icmp_ult, .icmp_ugt, .bit_or, .bit_xor => true,
        else => false,
    };
}

pub fn compute(allocator: std.mem.Allocator, func: *const module_mod.Function, pool: *const types.TypePool, isa: Isa) error{OutOfMemory}!Folds {
    var folds: Folds = .{};
    errdefer folds.deinit(allocator);
    const m: Matcher = .{ .func = func, .pool = pool };

    var uses: []u32 = &.{};
    defer allocator.free(uses);
    // Values whose last reader may be gone.
    var work: std.ArrayList(ids.ValueId) = .empty;
    defer work.deinit(allocator);

    // Carries start at a `booltoint`: without one there is nothing to look for.
    const has_bits = for (func.insts.items) |inst| {
        if (inst.alive and opcodes.fromId(inst.opcode) == .booltoint) break true;
    } else false;

    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        // Users first, so that the outermost sum becomes the root.
        var k = blk.insts.items.len;
        while (k > 0) {
            k -= 1;
            const iid = blk.insts.items[k];
            const ii: u32 = @intCast(iid.toIndex().?);
            const inst = func.insts.items[ii];
            if (!inst.alive or folds.skip.contains(ii) or folds.roots.contains(ii)) continue;
            const op = opcodes.fromId(inst.opcode) orelse continue;
            switch (op) {
                .add, .fpext, .shuffle, .trunc, .shl, .lshr, .ashr, .booltoint => {},
                .bit_or, .bit_xor, .sub => if (!has_bits) continue,
                else => continue,
            }
            const res = (func.instResults(iid) orelse continue)[0];
            if (op == .booltoint or op == .bit_or or op == .bit_xor or op == .sub or op == .add) carry: {
                if (!has_bits or !m.is64(res)) break :carry;
                if (uses.len == 0) uses = try addr_fold.countUses(allocator, func);
                const d = m.def(res) orelse break :carry;
                var at = ii;
                const cm = if (op != .sub and uses[res.toIndex().?] > 0) m.carryOut(res, uses) else null;
                const match = if (cm) |c| blk2: {
                    at = @intCast(func.values.items[c.root.toIndex().?].def.inst_result.inst.toIndex().?);
                    if (folds.roots.contains(at) or folds.skip.contains(at)) break :carry;
                    var cm2 = c.m;
                    cm2.once = uses[res.toIndex().?] == 1;
                    break :blk2 cm2;
                } else if (op == .add or op == .sub) (m.carryLast(res, d, uses) orelse break :carry) else break :carry;
                try folds.roots.put(allocator, at, match);
                for ([_]ids.ValueId{ match.a, match.b, match.acc }) |v| if (v.isValid()) {
                    uses[v.toIndex().?] += 1;
                };
                if (at != ii) {
                    try folds.skip.put(allocator, ii, {});
                    try release(allocator, func, iid, uses, &work);
                }
                try release(allocator, func, @fromBackingInt(at), uses, &work);
                try drop(allocator, func, &folds, uses, &work);
                continue;
            }
            switch (op) {
                .booltoint, .bit_or, .bit_xor, .sub => continue,
                else => {},
            }
            const match = m.root(res, isa) orelse continue;
            if (uses.len == 0) uses = try addr_fold.countUses(allocator, func);
            if (match.kind == .mulhi) {
                // A product with another reader is computed in full anyway, and that gives the high half.
                const h = m.def(m.def(res).?.ops[0].value).?;
                if (uses[h.ops[0].value.toIndex().?] > 1) continue;
            }
            try folds.roots.put(allocator, ii, match);
            for ([_]ids.ValueId{ match.a, match.b, match.acc }) |v| if (v.isValid()) {
                uses[v.toIndex().?] += 1;
            };
            try release(allocator, func, iid, uses, &work);
            try drop(allocator, func, &folds, uses, &work);
        }
    }
    return folds;
}

/// Skips what nobody reads any more.
fn drop(allocator: std.mem.Allocator, func: *const module_mod.Function, folds: *Folds, uses: []u32, work: *std.ArrayList(ids.ValueId)) error{OutOfMemory}!void {
    while (work.pop()) |v| {
        const vi = v.toIndex().?;
        if (uses[vi] != 0) continue;
        const d = func.values.items[vi].def;
        if (d != .inst_result) continue;
        const di: u32 = @intCast(d.inst_result.inst.toIndex().?);
        if (folds.roots.contains(di) or !removable(opcodes.fromId(func.insts.items[di].opcode).?)) continue;
        const gop = try folds.skip.getOrPut(allocator, di);
        if (!gop.found_existing) try release(allocator, func, d.inst_result.inst, uses, work);
    }
}

/// Drops the operand uses of `iid`.
fn release(allocator: std.mem.Allocator, func: *const module_mod.Function, iid: ids.InstId, uses: []u32, work: *std.ArrayList(ids.ValueId)) error{OutOfMemory}!void {
    var buf: [4]module_mod.Operand = undefined;
    for (addr_fold.instOps(func, iid, &buf).?) |o| if (o == .value) {
        const vi = o.value.toIndex().?;
        uses[vi] -= 1;
        if (uses[vi] == 0) try work.append(allocator, o.value);
    };
}

test "compute finds pairwise sums and keeps operands that are still read" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const diag = @import("../core/diag.zig");
    const head =
        \\hir 0.1
        \\module @pf
        \\requires [simd]
        \\func @f(%a: ptr, %b: ptr, %o: ptr) -> void {
        \\entry:
        \\    %x = load.vec<8, i16> %a [align(2)]
        \\    %y = load.vec<8, i16> %b [align(2)]
        \\    %c = const.i32 16
        \\    %s = splat.vec<4, i32> %c
        \\    %xv = bitcast.vec<4, i32> %x
        \\    %yv = bitcast.vec<4, i32> %y
        \\    %xl = shl %xv, %s
        \\    %yl = shl %yv, %s
        \\    %xe = ashr %xl, %s
        \\    %ye = ashr %yl, %s
        \\    %xo = ashr %xv, %s
        \\    %yo = ashr %yv, %s
        \\
    ;
    const Case = struct { body: []const u8, arm: ?Kind, x86: ?Kind, skipped_arm: u32 };
    for ([_]Case{
        // Two shl/ashr chains, the products, the bitcasts, the splat and its constant.
        .{ .body = "    %p = mul %xe, %ye\n    %q = mul %yo, %xo\n    %r = add %q, %p\n", .arm = .mulpair, .x86 = .mulpair, .skipped_arm = 12 },
        .{ .body = "    %r = add %xo, %xe\n", .arm = .pair, .x86 = .mulpair, .skipped_arm = 4 },
        // Halves of different values, and mixed signedness, are ordinary additions.
        .{ .body = "    %r = add %xo, %ye\n", .arm = null, .x86 = null, .skipped_arm = 0 },
        .{ .body = "    %u = lshr %xv, %s\n    %r = add %u, %xe\n", .arm = null, .x86 = null, .skipped_arm = 0 },
        // `%xo` is read again: only the even half goes.
        .{ .body = "    %t = add %xo, %xe\n    %r = xor %t, %xo\n", .arm = .pair, .x86 = .mulpair, .skipped_arm = 2 },
    }) |case| {
        var ctx = context.Context.init(std.testing.allocator, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
        defer diags.deinit();
        const src = try std.mem.concat(std.testing.allocator, u8, &.{ head, case.body, "    store %o, %r [align(4)]\n    ret\n}\n" });
        defer std.testing.allocator.free(src);
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        const func = &mod.functions.items[0];
        for ([_]Isa{ .{ .aarch64 = .{ .dotprod = false } }, .x86_64 }, [_]?Kind{ case.arm, case.x86 }) |isa, want| {
            var folds = try compute(std.testing.allocator, func, &mod.types, isa);
            defer folds.deinit(std.testing.allocator);
            try std.testing.expectEqual(@as(u32, if (want == null) 0 else 1), folds.roots.count());
            var it = folds.roots.valueIterator();
            if (want) |k| try std.testing.expectEqual(k, it.next().?.kind);
            if (isa == .aarch64) try std.testing.expectEqual(case.skipped_arm, folds.skip.count());
        }
    }
}

test "P6.R5 FP conversions in halves: matched forms, absorbed instructions, NaN canonicalization of the joined halves" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const fp_canon = @import("fp_canon.zig");
    const Case = struct { body: []const u8, kind: ?Kind, high: bool = false, skipped: u32 = 0, canon: bool = false };
    for ([_]Case{
        .{ .body = "    %s = shuffle %x, %x, [2, 3]\n    %r = fpext.vec<2, f64> %s\n", .kind = .fp_wide, .high = true, .skipped = 1, .canon = true },
        .{ .body = "    %s = shuffle %x, %y, [4, 5]\n    %r = fpext.vec<2, f64> %s\n", .kind = .fp_wide, .skipped = 1, .canon = true },
        // Not two neighbouring lanes of one half.
        .{ .body = "    %s = shuffle %x, %y, [1, 2]\n    %r = fpext.vec<2, f64> %s\n", .kind = null },
        .{ .body = "    %s = fptrunc.vec<2, f32> %u\n    %t = fptrunc.vec<2, f32> %v\n    %r = shuffle %s, %t, [0, 1, 2, 3]\n", .kind = .fp_narrow, .skipped = 2, .canon = true },
        .{ .body = "    %s = fptrunc.vec<2, f32> %u\n    %t = fptrunc.vec<2, f32> %v\n    %r = shuffle %s, %t, [2, 3, 0, 1]\n", .kind = null },
        // Only used as a number: nothing to canonicalize.
        .{ .body = "    %s = fptrunc.vec<2, f32> %u\n    %t = fptrunc.vec<2, f32> %v\n    %j = shuffle %s, %t, [0, 1, 2, 3]\n    %r = fadd %j, %x\n", .kind = .fp_narrow, .skipped = 2 },
    }) |case| {
        var ctx = context.Context.init(std.testing.allocator, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
        defer diags.deinit();
        const src = try std.mem.concat(std.testing.allocator, u8, &.{
            \\hir 0.1
            \\module @t
            \\requires [simd]
            \\func @f(%a: ptr, %b: ptr, %o: ptr) -> void {
            \\entry:
            \\    %x = load.vec<4, f32> %a [align(4)]
            \\    %y = load.vec<4, f32> %b [align(4)]
            \\    %u = load.vec<2, f64> %a [align(8)]
            \\    %v = load.vec<2, f64> %b [align(8)]
            \\
            ,
            case.body,
            "    store %o, %r [align(4)]\n    ret\n}\n",
        });
        defer std.testing.allocator.free(src);
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        const func = &mod.functions.items[0];
        const nan_plan = try fp_canon.plan(std.testing.allocator, &mod, func);
        defer std.testing.allocator.free(nan_plan);
        for ([_]Isa{ .{ .aarch64 = .{ .dotprod = false } }, .x86_64 }) |isa| {
            var folds = try compute(std.testing.allocator, func, &mod.types, isa);
            defer folds.deinit(std.testing.allocator);
            try std.testing.expectEqual(@as(u32, if (case.kind == null) 0 else 1), folds.roots.count());
            var it = folds.roots.iterator();
            const e = it.next() orelse continue;
            try std.testing.expectEqual(case.kind.?, e.value_ptr.kind);
            try std.testing.expectEqual(case.high, e.value_ptr.high);
            try std.testing.expectEqual(case.skipped, folds.skip.count());
            const result = func.instResults(@fromBackingInt(e.key_ptr.*)).?[0];
            try std.testing.expectEqual(case.canon, folds.needsCanon(e.value_ptr.*, nan_plan, result));
        }
    }
}

test "compute drops the check of shift amounts masked below the width only" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const diag = @import("../core/diag.zig");
    const Case = struct { ty: []const u8, op: []const u8, mask: u32, match: bool, skipped: u32 = 0 };
    for ([_]Case{
        .{ .ty = "i64", .op = "shl", .mask = 63, .match = true, .skipped = 1 },
        .{ .ty = "i32", .op = "ashr", .mask = 31, .match = true, .skipped = 1 },
        .{ .ty = "i32", .op = "lshr", .mask = 15, .match = true },
        .{ .ty = "i8", .op = "lshr", .mask = 7, .match = true }, // the machine shift takes it modulo 32
        .{ .ty = "i64", .op = "shl", .mask = 127, .match = false },
        .{ .ty = "i32", .op = "shl", .mask = 63, .match = false },
        .{ .ty = "i8", .op = "shl", .mask = 31, .match = false },
    }) |case| {
        var buf: [512]u8 = undefined;
        const src = try std.fmt.bufPrint(&buf, "hir 0.1\nmodule @ms\nfunc @f(%x: {s}, %n: {s}) -> {s} {{\nentry:\n    %m = and %n, {d}\n    %r = {s} %x, %m\n    ret %r\n}}\n", .{ case.ty, case.ty, case.ty, case.mask, case.op });
        const a = std.testing.allocator;
        var ctx = context.Context.init(std.testing.allocator, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(a, 8);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        for ([_]Isa{ .{ .aarch64 = .{ .dotprod = false } }, .x86_64 }) |isa| {
            var folds = try compute(a, &mod.functions.items[0], &mod.types, isa);
            defer folds.deinit(a);
            try std.testing.expectEqual(case.match, folds.roots.count() == 1);
            try std.testing.expectEqual(case.skipped, folds.skip.count());
        }
    }
}
