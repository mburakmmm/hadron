const std = @import("std");
const builtin = @import("builtin");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("target.zig");
const features_mod = @import("features.zig");

pub const canonical_f16_nan: u16 = 0x7e00;
pub const canonical_bf16_nan: u16 = 0x7fc0;
pub const canonical_f32_nan: u32 = 0x7fc0_0000;
pub const canonical_f64_nan: u64 = 0x7ff8_0000_0000_0000;

pub fn f16IsNan(bits: u16) bool {
    return (bits & 0x7fff) > 0x7c00;
}

pub fn f16IsInf(bits: u16) bool {
    return (bits & 0x7fff) == 0x7c00;
}

pub fn f16IsFinite(bits: u16) bool {
    return (bits & 0x7c00) != 0x7c00;
}

pub fn bf16IsNan(bits: u16) bool {
    return (bits & 0x7fff) > 0x7f80;
}

pub fn bf16IsInf(bits: u16) bool {
    return (bits & 0x7fff) == 0x7f80;
}

pub fn bf16IsFinite(bits: u16) bool {
    return (bits & 0x7f80) != 0x7f80;
}

/// Exact lossless conversion from IEEE-754 binary16 to binary32 bit pattern,
/// canonicalizing NaNs and preserving signed zeros and subnormals.
pub fn f16ToF32Bits(h: u16) u32 {
    const sign: u32 = @as(u32, h & 0x8000) << 16;
    const exp: u32 = (h >> 10) & 0x1f;
    const frac: u32 = h & 0x03ff;

    if (exp == 0x1f) {
        if (frac != 0) return canonical_f32_nan;
        return sign | 0x7f80_0000;
    }
    if (exp == 0) {
        if (frac == 0) return sign;
        // Subnormal: normalize 10-bit fraction so leading 1 becomes implicit bit.
        const lz: u5 = @intCast(@clz(@as(u16, @intCast(frac))));
        // bit 9 is frac MSB -> clz(0x0200)=6, shift to bit 10 = lz - 5
        const shift: u5 = lz - 5;
        const norm_frac: u32 = (frac << shift) & 0x03ff;
        const f32_exp: u32 = 127 - 14 - @as(u32, shift);
        return sign | (f32_exp << 23) | (norm_frac << 13);
    }
    const f32_exp: u32 = exp + (127 - 15);
    return sign | (f32_exp << 23) | (frac << 13);
}

/// Exact round-to-nearest-even conversion from IEEE-754 binary32 to binary16 bit pattern.
pub fn f32BitsToF16(bits: u32) u16 {
    const sign: u16 = @truncate((bits >> 16) & 0x8000);
    const exp32: i32 = @intCast((bits >> 23) & 0xff);
    const frac32: u32 = bits & 0x007f_ffff;

    if (exp32 == 0xff) {
        if (frac32 != 0) return canonical_f16_nan;
        return sign | 0x7c00;
    }
    if (exp32 == 0) return sign; // +-0 and f32 subnormals < 2^-126 -> +-0 in f16

    const exp16: i32 = exp32 - (127 - 15);
    if (exp16 >= 31) return sign | 0x7c00;

    if (exp16 >= 1) {
        const frac10: u32 = frac32 >> 13;
        const rem: u32 = frac32 & ((@as(u32, 1) << 13) - 1);
        const half: u32 = @as(u32, 1) << 12;
        const round_up = (rem > half) or (rem == half and (frac10 & 1) != 0);
        const mag: u16 = (@as(u16, @intCast(exp16)) << 10) + @as(u16, @intCast(frac10)) + @intFromBool(round_up);
        return sign | mag;
    }

    if (exp16 < -10) return sign;
    const sig24: u32 = (@as(u32, 1) << 23) | frac32;
    const shift: u5 = @intCast(14 + (-exp16));
    const mant_sub: u32 = sig24 >> shift;
    const rem: u32 = sig24 & ((@as(u32, 1) << shift) - 1);
    const half: u32 = @as(u32, 1) << (shift - 1);
    const round_up = (rem > half) or (rem == half and (mant_sub & 1) != 0);
    const mag: u16 = @as(u16, @intCast(mant_sub)) + @intFromBool(round_up);
    return sign | mag;
}

/// Exact lossless conversion from bfloat16 to IEEE-754 binary32 bit pattern.
pub fn bf16ToF32Bits(b: u16) u32 {
    if (bf16IsNan(b)) return canonical_f32_nan;
    return @as(u32, b) << 16;
}

/// Exact round-to-nearest-even conversion from IEEE-754 binary32 to bfloat16 bit pattern.
pub fn f32BitsToBf16(bits: u32) u16 {
    const exp32: u32 = (bits >> 23) & 0xff;
    const frac32: u32 = bits & 0x007f_ffff;
    if (exp32 == 0xff) {
        if (frac32 != 0) return canonical_bf16_nan;
        return @truncate(bits >> 16);
    }
    const bias: u32 = 0x7fff + ((bits >> 16) & 1);
    return @truncate((bits +% bias) >> 16);
}

