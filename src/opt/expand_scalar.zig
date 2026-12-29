//! Scalar half of `expand`: 128-bit integer operations, half-precision floats and the x86-64
//! operations missing from baseline SSE2, written with operations every target has.
//!
//! Rounding: a half-float operation runs in `f64` (or `f32` for f16) and rounds once more. That is
//! exact because the wider format keeps more than 2p+2 bits; `fma` instead rounds its sum to odd,
//! which keeps the information the last rounding needs.
const std = @import("std");
const ids = @import("../core/ids.zig");
const context = @import("../core/context.zig");
const diag = @import("../core/diag.zig");
const module_mod = @import("../hir/module.zig");
const parser = @import("../hir/parser.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const target_mod = @import("../target/target.zig");
const features_mod = @import("../target/features.zig");
const va = @import("vec_analysis.zig");
const Builder = va.Builder;

const Op = opcodes.Opcode;
const TP = types.TypePool;
const V = ids.ValueId;
const Ty = ids.TypeId;
pub const Error = module_mod.ModuleError || std.mem.Allocator.Error;

pub const Caps = struct {
    x86: bool,
    /// `roundss`/`roundsd` or an equivalent.
    round: bool,
    fma: bool,

    pub fn init(features: features_mod.TargetFeatures) Caps {
        return switch (features) {
            .aarch64 => .{ .x86 = false, .round = true, .fma = true },
            .x86_64 => |f| .{ .x86 = true, .round = f.sse4_1, .fma = f.fma },
        };
    }
};

fn isHalf(d: types.TypeData) bool {
    return d == .f16 or d == .bf16;
}

/// Whether the selectors take `op` on scalars; `from` is the type of its first operand.
pub fn native(c: Caps, op: Op, from: types.TypeData, to: types.TypeData) bool {
    if (from == .i128 or to == .i128) switch (op) {
        .rotl, .rotr, .sdiv, .udiv, .srem, .urem, .popcnt, .clz, .ctz, .bswap, .bitrev, .sitofp, .uitofp, .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating, .booltoint, .inttobool => return false,
        .bitcast => return from != .i128 or to != .i128,
        .add_saturating_s, .add_saturating_u, .sub_saturating_s, .sub_saturating_u, .mul_saturating_s, .mul_saturating_u => return false,
        .add_trap_s, .add_trap_u, .sub_trap_s, .sub_trap_u, .mul_trap_s, .mul_trap_u, .add_checked_s, .add_checked_u, .sub_checked_s, .sub_checked_u, .mul_checked_s, .mul_checked_u => return false,
        else => {},
    };
    if (isHalf(from) or isHalf(to)) switch (op) {
        .fpext, .fptrunc, .fpconvert => return !c.x86 or (from == .bf16 and to != .f16) or (from == .f32 and to == .bf16),
        .fsignbit => return !c.x86,
        .fadd, .fsub, .fmul, .fdiv, .fsqrt, .fma, .fmin, .fmax, .fminnum, .fmaxnum, .fcopysign, .ffloor, .fceil, .ftrunc, .froundeven, .fisnan, .fisinf, .fisfinite, .sitofp, .uitofp, .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating => return false,
        .fcmp_oeq, .fcmp_one, .fcmp_olt, .fcmp_ole, .fcmp_ogt, .fcmp_oge, .fcmp_ord, .fcmp_ueq, .fcmp_une, .fcmp_ult, .fcmp_ule, .fcmp_ugt, .fcmp_uge, .fcmp_uno => return false,
        else => {},
    };
    return switch (op) {
        .ffloor, .fceil, .ftrunc, .froundeven => c.round,
        .fma => c.fma,
        .addrspacecast => !c.x86,
        else => true,
    };
}

/// Runtime functions a module needs after its expansion.
pub const Helpers = struct { udiv128: bool = false, fma64: bool = false };

pub const Scalar = struct {
    b: *Builder,
    caps: Caps,
    /// 16 bytes of stack in the entry block; set in functions that divide 128-bit integers.
    slot: ?V,
    helpers: *Helpers,

    fn un(s: *Scalar, op: Op, a: V, ty: Ty) Error!V {
        return s.b.value(op, if (opcodes.info(op).has_type_param) ty else TP.void_id, &.{.{ .value = a }}, ty, .none);
    }
    fn bin(s: *Scalar, op: Op, a: V, b: V, ty: Ty) Error!V {
        return s.b.binop(op, .{ .value = a }, .{ .value = b }, ty);
    }
    fn imm(s: *Scalar, op: Op, a: V, c: i128, ty: Ty) Error!V {
        return s.b.binop(op, .{ .value = a }, .{ .literal = .{ .int = c } }, ty);
    }
    fn cmp(s: *Scalar, op: Op, a: V, b: V) Error!V {
        return s.bin(op, a, b, TP.bool_id);
    }
    fn cmpImm(s: *Scalar, op: Op, a: V, c: i128) Error!V {
        return s.imm(op, a, c, TP.bool_id);
    }
    fn sel(s: *Scalar, c: V, a: V, b: V, ty: Ty) Error!V {
        return s.b.value(.select, TP.void_id, &.{ .{ .value = c }, .{ .value = a }, .{ .value = b } }, ty, .none);
    }
    fn int(s: *Scalar, ty: Ty, c: i128) Error!V {
        return s.b.constant(ty, .{ .int = c });
    }
    /// An `f64` constant from its bits.
    fn f64Of(s: *Scalar, x: f64) Error!V {
        return s.un(.bitcast, try s.int(TP.i64_id, @as(i64, @bitCast(x))), TP.f64_id);
    }
    fn guard(s: *Scalar, ok: V, code: []const u8) Error!void {
        const sym = s.b.mod.internSymbol(code) catch |e| switch (e) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return error.ResourceLimitExceeded,
        };
        _ = try s.b.emit(.guard, TP.void_id, &.{.{ .value = ok }}, null, .{ .trap_code = sym });
    }
    fn lo(s: *Scalar, x: V) Error!V {
        return s.un(.trunc, x, TP.i64_id);
    }
    fn hi(s: *Scalar, x: V) Error!V {
        return s.lo(try s.imm(.lshr, x, 64, TP.i128_id));
    }
    fn join(s: *Scalar, h: V, l: V) Error!V {
        return s.bin(.bit_or, try s.imm(.shl, try s.un(.zext, h, TP.i128_id), 64, TP.i128_id), try s.un(.zext, l, TP.i128_id), TP.i128_id);
    }
    fn both(s: *Scalar, a: V, b: V) Error!V {
        return s.bin(.bit_and, a, b, TP.bool_id);
    }
    fn either(s: *Scalar, a: V, b: V) Error!V {
        return s.bin(.bit_or, a, b, TP.bool_id);
    }

    fn data(s: *const Scalar, ty: Ty) types.TypeData {
        return s.b.mod.types.get(ty).?;
    }

    /// Emits `op` on `args` (types `from`, result `to`); `out[1]` is the flag of checked operations.
    pub fn emit(s: *Scalar, op: Op, args: []const V, from: Ty, to: Ty) Error![2]V {
        var out = [2]V{ .invalid, .invalid };
        const f = s.data(from);
        const t = s.data(to);
        if ((op == .addrspacecast or op == .bitcast) and Ty.eql(from, to)) {
            out[0] = args[0];
        } else if (native(s.caps, op, f, t) or op == .addrspacecast) {
            var ops: [3]module_mod.Operand = undefined;
            for (args, 0..) |a, i| ops[i] = .{ .value = a };
            const two = switch (op) {
                .add_checked_s, .add_checked_u, .sub_checked_s, .sub_checked_u, .mul_checked_s, .mul_checked_u => true,
                else => false,
            };
            const tys = [2]Ty{ to, TP.bool_id };
            const b = s.b;
            std.debug.assert(b.cursor == null);
            const id = try b.func.appendRichInst(b.allocator, b.block, opcodes.info(op).id, if (opcodes.info(op).has_type_param) to else TP.void_id, ops[0..args.len], tys[0..if (two) 2 else 1], &.{}, .none, b.span, false, &b.mod.types, b.mod.ctx.limits);
            for (b.func.instResults(id).?, 0..) |v, i| out[i] = v;
        } else if (isHalf(f) or isHalf(t)) {
            out[0] = try s.half(op, args, from, to);
        } else if (f == .i128 or t == .i128) {
            try s.int128(op, args, from, to, &out);
        } else switch (op) {
            .fma => out[0] = try s.fma(args, to),
            else => out[0] = try s.round(op, args[0], to),
        }
        return out;
    }

    fn one(s: *Scalar, op: Op, args: []const V, from: Ty, to: Ty) Error!V {
        return (try s.emit(op, args, from, to))[0];
    }

    // ---- 128-bit integers

    fn int128(s: *Scalar, op: Op, args: []const V, from: Ty, to: Ty, out: *[2]V) Error!void {
        const W = TP.i128_id;
        const min: i128 = std.math.minInt(i128);
        const max: i128 = std.math.maxInt(i128);
        const a = args[0];
        switch (op) {
            .rotl, .rotr => {
                const n = try s.imm(.bit_and, args[1], 127, W);
                const m = try s.imm(.bit_and, try s.un(.neg, args[1], W), 127, W);
                const l = if (op == .rotl) n else m;
                out[0] = try s.bin(.bit_or, try s.bin(.shl, a, l, W), try s.bin(.lshr, a, if (op == .rotl) m else n, W), W);
            },
            .popcnt => out[0] = try s.un(.zext, try s.bin(.add, try s.un(.popcnt, try s.lo(a), TP.i64_id), try s.un(.popcnt, try s.hi(a), TP.i64_id), TP.i64_id), W),
            .clz, .ctz => {
                const near = if (op == .clz) try s.hi(a) else try s.lo(a);
                const far = if (op == .clz) try s.lo(a) else try s.hi(a);
                const n = try s.sel(try s.cmpImm(.icmp_eq, near, 0), try s.imm(.add, try s.un(op, far, TP.i64_id), 64, TP.i64_id), try s.un(op, near, TP.i64_id), TP.i64_id);
                out[0] = try s.un(.zext, n, W);
            },
            .booltoint => out[0] = try s.un(.zext, try s.un(.booltoint, a, TP.i64_id), W),
            .inttobool => out[0] = try s.cmpImm(.icmp_ne, a, 0),
            .bswap, .bitrev => out[0] = try s.join(try s.un(op, try s.lo(a), TP.i64_id), try s.un(op, try s.hi(a), TP.i64_id)),
            .udiv => {
                const half_divisor = s.fitsHalf(args[1]);
                try s.guard(try s.cmpImm(.icmp_ne, if (half_divisor) try s.lo(args[1]) else args[1], 0), "division_by_zero");
                out[0] = try s.udiv(a, args[1]);
            },
            .urem => if (s.fitsHalf(args[1])) {
                const d = try s.lo(args[1]);
                try s.guard(try s.cmpImm(.icmp_ne, d, 0), "division_by_zero");
                s.helpers.udiv128 = true;
                out[0] = try s.un(.zext, try s.call("__hadron_umod64", &.{ try s.lo(a), try s.hi(a), d }, TP.i64_id), W);
            } else {
                try s.guard(try s.cmpImm(.icmp_ne, args[1], 0), "division_by_zero");
                out[0] = try s.bin(.sub, a, try s.bin(.mul, try s.udiv(a, args[1]), args[1], W), W);
            },
            .sdiv, .srem => {
                const b = args[1];
                try s.guard(try s.cmpImm(.icmp_ne, b, 0), "division_by_zero");
                try s.guard(try s.either(try s.cmpImm(.icmp_ne, a, min), try s.cmpImm(.icmp_ne, b, -1)), "integer_overflow");
                const q = try s.udiv(try s.magnitude(a), try s.magnitude(b));
                const neg = try s.cmpImm(.icmp_slt, try s.bin(.bit_xor, a, b, W), 0);
                const sq = try s.sel(neg, try s.un(.neg, q, W), q, W);
                out[0] = if (op == .sdiv) sq else try s.bin(.sub, a, try s.bin(.mul, sq, b, W), W);
            },
            .sitofp, .uitofp => {
                const neg = try s.cmpImm(.icmp_slt, a, 0);
                const m = if (op == .sitofp) try s.magnitude(a) else a;
                // The top 64 bits, the last one collecting everything below.
                const n = try s.un(.clz, try s.hi(m), TP.i64_id);
                const n2 = try s.sel(try s.cmpImm(.icmp_eq, n, 64), try s.imm(.add, try s.un(.clz, try s.imm(.bit_or, try s.lo(m), 1, TP.i64_id), TP.i64_id), 64, TP.i64_id), n, TP.i64_id);
                const top = try s.bin(.shl, m, try s.un(.zext, n2, W), W);
                const h = try s.sticky(try s.hi(top), try s.cmpImm(.icmp_ne, try s.lo(top), 0));
                const e = try s.bin(.sub, try s.int(TP.i64_id, 1023 + 64), n2, TP.i64_id);
                const scale = try s.un(.bitcast, try s.imm(.shl, e, 52, TP.i64_id), TP.f64_id);
                // One rounding only: a narrower format than f64 gets a value rounded to odd.
                var r: V = undefined;
                if (Ty.eql(to, TP.f64_id)) {
                    r = try s.bin(.fmul, try s.un(.uitofp, h, TP.f64_id), scale, TP.f64_id);
                    r = try s.sel(try s.both(neg, try s.b.constant(TP.bool_id, .{ .boolean = op == .sitofp })), try s.un(.fneg, r, TP.f64_id), r, TP.f64_id);
                } else {
                    r = try s.bin(.fmul, try s.un(.uitofp, try s.odd53(h), TP.f64_id), scale, TP.f64_id);
                    if (op == .sitofp) r = try s.sel(neg, try s.un(.fneg, r, TP.f64_id), r, TP.f64_id);
                    r = try s.one(.fptrunc, &.{r}, TP.f64_id, to);
                }
                out[0] = r;
            },
            .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating => {
                const x = if (Ty.eql(from, TP.f64_id)) a else try s.one(.fpext, &.{a}, from, TP.f64_id);
                const signed = op == .fptosi or op == .fptosi_saturating;
                const top = try s.f64Of(if (signed) 0x1p127 else 0x1p128);
                const under = try s.cmp(.fcmp_olt, x, top);
                if (op == .fptosi or op == .fptoui) {
                    const above = if (signed) try s.cmp(.fcmp_oge, x, try s.f64Of(-0x1p127)) else try s.cmp(.fcmp_ogt, x, try s.f64Of(-1));
                    try s.guard(try s.both(under, above), "invalid_conversion");
                }
                const bits = try s.un(.bitcast, x, TP.i64_id);
                const e = try s.imm(.bit_and, try s.imm(.lshr, bits, 52, TP.i64_id), 0x7ff, TP.i64_id);
                const m = try s.un(.zext, try s.imm(.bit_or, try s.imm(.bit_and, bits, (1 << 52) - 1, TP.i64_id), 1 << 52, TP.i64_id), W);
                const left = try s.un(.zext, try s.imm(.bit_and, try s.imm(.sub, e, 1075, TP.i64_id), 127, TP.i64_id), W);
                const right = try s.un(.zext, try s.imm(.bit_and, try s.bin(.sub, try s.int(TP.i64_id, 1075), e, TP.i64_id), 63, TP.i64_id), W);
                var r = try s.sel(try s.cmpImm(.icmp_uge, e, 1075), try s.bin(.shl, m, left, W), try s.bin(.lshr, m, right, W), W);
                r = try s.sel(try s.cmpImm(.icmp_ult, e, 1023), try s.int(W, 0), r, W);
                const below = try s.cmpImm(.icmp_slt, bits, 0);
                if (signed) r = try s.sel(below, try s.un(.neg, r, W), r, W);
                if (op == .fptosi_saturating or op == .fptoui_saturating) {
                    r = try s.sel(try s.cmp(.fcmp_oge, x, top), try s.int(W, if (signed) max else -1), r, W);
                    r = if (signed) try s.sel(try s.cmp(.fcmp_olt, x, try s.f64Of(-0x1p127)), try s.int(W, min), r, W) else try s.sel(try s.cmp(.fcmp_olt, x, try s.f64Of(0)), try s.int(W, 0), r, W);
                    r = try s.sel(try s.un(.fisnan, x, TP.bool_id), try s.int(W, 0), r, W);
                }
                out[0] = r;
            },
            else => {
                const b = args[1];
                const kind: Op = switch (op) {
                    .add_checked_s, .add_checked_u, .add_trap_s, .add_trap_u, .add_saturating_s, .add_saturating_u => .add,
                    .sub_checked_s, .sub_checked_u, .sub_trap_s, .sub_trap_u, .sub_saturating_s, .sub_saturating_u => .sub,
                    else => .mul,
                };
                const signed = switch (op) {
                    .add_checked_s, .sub_checked_s, .mul_checked_s, .add_trap_s, .sub_trap_s, .mul_trap_s, .add_saturating_s, .sub_saturating_s, .mul_saturating_s => true,
                    else => false,
                };
                const r = try s.bin(kind, a, b, W);
                const x = try s.bin(.bit_xor, a, b, W);
                const over = switch (kind) {
                    .add => if (signed) try s.cmpImm(.icmp_slt, try s.bin(.bit_and, try s.bin(.bit_xor, a, r, W), try s.bin(.bit_xor, b, r, W), W), 0) else try s.cmp(.icmp_ult, r, a),
                    .sub => if (signed) try s.cmpImm(.icmp_slt, try s.bin(.bit_and, x, try s.bin(.bit_xor, a, r, W), W), 0) else try s.cmp(.icmp_ult, a, b),
                    else => if (signed) blk: {
                        const ma = try s.magnitude(a);
                        const mb = try s.magnitude(b);
                        const limit = try s.sel(try s.cmpImm(.icmp_slt, x, 0), try s.int(W, min), try s.int(W, max), W);
                        break :blk try s.either(try s.mulOverflows(ma, mb), try s.cmp(.icmp_ugt, try s.bin(.mul, ma, mb, W), limit));
                    } else try s.mulOverflows(a, b),
                };
                out[0] = r;
                switch (op) {
                    .add_trap_s, .add_trap_u, .sub_trap_s, .sub_trap_u, .mul_trap_s, .mul_trap_u => try s.guard(try s.un(.bit_not, over, TP.bool_id), "integer_overflow"),
                    .add_saturating_s, .sub_saturating_s, .mul_saturating_s => {
                        const neg = try s.cmpImm(.icmp_slt, if (kind == .mul) x else a, 0);
                        out[0] = try s.sel(over, try s.sel(neg, try s.int(W, min), try s.int(W, max), W), r, W);
                    },
                    .add_saturating_u, .mul_saturating_u, .sub_saturating_u => out[0] = try s.sel(over, try s.int(W, if (kind == .sub) 0 else -1), r, W),
                    else => out[1] = over,
                }
            },
        }
    }

    fn magnitude(s: *Scalar, a: V) Error!V {
        return s.sel(try s.cmpImm(.icmp_slt, a, 0), try s.un(.neg, a, TP.i128_id), a, TP.i128_id);
    }

    fn mulOverflows(s: *Scalar, a: V, b: V) Error!V {
        const W = TP.i128_id;
        const al = try s.un(.zext, try s.lo(a), W);
        const ah = try s.un(.zext, try s.hi(a), W);
        const bl = try s.un(.zext, try s.lo(b), W);
        const bh = try s.un(.zext, try s.hi(b), W);
        const high = try s.both(try s.cmpImm(.icmp_ne, ah, 0), try s.cmpImm(.icmp_ne, bh, 0));
        // With one high half zero the sum of the cross products is one product.
        const cross = try s.bin(.add, try s.bin(.mul, ah, bl, W), try s.bin(.mul, al, bh, W), W);
        const carry = try s.bin(.add, try s.un(.zext, try s.lo(cross), W), try s.imm(.lshr, try s.bin(.mul, al, bl, W), 64, W), W);
        return s.either(high, try s.either(try s.cmpImm(.icmp_ne, try s.hi(cross), 0), try s.cmpImm(.icmp_ne, try s.hi(carry), 0)));
    }

    /// Whether the high half of a 128-bit value is known to be zero.
    fn fitsHalf(s: *const Scalar, v: V) bool {
        const d = va.defInst(s.b.func, v) orelse return false;
        return va.opcodeOf(s.b.func, d) == .zext;
    }

    fn udiv(s: *Scalar, a: V, b: V) Error!V {
        s.helpers.udiv128 = true;
        const l = try s.call("__hadron_udiv128", &.{ try s.lo(a), try s.hi(a), try s.lo(b), try s.hi(b), s.slot.? }, TP.i64_id);
        const h = try s.b.value(.load, TP.i64_id, &.{.{ .value = s.slot.? }}, TP.i64_id, .{ .mem_attrs = .{} });
        return s.join(h, l);
    }

    fn call(s: *Scalar, name: []const u8, args: []const V, ret: Ty) Error!V {
        const sym = s.b.mod.internSymbol(name) catch |e| switch (e) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return error.ResourceLimitExceeded,
        };
        var ops: [5]module_mod.Operand = undefined;
        for (args, 0..) |a, i| ops[i] = .{ .value = a };
        return s.b.value(.call, TP.void_id, ops[0..args.len], ret, .{ .symbol = sym });
    }

    // ---- rounding helpers

    /// `x` with its lowest bit set when `inexact`.
    fn sticky(s: *Scalar, x: V, inexact: V) Error!V {
        return s.bin(.bit_or, x, try s.un(.booltoint, inexact, TP.i64_id), TP.i64_id);
    }

    /// Unsigned `x` rounded to odd at 53 significant bits (only values of 2^53 and more change).
    fn odd53(s: *Scalar, x: V) Error!V {
        const I = TP.i64_id;
        const low = try s.cmpImm(.icmp_ne, try s.imm(.bit_and, x, 0x7ff, I), 0);
        const cut = try s.bin(.bit_or, try s.imm(.bit_and, x, ~@as(i128, 0x7ff), I), try s.imm(.shl, try s.un(.booltoint, low, I), 11, I), I);
        return s.sel(try s.cmpImm(.icmp_ult, x, 1 << 53), x, cut, I);
    }

    /// `p + c` rounded to odd (two-sum gives the exact error).
    fn oddSum(s: *Scalar, p: V, c: V) Error!V {
        const F = TP.f64_id;
        const I = TP.i64_id;
        const sum = try s.bin(.fadd, p, c, F);
        const bb = try s.bin(.fsub, sum, p, F);
        const err = try s.bin(.fadd, try s.bin(.fsub, p, try s.bin(.fsub, sum, bb, F), F), try s.bin(.fsub, c, bb, F), F);
        const bits = try s.un(.bitcast, sum, I);
        const eb = try s.un(.bitcast, err, I);
        const inexact = try s.cmp(.fcmp_one, err, try s.f64Of(0));
        const even = try s.cmpImm(.icmp_eq, try s.imm(.bit_and, bits, 1, I), 0);
        // Away from zero when the error has the sign of the sum, towards zero otherwise.
        const step = try s.sel(try s.cmpImm(.icmp_slt, try s.bin(.bit_xor, bits, eb, I), 0), try s.int(I, -1), try s.int(I, 1), I);
        return s.un(.bitcast, try s.sel(try s.both(inexact, even), try s.bin(.add, bits, step, I), bits, I), F);
    }

    fn fma(s: *Scalar, args: []const V, to: Ty) Error!V {
        if (Ty.eql(to, TP.f64_id)) {
            s.helpers.fma64 = true;
            return s.call("__hadron_fma64", args, to);
        }
        const F = TP.f64_id;
        var w: [3]V = undefined;
        for (&w, args) |*o, a| o.* = try s.one(.fpext, &.{a}, to, F);
        // The product of two f32 (or narrower) values is exact in f64.
        return s.one(.fptrunc, &.{try s.oddSum(try s.bin(.fmul, w[0], w[1], F), w[2])}, F, to);
    }

    /// Rounding to an integer without `roundsd`: adding and taking off 2^(p-1) rounds to nearest
    /// even; directed modes step back by one.
    fn round(s: *Scalar, op: Op, x: V, ty: Ty) Error!V {
        const wide = Ty.eql(ty, TP.f64_id);
        const I = if (wide) TP.i64_id else TP.i32_id;
        const big = try s.un(.bitcast, try s.int(I, if (wide) @as(i64, @bitCast(@as(f64, 0x1p52))) else @as(i32, @bitCast(@as(f32, 0x1p23)))), ty);
        const unit = try s.un(.bitcast, try s.int(I, if (wide) @as(i64, @bitCast(@as(f64, 1))) else @as(i32, @bitCast(@as(f32, 1)))), ty);
        const m = try s.un(.fabs, x, ty);
        const near = try s.bin(.fsub, try s.bin(.fadd, m, big, ty), big, ty);
        var r = near;
        switch (op) {
            .froundeven => {},
            .ftrunc => r = try s.sel(try s.cmp(.fcmp_ogt, near, m), try s.bin(.fsub, near, unit, ty), near, ty),
            else => {
                const v = try s.bin(.fcopysign, near, x, ty);
                r = if (op == .ffloor) try s.sel(try s.cmp(.fcmp_ogt, v, x), try s.bin(.fsub, v, unit, ty), v, ty) else try s.sel(try s.cmp(.fcmp_olt, v, x), try s.bin(.fadd, v, unit, ty), v, ty);
            },
        }
        // Results keep the sign of the input, zeros included. Large values are integers already;
        // adding zero makes a NaN canonical.
        r = try s.bin(.fcopysign, r, x, ty);
        const zero = try s.un(.bitcast, try s.int(I, 0), ty);
        const same = try s.sel(try s.un(.fisnan, x, TP.bool_id), try s.bin(.fadd, x, zero, ty), x, ty);
        return s.sel(try s.cmp(.fcmp_olt, m, big), r, same, ty);
    }

    // ---- half precision

    fn half(s: *Scalar, op: Op, args: []const V, from: Ty, to: Ty) Error!V {
        const S = TP.i16_id;
        const f = s.data(from);
        // f16 fits f32 with bits to spare; bf16 shares its exponent range and needs f64.
        const wide = if (f == .bf16 or s.data(to) == .bf16) TP.f64_id else TP.f32_id;
        switch (op) {
            .fpext => {
                const x = try s.extend16(args[0]);
                return if (Ty.eql(to, TP.f64_id)) s.un(.fpext, x, to) else x;
            },
            .fptrunc => return s.narrow(if (Ty.eql(from, TP.f64_id)) args[0] else try s.un(.fpext, args[0], TP.f64_id), to),
            .fpconvert => return s.one(.fptrunc, &.{try s.one(.fpext, &.{args[0]}, from, TP.f64_id)}, TP.f64_id, to),
            .fcopysign => {
                const a = try s.imm(.bit_and, try s.un(.bitcast, args[0], S), 0x7fff, S);
                const b = try s.imm(.bit_and, try s.un(.bitcast, args[1], S), -0x8000, S);
                return s.un(.bitcast, try s.bin(.bit_or, a, b, S), to);
            },
            .fsignbit => return s.cmpImm(.icmp_slt, try s.un(.bitcast, args[0], S), 0),
            .fma => return s.fma(args, to),
            .sitofp, .uitofp => {
                if (f == .i128) {
                    var out: [2]V = undefined;
                    try s.int128(op, args, from, to, &out);
                    return out[0];
                }
                const F = TP.f64_id;
                if (f != .i64 and f != .isize) return s.one(.fptrunc, &.{try s.un(op, args[0], F)}, F, to);
                const I = TP.i64_id;
                const x = if (f == .isize) try s.un(if (op == .sitofp) .sext else .zext, args[0], I) else args[0];
                const neg = try s.cmpImm(.icmp_slt, x, 0);
                const m = if (op == .sitofp) try s.sel(neg, try s.un(.neg, x, I), x, I) else x;
                var r = try s.un(.uitofp, try s.odd53(m), F);
                if (op == .sitofp) r = try s.sel(neg, try s.un(.fneg, r, F), r, F);
                return s.one(.fptrunc, &.{r}, F, to);
            },
            .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating => return s.one(op, &.{try s.one(.fpext, &.{args[0]}, from, TP.f32_id)}, TP.f32_id, to),
            else => {},
        }
        var w: [2]V = undefined;
        for (args, 0..) |a, i| w[i] = try s.one(.fpext, &.{a}, from, wide);
        if (Ty.eql(to, TP.bool_id)) return s.one(op, w[0..args.len], wide, to);
        return s.one(.fptrunc, &.{try s.one(op, w[0..args.len], wide, wide)}, wide, to);
    }

    /// f16 to f32 on integers: rebias the exponent, renormalize subnormals by one subtraction.
    fn extend16(s: *Scalar, x: V) Error!V {
        const I = TP.i32_id;
        const F = TP.f32_id;
        const h = try s.un(.zext, try s.un(.bitcast, x, TP.i16_id), I);
        const m = try s.imm(.bit_and, h, 0x7fff, I);
        const shifted = try s.imm(.shl, m, 13, I);
        const normal = try s.imm(.add, shifted, 112 << 23, I);
        const small = try s.un(.bitcast, try s.imm(.add, shifted, 113 << 23, I), F);
        const sub = try s.un(.bitcast, try s.bin(.fsub, small, try s.un(.bitcast, try s.int(I, 113 << 23), F), F), I);
        var r = try s.sel(try s.cmpImm(.icmp_ult, m, 0x0400), sub, normal, I);
        r = try s.sel(try s.cmpImm(.icmp_eq, m, 0x7c00), try s.int(I, 0x7f800000), r, I);
        r = try s.bin(.bit_or, r, try s.imm(.shl, try s.imm(.lshr, h, 15, I), 31, I), I);
        return s.un(.bitcast, try s.sel(try s.cmpImm(.icmp_ugt, m, 0x7c00), try s.int(I, 0x7fc00000), r, I), F);
    }

    /// f64 to f16 or bf16, nearest even.
    fn narrow(s: *Scalar, x: V, to: Ty) Error!V {
        const I = TP.i64_id;
        const F = TP.f64_id;
        const brain = s.data(to) == .bf16;
        const drop: i128 = if (brain) 45 else 42; // fraction bits that go
        const rebias: i128 = if (brain) (1023 - 127) << 7 else (1023 - 15) << 10;
        const inf: i128 = if (brain) 0x7f80 else 0x7c00;
        const nan: i128 = if (brain) 0x7fc0 else 0x7e00;
        const bits = try s.un(.bitcast, x, I);
        const m = try s.un(.fabs, x, F);
        const mb = try s.un(.bitcast, m, I);
        // Ordinary results: round half to even on the bits; a carry moves into the exponent.
        const up = try s.imm(.add, try s.imm(.bit_and, try s.imm(.lshr, mb, drop, I), 1, I), (@as(i128, 1) << @intCast(drop - 1)) - 1, I);
        const normal = try s.imm(.sub, try s.imm(.lshr, try s.bin(.add, mb, up, I), drop, I), rebias, I);
        // Subnormal results: an addition whose last place is the smallest subnormal rounds.
        const pin: f64 = if (brain) 0x1p-81 else 0x1p28;
        const sub = try s.imm(.sub, try s.un(.bitcast, try s.bin(.fadd, m, try s.f64Of(pin), F), I), @as(i64, @bitCast(pin)), I);
        const least: f64 = if (brain) 0x1p-126 else 0x1p-14;
        const past: f64 = if (brain) 0x1p128 else 0x1p16;
        var r = try s.sel(try s.cmp(.fcmp_olt, m, try s.f64Of(least)), sub, normal, I);
        r = try s.sel(try s.cmp(.fcmp_oge, m, try s.f64Of(past)), try s.int(I, inf), r, I);
        r = try s.bin(.bit_or, r, try s.imm(.shl, try s.imm(.lshr, bits, 63, I), 15, I), I);
        r = try s.sel(try s.un(.fisnan, x, TP.bool_id), try s.int(I, nan), r, I);
        return s.un(.bitcast, try s.un(.trunc, r, TP.i16_id), to);
    }
};

