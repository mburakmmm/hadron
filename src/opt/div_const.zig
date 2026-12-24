//! M05P/P6.R10: division by a constant without a divide instruction.
//!
//! `x / d` for a constant `d` becomes a multiplication by `ceil(2^s / d)` and a shift by `s`.
//! With `e = M * d - 2^s` (`0 < e < d`), `floor(x * M / 2^s) = floor(x / d)` for every `x <= max`
//! exactly when `max * e < 2^s`; the smallest such `s` gives the shortest multiplier. The bound
//! `max` comes from the known range of `x`, so a value that is known to be small needs only one
//! 64-bit multiplication, and a value known to be non-negative needs no sign correction. The upper
//! half of a 64 x 64-bit product is written as `trunc.i64 (lshr.i128 (mul.i128 (ext a), (ext M)), 64)`,
//! which `target/pair_fold.zig` recognizes. Powers of two become shifts and masks. A remainder is
//! `x - q * d`; GVN then shares `q` with a division by the same constant.
//!
//! Every result is exact for every input. Divisions that can trap (`d == 0`, and `d == -1` for a
//! signed operand, HIR §5.1) stay as they are.
const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const addr_fold = @import("../target/addr_fold.zig");
const analysis_mod = @import("analysis_manager.zig");
const budget_mod = @import("budget.zig");
const known_bits = @import("known_bits.zig");

const Op = opcodes.Opcode;
const V = ids.ValueId;
const Ty = ids.TypeId;
const TP = types.TypePool;
const Operand = module_mod.Operand;

pub const pass_id = "DIV-CONST";
pub const Error = module_mod.ModuleError || error{InvalidFunction};

pub const Config = struct {
    /// Size-first levels keep the divide instruction, which is shorter than its replacement; only
    /// unsigned powers of two are rewritten.
    minimal_size: bool = false,
};

/// `floor(x * m / 2^s)` with `m < 2^65`.
pub const Magic = struct { m: u128, s: u8 };

/// The shortest multiplier that divides every `x <= max` by `d`; `d` is not a power of two and
/// `d <= max < 2^64`.
pub fn magic(d: u64, max: u64) Magic {
    std.debug.assert(!std.math.isPowerOfTwo(d) and d != 0 and d <= max);
    // 2^s mod d and 2^s div d, for increasing s. The loop ends: max * e < 2^64 * d <= 2^s at the latest.
    var s: u8 = std.math.log2_int(u64, d);
    var q: u128 = 0;
    var r: u128 = @as(u128, 1) << @intCast(s);
    while (@as(u256, d - r) * max >= @as(u256, 1) << s) {
        s += 1;
        q *= 2;
        r *= 2;
        if (r >= d) {
            r -= d;
            q += 1;
        }
    }
    return .{ .m = q + 1, .s = s };
}

