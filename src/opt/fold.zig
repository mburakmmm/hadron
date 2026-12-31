const std = @import("std");
const addr_fold = @import("../target/addr_fold.zig");
const wide_int = @import("../target/wide_int.zig");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const value_mod = @import("../interp/value.zig");
const interp_mod = @import("../interp/interp.zig");
const math_helpers = @import("../target/math_helpers.zig");
const budget_mod = @import("budget.zig");
const use_def_mod = @import("use_def.zig");
const vec_analysis = @import("vec_analysis.zig");

pub const RuntimeValue = value_mod.RuntimeValue;

pub const FoldResult = union(enum) {
    none,
    one: RuntimeValue,
    two: struct {
        a: RuntimeValue,
        b: RuntimeValue,
    },
};

/// Resolves an `Operand` to a `RuntimeValue` if it is a literal or if `lookup` returns a constant for its `ValueId`.
pub fn resolveConstOperand(
    mod: *const module_mod.Module,
    target: target_mod.Target,
    op: module_mod.Operand,
    expected_ty: ids.TypeId,
    ctx: anytype,
    lookupFn: *const fn (@TypeOf(ctx), ids.ValueId) ?RuntimeValue,
) ?RuntimeValue {
    return switch (op) {
        .value => |v| lookupFn(ctx, v),
        .literal => |lit| value_mod.fromLiteralForTarget(lit, expected_ty, &mod.types, target.pointer_bits) catch null,
    };
}

/// Converts a scalar `RuntimeValue` back to a verifier-accepted `module_mod.Literal`.
pub fn runtimeValueToLiteral(rv: RuntimeValue, ty_id: ids.TypeId) ?module_mod.Literal {
    return switch (rv) {
        .bool_val => |b| .{ .boolean = b },
        .i8_val => |v| .{ .int = @as(i128, v) },
        .i16_val => |v| .{ .int = @as(i128, v) },
        .i32_val => |v| .{ .int = @as(i128, v) },
        .i64_val => |v| .{ .int = @as(i128, v) },
        .i128_val => |v| .{ .int = @as(i128, @bitCast(v)) },
        .isize_val => |v| .{ .int = @as(i128, v) },
        .f16_bits => |b| .{ .float_bits = .{ .ty = ty_id, .bits = b } },
        .bf16_bits => |b| .{ .float_bits = .{ .ty = ty_id, .bits = b } },
        .f32_bits => |b| .{ .float_bits = .{ .ty = ty_id, .bits = b } },
        .f64_bits => |b| .{ .float_bits = .{ .ty = ty_id, .bits = b } },
        .ptr_val => |p| if (p.eqlBits(.null_ptr)) .null_ptr else null,
        .fnptr_val, .vec_val, .agg_val => null,
    };
}