/// Exact lossless widening from binary16 to IEEE-754 binary64 bit pattern.
pub fn f16ToF64Bits(h: u16) u64 {
    if (f16IsNan(h)) return canonical_f64_nan;
    const f32_val: f32 = @bitCast(f16ToF32Bits(h));
    const f64_val: f64 = @floatCast(f32_val);
    return @bitCast(f64_val);
}

/// Exact lossless widening from bfloat16 to IEEE-754 binary64 bit pattern.
pub fn bf16ToF64Bits(b: u16) u64 {
    if (bf16IsNan(b)) return canonical_f64_nan;
    const f32_val: f32 = @bitCast(bf16ToF32Bits(b));
    const f64_val: f64 = @floatCast(f32_val);
    return @bitCast(f64_val);
}

/// Direct single-rounding conversion from IEEE-754 binary64 to binary16 (never double-rounds via f32).
pub fn f64BitsToF16(bits: u64) u16 {
    const sign: u16 = @truncate((bits >> 48) & 0x8000);
    const exp64: i32 = @intCast((bits >> 52) & 0x7ff);
    const frac64: u64 = bits & 0x000f_ffff_ffff_ffff;

    if (exp64 == 0x7ff) {
        if (frac64 != 0) return canonical_f16_nan;
        return sign | 0x7c00;
    }
    if (exp64 == 0) return sign;

    const exp16: i32 = exp64 - (1023 - 15);
    if (exp16 >= 31) return sign | 0x7c00;

    if (exp16 >= 1) {
        const frac10: u64 = frac64 >> 42;
        const rem: u64 = frac64 & ((@as(u64, 1) << 42) - 1);
        const half: u64 = @as(u64, 1) << 41;
        const round_up = (rem > half) or (rem == half and (frac10 & 1) != 0);
        const mag: u16 = (@as(u16, @intCast(exp16)) << 10) + @as(u16, @intCast(frac10)) + @intFromBool(round_up);
        return sign | mag;
    }

    if (exp16 < -10) return sign;
    const sig53: u64 = (@as(u64, 1) << 52) | frac64;
    const shift: u6 = @intCast(43 + (-exp16));
    const mant_sub: u64 = sig53 >> shift;
    const rem: u64 = sig53 & ((@as(u64, 1) << shift) - 1);
    const half: u64 = @as(u64, 1) << (shift - 1);
    const round_up = (rem > half) or (rem == half and (mant_sub & 1) != 0);
    const mag: u16 = @as(u16, @intCast(mant_sub)) + @intFromBool(round_up);
    return sign | mag;
}

/// Direct single-rounding conversion from IEEE-754 binary64 to bfloat16 (never double-rounds via f32).
pub fn f64BitsToBf16(bits: u64) u16 {
    const sign: u16 = @truncate((bits >> 48) & 0x8000);
    const exp64: i32 = @intCast((bits >> 52) & 0x7ff);
    const frac64: u64 = bits & 0x000f_ffff_ffff_ffff;

    if (exp64 == 0x7ff) {
        if (frac64 != 0) return canonical_bf16_nan;
        return sign | 0x7f80;
    }
    if (exp64 == 0) return sign;

    const exp8: i32 = exp64 - (1023 - 127);
    if (exp8 >= 255) return sign | 0x7f80;

    if (exp8 >= 1) {
        const frac7: u64 = frac64 >> 45;
        const rem: u64 = frac64 & ((@as(u64, 1) << 45) - 1);
        const half: u64 = @as(u64, 1) << 44;
        const round_up = (rem > half) or (rem == half and (frac7 & 1) != 0);
        const mag: u16 = (@as(u16, @intCast(exp8)) << 7) + @as(u16, @intCast(frac7)) + @intFromBool(round_up);
        return sign | mag;
    }

    if (exp8 < -7) return sign;
    const sig53: u64 = (@as(u64, 1) << 52) | frac64;
    const shift: u6 = @intCast(46 + (-exp8));
    const mant_sub: u64 = sig53 >> shift;
    const rem: u64 = sig53 & ((@as(u64, 1) << shift) - 1);
    const half: u64 = @as(u64, 1) << (shift - 1);
    const round_up = (rem > half) or (rem == half and (mant_sub & 1) != 0);
    const mag: u16 = @as(u16, @intCast(mant_sub)) + @intFromBool(round_up);
    return sign | mag;
}

pub fn f16ToBf16(h: u16) u16 {
    if (f16IsNan(h)) return canonical_bf16_nan;
    return f32BitsToBf16(f16ToF32Bits(h));
}

pub fn bf16ToF16(b: u16) u16 {
    if (bf16IsNan(b)) return canonical_f16_nan;
    return f32BitsToF16(bf16ToF32Bits(b));
}

pub fn f16MinMax(a: u16, b: u16, is_max: bool, is_num: bool) u16 {
    const a_nan = f16IsNan(a);
    const b_nan = f16IsNan(b);
    if (a_nan or b_nan) {
        if (!is_num or (a_nan and b_nan)) return canonical_f16_nan;
        return if (a_nan) b else a;
    }
    const af: f64 = @bitCast(f16ToF64Bits(a));
    const bf: f64 = @bitCast(f16ToF64Bits(b));
    if (af == 0.0 and bf == 0.0) {
        if (is_max) {
            return if ((a & 0x8000) == 0) a else b;
        }
        return if ((a & 0x8000) != 0) a else b;
    }
    return if (is_max) (if (af > bf) a else b) else (if (af < bf) a else b);
}