const Rewriter = struct {
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func: *module_mod.Function,
    block: ids.BlockId,
    span: @import("../core/diag.zig").SourceSpan = .{},

    fn emit(r: *Rewriter, op: Op, ops: []const Operand, ty: Ty) Error!V {
        const id = try r.func.appendRichInst(r.mod.ctx.allocator, r.block, opcodes.info(op).id, if (opcodes.info(op).has_type_param) ty else TP.void_id, ops, &.{ty}, &.{}, .none, r.span, false, &r.mod.types, r.mod.ctx.limits);
        return r.func.instResults(id).?[0];
    }
    fn bin(r: *Rewriter, op: Op, a: V, b: V, ty: Ty) Error!V {
        return r.emit(op, &.{ .{ .value = a }, .{ .value = b } }, ty);
    }
    fn imm(r: *Rewriter, op: Op, a: V, c: i128, ty: Ty) Error!V {
        return r.emit(op, &.{ .{ .value = a }, .{ .literal = .{ .int = c } } }, ty);
    }
    fn un(r: *Rewriter, op: Op, a: V, ty: Ty) Error!V {
        return r.emit(op, &.{.{ .value = a }}, ty);
    }
    fn int(r: *Rewriter, c: i128, ty: Ty) Error!V {
        return r.emit(.const_op, &.{.{ .literal = .{ .int = c } }}, ty);
    }
    fn shr(r: *Rewriter, op: Op, a: V, n: u8, ty: Ty) Error!V {
        return if (n == 0) a else r.imm(op, a, n, ty);
    }
    /// Upper half of the product of two `i64` values.
    fn mulHigh(r: *Rewriter, a: V, m: u64, sign: bool) Error!V {
        const ext: Op = if (sign) .sext else .zext;
        const c = try r.int(@as(i64, @bitCast(m)), TP.i64_id);
        const p = try r.bin(.mul, try r.un(ext, a, TP.i128_id), try r.un(ext, c, TP.i128_id), TP.i128_id);
        return r.un(.trunc, try r.imm(.lshr, p, 64, TP.i128_id), TP.i64_id);
    }

    /// Quotient of the `i64` value `x <= max` by `d`, not a power of two.
    fn unsigned(r: *Rewriter, x: V, d: u64, max: u64) Error!V {
        if (d > max) return r.int(0, TP.i64_id);
        const g = magic(d, max);
        if (@as(u256, g.m) * max < @as(u256, 1) << 64) {
            const p = try r.bin(.mul, x, try r.int(@as(i64, @bitCast(@as(u64, @intCast(g.m)))), TP.i64_id), TP.i64_id);
            return r.shr(.lshr, p, g.s, TP.i64_id);
        }
        if (g.s <= 64) return r.mulHigh(x, @intCast(g.m << @intCast(64 - g.s)), false);
        if (g.m < 1 << 64) return r.shr(.lshr, try r.mulHigh(x, @intCast(g.m), false), g.s - 64, TP.i64_id);
        const tz = @ctz(d);
        if (tz > 0) return r.unsigned(try r.imm(.lshr, x, tz, TP.i64_id), d >> @intCast(tz), max >> @intCast(tz));
        // floor((x * (m - 2^64) / 2^64 + x) / 2^(s - 64)) without the carry of the sum.
        const t = try r.mulHigh(x, @truncate(g.m), false);
        const half = try r.imm(.lshr, try r.bin(.sub, x, t, TP.i64_id), 1, TP.i64_id);
        return r.shr(.lshr, try r.bin(.add, half, t, TP.i64_id), g.s - 65, TP.i64_id);
    }

    /// Quotient, truncated toward zero, of the `i64` value `x` with `|x| <= max` by `+-d`.
    fn signed(r: *Rewriter, x: V, d: u64, negative: bool, max: u64) Error!V {
        if (d > max) return r.int(0, TP.i64_id);
        const g = magic(d, max);
        var p: V = undefined;
        if (@as(u256, g.m) * max < @as(u256, 1) << 63) {
            p = try r.bin(.mul, x, try r.int(@as(i64, @intCast(g.m)), TP.i64_id), TP.i64_id);
            p = try r.shr(.ashr, p, g.s, TP.i64_id);
        } else {
            const m: u64 = @intCast(if (g.s < 64) g.m << @intCast(64 - g.s) else g.m);
            p = try r.mulHigh(x, m, true);
            if (m >> 63 != 0) p = try r.bin(.add, p, x, TP.i64_id); // the multiplier was read as m - 2^64
            p = try r.shr(.ashr, p, @max(g.s, 64) - 64, TP.i64_id);
        }
        // `p` is the floor; it is one below the truncated quotient for x < 0.
        const sign = try r.imm(.ashr, x, 63, TP.i64_id);
        return if (negative) r.bin(.sub, sign, p, TP.i64_id) else r.bin(.sub, p, sign, TP.i64_id);
    }

    fn widen(r: *Rewriter, x: V, ty: Ty, sign: bool) Error!V {
        return if (Ty.eql(ty, TP.i64_id)) x else r.un(if (sign) .sext else .zext, x, TP.i64_id);
    }
    fn narrow(r: *Rewriter, x: V, ty: Ty) Error!V {
        return if (Ty.eql(ty, TP.i64_id)) x else r.un(.trunc, x, ty);
    }
};

