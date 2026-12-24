//! P6.R5 target-independent recognition of widening pairwise sums for the native selectors.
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
//! Instructions that only feed a match are not selected. Without a match the plain operations are.
const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const opcodes = @import("../hir/opcodes.zig");
const addr_fold = @import("addr_fold.zig");

const Func = module_mod.Function;

pub const Kind = enum { pair, mulpair, dot8 };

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

    fn root(self: Matcher, v: ids.ValueId, isa: Isa) ?Match {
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
        .add, .mul, .shl, .ashr, .lshr, .bit_and, .bitcast, .splat, .const_op => true,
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
            if (!inst.alive or opcodes.fromId(inst.opcode) != .add or folds.skip.contains(ii)) continue;
            const res = (func.instResults(iid) orelse continue)[0];
            const match = m.root(res, isa) orelse continue;
            if (uses.len == 0) uses = try addr_fold.countUses(allocator, func);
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