// ---- runtime functions

/// Quotient of two 128-bit integers (divisor not zero): low half returned, high half stored.
/// One or two 128/64 steps with 32-bit digits (Knuth, algorithm D).
const udiv128_text =
    \\func @__hadron_div_step(%u1: i64, %u0: i64, %d: i64) -> i64 {
    \\entry:
    \\    %s = clz %d
    \\    %v = shl %d, %s
    \\    %top = lshr %v, 32
    \\    %uh = zext.i128 %u1
    \\    %ul = zext.i128 %u0
    \\    %u2 = shl %uh, 64
    \\    %u3 = or %u2, %ul
    \\    %sw = zext.i128 %s
    \\    %u = shl %u3, %sw
    \\    %vw = zext.i128 %v
    \\    %n1 = lshr %u, 32
    \\    %h1 = lshr %u, 64
    \\    %h1n = trunc.i64 %h1
    \\    %n1n = trunc.i64 %n1
    \\    %qa = call @__hadron_div_digit(%h1n, %top, %n1n, %v)
    \\    %qaw = zext.i128 %qa
    \\    %pa = mul %qaw, %vw
    \\    %ra = sub %n1, %pa
    \\    %ran = trunc.i64 %ra
    \\    %ras = shl %ra, 32
    \\    %un = trunc.i64 %u
    \\    %u4 = and %un, 4294967295
    \\    %u4w = zext.i128 %u4
    \\    %n0 = or %ras, %u4w
    \\    %n0n = trunc.i64 %n0
    \\    %qb = call @__hadron_div_digit(%ran, %top, %n0n, %v)
    \\    %q1 = shl %qa, 32
    \\    %q = or %q1, %qb
    \\    ret %q
    \\}
    \\func @__hadron_div_digit(%h: i64, %top: i64, %nl: i64, %vl: i64) -> i64 {
    \\entry:
    \\    %v = zext.i128 %vl
    \\    %nh = lshr %h, 32
    \\    %nhw = zext.i128 %nh
    \\    %nh2 = shl %nhw, 64
    \\    %nlw = zext.i128 %nl
    \\    %n = or %nh2, %nlw
    \\    %q0 = udiv %h, %top
    \\    %w0 = zext.i128 %q0
    \\    %p0 = mul %w0, %v
    \\    %c0 = icmp.ugt %p0, %n
    \\    %k0 = booltoint.i64 %c0
    \\    %q1 = sub %q0, %k0
    \\    %w1 = zext.i128 %q1
    \\    %p1 = mul %w1, %v
    \\    %c1 = icmp.ugt %p1, %n
    \\    %k1 = booltoint.i64 %c1
    \\    %q2 = sub %q1, %k1
    \\    ret %q2
    \\}
    \\func @__hadron_umod64(%al: i64, %ah: i64, %b: i64) -> i64 {
    \\entry:
    \\    %c = icmp.ult %ah, %b
    \\    branch %c, step(%ah), reduce
    \\reduce:
    \\    %rh = urem %ah, %b
    \\    jump step(%rh)
    \\step(%h: i64):
    \\    %q = call @__hadron_div_step(%h, %al, %b)
    \\    %p = mul %q, %b
    \\    %r = sub %al, %p
    \\    ret %r
    \\}
    \\func @__hadron_udiv128(%al: i64, %ah: i64, %bl: i64, %bh: i64, %out: ptr) -> i64 {
    \\entry:
    \\    %zero = const.i64 0
    \\    %any = or %ah, %bh
    \\    %c0 = icmp.eq %any, 0
    \\    branch %c0, small, large
    \\small:
    \\    %q0 = udiv %al, %bl
    \\    store %out, %zero
    \\    ret %q0
    \\large:
    \\    %c1 = icmp.eq %bh, 0
    \\    branch %c1, one, two
    \\one:
    \\    %qh = udiv %ah, %bl
    \\    %rh = urem %ah, %bl
    \\    %ql = call @__hadron_div_step(%rh, %al, %bl)
    \\    store %out, %qh
    \\    ret %ql
    \\two:
    \\    %blw = zext.i128 %bl
    \\    %bhw = zext.i128 %bh
    \\    %bh2 = shl %bhw, 64
    \\    %b = or %bh2, %blw
    \\    %alw = zext.i128 %al
    \\    %ahw = zext.i128 %ah
    \\    %ah2 = shl %ahw, 64
    \\    %a = or %ah2, %alw
    \\    %n = clz %bh
    \\    %nw = zext.i128 %n
    \\    %bn = shl %b, %nw
    \\    %v2 = lshr %bn, 64
    \\    %v1 = trunc.i64 %v2
    \\    %half = lshr %a, 1
    \\    %half2 = lshr %half, 64
    \\    %hh = trunc.i64 %half2
    \\    %hl = trunc.i64 %half
    \\    %e = call @__hadron_div_step(%hh, %hl, %v1)
    \\    %ew = zext.i128 %e
    \\    %es = shl %ew, %nw
    \\    %e2 = lshr %es, 63
    \\    %nz = icmp.ne %e2, 0
    \\    %decx = booltoint.i64 %nz
    \\    %dec = zext.i128 %decx
    \\    %q2 = sub %e2, %dec
    \\    %p = mul %q2, %b
    \\    %r = sub %a, %p
    \\    %more = icmp.uge %r, %b
    \\    %incx = booltoint.i64 %more
    \\    %inc = zext.i128 %incx
    \\    %q3 = add %q2, %inc
    \\    %q = trunc.i64 %q3
    \\    store %out, %zero
    \\    ret %q
    \\}
    \\