const Division = struct { signed: bool, rem: bool, x: V, ty: Ty, bits: u8, d: u64, negative: bool };

fn typeBits(pool: *const TP, ty: Ty, target: target_mod.Target) ?u8 {
    return switch (pool.get(ty) orelse return null) {
        .i8 => 8,
        .i16 => 16,
        .i32 => 32,
        .i64 => 64,
        .isize => if (target.pointer_bits == 64) 64 else null,
        else => null,
    };
}

/// A division that this pass can replace.
fn divisionOf(mod: *const module_mod.Module, func: *const module_mod.Function, iid: ids.InstId, target: target_mod.Target) ?Division {
    const inst = func.insts.items[iid.toIndex().?];
    if (!inst.alive) return null;
    const op = opcodes.fromId(inst.opcode) orelse return null;
    const signed = op == .sdiv or op == .srem;
    if (!signed and op != .udiv and op != .urem) return null;
    var buf: [2]Operand = undefined;
    const ops = addr_fold.instOps(func, iid, &buf) orelse return null;
    if (ops.len != 2 or ops[0] != .value) return null;
    const c = addr_fold.intConstOf(func, ops[1]) orelse return null;
    const ty = func.values.items[(func.instResults(iid) orelse return null)[0].toIndex().?].ty;
    const bits = typeBits(&mod.types, ty, target) orelse return null;
    const raw = @as(u64, @truncate(@as(u128, @bitCast(c)))) & known_bits.widthMask(bits);
    const s = known_bits.signExtendBits(raw, bits);
    const negative = signed and s < 0;
    const d: u64 = if (negative) @abs(s) else raw;
    if (d == 0 or (d == 1 and negative)) return null;
    return .{ .signed = signed, .rem = op == .srem or op == .urem, .x = ops[0].value, .ty = ty, .bits = bits, .d = d, .negative = negative };
}

const Shift = struct { op: Op, x: Operand, amount: V, ty: Ty, bits: u8 };

/// A shift whose amount is neither a constant nor masked to the width.
fn shiftOf(mod: *const module_mod.Module, func: *const module_mod.Function, iid: ids.InstId, target: target_mod.Target) ?Shift {
    const inst = func.insts.items[iid.toIndex().?];
    if (!inst.alive) return null;
    const op = opcodes.fromId(inst.opcode) orelse return null;
    if (op != .shl and op != .lshr and op != .ashr) return null;
    var buf: [2]Operand = undefined;
    const ops = addr_fold.instOps(func, iid, &buf) orelse return null;
    if (ops.len != 2 or ops[1] != .value or addr_fold.intConstOf(func, ops[1]) != null) return null;
    const ty = func.values.items[(func.instResults(iid) orelse return null)[0].toIndex().?].ty;
    const bits = typeBits(&mod.types, ty, target) orelse return null;
    if (addr_fold.maskedAmount(func, ops[1], bits) != null) return null;
    return .{ .op = op, .x = ops[0], .amount = ops[1].value, .ty = ty, .bits = bits };
}

const Trapping = struct { op: Op, signed: bool, ops: [2]Operand, ty: Ty, bits: u8 };

/// Arithmetic that traps on overflow, with the operation it is when it cannot.
fn trappingOf(mod: *const module_mod.Module, func: *const module_mod.Function, iid: ids.InstId, target: target_mod.Target) ?Trapping {
    const inst = func.insts.items[iid.toIndex().?];
    if (!inst.alive) return null;
    const op: Op, const signed: bool = switch (opcodes.fromId(inst.opcode) orelse return null) {
        .add_trap_s => .{ .add, true },
        .add_trap_u => .{ .add, false },
        .sub_trap_s => .{ .sub, true },
        .sub_trap_u => .{ .sub, false },
        .mul_trap_s => .{ .mul, true },
        .mul_trap_u => .{ .mul, false },
        else => return null,
    };
    var buf: [2]Operand = undefined;
    const ops = addr_fold.instOps(func, iid, &buf) orelse return null;
    if (ops.len != 2) return null;
    const ty = func.values.items[(func.instResults(iid) orelse return null)[0].toIndex().?].ty;
    const bits = typeBits(&mod.types, ty, target) orelse return null;
    return .{ .op = op, .signed = signed, .ops = .{ ops[0], ops[1] }, .ty = ty, .bits = bits };
}