/// Evaluates `inst_id` deterministically when its inputs resolve to constants.
/// Trapping instructions (`sdiv`, `udiv`, `srem`, `urem`, `shl`, `lshr`, `ashr`, `*_trap_*`, `fptosi`/`fptoui`)
/// fold ONLY when guaranteed trap-free; trapping inputs return `.none` so observable traps are preserved.
pub fn foldInst(
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    inst_id: ids.InstId,
    target: target_mod.Target,
    ctx: anytype,
    lookupFn: *const fn (@TypeOf(ctx), ids.ValueId) ?RuntimeValue,
) FoldResult {
    const i_idx = inst_id.toIndex() orelse return .none;
    const inst = func.insts.items[i_idx];
    if (!inst.alive) return .none;
    const hop = opcodes.fromId(inst.opcode) orelse return .none;
    const results = func.instResults(inst_id) orelse return .none;
    if (results.len == 0) return .none;

    var scratch: [4]module_mod.Operand = undefined;
    const ops: []const module_mod.Operand = if (func.instRichOperands(inst_id)) |rich|
        rich
    else blk: {
        const v_ops = func.instOperands(inst_id) orelse return .none;
        if (v_ops.len > scratch.len) return .none;
        for (v_ops, 0..) |v, k| scratch[k] = .{ .value = v };
        break :blk scratch[0..v_ops.len];
    };

    const pbits = target.pointer_bits;

    switch (hop) {
        .const_op => {
            const rv = resolveConstOperand(mod, target, ops[0], inst.ty, ctx, lookupFn) orelse return .none;
            return .{ .one = rv };
        },

        .add,
        .sub,
        .mul,
        .bit_and,
        .bit_or,
        .bit_xor,
        .add_checked_s,
        .add_checked_u,
        .sub_checked_s,
        .sub_checked_u,
        .mul_checked_s,
        .mul_checked_u,
        .add_trap_s,
        .add_trap_u,
        .sub_trap_s,
        .sub_trap_u,
        .mul_trap_s,
        .mul_trap_u,
        .add_saturating_s,
        .add_saturating_u,
        .sub_saturating_s,
        .sub_saturating_u,
        .mul_saturating_s,
        .mul_saturating_u,
        .sdiv,
        .udiv,
        .srem,
        .urem,
        .shl,
        .lshr,
        .ashr,
        .rotl,
        .rotr,
        .icmp_eq,
        .icmp_ne,
        .icmp_slt,
        .icmp_sle,
        .icmp_sgt,
        .icmp_sge,
        .icmp_ult,
        .icmp_ule,
        .icmp_ugt,
        .icmp_uge,
        => {
            const pair_ty: ids.TypeId = switch (ops[0]) {
                .value => |v| func.values.items[v.toIndex().?].ty,
                .literal => switch (ops[1]) {
                    .value => |v| func.values.items[v.toIndex().?].ty,
                    .literal => return .none,
                },
            };
            const va = resolveConstOperand(mod, target, ops[0], pair_ty, ctx, lookupFn) orelse return .none;
            const vb = resolveConstOperand(mod, target, ops[1], pair_ty, ctx, lookupFn) orelse return .none;

            if (va == .bool_val) {
                if (vb != .bool_val) return .none;
                const bres: bool = switch (hop) {
                    .bit_and => va.bool_val and vb.bool_val,
                    .bit_or => va.bool_val or vb.bool_val,
                    .bit_xor, .icmp_ne => va.bool_val != vb.bool_val,
                    .icmp_eq => va.bool_val == vb.bool_val,
                    else => return .none,
                };
                return .{ .one = .{ .bool_val = bres } };
            }

            const info_a = interp_mod.unpackIntBitsWide(va, pbits) orelse return .none;
            const raw_b = interp_mod.zeroExtendToU128(vb);
            const eff_ty = interp_mod.effectiveIntTyData(info_a.ty_data, pbits);
            const res = switch (eff_ty) {
                .i8 => interp_mod.execIntBinopTypedWide(u8, i8, hop, info_a.raw, raw_b),
                .i16 => interp_mod.execIntBinopTypedWide(u16, i16, hop, info_a.raw, raw_b),
                .i32 => interp_mod.execIntBinopTypedWide(u32, i32, hop, info_a.raw, raw_b),
                .i64 => interp_mod.execIntBinopTypedWide(u64, i64, hop, info_a.raw, raw_b),
                .i128 => interp_mod.execIntBinopTypedWide(u128, i128, hop, info_a.raw, raw_b),
                else => return .none,
            };
            return switch (res) {
                .one => |raw| .{ .one = interp_mod.packIntValueWide(info_a.ty_data, raw, pbits) },
                .two => |pair| .{ .two = .{
                    .a = interp_mod.packIntValueWide(info_a.ty_data, pair.val, pbits),
                    .b = .{ .bool_val = pair.flag },
                } },
                .cmp => |flag| .{ .one = .{ .bool_val = flag } },
                .trapped => .none,
            };
        },

        .neg, .bit_not, .popcnt, .clz, .ctz, .bswap, .bitrev => {
            const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
            const va = resolveConstOperand(mod, target, ops[0], src_ty, ctx, lookupFn) orelse return .none;
            if (va == .bool_val) {
                if (hop != .bit_not) return .none;
                return .{ .one = .{ .bool_val = !va.bool_val } };
            }
            const info_a = interp_mod.unpackIntBitsWide(va, pbits) orelse return .none;
            const eff_ty = interp_mod.effectiveIntTyData(info_a.ty_data, pbits);
            const raw = switch (eff_ty) {
                .i8 => interp_mod.execIntUnopTypedWide(u8, hop, info_a.raw),
                .i16 => interp_mod.execIntUnopTypedWide(u16, hop, info_a.raw),
                .i32 => interp_mod.execIntUnopTypedWide(u32, hop, info_a.raw),
                .i64 => interp_mod.execIntUnopTypedWide(u64, hop, info_a.raw),
                .i128 => interp_mod.execIntUnopTypedWide(u128, hop, info_a.raw),
                else => return .none,
            };
            return .{ .one = interp_mod.packIntValueWide(info_a.ty_data, raw, pbits) };
        },

        .select => {
            const cond = resolveConstOperand(mod, target, ops[0], types.TypePool.bool_id, ctx, lookupFn) orelse return .none;
            const res_ty = func.values.items[results[0].toIndex().?].ty;
            const chosen_op = if (cond.bool_val) ops[1] else ops[2];
            const cv = resolveConstOperand(mod, target, chosen_op, res_ty, ctx, lookupFn) orelse return .none;
            return .{ .one = cv };
        },

        .fadd, .fsub, .fmul, .fdiv, .fcopysign, .fmin, .fmax, .fminnum, .fmaxnum => {
            const pair_ty: ids.TypeId = switch (ops[0]) {
                .value => |v| func.values.items[v.toIndex().?].ty,
                .literal => switch (ops[1]) {
                    .value => |v| func.values.items[v.toIndex().?].ty,
                    .literal => return .none,
                },
            };
            const va = resolveConstOperand(mod, target, ops[0], pair_ty, ctx, lookupFn) orelse return .none;
            const vb = resolveConstOperand(mod, target, ops[1], pair_ty, ctx, lookupFn) orelse return .none;
            switch (va) {
                .f32_bits => |ab| {
                    const bb = vb.f32_bits;
                    const af: f32 = @bitCast(ab);
                    const bf: f32 = @bitCast(bb);
                    const out_bits: u32 = switch (hop) {
                        .fadd => value_mod.canonicalizeF32(af + bf),
                        .fsub => value_mod.canonicalizeF32(af - bf),
                        .fmul => value_mod.canonicalizeF32(af * bf),
                        .fdiv => value_mod.canonicalizeF32(af / bf),
                        .fcopysign => (ab & 0x7fff_ffff) | (bb & 0x8000_0000),
                        .fmin => value_mod.fminF32(ab, bb, false),
                        .fmax => value_mod.fmaxF32(ab, bb, false),
                        .fminnum => value_mod.fminF32(ab, bb, true),
                        .fmaxnum => value_mod.fmaxF32(ab, bb, true),
                        else => return .none,
                    };
                    return .{ .one = .{ .f32_bits = out_bits } };
                },
                .f64_bits => |ab| {
                    const bb = vb.f64_bits;
                    const af: f64 = @bitCast(ab);
                    const bf: f64 = @bitCast(bb);
                    const out_bits: u64 = switch (hop) {
                        .fadd => value_mod.canonicalizeF64(af + bf),
                        .fsub => value_mod.canonicalizeF64(af - bf),
                        .fmul => value_mod.canonicalizeF64(af * bf),
                        .fdiv => value_mod.canonicalizeF64(af / bf),
                        .fcopysign => (ab & 0x7fff_ffff_ffff_ffff) | (bb & 0x8000_0000_0000_0000),
                        .fmin => value_mod.fminF64(ab, bb, false),
                        .fmax => value_mod.fmaxF64(ab, bb, false),
                        .fminnum => value_mod.fminF64(ab, bb, true),
                        .fmaxnum => value_mod.fmaxF64(ab, bb, true),
                        else => return .none,
                    };
                    return .{ .one = .{ .f64_bits = out_bits } };
                },
                else => return .none,
            }
        },

        .fma => {
            const ty_id = func.values.items[ops[0].value.toIndex().?].ty;
            const va = resolveConstOperand(mod, target, ops[0], ty_id, ctx, lookupFn) orelse return .none;
            const vb = resolveConstOperand(mod, target, ops[1], ty_id, ctx, lookupFn) orelse return .none;
            const vc = resolveConstOperand(mod, target, ops[2], ty_id, ctx, lookupFn) orelse return .none;
            return switch (va) {
                .f32_bits => |ab| .{ .one = .{ .f32_bits = value_mod.canonicalizeF32(@mulAdd(f32, @bitCast(ab), @bitCast(vb.f32_bits), @bitCast(vc.f32_bits))) } },
                .f64_bits => |ab| .{ .one = .{ .f64_bits = value_mod.canonicalizeF64(@mulAdd(f64, @bitCast(ab), @bitCast(vb.f64_bits), @bitCast(vc.f64_bits))) } },
                else => .none,
            };
        },

        .fsqrt, .fneg, .fabs, .ffloor, .fceil, .ftrunc, .froundeven, .fisnan, .fisinf, .fisfinite, .fsignbit => {
            const ty_id = func.values.items[ops[0].value.toIndex().?].ty;
            const val = resolveConstOperand(mod, target, ops[0], ty_id, ctx, lookupFn) orelse return .none;
            return switch (val) {
                .f32_bits => |ab| blk: {
                    const af: f32 = @bitCast(ab);
                    break :blk switch (hop) {
                        .fsqrt => .{ .one = .{ .f32_bits = value_mod.canonicalizeF32(@sqrt(af)) } },
                        .fneg => .{ .one = .{ .f32_bits = ab ^ 0x8000_0000 } },
                        .fabs => .{ .one = .{ .f32_bits = ab & 0x7fff_ffff } },
                        .ffloor => .{ .one = .{ .f32_bits = value_mod.canonicalizeF32(@floor(af)) } },
                        .fceil => .{ .one = .{ .f32_bits = value_mod.canonicalizeF32(@ceil(af)) } },
                        .ftrunc => .{ .one = .{ .f32_bits = value_mod.canonicalizeF32(@trunc(af)) } },
                        .froundeven => .{ .one = .{ .f32_bits = value_mod.roundEvenF32(ab) } },
                        .fisnan => .{ .one = .{ .bool_val = std.math.isNan(af) } },
                        .fisinf => .{ .one = .{ .bool_val = std.math.isInf(af) } },
                        .fisfinite => .{ .one = .{ .bool_val = std.math.isFinite(af) } },
                        .fsignbit => .{ .one = .{ .bool_val = (ab & 0x8000_0000) != 0 } },
                        else => .none,
                    };
                },
                .f64_bits => |ab| blk: {
                    const af: f64 = @bitCast(ab);
                    break :blk switch (hop) {
                        .fsqrt => .{ .one = .{ .f64_bits = value_mod.canonicalizeF64(@sqrt(af)) } },
                        .fneg => .{ .one = .{ .f64_bits = ab ^ 0x8000_0000_0000_0000 } },
                        .fabs => .{ .one = .{ .f64_bits = ab & 0x7fff_ffff_ffff_ffff } },
                        .ffloor => .{ .one = .{ .f64_bits = value_mod.canonicalizeF64(@floor(af)) } },
                        .fceil => .{ .one = .{ .f64_bits = value_mod.canonicalizeF64(@ceil(af)) } },
                        .ftrunc => .{ .one = .{ .f64_bits = value_mod.canonicalizeF64(@trunc(af)) } },
                        .froundeven => .{ .one = .{ .f64_bits = value_mod.roundEvenF64(ab) } },
                        .fisnan => .{ .one = .{ .bool_val = std.math.isNan(af) } },
                        .fisinf => .{ .one = .{ .bool_val = std.math.isInf(af) } },
                        .fisfinite => .{ .one = .{ .bool_val = std.math.isFinite(af) } },
                        .fsignbit => .{ .one = .{ .bool_val = (ab & 0x8000_0000_0000_0000) != 0 } },
                        else => .none,
                    };
                },
                else => .none,
            };
        },

        .fcmp_oeq,
        .fcmp_one,
        .fcmp_olt,
        .fcmp_ole,
        .fcmp_ogt,
        .fcmp_oge,
        .fcmp_ord,
        .fcmp_ueq,
        .fcmp_une,
        .fcmp_ult,
        .fcmp_ule,
        .fcmp_ugt,
        .fcmp_uge,
        .fcmp_uno,
        => {
            const pair_ty: ids.TypeId = switch (ops[0]) {
                .value => |v| func.values.items[v.toIndex().?].ty,
                .literal => switch (ops[1]) {
                    .value => |v| func.values.items[v.toIndex().?].ty,
                    .literal => return .none,
                },
            };
            const va = resolveConstOperand(mod, target, ops[0], pair_ty, ctx, lookupFn) orelse return .none;
            const vb = resolveConstOperand(mod, target, ops[1], pair_ty, ctx, lookupFn) orelse return .none;
            const flag = switch (va) {
                .f32_bits => |ab| interp_mod.execFpCompare(f32, hop, @bitCast(ab), @bitCast(vb.f32_bits)),
                .f64_bits => |ab| interp_mod.execFpCompare(f64, hop, @bitCast(ab), @bitCast(vb.f64_bits)),
                else => return .none,
            };
            return .{ .one = .{ .bool_val = flag } };
        },

        .trunc, .zext, .sext, .booltoint, .inttobool => {
            const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
            const src = resolveConstOperand(mod, target, ops[0], src_ty, ctx, lookupFn) orelse return .none;
            const dst_data = mod.types.get(inst.ty) orelse return .none;
            switch (hop) {
                .trunc, .zext => {
                    if (interp_mod.unpackIntBitsWide(src, pbits) == null) return .none;
                    const raw = interp_mod.zeroExtendToU128(src);
                    return switch (dst_data) {
                        .i8, .i16, .i32, .i64, .i128, .isize => .{ .one = interp_mod.packIntValueWide(dst_data, raw, pbits) },
                        else => .none,
                    };
                },
                .sext => {
                    if (interp_mod.unpackIntBitsWide(src, pbits) == null) return .none;
                    const s_val: u128 = @bitCast(interp_mod.signExtendToI128(src, pbits));
                    return switch (dst_data) {
                        .i8, .i16, .i32, .i64, .i128, .isize => .{ .one = interp_mod.packIntValueWide(dst_data, s_val, pbits) },
                        else => .none,
                    };
                },
                .booltoint => {
                    if (src != .bool_val) return .none;
                    const bit: u128 = if (src.bool_val) 1 else 0;
                    return switch (dst_data) {
                        .i8, .i16, .i32, .i64, .i128, .isize => .{ .one = interp_mod.packIntValueWide(dst_data, bit, pbits) },
                        else => .none,
                    };
                },
                .inttobool => {
                    if (interp_mod.unpackIntBitsWide(src, pbits) == null) return .none;
                    return .{ .one = .{ .bool_val = interp_mod.zeroExtendToU128(src) != 0 } };
                },
                else => return .none,
            }
        },

        .sitofp, .uitofp => {
            const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
            const src = resolveConstOperand(mod, target, ops[0], src_ty, ctx, lookupFn) orelse return .none;
            if (interp_mod.unpackIntBits(src, pbits) == null) return .none;
            const dst_data = mod.types.get(inst.ty) orelse return .none;
            return switch (dst_data) {
                .f32 => .{ .one = .{ .f32_bits = @bitCast(if (hop == .sitofp) @as(f32, @floatFromInt(interp_mod.signExtendToI64(src, pbits))) else @as(f32, @floatFromInt(interp_mod.zeroExtendToU64(src)))) } },
                .f64 => .{ .one = .{ .f64_bits = @bitCast(if (hop == .sitofp) @as(f64, @floatFromInt(interp_mod.signExtendToI64(src, pbits))) else @as(f64, @floatFromInt(interp_mod.zeroExtendToU64(src)))) } },
                else => .none,
            };
        },

        .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating => {
            const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
            const src = resolveConstOperand(mod, target, ops[0], src_ty, ctx, lookupFn) orelse return .none;
            const dst_data = mod.types.get(inst.ty) orelse return .none;
            const eff_dst = interp_mod.effectiveIntTyData(dst_data, pbits);
            const saturating = (hop == .fptosi_saturating or hop == .fptoui_saturating);
            const signed = (hop == .fptosi or hop == .fptosi_saturating);

            const out_raw: u64 = switch (src) {
                .f32_bits => |ab| blk: {
                    const f: f32 = @bitCast(ab);
                    break :blk switch (eff_dst) {
                        .i8 => if (signed) @as(u8, @bitCast(value_mod.fpToSignedInt(f32, i8, f, saturating) catch return .none)) else value_mod.fpToUnsignedInt(f32, u8, f, saturating) catch return .none,
                        .i16 => if (signed) @as(u16, @bitCast(value_mod.fpToSignedInt(f32, i16, f, saturating) catch return .none)) else value_mod.fpToUnsignedInt(f32, u16, f, saturating) catch return .none,
                        .i32 => if (signed) @as(u32, @bitCast(value_mod.fpToSignedInt(f32, i32, f, saturating) catch return .none)) else value_mod.fpToUnsignedInt(f32, u32, f, saturating) catch return .none,
                        .i64 => if (signed) @as(u64, @bitCast(value_mod.fpToSignedInt(f32, i64, f, saturating) catch return .none)) else value_mod.fpToUnsignedInt(f32, u64, f, saturating) catch return .none,
                        else => return .none,
                    };
                },
                .f64_bits => |ab| blk: {
                    const f: f64 = @bitCast(ab);
                    break :blk switch (eff_dst) {
                        .i8 => if (signed) @as(u8, @bitCast(value_mod.fpToSignedInt(f64, i8, f, saturating) catch return .none)) else value_mod.fpToUnsignedInt(f64, u8, f, saturating) catch return .none,
                        .i16 => if (signed) @as(u16, @bitCast(value_mod.fpToSignedInt(f64, i16, f, saturating) catch return .none)) else value_mod.fpToUnsignedInt(f64, u16, f, saturating) catch return .none,
                        .i32 => if (signed) @as(u32, @bitCast(value_mod.fpToSignedInt(f64, i32, f, saturating) catch return .none)) else value_mod.fpToUnsignedInt(f64, u32, f, saturating) catch return .none,
                        .i64 => if (signed) @as(u64, @bitCast(value_mod.fpToSignedInt(f64, i64, f, saturating) catch return .none)) else value_mod.fpToUnsignedInt(f64, u64, f, saturating) catch return .none,
                        else => return .none,
                    };
                },
                else => return .none,
            };
            return .{ .one = interp_mod.packIntValue(dst_data, out_raw, pbits) };
        },

        .fpext, .fptrunc, .fpconvert => {
            const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
            const src = resolveConstOperand(mod, target, ops[0], src_ty, ctx, lookupFn) orelse return .none;
            const dst_data = mod.types.get(inst.ty) orelse return .none;
            if (dst_data == .f128) return .none;
            const rv = interp_mod.evalFpToFpCast(src, dst_data) orelse return .none;
            return .{ .one = rv };
        },

        .bitcast => {
            const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
            const src = resolveConstOperand(mod, target, ops[0], src_ty, ctx, lookupFn) orelse return .none;
            const dst_data = mod.types.get(inst.ty) orelse return .none;
            return switch (src) {
                .i16_val => |v| switch (dst_data) {
                    .f16 => .{ .one = .{ .f16_bits = v } },
                    .bf16 => .{ .one = .{ .bf16_bits = v } },
                    else => .none,
                },
                .f16_bits => |v| if (dst_data == .i16) .{ .one = .{ .i16_val = v } } else if (dst_data == .bf16) .{ .one = .{ .bf16_bits = v } } else .none,
                .bf16_bits => |v| if (dst_data == .i16) .{ .one = .{ .i16_val = v } } else if (dst_data == .f16) .{ .one = .{ .f16_bits = v } } else .none,
                .i32_val => |v| if (dst_data == .f32) .{ .one = .{ .f32_bits = v } } else .none,
                .f32_bits => |v| if (dst_data == .i32) .{ .one = .{ .i32_val = v } } else .none,
                .i64_val => |v| if (dst_data == .f64) .{ .one = .{ .f64_bits = v } } else .none,
                .f64_bits => |v| if (dst_data == .i64) .{ .one = .{ .i64_val = v } } else .none,
                else => .none,
            };
        },

        else => return .none,
    }
}