pub fn bf16MinMax(a: u16, b: u16, is_max: bool, is_num: bool) u16 {
    const a_nan = bf16IsNan(a);
    const b_nan = bf16IsNan(b);
    if (a_nan or b_nan) {
        if (!is_num or (a_nan and b_nan)) return canonical_bf16_nan;
        return if (a_nan) b else a;
    }
    const af: f64 = @bitCast(bf16ToF64Bits(a));
    const bf: f64 = @bitCast(bf16ToF64Bits(b));
    if (af == 0.0 and bf == 0.0) {
        if (is_max) {
            return if ((a & 0x8000) == 0) a else b;
        }
        return if ((a & 0x8000) != 0) a else b;
    }
    return if (is_max) (if (af > bf) a else b) else (if (af < bf) a else b);
}

fn roundEvenF64Bits(bits: u64) u64 {
    const x: f64 = @bitCast(bits);
    if (std.math.isNan(x)) return canonical_f64_nan;
    if (std.math.isInf(x) or x == 0.0) return bits;
    const ax = @abs(x);
    if (ax >= 4503599627370496.0) return bits;
    const fl = @floor(ax);
    const frac = ax - fl;
    const res_abs: f64 = if (frac > 0.5)
        fl + 1.0
    else if (frac < 0.5)
        fl
    else if (@rem(fl, 2.0) == 0.0)
        fl
    else
        fl + 1.0;
    const res_bits: u64 = @bitCast(res_abs);
    return (bits & 0x8000_0000_0000_0000) | (res_bits & 0x7fff_ffff_ffff_ffff);
}

pub fn f16RoundEven(h: u16) u16 {
    if (f16IsNan(h)) return canonical_f16_nan;
    const widened = f16ToF64Bits(h);
    return f64BitsToF16(roundEvenF64Bits(widened));
}

pub fn bf16RoundEven(b: u16) u16 {
    if (bf16IsNan(b)) return canonical_bf16_nan;
    const widened = bf16ToF64Bits(b);
    return f64BitsToBf16(roundEvenF64Bits(widened));
}

// ============================================================================
// Runtime Math & Legalization Helper Registry (Architecture §6)
// ============================================================================

pub const PrecisionContract = enum {
    exact_ieee,
    correctly_rounded_0_5_ulp,
    ulp_bounded,
    unsupported,
};

pub const HelperEffect = enum {
    pure,
    trapping,
};

pub const HelperId = enum(u16) {
    // IEEE binary16 / bfloat16 exact conversions
    f16_to_f32 = 1,
    f32_to_f16 = 2,
    bf16_to_f32 = 3,
    f32_to_bf16 = 4,
    f16_to_bf16 = 5,
    bf16_to_f16 = 6,
    f16_to_f64 = 7,
    f64_to_f16 = 8,
    bf16_to_f64 = 9,
    f64_to_bf16 = 10,

    // 128-bit integer runtime helpers
    i128_mul = 20,
    i128_sdiv = 21,
    i128_udiv = 22,
    i128_srem = 23,
    i128_urem = 24,
    i128_shl = 25,
    i128_lshr = 26,
    i128_ashr = 27,

    // Strict FP & FMA contracts
    f32_fma_strict = 40,
    f64_fma_strict = 41,
    f64_sqrt_strict = 42,
    f64_roundeven_strict = 43,

    // Reserved / explicitly unsupported strict transcendentals and f128
    f32_sin_strict = 100,
    f64_sin_strict = 101,
    f32_cos_strict = 102,
    f64_cos_strict = 103,
    f32_exp_strict = 104,
    f64_exp_strict = 105,
    f32_log_strict = 106,
    f64_log_strict = 107,
    f32_pow_strict = 108,
    f64_pow_strict = 109,
    f128_arith = 110,
};

pub const HelperSpec = struct {
    id: HelperId,
    symbol: []const u8,
    version: u32,
    signature: []const u8,
    effect: HelperEffect,
    contract: PrecisionContract,
    max_ulp: ?f32,
    required_feature: ?[]const u8,
    provider: []const u8,
    available: bool,
};