;

/// Fused multiply-add on integers: the 106-bit product and the addend aligned in 128 bits, with
/// lost bits kept in the lowest one, then one rounding. An infinite addend wins over a finite product
/// that would overflow.
const fma64_text =
    \\func @__hadron_fma64(%x: f64, %y: f64, %z: f64) -> f64 {
    \\entry:
    \\    %zero = const.f64 0.0
    \\    %p = fmul %x, %y
    \\    %fx = fisfinite %x
    \\    %fy = fisfinite %y
    \\    %fz = fisfinite %z
    \\    %f1 = and %fx, %fy
    \\    %f2 = and %f1, %fz
    \\    %nx = fcmp.une %x, %zero
    \\    %ny = fcmp.une %y, %zero
    \\    %n1 = and %nx, %ny
    \\    %ok = and %f2, %n1
    \\    branch %ok, finite, plain
    \\plain:
    \\    %nz = not %fz
    \\    %only = and %f1, %nz
    \\    %first = select %only, %z, %p
    \\    %r0 = fadd %first, %z
    \\    ret %r0
    \\product:
    \\    ret %p
    \\finite:
    \\    %cz = fcmp.oeq %z, %zero
    \\    branch %cz, product, work
    \\work:
    \\    %mx, %ex = call @__hadron_split64(%x)
    \\    %my, %ey = call @__hadron_split64(%y)
    \\    %mz, %ez = call @__hadron_split64(%z)
    \\    %bx = bitcast.i64 %x
    \\    %by = bitcast.i64 %y
    \\    %bz = bitcast.i64 %z
    \\    %sp0 = xor %bx, %by
    \\    %sp = icmp.slt %sp0, 0
    \\    %sd0 = xor %sp0, %bz
    \\    %differ = icmp.slt %sd0, 0
    \\    %wx = zext.i128 %mx
    \\    %wy = zext.i128 %my
    \\    %wz = zext.i128 %mz
    \\    %pp = mul %wx, %wy
    \\    %pm = shl %pp, 20
    \\    %zm = shl %wz, 72
    \\    %pe0 = add %ex, %ey
    \\    %pe = sub %pe0, 20
    \\    %ze = sub %ez, 72
    \\    %d = sub %pe, %ze
    \\    %pbig = icmp.sge %d, 0
    \\    %dn = neg %d
    \\    %ad = select %pbig, %d, %dn
    \\    %adl = icmp.slt %ad, 127
    \\    %c127 = const.i64 127
    \\    %sh = select %adl, %ad, %c127
    \\    %shw = zext.i128 %sh
    \\    %e = select %pbig, %pe, %ze
    \\    %small = select %pbig, %zm, %pm
    \\    %cut = lshr %small, %shw
    \\    %back = shl %cut, %shw
    \\    %lost = icmp.ne %back, %small
    \\    %lostwx = booltoint.i64 %lost
    \\    %lostw = zext.i128 %lostwx
    \\    %sj = or %cut, %lostw
    \\    %a = select %pbig, %pm, %sj
    \\    %b = select %pbig, %sj, %zm
    \\    %bneg = neg %b
    \\    %b2 = select %differ, %bneg, %b
    \\    %sum = add %a, %b2
    \\    %iszero = icmp.eq %sum, 0
    \\    branch %iszero, cancel, round
    \\cancel:
    \\    ret %zero
    \\round:
    \\    %sn = icmp.slt %sum, 0
    \\    %sumn = neg %sum
    \\    %mag = select %sn, %sumn, %sum
    \\    %neg = xor %sp, %sn
    \\    %hi0 = lshr %mag, 64
    \\    %hi = trunc.i64 %hi0
    \\    %lo = trunc.i64 %mag
    \\    %hz = icmp.eq %hi, 0
    \\    %nh = clz %hi
    \\    %nl0 = clz %lo
    \\    %nl = add %nl0, 64
    \\    %n = select %hz, %nl, %nh
    \\    %nw = zext.i128 %n
    \\    %norm = shl %mag, %nw
    \\    %m0w = lshr %norm, 64
    \\    %m0 = trunc.i64 %m0w
    \\    %rest = trunc.i64 %norm
    \\    %rs = icmp.ne %rest, 0
    \\    %rsi = booltoint.i64 %rs
    \\    %m = or %m0, %rsi
    \\    %e1 = sub %e, %n
    \\    %top = add %e1, 127
    \\    %issub = icmp.slt %top, -1022
    \\    %signbit = booltoint.i64 %neg
    \\    %sign = shl %signbit, 63
    \\    branch %issub, tiny, normal
    \\normal:
    \\    %f = uitofp.f64 %m
    \\    %down = const.i64 4323455642275676160
    \\    %downf = bitcast.f64 %down
    \\    %unit = fmul %f, %downf
    \\    %over = icmp.sgt %top, 1023
    \\    %c1023 = const.i64 1023
    \\    %tc = select %over, %c1023, %top
    \\    %tb = add %tc, 1023
    \\    %sb = shl %tb, 52
    \\    %scale = bitcast.f64 %sb
    \\    %r1 = fmul %unit, %scale
    \\    %r2 = fadd %r1, %r1
    \\    %r3 = select %over, %r2, %r1
    \\    %r4 = bitcast.i64 %r3
    \\    %r5 = or %r4, %sign
    \\    %r6 = bitcast.f64 %r5
    \\    ret %r6
    \\tiny:
    \\    %t0 = neg %top
    \\    %t1 = sub %t0, 1013
    \\    %tl = icmp.slt %t1, 63
    \\    %c63 = const.i64 63
    \\    %t = select %tl, %t1, %c63
    \\    %k0 = lshr %m, %t
    \\    %k1 = shl %k0, %t
    \\    %kl = icmp.ne %k1, %m
    \\    %kli = booltoint.i64 %kl
    \\    %k = or %k0, %kli
    \\    %odd0 = lshr %k, 2
    \\    %odd = and %odd0, 1
    \\    %k2 = add %k, %odd
    \\    %k3 = add %k2, 1
    \\    %k4 = lshr %k3, 2
    \\    %k5 = or %k4, %sign
    \\    %k6 = bitcast.f64 %k5
    \\    ret %k6
    \\}
    \\func @__hadron_split64(%x: f64) -> (i64, i64) {
    \\entry:
    \\    %b = bitcast.i64 %x
    \\    %e0 = lshr %b, 52
    \\    %e = and %e0, 2047
    \\    %f = and %b, 4503599627370495
    \\    %n = icmp.ne %e, 0
    \\    %m1 = or %f, 4503599627370496
    \\    %e1 = sub %e, 1075
    \\    %lz = clz %f
    \\    %s0 = sub %lz, 11
    \\    %s = and %s0, 63
    \\    %m2 = shl %f, %s
    \\    %c = const.i64 -1074
    \\    %e2 = sub %c, %s
    \\    %m = select %n, %m1, %m2
    \\    %ee = select %n, %e1, %e2
    \\    ret %m, %ee
    \\}
    \\