/// Whether no pair of values from the two ranges overflows.
fn cannotOverflow(t: Trapping, a: known_bits.IntRange, b: known_bits.IntRange) bool {
    if (!t.signed) return switch (t.op) {
        .add => @as(u128, a.umax) + b.umax <= known_bits.widthMask(t.bits),
        .sub => a.umin >= b.umax,
        else => @as(u128, a.umax) * b.umax <= known_bits.widthMask(t.bits),
    };
    const x = [2]i128{ a.smin, a.smax };
    const y = [2]i128{ b.smin, b.smax };
    for (x) |p| for (y) |q| {
        const r = switch (t.op) {
            .add => p + q,
            .sub => p - q,
            else => p * q,
        };
        if (r < known_bits.signedMinForWidth(t.bits) or r > known_bits.signedMaxForWidth(t.bits)) return false;
    };
    return true;
}

fn hasWork(mod: *const module_mod.Module, func: *const module_mod.Function, bid: ids.BlockId, target: target_mod.Target) bool {
    const blk = &func.blocks.items[bid.toIndex().?];
    if (!blk.alive) return false;
    for (blk.insts.items) |iid| if (divisionOf(mod, func, iid, target) != null or shiftOf(mod, func, iid, target) != null or trappingOf(mod, func, iid, target) != null) return true;
    return false;
}

/// Emits the replacement of `v` at the end of the current block; null keeps the division.
fn replace(r: *Rewriter, v: Division, range: known_bits.IntRange, cfg: Config) Error!?V {
    const nonneg = !v.signed or range.smin >= 0;
    const pow2 = std.math.isPowerOfTwo(v.d);
    const k = std.math.log2_int(u64, v.d);
    if (cfg.minimal_size and !(nonneg and pow2 and !v.negative)) return null;
    const mask: i128 = @as(i64, @bitCast(v.d -% 1));
    const minus_d: i128 = -@as(i128, v.d);
    if (v.d == 1) return if (v.rem) try r.int(0, v.ty) else v.x;
    if (pow2) {
        if (nonneg) {
            if (v.rem) return try r.imm(.bit_and, v.x, known_bits.signExtendBits(@bitCast(@as(i64, @truncate(mask))), v.bits), v.ty);
            const q = try r.shr(.lshr, v.x, k, v.ty);
            return if (v.negative) try r.un(.neg, q, v.ty) else q;
        }
        // Rounds toward zero: a negative dividend gets 2^k - 1 more.
        const sign = if (k == 1) v.x else try r.imm(.ashr, v.x, v.bits - 1, v.ty);
        const up = try r.bin(.add, v.x, try r.imm(.lshr, sign, v.bits - @as(i128, k), v.ty), v.ty);
        if (v.rem) return try r.bin(.sub, v.x, try r.imm(.bit_and, up, minus_d, v.ty), v.ty);
        const q = try r.imm(.ashr, up, k, v.ty);
        return if (v.negative) try r.un(.neg, q, v.ty) else q;
    }
    var q: V = undefined;
    if (nonneg) {
        q = try r.unsigned(try r.widen(v.x, v.ty, false), v.d, if (v.signed) @intCast(range.smax) else range.umax);
        if (v.negative and !v.rem) q = try r.un(.neg, q, TP.i64_id);
    } else {
        // The sign of the divisor does not change the remainder.
        q = try r.signed(try r.widen(v.x, v.ty, true), v.d, v.negative and !v.rem, @max(@abs(range.smin), @abs(range.smax)));
    }
    q = try r.narrow(q, v.ty);
    if (!v.rem) return q;
    return try r.bin(.sub, v.x, try r.imm(.mul, q, known_bits.signExtendBits(v.d, v.bits), v.ty), v.ty);
}