pub fn specOf(id: HelperId) HelperSpec {
    return switch (id) {
        .f16_to_f32 => .{ .id = id, .symbol = "__hadron_rt_f16_to_f32_v1", .version = 1, .signature = "(f16) -> f32", .effect = .pure, .contract = .exact_ieee, .max_ulp = 0.0, .required_feature = null, .provider = "hadron_softfp", .available = true },
        .f32_to_f16 => .{ .id = id, .symbol = "__hadron_rt_f32_to_f16_v1", .version = 1, .signature = "(f32) -> f16", .effect = .pure, .contract = .correctly_rounded_0_5_ulp, .max_ulp = 0.5, .required_feature = null, .provider = "hadron_softfp", .available = true },
        .bf16_to_f32 => .{ .id = id, .symbol = "__hadron_rt_bf16_to_f32_v1", .version = 1, .signature = "(bf16) -> f32", .effect = .pure, .contract = .exact_ieee, .max_ulp = 0.0, .required_feature = null, .provider = "hadron_softfp", .available = true },
        .f32_to_bf16 => .{ .id = id, .symbol = "__hadron_rt_f32_to_bf16_v1", .version = 1, .signature = "(f32) -> bf16", .effect = .pure, .contract = .correctly_rounded_0_5_ulp, .max_ulp = 0.5, .required_feature = null, .provider = "hadron_softfp", .available = true },
        .f16_to_bf16 => .{ .id = id, .symbol = "__hadron_rt_f16_to_bf16_v1", .version = 1, .signature = "(f16) -> bf16", .effect = .pure, .contract = .correctly_rounded_0_5_ulp, .max_ulp = 0.5, .required_feature = null, .provider = "hadron_softfp", .available = true },
        .bf16_to_f16 => .{ .id = id, .symbol = "__hadron_rt_bf16_to_f16_v1", .version = 1, .signature = "(bf16) -> f16", .effect = .pure, .contract = .correctly_rounded_0_5_ulp, .max_ulp = 0.5, .required_feature = null, .provider = "hadron_softfp", .available = true },
        .f16_to_f64 => .{ .id = id, .symbol = "__hadron_rt_f16_to_f64_v1", .version = 1, .signature = "(f16) -> f64", .effect = .pure, .contract = .exact_ieee, .max_ulp = 0.0, .required_feature = null, .provider = "hadron_softfp", .available = true },
        .f64_to_f16 => .{ .id = id, .symbol = "__hadron_rt_f64_to_f16_v1", .version = 1, .signature = "(f64) -> f16", .effect = .pure, .contract = .correctly_rounded_0_5_ulp, .max_ulp = 0.5, .required_feature = null, .provider = "hadron_softfp", .available = true },
        .bf16_to_f64 => .{ .id = id, .symbol = "__hadron_rt_bf16_to_f64_v1", .version = 1, .signature = "(bf16) -> f64", .effect = .pure, .contract = .exact_ieee, .max_ulp = 0.0, .required_feature = null, .provider = "hadron_softfp", .available = true },
        .f64_to_bf16 => .{ .id = id, .symbol = "__hadron_rt_f64_to_bf16_v1", .version = 1, .signature = "(f64) -> bf16", .effect = .pure, .contract = .correctly_rounded_0_5_ulp, .max_ulp = 0.5, .required_feature = null, .provider = "hadron_softfp", .available = true },

        .i128_mul => .{ .id = id, .symbol = "__hadron_rt_i128_mul_v1", .version = 1, .signature = "(i128, i128) -> i128", .effect = .pure, .contract = .exact_ieee, .max_ulp = null, .required_feature = null, .provider = "hadron_int128", .available = true },
        .i128_sdiv => .{ .id = id, .symbol = "__hadron_rt_i128_sdiv_v1", .version = 1, .signature = "(i128, i128) -> i128", .effect = .trapping, .contract = .exact_ieee, .max_ulp = null, .required_feature = null, .provider = "hadron_int128", .available = true },
        .i128_udiv => .{ .id = id, .symbol = "__hadron_rt_i128_udiv_v1", .version = 1, .signature = "(i128, i128) -> i128", .effect = .trapping, .contract = .exact_ieee, .max_ulp = null, .required_feature = null, .provider = "hadron_int128", .available = true },
        .i128_srem => .{ .id = id, .symbol = "__hadron_rt_i128_srem_v1", .version = 1, .signature = "(i128, i128) -> i128", .effect = .trapping, .contract = .exact_ieee, .max_ulp = null, .required_feature = null, .provider = "hadron_int128", .available = true },
        .i128_urem => .{ .id = id, .symbol = "__hadron_rt_i128_urem_v1", .version = 1, .signature = "(i128, i128) -> i128", .effect = .trapping, .contract = .exact_ieee, .max_ulp = null, .required_feature = null, .provider = "hadron_int128", .available = true },
        .i128_shl => .{ .id = id, .symbol = "__hadron_rt_i128_shl_v1", .version = 1, .signature = "(i128, i128) -> i128", .effect = .trapping, .contract = .exact_ieee, .max_ulp = null, .required_feature = null, .provider = "hadron_int128", .available = true },
        .i128_lshr => .{ .id = id, .symbol = "__hadron_rt_i128_lshr_v1", .version = 1, .signature = "(i128, i128) -> i128", .effect = .trapping, .contract = .exact_ieee, .max_ulp = null, .required_feature = null, .provider = "hadron_int128", .available = true },
        .i128_ashr => .{ .id = id, .symbol = "__hadron_rt_i128_ashr_v1", .version = 1, .signature = "(i128, i128) -> i128", .effect = .trapping, .contract = .exact_ieee, .max_ulp = null, .required_feature = null, .provider = "hadron_int128", .available = true },

        .f32_fma_strict => .{ .id = id, .symbol = "__hadron_rt_f32_fma_strict_v1", .version = 1, .signature = "(f32, f32, f32) -> f32", .effect = .pure, .contract = .correctly_rounded_0_5_ulp, .max_ulp = 0.5, .required_feature = "fma", .provider = "target_hw_fma", .available = true },
        .f64_fma_strict => .{ .id = id, .symbol = "__hadron_rt_f64_fma_strict_v1", .version = 1, .signature = "(f64, f64, f64) -> f64", .effect = .pure, .contract = .correctly_rounded_0_5_ulp, .max_ulp = 0.5, .required_feature = "fma", .provider = "target_hw_fma", .available = true },
        .f64_sqrt_strict => .{ .id = id, .symbol = "__hadron_rt_f64_sqrt_strict_v1", .version = 1, .signature = "(f64) -> f64", .effect = .pure, .contract = .correctly_rounded_0_5_ulp, .max_ulp = 0.5, .required_feature = null, .provider = "target_hw_ieee", .available = true },
        .f64_roundeven_strict => .{ .id = id, .symbol = "__hadron_rt_f64_roundeven_strict_v1", .version = 1, .signature = "(f64) -> f64", .effect = .pure, .contract = .exact_ieee, .max_ulp = 0.0, .required_feature = null, .provider = "target_hw_ieee", .available = true },

        .f32_sin_strict => .{ .id = id, .symbol = "__hadron_rt_f32_sin_strict_v1", .version = 1, .signature = "(f32) -> f32", .effect = .pure, .contract = .unsupported, .max_ulp = null, .required_feature = null, .provider = "unavailable", .available = false },
        .f64_sin_strict => .{ .id = id, .symbol = "__hadron_rt_f64_sin_strict_v1", .version = 1, .signature = "(f64) -> f64", .effect = .pure, .contract = .unsupported, .max_ulp = null, .required_feature = null, .provider = "unavailable", .available = false },
        .f32_cos_strict => .{ .id = id, .symbol = "__hadron_rt_f32_cos_strict_v1", .version = 1, .signature = "(f32) -> f32", .effect = .pure, .contract = .unsupported, .max_ulp = null, .required_feature = null, .provider = "unavailable", .available = false },
        .f64_cos_strict => .{ .id = id, .symbol = "__hadron_rt_f64_cos_strict_v1", .version = 1, .signature = "(f64) -> f64", .effect = .pure, .contract = .unsupported, .max_ulp = null, .required_feature = null, .provider = "unavailable", .available = false },
        .f32_exp_strict => .{ .id = id, .symbol = "__hadron_rt_f32_exp_strict_v1", .version = 1, .signature = "(f32) -> f32", .effect = .pure, .contract = .unsupported, .max_ulp = null, .required_feature = null, .provider = "unavailable", .available = false },
        .f64_exp_strict => .{ .id = id, .symbol = "__hadron_rt_f64_exp_strict_v1", .version = 1, .signature = "(f64) -> f64", .effect = .pure, .contract = .unsupported, .max_ulp = null, .required_feature = null, .provider = "unavailable", .available = false },
        .f32_log_strict => .{ .id = id, .symbol = "__hadron_rt_f32_log_strict_v1", .version = 1, .signature = "(f32) -> f32", .effect = .pure, .contract = .unsupported, .max_ulp = null, .required_feature = null, .provider = "unavailable", .available = false },
        .f64_log_strict => .{ .id = id, .symbol = "__hadron_rt_f64_log_strict_v1", .version = 1, .signature = "(f64) -> f64", .effect = .pure, .contract = .unsupported, .max_ulp = null, .required_feature = null, .provider = "unavailable", .available = false },
        .f32_pow_strict => .{ .id = id, .symbol = "__hadron_rt_f32_pow_strict_v1", .version = 1, .signature = "(f32, f32) -> f32", .effect = .pure, .contract = .unsupported, .max_ulp = null, .required_feature = null, .provider = "unavailable", .available = false },
        .f64_pow_strict => .{ .id = id, .symbol = "__hadron_rt_f64_pow_strict_v1", .version = 1, .signature = "(f64, f64) -> f64", .effect = .pure, .contract = .unsupported, .max_ulp = null, .required_feature = null, .provider = "unavailable", .available = false },
        .f128_arith => .{ .id = id, .symbol = "__hadron_rt_f128_arith_v1", .version = 1, .signature = "(f128) -> f128", .effect = .pure, .contract = .unsupported, .max_ulp = null, .required_feature = null, .provider = "unavailable", .available = false },
    };
}