/// Rewrites single-result `inst_id` in place to `const_op` holding `rv`. Returns false if `rv` cannot be encoded as literal.
pub fn rewriteInstToConst(
    allocator: std.mem.Allocator,
    func: *module_mod.Function,
    inst_id: ids.InstId,
    res_ty: ids.TypeId,
    rv: RuntimeValue,
) error{ IdOverflow, OutOfMemory }!bool {
    const i_idx = inst_id.toIndex() orelse return false;
    const inst = &func.insts.items[i_idx];
    const lit = runtimeValueToLiteral(rv, res_ty) orelse return false;
    if (func.rich_operand_pool.items.len >= std.math.maxInt(u32)) return error.IdOverflow;

    const op_start: u32 = @intCast(func.rich_operand_pool.items.len);
    try func.rich_operand_pool.append(allocator, .{ .literal = lit });

    inst.opcode = opcodes.info(.const_op).id;
    inst.ty = res_ty;
    inst.uses_rich_operands = true;
    inst.operands = .{ .start = op_start, .len = 1 };
    func.inst_extras.items[i_idx] = .none;
    return true;
}

fn noLookup(_: void, _: ids.ValueId) ?RuntimeValue {
    return null;
}

/// The value of a `bool` constant instruction.
/// The `i64` value equal to the low 64 bits of `v`, or of what `v` shifts right by 64.
fn halfOf(mod: *const module_mod.Module, func: *const module_mod.Function, v: ids.ValueId) ?ids.ValueId {
    if (wide_int.lowHalf(func, &mod.types, .{ .value = v })) |l| return l;
    const d = func.values.items[v.toIndex().?].def;
    if (d != .inst_result) return null;
    const inst = func.insts.items[d.inst_result.inst.toIndex().?];
    if (!inst.alive or opcodes.fromId(inst.opcode) != .lshr) return null;
    var buf: [2]module_mod.Operand = undefined;
    const ops = addr_fold.instOps(func, d.inst_result.inst, &buf) orelse return null;
    if ((addr_fold.intConstOf(func, ops[1]) orelse return null) != 64) return null;
    return wide_int.highHalf(func, &mod.types, ops[0]);
}