/// Rewrites one function; returns whether it changed. The module is left unverified in that case.
pub fn run(allocator: std.mem.Allocator, am: *analysis_mod.AnalysisManager, mod: *module_mod.Module, fid: ids.FuncId, target: target_mod.Target, cfg: Config, budget: *budget_mod.WorkBudget) Error!bool {
    const func = &mod.functions.items[fid.toIndex() orelse return error.InvalidFunction];
    if (func.is_declaration) return false;
    // The common case, no such instruction, costs one scan.
    const found = for (func.block_order.items) |bid| {
        if (hasWork(mod, func, bid, target)) break true;
    } else false;
    if (!found) return false;

    var facts = try known_bits.ValueFacts.compute(allocator, mod, fid, try am.getCfg(mod, fid), target, budget);
    defer facts.deinit(allocator);
    const first_new = func.values.items.len;
    const with = try allocator.alloc(V, first_new);
    defer allocator.free(with);
    @memset(with, .invalid);

    var r: Rewriter = .{ .allocator = allocator, .mod = mod, .func = func, .block = undefined };
    var old: std.ArrayList(ids.InstId) = .empty;
    defer old.deinit(allocator);
    var changed = false;
    for (func.block_order.items) |bid| {
        if (!hasWork(mod, func, bid, target)) continue;
        const blk = &func.blocks.items[bid.toIndex().?];
        r.block = bid;
        old.clearRetainingCapacity();
        try old.appendSlice(allocator, blk.insts.items);
        blk.insts.clearRetainingCapacity();
        for (old.items) |iid| {
            if (divisionOf(mod, func, iid, target)) |v| {
                const known = if (v.x.toIndex().? < first_new) facts.get(v.x) else null;
                const range = if (known) |f| f.range else known_bits.IntRange.full(v.bits);
                r.span = func.inst_spans.items[iid.toIndex().?];
                if (try replace(&r, v, if (range.width == v.bits) range else .full(v.bits), cfg)) |q| {
                    with[func.instResults(iid).?[0].toIndex().?] = q;
                    func.insts.items[iid.toIndex().?].alive = false;
                    changed = true;
                    continue;
                }
            }
            // P6.R11: `and amount, width - 1` tells the selectors that the shift cannot trap; the
            // replacement of `x % d` would no longer show it.
            if (shiftOf(mod, func, iid, target)) |s| if (s.amount.toIndex().? < first_new) if (facts.get(s.amount)) |f| {
                if (f.range.width == s.bits and f.range.umax < s.bits) {
                    r.span = func.inst_spans.items[iid.toIndex().?];
                    const amount = try r.imm(.bit_and, s.amount, s.bits - 1, s.ty);
                    with[func.instResults(iid).?[0].toIndex().?] = try r.emit(s.op, &.{ s.x, .{ .value = amount } }, s.ty);
                    func.insts.items[iid.toIndex().?].alive = false;
                    changed = true;
                    continue;
                }
            };
            // P6.R9: overflow checks that the operands' ranges answer.
            if (trappingOf(mod, func, iid, target)) |t| {
                var ranges: [2]known_bits.IntRange = undefined;
                for (t.ops, &ranges) |o, *range| {
                    range.* = .full(t.bits);
                    if (addr_fold.intConstOf(func, o)) |c| {
                        range.* = .constant(t.bits, @truncate(@as(u128, @bitCast(c))));
                    } else if (o == .value and o.value.toIndex().? < first_new) if (facts.get(o.value)) |f| {
                        if (f.range.width == t.bits) range.* = f.range;
                    };
                }
                if (cannotOverflow(t, ranges[0], ranges[1])) {
                    r.span = func.inst_spans.items[iid.toIndex().?];
                    with[func.instResults(iid).?[0].toIndex().?] = try r.emit(t.op, &t.ops, t.ty);
                    func.insts.items[iid.toIndex().?].alive = false;
                    changed = true;
                    continue;
                }
            }
            try blk.insts.append(mod.ctx.allocator, iid);
        }
    }
    if (!changed) return false;
    // The replacement of a division may read the result of another one: new operands count too.
    const resolve = struct {
        fn f(w: []const V, v: V) V {
            var cur = v;
            while (cur.toIndex()) |i| {
                if (i >= w.len or !w[i].isValid()) break;
                cur = w[i];
            }
            return cur;
        }
    }.f;
    for (func.operand_pool.items) |*v| v.* = resolve(with, v.*);
    for (func.rich_operand_pool.items) |*o| if (o.* == .value) {
        o.value = resolve(with, o.value);
    };
    for (func.edge_arg_pool.items) |*o| if (o.* == .value) {
        o.value = resolve(with, o.value);
    };
    _ = mod.bumpRevision();
    return true;
}