/// Resolves reserved strict transcendental intrinsic/helper names so callers
/// never fall back silently to host libm with unknown accuracy or errno effects.
pub fn lookupStrictTranscendental(name: []const u8) ?HelperSpec {
    const Map = struct {
        name: []const u8,
        id: HelperId,
    };
    const entries = [_]Map{
        .{ .name = "hadron.math.sin.f32", .id = .f32_sin_strict },
        .{ .name = "hadron.math.sin.f64", .id = .f64_sin_strict },
        .{ .name = "hadron.math.cos.f32", .id = .f32_cos_strict },
        .{ .name = "hadron.math.cos.f64", .id = .f64_cos_strict },
        .{ .name = "hadron.math.exp.f32", .id = .f32_exp_strict },
        .{ .name = "hadron.math.exp.f64", .id = .f64_exp_strict },
        .{ .name = "hadron.math.log.f32", .id = .f32_log_strict },
        .{ .name = "hadron.math.log.f64", .id = .f64_log_strict },
        .{ .name = "hadron.math.pow.f32", .id = .f32_pow_strict },
        .{ .name = "hadron.math.pow.f64", .id = .f64_pow_strict },
        .{ .name = "__hadron_rt_f32_sin_strict_v1", .id = .f32_sin_strict },
        .{ .name = "__hadron_rt_f64_sin_strict_v1", .id = .f64_sin_strict },
        .{ .name = "__hadron_rt_f32_cos_strict_v1", .id = .f32_cos_strict },
        .{ .name = "__hadron_rt_f64_cos_strict_v1", .id = .f64_cos_strict },
        .{ .name = "__hadron_rt_f32_exp_strict_v1", .id = .f32_exp_strict },
        .{ .name = "__hadron_rt_f64_exp_strict_v1", .id = .f64_exp_strict },
        .{ .name = "__hadron_rt_f32_log_strict_v1", .id = .f32_log_strict },
        .{ .name = "__hadron_rt_f64_log_strict_v1", .id = .f64_log_strict },
        .{ .name = "__hadron_rt_f32_pow_strict_v1", .id = .f32_pow_strict },
        .{ .name = "__hadron_rt_f64_pow_strict_v1", .id = .f64_pow_strict },
    };
    for (entries) |entry| {
        if (std.mem.eql(u8, name, entry.name)) return specOf(entry.id);
    }
    return null;
}