fn boolConstOf(func: *const module_mod.Function, vid: ids.ValueId) ?bool {
    const v = func.values.items[vid.toIndex().?];
    if (v.def != .inst_result) return null;
    const inst = func.insts.items[v.def.inst_result.inst.toIndex().?];
    if (!inst.alive or opcodes.fromId(inst.opcode) != .const_op) return null;
    const rich = func.instRichOperands(v.def.inst_result.inst) orelse return null;
    return if (rich.len == 1 and rich[0] == .literal and rich[0].literal == .boolean) rich[0].literal.boolean else null;
}

/// `x` and `c` when `v` is `x + c` or `x - c`, the latter as `x + (-c)`.
fn addedConst(
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    v: ids.ValueId,
    ty: ids.TypeId,
    target: target_mod.Target,
    lctx: anytype,
    comptime get: fn (@TypeOf(lctx), ids.ValueId) ?RuntimeValue,
) ?struct { x: ids.ValueId, c: u64 } {
    const def = func.values.items[v.toIndex().?].def;
    if (def != .inst_result) return null;
    const iid = def.inst_result.inst;
    const inst = func.insts.items[iid.toIndex().?];
    if (!inst.alive) return null;
    const op = opcodes.fromId(inst.opcode) orelse return null;
    if (op != .add and op != .sub) return null;
    var buf: [2]module_mod.Operand = undefined;
    const ops = addr_fold.instOps(func, iid, &buf) orelse return null;
    if (ops.len != 2 or ops[0] != .value) return null;
    const c = interp_mod.zeroExtendToU64(resolveConstOperand(mod, target, ops[1], ty, lctx, get) orelse return null);
    return .{ .x = ops[0].value, .c = if (op == .add) c else 0 -% c };
}