;

/// Adds the runtime functions in `h` that `mod` does not define yet.
pub fn addHelpers(gpa: std.mem.Allocator, mod: *module_mod.Module, h: Helpers) Error!void {
    if (h.udiv128) try addText(gpa, mod, udiv128_text);
    if (h.fma64) try addText(gpa, mod, fma64_text);
}

fn addText(gpa: std.mem.Allocator, mod: *module_mod.Module, comptime text: []const u8) Error!void {
    var ctx = context.Context.init(gpa, .{});
    defer ctx.deinit() catch {};
    var diags = diag.DiagnosticBag.init(gpa, 4);
    defer diags.deinit();
    var src = parser.parse(&ctx, "hir 0.1\nmodule @runtime\n" ++ text, &diags) catch |e| switch (e) {
        error.OutOfMemory => return error.OutOfMemory,
        else => unreachable, // constant text, covered by tests
    };
    defer src.deinit();
    const verifier = @import("../hir/verifier.zig");
    verifier.verify(&src, &diags, .{}) catch |e| switch (e) {
        error.OutOfMemory => return error.OutOfMemory,
        else => unreachable,
    };
    for (src.functions.items) |*f| {
        const name = try copySymbol(mod, &src, f.name);
        for (mod.functions.items) |*have| {
            if (ids.SymbolId.eql(have.name, name)) break;
        } else {
            try copyFunction(mod, &src, f, name);
            if (std.mem.eql(u8, src.symbols.resolve(f.name).?, "__hadron_div_step")) mod.div_step = name;
        }
    }
}