pub const UnsupportedEntry = struct {
    op: opcodes.Opcode,
    ty: types.TypeData,
    reason: []const u8,
};

pub const DependencyReport = struct {
    helpers: std.ArrayList(HelperId) = .empty,
    unsupported: std.ArrayList(UnsupportedEntry) = .empty,

    pub fn deinit(self: *DependencyReport, allocator: std.mem.Allocator) void {
        self.helpers.deinit(allocator);
        self.unsupported.deinit(allocator);
    }

    pub fn hasUnsupported(self: *const DependencyReport) bool {
        return self.unsupported.items.len != 0;
    }

    fn recordHelper(self: *DependencyReport, allocator: std.mem.Allocator, id: HelperId) !void {
        for (self.helpers.items) |existing| {
            if (existing == id) return;
        }
        try self.helpers.append(allocator, id);
    }

    fn recordUnsupported(
        self: *DependencyReport,
        allocator: std.mem.Allocator,
        op: opcodes.Opcode,
        ty: types.TypeData,
        reason: []const u8,
    ) !void {
        try self.unsupported.append(allocator, .{ .op = op, .ty = ty, .reason = reason });
    }

    /// Analyzes a verified HIR module for target math/numeric runtime helpers and
    /// explicitly rejected precisions/operations.
    pub fn analyzeModule(
        allocator: std.mem.Allocator,
        target: target_mod.Target,
        features: features_mod.TargetFeatures,
        mod: *const module_mod.Module,
    ) !DependencyReport {
        var report: DependencyReport = .{};
        errdefer report.deinit(allocator);

        for (mod.functions.items) |*func| {
            if (func.is_declaration) continue;
            for (func.block_order.items) |bid| {
                const blk = &func.blocks.items[bid.toIndex().?];
                if (!blk.alive) continue;
                for (blk.insts.items) |iid| {
                    const inst = func.insts.items[iid.toIndex().?];
                    if (!inst.alive) continue;
                    const hop = opcodes.fromId(inst.opcode) orelse continue;
                    const inst_ty_data = mod.types.get(inst.ty) orelse .void;
                    const elem_ty_data = switch (inst_ty_data) {
                        .vec => |v| mod.types.get(v.elem) orelse .void,
                        else => inst_ty_data,
                    };

                    const first_val_id: ?ids.ValueId = if (func.instRichOperands(iid)) |rich|
                        (if (rich.len > 0 and rich[0] == .value) rich[0].value else null)
                    else blk_ops: {
                        const ops = func.instOperands(iid) orelse &.{};
                        break :blk_ops if (ops.len > 0) ops[0] else null;
                    };
                    const first_op_ty: types.TypeData = if (first_val_id) |fv|
                        mod.types.get(func.values.items[fv.toIndex().?].ty) orelse .void
                    else
                        .void;
                    const first_elem_ty: types.TypeData = switch (first_op_ty) {
                        .vec => |v| mod.types.get(v.elem) orelse .void,
                        else => first_op_ty,
                    };

                    if (elem_ty_data == .f128 or first_elem_ty == .f128) {
                        try report.recordUnsupported(allocator, hop, .f128, "f128 binary128 precision is reserved and unsupported");
                        continue;
                    }

                    if (hop == .call) {
                        if (func.instExtra(iid)) |extra| {
                            if (extra == .symbol) {
                                const sym_name = mod.symbols.resolve(extra.symbol) orelse "";
                                if (lookupStrictTranscendental(sym_name)) |_| {
                                    try report.recordUnsupported(allocator, hop, elem_ty_data, "strict transcendental intrinsic is unavailable (no silent libm fallback)");
                                    continue;
                                }
                            }
                        }
                    }

                    if (hop == .fma and target.arch == .x86_64 and !features.x86_64.fma) {
                        try report.recordUnsupported(allocator, hop, elem_ty_data, "strict single-rounding FMA requires +fma on x86-64");
                        continue;
                    }

                    if (elem_ty_data == .i128 or first_elem_ty == .i128) {
                        switch (hop) {
                            .mul, .mul_checked_s, .mul_checked_u, .mul_trap_s, .mul_trap_u, .mul_saturating_s, .mul_saturating_u => try report.recordHelper(allocator, .i128_mul),
                            .sdiv => try report.recordHelper(allocator, .i128_sdiv),
                            .udiv => try report.recordHelper(allocator, .i128_udiv),
                            .srem => try report.recordHelper(allocator, .i128_srem),
                            .urem => try report.recordHelper(allocator, .i128_urem),
                            .shl => try report.recordHelper(allocator, .i128_shl),
                            .lshr => try report.recordHelper(allocator, .i128_lshr),
                            .ashr => try report.recordHelper(allocator, .i128_ashr),
                            else => {},
                        }
                    }

                    if (hop == .fpext or hop == .fptrunc or hop == .fpconvert) {
                        const pair_id: ?HelperId = switch (first_elem_ty) {
                            .f16 => switch (elem_ty_data) {
                                .f32 => if (target.arch == .aarch64) null else .f16_to_f32,
                                .f64 => if (target.arch == .aarch64) null else .f16_to_f64,
                                .bf16 => .f16_to_bf16,
                                else => null,
                            },
                            .bf16 => switch (elem_ty_data) {
                                .f32 => .bf16_to_f32,
                                .f64 => .bf16_to_f64,
                                .f16 => .bf16_to_f16,
                                else => null,
                            },
                            .f32 => switch (elem_ty_data) {
                                .f16 => if (target.arch == .aarch64) null else .f32_to_f16,
                                .bf16 => .f32_to_bf16,
                                else => null,
                            },
                            .f64 => switch (elem_ty_data) {
                                .f16 => if (target.arch == .aarch64) null else .f64_to_f16,
                                .bf16 => .f64_to_bf16,
                                else => null,
                            },
                            else => null,
                        };
                        if (pair_id) |hid| try report.recordHelper(allocator, hid);
                    }
                }
            }
        }

        std.mem.sort(HelperId, report.helpers.items, {}, struct {
            fn lessThan(_: void, a: HelperId, b: HelperId) bool {
                return @backingInt(a) < @backingInt(b);
            }
        }.lessThan);
        return report;
    }
};