/// Bit-exact scalar algebraic peepholes (`x+0`, `x-0`, `x-x`, `x*1`, `x*0`, `x&0`, `x&-1`, `x&x`,
/// `x|0`, `x|x`, `x^0`, `x^x`, shifts/rotates by 0, `sdiv/udiv x, 1`, reflexive `icmp`, `select c, x, x`).
/// Floating-point reassociations or `+ 0.0` / `* 0.0` are strictly excluded to preserve `-0.0` and `NaN` semantics.
pub fn runPeepholes(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func_id: ids.FuncId,
    target: target_mod.Target,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) error{OutOfMemory}!bool {
    const f_idx = func_id.toIndex() orelse return false;
    const func = &mod.functions.items[f_idx];
    if (func.is_declaration) return false;

    const LookupWrap = struct {
        mod: *const module_mod.Module,
        func: *const module_mod.Function,
        target: target_mod.Target,

        fn get(self: @This(), vid: ids.ValueId) ?RuntimeValue {
            const v = self.func.values.items[vid.toIndex().?];
            if (v.def != .inst_result) return null;
            const iid = v.def.inst_result.inst;
            const inst = self.func.insts.items[iid.toIndex().?];
            if (!inst.alive or opcodes.fromId(inst.opcode) != .const_op) return null;
            const rich = self.func.instRichOperands(iid) orelse return null;
            if (rich.len != 1 or rich[0] != .literal) return null;
            return value_mod.fromLiteralForTarget(rich[0].literal, inst.ty, &self.mod.types, self.target.pointer_bits) catch null;
        }
    };
    const lctx = LookupWrap{ .mod = mod, .func = func, .target = target };

    var any_changed = false;
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            if (!budget.consumeVisit(1)) return any_changed;
            const i_idx = iid.toIndex().?;
            const inst = func.insts.items[i_idx];
            if (!inst.alive) continue;
            const hop = opcodes.fromId(inst.opcode) orelse continue;
            if (hop == .const_op) continue;

            // 1. Try direct constant folding if all operands are const_op or literals.
            const res = func.instResults(iid) orelse continue;
            if (res.len == 1) {
                switch (foldInst(mod, func, iid, target, lctx, LookupWrap.get)) {
                    .one => |cv| {
                        const r_ty = func.values.items[res[0].toIndex().?].ty;
                        if (rewriteInstToConst(allocator, func, iid, r_ty, cv) catch false) {
                            _ = budget.consumeRewrite(1);
                            if (remarks) |rl| try rl.record(.{ .pass_id = "O1-PEEP", .func = func_id, .kind = .applied, .reason = "const folded" });
                            any_changed = true;
                            continue;
                        }
                    },
                    else => {},
                }
            }

            if (res.len != 1) continue;
            const res_val = res[0];
            const res_ty = func.values.items[res_val.toIndex().?].ty;
            const ty_data = mod.types.get(res_ty) orelse continue;

            var scratch: [4]module_mod.Operand = undefined;
            const ops: []const module_mod.Operand = if (func.instRichOperands(iid)) |rich|
                rich
            else blk2: {
                const v_ops = func.instOperands(iid) orelse continue;
                if (v_ops.len > scratch.len) continue;
                for (v_ops, 0..) |v, k| scratch[k] = .{ .value = v };
                break :blk2 scratch[0..v_ops.len];
            };

            // P6.Z6: constant offsets from one pointer are one offset; inlining and unrolling stack them.
            // Leaving out the address in between only gives more programs a meaning (HIR.md 6.1).
            if ((hop == .ptrindex or hop == .ptradd) and ops.len == 2 and ops[0] == .value) {
                const c = vec_analysis.constIntOperand(func, ops[1]) orelse continue;
                if (c == 0) {
                    if (!budget.consumeRewrite(1)) continue;
                    _ = use_def_mod.replaceAllUses(func, res_val, ops[0].value);
                    func.insts.items[i_idx].alive = false;
                    any_changed = true;
                    continue;
                }
                const d = vec_analysis.defInst(func, ops[0].value) orelse continue;
                const di = func.insts.items[d.toIndex().?];
                if (opcodes.fromId(di.opcode) != hop or !ids.TypeId.eql(di.ty, inst.ty)) continue;
                var ds: [4]module_mod.Operand = undefined;
                const dops = vec_analysis.instOps(func, d, &ds) orelse continue;
                if (dops.len != 2 or dops[0] != .value) continue;
                const base = dops[0];
                const sum = std.math.add(i64, c, vec_analysis.constIntOperand(func, dops[1]) orelse continue) catch continue;
                // The offset in bytes stays far from the end of any address.
                if (sum < -(1 << 24) or sum > 1 << 24) continue;
                if (func.rich_operand_pool.items.len + 2 > std.math.maxInt(u32) or !budget.consumeRewrite(1)) continue;
                const start: u32 = @intCast(func.rich_operand_pool.items.len);
                try func.rich_operand_pool.appendSlice(allocator, &.{ base, .{ .literal = .{ .int = sum } } });
                func.insts.items[i_idx].operands = .{ .start = start, .len = 2 };
                func.insts.items[i_idx].uses_rich_operands = true;
                any_changed = true;
                continue;
            }

            // 2. Select algebraic simplification: select c, x, x -> x
            if (hop == .select and ops.len == 3) {
                // `select` of a constant condition is one of its arms.
                if (ops[0] == .value) if (boolConstOf(func, ops[0].value)) |cond| {
                    const arm = ops[if (cond) 1 else 2];
                    if (arm == .value and budget.consumeRewrite(1)) {
                        _ = use_def_mod.replaceAllUses(func, res_val, arm.value);
                        func.insts.items[i_idx].alive = false;
                        any_changed = true;
                        continue;
                    }
                };
                if (ops[1] == .value and ops[2] == .value and ids.ValueId.eql(ops[1].value, ops[2].value)) {
                    if (budget.consumeRewrite(1)) {
                        _ = use_def_mod.replaceAllUses(func, res_val, ops[1].value);
                        func.insts.items[i_idx].alive = false;
                        any_changed = true;
                    }
                }
                continue;
            }

            // A half of an `i128` that was built from 64-bit values is one of them.
            if (hop == .trunc and ops.len == 1 and ty_data == .i64 and ops[0] == .value and
                mod.types.get(func.values.items[ops[0].value.toIndex().?].ty).? == .i128)
            {
                if (halfOf(mod, func, ops[0].value)) |v| if (budget.consumeRewrite(1)) {
                    _ = use_def_mod.replaceAllUses(func, res_val, v);
                    func.insts.items[i_idx].alive = false;
                    any_changed = true;
                };
                continue;
            }

            if (ops.len != 2) continue;
            const op_ty: ids.TypeId = switch (ops[0]) {
                .value => |v| func.values.items[v.toIndex().?].ty,
                .literal => switch (ops[1]) {
                    .value => |v| func.values.items[v.toIndex().?].ty,
                    .literal => continue,
                },
            };
            const op_data = mod.types.get(op_ty) orelse continue;

            // Reflexive integer/ptr comparisons (x op x -> true / false).
            if (ops[0] == .value and ops[1] == .value and ids.ValueId.eql(ops[0].value, ops[1].value)) {
                const reflex_bool: ?bool = switch (hop) {
                    .icmp_eq, .icmp_sle, .icmp_sge, .icmp_ule, .icmp_uge, .ptrcmp_eq, .ptrcmp_le, .ptrcmp_ge => true,
                    .icmp_ne, .icmp_slt, .icmp_sgt, .icmp_ult, .icmp_ugt, .ptrcmp_ne, .ptrcmp_lt, .ptrcmp_gt => false,
                    else => null,
                };
                if (reflex_bool) |rb| {
                    // Lane-wise vector comparisons yield `vec<N, bool>`; a scalar bool constant
                    // would change the result type, so only scalar comparisons fold here.
                    if (ty_data == .bool and budget.consumeRewrite(1)) {
                        _ = rewriteInstToConst(allocator, func, iid, types.TypePool.bool_id, .{ .bool_val = rb }) catch false;
                        any_changed = true;
                    }
                    continue;
                }

                // Self identities: x ^ x = 0, x - x = 0, x & x = x, x | x = x.
                switch (hop) {
                    .sub, .bit_xor => if (ty_data == .i8 or ty_data == .i16 or ty_data == .i32 or ty_data == .i64 or ty_data == .isize) {
                        const zero_rv = value_mod.fromLiteralForTarget(.{ .int = 0 }, res_ty, &mod.types, target.pointer_bits) catch null;
                        if (zero_rv) |zv| {
                            if (budget.consumeRewrite(1)) {
                                _ = rewriteInstToConst(allocator, func, iid, res_ty, zv) catch false;
                                any_changed = true;
                            }
                        }
                        continue;
                    },
                    .bit_and, .bit_or => {
                        if (budget.consumeRewrite(1)) {
                            _ = use_def_mod.replaceAllUses(func, res_val, ops[0].value);
                            func.insts.items[i_idx].alive = false;
                            any_changed = true;
                        }
                        continue;
                    },
                    else => {},
                }
            }

            // Integer bit-exact constant identities (exclude floats to preserve NaN/-0.0!).
            const is_int_or_ptr = switch (op_data) {
                .i8, .i16, .i32, .i64, .isize => true,
                else => false,
            };
            if (!is_int_or_ptr) continue;

            const c0 = resolveConstOperand(mod, target, ops[0], op_ty, lctx, LookupWrap.get);
            const c1 = resolveConstOperand(mod, target, ops[1], op_ty, lctx, LookupWrap.get);
            const info_op = if (c1) |cv| interp_mod.unpackIntBits(cv, target.pointer_bits) else if (c0) |cv| interp_mod.unpackIntBits(cv, target.pointer_bits) else null;
            if (info_op == null) continue;
            const all_ones: u64 = value_mod.maskForBits(std.math.maxInt(u64), info_op.?.bits);

            // `(x + a) == b` compares `x`, `(x + a) + b` adds once: no wait for the first sum. Exact
            // because integers wrap.
            if (c1) |rv1| if (ops[0] == .value) switch (hop) {
                .add, .sub, .icmp_eq, .icmp_ne => if (addedConst(mod, func, ops[0].value, op_ty, target, lctx, LookupWrap.get)) |in| {
                    const k = interp_mod.zeroExtendToU64(rv1);
                    const sum = value_mod.maskForBits(if (hop == .add) in.c +% k else k -% in.c, info_op.?.bits);
                    const rv = interp_mod.packIntValue(op_data, sum, target.pointer_bits);
                    const lit = runtimeValueToLiteral(rv, op_ty) orelse continue;
                    if (func.rich_operand_pool.items.len + 2 > std.math.maxInt(u32) or !budget.consumeRewrite(1)) continue;
                    const start: u32 = @intCast(func.rich_operand_pool.items.len);
                    try func.rich_operand_pool.appendSlice(allocator, &.{ .{ .value = in.x }, .{ .literal = lit } });
                    func.insts.items[i_idx].operands = .{ .start = start, .len = 2 };
                    func.insts.items[i_idx].uses_rich_operands = true;
                    any_changed = true;
                    continue;
                },
                else => {},
            };

            var replace_with: ?ids.ValueId = null;
            var const_fold: ?u64 = null;

            if (c1) |rv1| {
                const k = interp_mod.zeroExtendToU64(rv1);
                if (ops[0] == .value) {
                    const x = ops[0].value;
                    switch (hop) {
                        .bit_or => if (k == 0) {
                            replace_with = x;
                        } else if (k == all_ones) {
                            const_fold = all_ones;
                        },
                        .add, .sub, .bit_xor, .shl, .lshr, .ashr, .rotl, .rotr => if (k == 0) {
                            replace_with = x;
                        },
                        .mul, .sdiv, .udiv => if (k == 1) {
                            replace_with = x;
                        } else if (k == 0 and hop == .mul) {
                            const_fold = 0;
                        },
                        .bit_and => if (k == 0) {
                            const_fold = 0;
                        } else if (k == all_ones) {
                            replace_with = x;
                        },
                        else => {},
                    }
                }
            }
            if (replace_with == null and const_fold == null and c0 != null and ops[1] == .value) {
                const k = interp_mod.zeroExtendToU64(c0.?);
                const x = ops[1].value;
                switch (hop) {
                    .add, .bit_xor => if (k == 0) {
                        replace_with = x;
                    },
                    .bit_or => if (k == 0) {
                        replace_with = x;
                    } else if (k == all_ones) {
                        const_fold = all_ones;
                    },
                    .mul => if (k == 1) {
                        replace_with = x;
                    } else if (k == 0) {
                        const_fold = 0;
                    },
                    .bit_and => if (k == 0) {
                        const_fold = 0;
                    } else if (k == all_ones) {
                        replace_with = x;
                    },
                    else => {},
                }
            }

            if (replace_with) |rep| {
                if (budget.consumeRewrite(1)) {
                    _ = use_def_mod.replaceAllUses(func, res_val, rep);
                    func.insts.items[i_idx].alive = false;
                    any_changed = true;
                }
            } else if (const_fold) |cf| {
                if (budget.consumeRewrite(1)) {
                    const rv = interp_mod.packIntValue(ty_data, cf, target.pointer_bits);
                    _ = rewriteInstToConst(allocator, func, iid, res_ty, rv) catch false;
                    any_changed = true;
                }
            }
        }
    }

    if (any_changed) _ = mod.bumpRevision();
    return any_changed;
}