fn copySymbol(mod: *module_mod.Module, src: *const module_mod.Module, s: ids.SymbolId) Error!ids.SymbolId {
    if (!s.isValid()) return s;
    return mod.internSymbol(src.symbols.resolve(s).?) catch |e| switch (e) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.ResourceLimitExceeded,
    };
}

/// Copies a function whose types are all built in (equal ids in every module).
fn copyFunction(mod: *module_mod.Module, src: *const module_mod.Module, f: *const module_mod.Function, name: ids.SymbolId) Error!void {
    const a = mod.ctx.allocator;
    var g: module_mod.Function = .{ .name = name, .cc = f.cc, .is_declaration = false, .attrs = f.attrs };
    errdefer g.deinit(a);
    inline for (.{ "params", "param_exts", "result_types", "result_exts", "block_order", "insts", "inst_spans", "inst_extras", "values", "operand_pool", "rich_operand_pool", "result_pool", "edge_arg_pool", "switch_cases", "shuffle_indices" }) |field| {
        try @field(g, field).appendSlice(a, @field(f, field).items);
    }
    try g.value_names.appendNTimes(a, .invalid, f.value_names.items.len);
    try g.block_names.appendNTimes(a, .invalid, f.block_names.items.len);
    for (f.blocks.items) |b| {
        try g.blocks.append(a, .{ .alive = b.alive });
        const nb = &g.blocks.items[g.blocks.items.len - 1];
        try nb.params.appendSlice(a, b.params.items);
        try nb.insts.appendSlice(a, b.insts.items);
    }
    for (g.inst_spans.items) |*sp| sp.* = .{};
    for (g.inst_extras.items) |*x| switch (x.*) {
        .symbol => |s| x.* = .{ .symbol = try copySymbol(mod, src, s) },
        .trap_code => |s| x.* = .{ .trap_code = try copySymbol(mod, src, s) },
        else => {},
    };
    try mod.functions.append(a, g);
    _ = mod.bumpRevision();
}