test "f16 and bf16 IEEE conversion contracts, subnormals, ties, NaN, and no double-rounding" {
    // Exhaustive f16 -> f32 -> f16 round-trip for every finite non-NaN u16 bit pattern.
    var h: u32 = 0;
    while (h <= 0xffff) : (h += 1) {
        const hu: u16 = @intCast(h);
        const f32b = f16ToF32Bits(hu);
        const back = f32BitsToF16(f32b);
        if (f16IsNan(hu)) {
            try std.testing.expectEqual(canonical_f32_nan, f32b);
            try std.testing.expectEqual(canonical_f16_nan, back);
        } else {
            try std.testing.expectEqual(hu, back);
        }
    }

    // Signed zero and subnormal boundaries for f16
    try std.testing.expectEqual(@as(u16, 0x8000), f32BitsToF16(0x8000_0000));
    try std.testing.expectEqual(@as(u16, 0x0001), f32BitsToF16(0x3380_0000)); // 2^-24
    try std.testing.expectEqual(@as(u16, 0x0000), f32BitsToF16(0x3300_0000)); // 2^-25 (tie to even 0)
    try std.testing.expectEqual(@as(u16, 0x0001), f32BitsToF16(0x3300_0001)); // > 2^-25 (rounds up)
    try std.testing.expectEqual(@as(u16, 0x7bff), f32BitsToF16(@bitCast(@as(f32, 65504.0))));
    try std.testing.expectEqual(@as(u16, 0x7c00), f32BitsToF16(@bitCast(@as(f32, 65520.0)))); // overflow tie -> inf
    try std.testing.expectEqual(@as(u16, 0xfc00), f32BitsToF16(@bitCast(@as(f32, -65536.0))));

    // Double-rounding trap check: f64 -> f16 vs f64 -> f32 -> f16.
    // Value halfway in f16 (1.0 + 2^-11) minus 2^-52 must round DOWN to 1.0 (0x3c00),
    // even if cast through f32 might round to midpoint and tie to odd/even differently.
    // Specifically take 1.0 + 2^-11 + 2^-10 (odd mantissa = 1) minus 2^-52 = strictly < midpoint(1.0005),
    // which rounds to odd 0x3c01 in f32 if biased up? Let's test exact halfway + 0 vs -1 ulp64:
    // Halfway between 0x3c00 (1.0) and 0x3c01 (1 + 2^-10) is 1.0 + 2^-11.
    // Subtract 1 f64 ULP -> strictly < 1.0 + 2^-11, so MUST round to 0x3c00, whereas cast-via-f32 rounds to exact midpoint (if rounded to odd, check 0x3c01 + 2^-11).
    const base_odd: f64 = 1.0 + std.math.ldexp(@as(f64, 1.0), -10); // f16 0x3c01
    const mid_odd: f64 = base_odd + std.math.ldexp(@as(f64, 1.0), -11); // exact midpoint between 0x3c01 and 0x3c02
    const just_below_mid_odd: u64 = @as(u64, @bitCast(mid_odd)) - 1;
    // Direct single-rounding sees it's strictly below midpoint -> stays 0x3c01!
    try std.testing.expectEqual(@as(u16, 0x3c01), f64BitsToF16(just_below_mid_odd));
    // Exact midpoint between 0x3c01 and 0x3c02 -> tie to even (0x3c02)!
    try std.testing.expectEqual(@as(u16, 0x3c02), f64BitsToF16(@bitCast(mid_odd)));

    // Double-rounding trap check for f64 -> bf16:
    // bf16 0x3f81 = 1.0 + 2^-7; midpoint to 0x3f82 is 1.0 + 2^-7 + 2^-8.
    const bf_mid: f64 = 1.0 + std.math.ldexp(@as(f64, 1.0), -7) + std.math.ldexp(@as(f64, 1.0), -8);
    const bf_just_below: u64 = @as(u64, @bitCast(bf_mid)) - 1;
    // Going via f32 would round bf_just_below UP to bf_mid in f32, then tie-to-even UP to 0x3f82 (WRONG)!
    // Direct single rounding keeps 0x3f81 (EXACT)!
    try std.testing.expectEqual(@as(u16, 0x3f81), f64BitsToBf16(bf_just_below));
    try std.testing.expectEqual(@as(u16, 0x3f82), f64BitsToBf16(@bitCast(bf_mid)));

    // bf16 exhaustive round-trip through f32 & f16 <-> bf16
    var b: u32 = 0;
    while (b <= 0xffff) : (b += 1) {
        const bu: u16 = @intCast(b);
        const f32b = bf16ToF32Bits(bu);
        const back = f32BitsToBf16(f32b);
        if (bf16IsNan(bu)) {
            try std.testing.expectEqual(canonical_f32_nan, f32b);
            try std.testing.expectEqual(canonical_bf16_nan, back);
        } else {
            try std.testing.expectEqual(bu, back);
        }
    }
    try std.testing.expectEqual(@as(u16, 0x3f80), f16ToBf16(0x3c00)); // 1.0
    try std.testing.expectEqual(@as(u16, 0x3c00), bf16ToF16(0x3f80));
    try std.testing.expectEqual(canonical_bf16_nan, f16ToBf16(0x7e01));
    try std.testing.expectEqual(canonical_f16_nan, bf16ToF16(0x7fc1));
    try std.testing.expectEqual(@as(u16, 0x4000), f16RoundEven(0x4100)); // 2.5 -> 2.0
    try std.testing.expectEqual(@as(u16, 0x4400), f16RoundEven(0x4300)); // 3.5 -> 4.0
    try std.testing.expectEqual(@as(u16, 0x4000), bf16RoundEven(0x4020)); // 2.5 -> 2.0
    try std.testing.expectEqual(@as(u16, 0x4080), bf16RoundEven(0x4060)); // 3.5 -> 4.0
}