test "magic: exact for every 8-bit and many wider dividends and divisors" {
    for (3..256) |d| {
        if (std.math.isPowerOfTwo(d)) continue;
        for ([_]u64{ 255, 127, d + 3, d }) |max| {
            if (max < d) continue;
            const g = magic(d, max);
            for (0..max + 1) |x| try std.testing.expectEqual(x / d, @as(u64, @intCast((x * g.m) >> @intCast(g.s))));
        }
    }
    var prng = std.Random.DefaultPrng.init(7);
    const rnd = prng.random();
    try std.testing.expectEqual(@as(u8, 128), magic(10711008254575557029, std.math.maxInt(u64)).s); // the largest shift
    for (0..4000) |_| {
        const max = rnd.int(u64) >> rnd.int(u6) | 7;
        const d = @max(3, rnd.int(u64) >> rnd.int(u6)) % max | 1;
        if (std.math.isPowerOfTwo(d)) continue;
        const g = magic(d, max);
        try std.testing.expect(g.m < 1 << 65);
        const top = max / d;
        for ([_]u64{ 0, 1, d - 1, d, d + 1, top * d, top * d -| 1, max, max - 1, rnd.uintAtMost(u64, max) }) |x| {
            if (x <= max) try std.testing.expectEqual(x / d, @as(u64, @intCast((@as(u256, x) * g.m) >> g.s)));
        }
    }
}