test "exact folding preserves trapping ops and -0.0, and peepholes simplify integer identities" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @fold_test
        \\func @f(%x: i64, %f: f64) -> i64 {
        \\entry:
        \\    %c0 = const.i64 10
        \\    %c1 = const.i64 0
        \\    %trap_div = sdiv %c0, %c1
        \\    %add0 = add %x, 0
        \\    %xorx = xor %add0, %add0
        \\    %mul1 = mul %x, 1
        \\    %c6 = const.i64 6
        \\    %ok_div = sdiv 42, %c6
        \\    %r0 = add %mul1, %ok_div
        \\    %r1 = add %r0, %xorx
        \\    %r2 = add %r1, %trap_div
        \\    ret %r2
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    var budget = budget_mod.WorkBudget.forOptLevel(1);
    var rl = budget_mod.RemarkLog.init(std.testing.allocator, 16);
    defer rl.deinit();

    const changed = try runPeepholes(std.testing.allocator, &mod, @fromBackingInt(0), target_mod.Target.aarch64_macos, &budget, &rl);
    try std.testing.expect(changed);
    try verifier.verify(&mod, &diags, .{});

    // `sdiv 10, 0` must remain an sdiv (trap preserved), while `sdiv 42, %c6` became `const.i64 7`.
    const f = &mod.functions.items[0];
    try std.testing.expectEqual(opcodes.Opcode.sdiv, opcodes.fromId(f.insts.items[2].opcode).?);
    try std.testing.expectEqual(opcodes.Opcode.const_op, opcodes.fromId(f.insts.items[7].opcode).?);
}