test "math helper registry and dependency reporting track helpers and reject unsupported ops" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    try std.testing.expectEqualStrings("__hadron_rt_f16_to_bf16_v1", specOf(.f16_to_bf16).symbol);
    try std.testing.expectEqual(PrecisionContract.correctly_rounded_0_5_ulp, specOf(.f64_fma_strict).contract);
    const sin_spec = lookupStrictTranscendental("hadron.math.sin.f64").?;
    try std.testing.expect(!sin_spec.available);
    try std.testing.expectEqual(PrecisionContract.unsupported, sin_spec.contract);

    const hir_src =
        \\hir 0.1
        \\module @deps
        \\func @k1(%a: i128, %b: i128, %h: f16) -> i128 {
        \\entry:
        \\    %q = sdiv %a, %b
        \\    %bf = fpconvert.bf16 %h
        \\    ret %q
        \\}
        \\func @k_fma(%x: f64, %y: f64, %z: f64) -> f64 {
        \\entry:
        \\    %r = fma %x, %y, %z
        \\    ret %r
        \\}
    ;
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, hir_src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    // Without +fma on x86-64, dependency analyzer rejects fma cleanly while reporting needed helpers.
    var rep_x64 = try DependencyReport.analyzeModule(
        std.testing.allocator,
        target_mod.Target.x86_64_linux,
        features_mod.TargetFeatures.baselineFor(target_mod.Target.x86_64_linux),
        &mod,
    );
    defer rep_x64.deinit(std.testing.allocator);
    try std.testing.expect(rep_x64.hasUnsupported());
    try std.testing.expect(rep_x64.helpers.items.len >= 2);

    // On AArch64 baseline, fma, i128_sdiv, and f16_to_bf16 have no unsupported entries.
    var rep_arm = try DependencyReport.analyzeModule(
        std.testing.allocator,
        target_mod.Target.aarch64_macos,
        features_mod.TargetFeatures.baselineFor(target_mod.Target.aarch64_macos),
        &mod,
    );
    defer rep_arm.deinit(std.testing.allocator);
    try std.testing.expect(!rep_arm.hasUnsupported());
    try std.testing.expectEqual(@as(usize, 2), rep_arm.helpers.items.len);
}