test "P6.R10 division by constants: no divide left, same results and traps as the interpreter at every level" {
    const gpa = std.testing.allocator;
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    const pipeline = @import("pipeline.zig");
    const diag = @import("../core/diag.zig");
    const divisors = [_]i64{ 1, 2, 3, 5, 6, 7, 10, 14, 25, 28, 60, 64, 100, 125, 127, -2, -3, -7, -10, -64, -127, -128, 641, 1000, 32767, 86400, 65537, 1000000007, 146097, -1000, 2147483647, 6700417, 1000000000000, 9223372036854775807, -9223372036854775807, -9223372036854775808 };
    for ([_]u8{ 8, 16, 32, 64 }) |bits| {
        var src: std.ArrayList(u8) = .empty;
        defer src.deinit(gpa);
        try src.appendSlice(gpa, "hir 0.1\nmodule @d\n");
        var n: usize = 0;
        const masks = [_]u64{ 0, 0x7f, 0x3fffffff }; // a known range selects the short forms
        for (divisors) |d| {
            if (d > known_bits.signedMaxForWidth(bits) or d < known_bits.signedMinForWidth(bits)) continue;
            const m = masks[n % 3] & known_bits.widthMask(bits - 1);
            var buf: [900]u8 = undefined;
            try src.appendSlice(gpa, try std.fmt.bufPrint(&buf,
                \\func @f{d}(%y: i{d}) -> i64 {{
                \\entry:
                \\    %x = {s} %y, {d}
                \\    %a = sdiv %x, {d}
                \\    %b = srem %x, {d}
                \\    %c = udiv %x, {d}
                \\    %e = urem %x, {d}
                \\    %s1 = rotl %a, 3
                \\    %s2 = xor %s1, %b
                \\    %s3 = rotl %s2, 3
                \\    %s4 = xor %s3, %c
                \\    %s5 = rotl %s4, 3
                \\    %s6 = xor %s5, %e
                \\    %r = {s}.i64 %s6
                \\    ret %r
                \\}}
                \\
            , .{ n, bits, if (m == 0) "add" else "and", m, d, d, d, d, if (bits == 64) "bitcast" else "zext" }));
            n += 1;
        }
        var ctx = context.Context.init(gpa, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(gpa, 16);
        defer diags.deinit();
        var want = try parser.parse(&ctx, src.items, &diags);
        defer want.deinit();
        try verifier.verify(&want, &diags, .{});
        for ([_]pipeline.OptLevel{ .o1, .o3, .oz }) |lvl| {
            var got = try parser.parse(&ctx, src.items, &diags);
            defer got.deinit();
            try verifier.verify(&got, &diags, .{});
            const tgt = target_mod.Target.x86_64_linux;
            _ = try pipeline.run(gpa, &got, tgt, lvl, null);
            if (lvl != .oz) for (got.functions.items) |f| for (f.insts.items) |inst| if (inst.alive) switch (opcodes.fromId(inst.opcode).?) {
                .sdiv, .udiv, .srem, .urem => return error.DivisionLeft,
                else => {},
            };
            for (0..n) |k| {
                var name: [8]u8 = undefined;
                const fname = try std.fmt.bufPrint(&name, "f{d}", .{k});
                for ([_]i64{ 0, 1, 2, 6, 7, 63, 99, 100, 127, -1, -2, -7, -100, -128, 32767, -32768, 86399, 2147483647, -2147483648, 9223372036854775807, -9223372036854775808, 1234567890123456789 }) |x| {
                    const u: u64 = @bitCast(x);
                    const arg: @import("../interp/value.zig").RuntimeValue = switch (bits) {
                        8 => .{ .i8_val = @truncate(u) },
                        16 => .{ .i16_val = @truncate(u) },
                        32 => .{ .i32_val = @truncate(u) },
                        else => .{ .i64_val = u },
                    };
                    var a = try interp.runFunction(gpa, &want, fname, &.{arg}, .{ .target = tgt });
                    defer a.deinit();
                    var b = try interp.runFunction(gpa, &got, fname, &.{arg}, .{ .target = tgt });
                    defer b.deinit();
                    try std.testing.expectEqual(a.status.returned[0].i64_val, b.status.returned[0].i64_val);
                }
            }
        }
    }
}

test "P6.R9 overflow checks go when the ranges answer them, and stay when one value pair overflows" {
    const T = known_bits.IntRange;
    const case = struct {
        fn f(op: Op, signed: bool, bits: u8, a: [2]i64, b: [2]i64) bool {
            const r = struct {
                fn r(w: u8, x: [2]i64) T {
                    return .{ .umin = @bitCast(x[0]), .umax = @bitCast(x[1]), .smin = x[0], .smax = x[1], .width = w };
                }
            }.r;
            return cannotOverflow(.{ .op = op, .signed = signed, .ops = undefined, .ty = TP.i32_id, .bits = bits }, r(bits, a), r(bits, b));
        }
    }.f;
    try std.testing.expect(case(.mul, true, 32, .{ 0, 1023 }, .{ 1000, 1000 }));
    try std.testing.expect(!case(.mul, true, 32, .{ 0, 65535 }, .{ 40000, 40000 }));
    try std.testing.expect(case(.mul, true, 8, .{ -16, 15 }, .{ -7, 7 }));
    try std.testing.expect(!case(.mul, true, 8, .{ -16, 15 }, .{ -8, 7 })); // -16 * -8 = 128
    try std.testing.expect(case(.sub, false, 16, .{ 10, 20 }, .{ 0, 10 }));
    try std.testing.expect(!case(.sub, false, 16, .{ 10, 20 }, .{ 0, 11 }));
    try std.testing.expect(case(.add, false, 8, .{ 0, 200 }, .{ 0, 55 }));
    try std.testing.expect(!case(.add, false, 8, .{ 0, 200 }, .{ 0, 56 }));
    try std.testing.expect(!case(.add, true, 64, .{ 0, std.math.maxInt(i64) }, .{ 0, 1 }));
    try std.testing.expect(case(.sub, true, 64, .{ 0, std.math.maxInt(i64) }, .{ 0, std.math.maxInt(i64) }));
}