test "reflexive vector comparison keeps its vec<N, bool> type (H02 fuzz regression)" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");

    // Found by the native differential fuzzer: `icmp.slt %v, %v` on vectors was rewritten to a
    // scalar `const.bool false`, so `reduce.any` / `vselect` users failed post-opt verification.
    const src =
        \\hir 0.1
        \\module @fold_vec_reflex requires [simd]
        \\func @f(%a: i32) -> i32 {
        \\entry:
        \\    %v = splat.vec<4, i32> %a
        \\    %lt = icmp.slt %v, %v
        \\    %le = icmp.sle %v, %v
        \\    %s = vselect %le, %v, %v
        \\    %any = reduce.any %lt
        \\    %all = reduce.all %le
        \\    %e = extractlane %s, 2
        \\    %b0 = booltoint.i32 %any
        \\    %b1 = booltoint.i32 %all
        \\    %t = add %e, %b0
        \\    %r = add %t, %b1
        \\    ret %r
        \\}
    ;
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    var budget = budget_mod.WorkBudget.forOptLevel(1);
    var rl = budget_mod.RemarkLog.init(std.testing.allocator, 16);
    defer rl.deinit();
    _ = try runPeepholes(std.testing.allocator, &mod, @fromBackingInt(0), target_mod.Target.aarch64_macos, &budget, &rl);
    try verifier.verify(&mod, &diags, .{});

    var out = try interp.runFunction(std.testing.allocator, &mod, "f", &.{.{ .i32_val = 41 }}, .{});
    defer out.deinit();
    try std.testing.expectEqual(@as(u32, 42), out.status.returned[0].i32_val);
}