test "P6.Z3 a 128-bit remainder by a 64-bit number has its own short helper" {
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @m
        \\func @f(%a: i64, %b: i64, %d: i64) -> i64 {
        \\entry:
        \\    %l = zext.i128 %a
        \\    %h = zext.i128 %b
        \\    %s = shl %h, 64
        \\    %n = or %s, %l
        \\    %w = zext.i128 %d
        \\    %r = urem %n, %w
        \\    %t = trunc.i64 %r
        \\    ret %t
        \\}
    ;
    const tgt = target_mod.Target.x86_64_linux;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var m = try parser.parse(&ctx, src, &diags);
    defer m.deinit();
    try verifier.verify(&m, &diags, .{});
    try std.testing.expect(try @import("expand.zig").run(alloc, &m, tgt, features_mod.TargetFeatures.baselineFor(tgt)));
    try verifier.verify(&m, &diags, .{});
    var calls: u32 = 0;
    for (m.functions.items[0].insts.items) |i| calls += @intFromBool(i.alive and opcodes.fromId(i.opcode) == .call);
    try std.testing.expectEqual(@as(u32, 1), calls);
    const N = [_]u64{ 0, 1, 2, 3, 10, 0xffffffff, 0x100000000, 0x100000001, 0x7fffffffffffffff, 0x8000000000000000, 0x8000000000000001, 0xfffffffffffffffe, 0xffffffffffffffff, 0x9e3779b97f4a7c15 };
    for (N) |a| for (N) |b| for (N) |d| {
        var got = try interp.runFunction(alloc, &m, "f", &.{ .{ .i64_val = a }, .{ .i64_val = b }, .{ .i64_val = d } }, .{ .target = tgt });
        defer got.deinit();
        if (d == 0) {
            try std.testing.expect(got.status == .trapped);
        } else try std.testing.expectEqual(@as(u64, @truncate(((@as(u128, b) << 64) | a) % d)), got.status.returned[0].i64_val);
    };
}
