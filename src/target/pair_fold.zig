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
//! Instructions that only feed a match are not selected. Without a match the plain operations are.
const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const opcodes = @import("../hir/opcodes.zig");
const addr_fold = @import("addr_fold.zig");

const Func = module_mod.Function;

pub const Kind = enum { pair, mulpair, dot8, fp_wide, fp_narrow, mulhi, masked_shift };

pub const Match = struct {
    kind: Kind,
    signed: bool,
    /// Bits of one source element (`M`); the result lanes have `2M` (`dot8`: `4M`).
    bits: u16,
    a: ids.ValueId,
    /// Second factor; invalid for `pair`.
    b: ids.ValueId = .invalid,
    /// Value added to the sum; invalid when there is none.
    acc: ids.ValueId = .invalid,
    /// `fp_wide`: the upper two lanes.
    high: bool = false,
    /// `mulhi`: the second factor when it is a constant without a 64-bit register; `b` is invalid.
    b_const: u64 = 0,
    /// `fp_narrow`: the two converted halves, which have no register of their own.
    halves: [2]ids.ValueId = .{ .invalid, .invalid },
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

/// True for the pure operations a match is made of.
fn removable(op: opcodes.Opcode) bool {
    return switch (op) {
        .add, .mul, .shl, .ashr, .lshr, .bit_and, .bitcast, .splat, .const_op, .shuffle, .fptrunc, .zext, .sext => true,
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
            if (!inst.alive or folds.skip.contains(ii)) continue;
            switch (opcodes.fromId(inst.opcode) orelse continue) {
                .add, .fpext, .shuffle, .trunc, .shl, .lshr, .ashr => {},
                else => continue,
            }
            const res = (func.instResults(iid) orelse continue)[0];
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
            while (work.pop()) |v| {
                const vi = v.toIndex().?;
                if (uses[vi] != 0) continue;
                const d = func.values.items[vi].def;
                if (d != .inst_result) continue;
                const di: u32 = @intCast(d.inst_result.inst.toIndex().?);
                if (folds.roots.contains(di) or !removable(opcodes.fromId(func.insts.items[di].opcode).?)) continue;
                const gop = try folds.skip.getOrPut(allocator, di);
                if (!gop.found_existing) try release(allocator, func, d.inst_result.inst, uses, &work);
            }
        }
    }
    return folds;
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