test "P6.R16a constants added in steps are added once, and a comparison looks through them" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%x: i8) -> i8 {
        \\entry:
        \\    %y = sub %x, 100
        \\    %e = icmp.eq %y, 100
        \\    %z = sub %y, 100
        \\    %l = icmp.slt %y, 5
        \\    %r = select %e, %z, %y
        \\    %q = select %l, %r, %x
        \\    ret %q
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(1);
    try std.testing.expect(try runPeepholes(alloc, &mod, @fromBackingInt(0), target_mod.Target.aarch64_macos, &budget, null));
    try verifier.verify(&mod, &diags, .{});
    const f = &mod.functions.items[0];
    // 100 + 100 = -56 in 8 bits; an ordered comparison may not move.
    for ([_]struct { usize, i128, bool }{ .{ 1, -56, true }, .{ 2, -56, true }, .{ 3, 5, false } }) |w| {
        const ops = f.instRichOperands(f.blocks.items[0].insts.items[w[0]]).?;
        const x = f.blocks.items[0].insts.items[0];
        try std.testing.expectEqual(!w[2], ids.ValueId.eql(ops[0].value, f.instResults(x).?[0]));
        try std.testing.expectEqual(@as(u8, @truncate(@as(u128, @bitCast(w[1])))), @as(u8, @truncate(@as(u128, @bitCast(ops[1].literal.int)))));
    }
}

test "P6.Z6 constant offsets from one pointer are added once" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%p: ptr, %i: isize) -> i32 {
        \\entry:
        \\    %a = ptrindex.i32 %p, 5
        \\    %b = ptrindex.i32 %a, -2
        \\    %c = ptrindex.i32 %b, 0
        \\    %d = ptrindex.i64 %a, 1
        \\    %e = ptrindex.i32 %p, %i
        \\    %g = ptrindex.i32 %e, 4
        \\    %h = ptrindex.i32 %a, 16777216
        \\    %v = load.i32 %c
        \\    %w = load.i32 %d
        \\    %x = load.i32 %g
        \\    %y = load.i32 %h
        \\    %s = add %v, %w
        \\    %t = add %s, %x
        \\    %u = add %t, %y
        \\    ret %u
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    const f = &mod.functions.items[0];
    var at: [11]ids.InstId = undefined;
    @memcpy(&at, f.blocks.items[0].insts.items[0..11]);
    var budget = budget_mod.WorkBudget.forOptLevel(1);
    try std.testing.expect(try runPeepholes(alloc, &mod, @fromBackingInt(0), target_mod.Target.aarch64_macos, &budget, null));
    try verifier.verify(&mod, &diags, .{});
    const base = struct {
        fn of(func: *const module_mod.Function, i: ids.InstId) ids.ValueId {
            var buf: [4]module_mod.Operand = undefined;
            return vec_analysis.instOps(func, i, &buf).?[0].value;
        }
    }.of;
    const p = f.params.items[0];
    // `%b` is `%p + 3`, and `%c` is gone.
    try std.testing.expectEqual(p, base(f, at[1]));
    try std.testing.expectEqual(@as(i128, 3), f.instRichOperands(at[1]).?[1].literal.int);
    try std.testing.expect(!f.insts.items[at[2].toIndex().?].alive);
    try std.testing.expectEqual(f.instResults(at[1]).?[0], base(f, at[7]));
    // Another element size, an index that is not constant, a sum that is too large.
    for ([_]usize{ 3, 5, 6 }, [_]usize{ 0, 4, 0 }) |i, d| try std.testing.expectEqual(f.instResults(at[d]).?[0], base(f, at[i]));
}
