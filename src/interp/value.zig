const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const memory = @import("memory.zig");

pub const canonical_f32_nan: u32 = 0x7fc0_0000;
pub const canonical_f64_nan: u64 = 0x7ff8_0000_0000_0000;

/// Signless scalar and pointer runtime value holding exact bit representations.
pub const RuntimeValue = union(enum) {
    bool_val: bool,
    i8_val: u8,
    i16_val: u16,
    i32_val: u32,
    i64_val: u64,
    isize_val: u64,
    f32_bits: u32,
    f64_bits: u64,
    ptr_val: memory.PointerVal,
    fnptr_val: memory.FnPtrVal,

    pub fn eqlBits(a: RuntimeValue, b: RuntimeValue) bool {
        const Tag = std.meta.Tag(RuntimeValue);
        if (@as(Tag, a) != @as(Tag, b)) return false;
        return switch (a) {
            .bool_val => |v| v == b.bool_val,
            .i8_val => |v| v == b.i8_val,
            .i16_val => |v| v == b.i16_val,
            .i32_val => |v| v == b.i32_val,
            .i64_val => |v| v == b.i64_val,
            .isize_val => |v| v == b.isize_val,
            .f32_bits => |v| v == b.f32_bits,
            .f64_bits => |v| v == b.f64_bits,
            .ptr_val => |v| memory.PointerVal.eqlBits(v, b.ptr_val),
            .fnptr_val => |v| v.func_idx == b.fnptr_val.func_idx,
        };
    }

    pub fn matchesType(self: RuntimeValue, ty_id: ids.TypeId, pool: *const types.TypePool) bool {
        const ty_data = pool.get(ty_id) orelse return false;
        return switch (self) {
            .bool_val => ty_data == .bool,
            .i8_val => ty_data == .i8,
            .i16_val => ty_data == .i16,
            .i32_val => ty_data == .i32,
            .i64_val => ty_data == .i64,
            .isize_val => ty_data == .isize,
            .f32_bits => ty_data == .f32,
            .f64_bits => ty_data == .f64,
            .ptr_val => ty_data == .ptr,
            .fnptr_val => ty_data == .fnptr,
        };
    }
};

pub fn maskForBits(val: u64, bits: u16) u64 {
    if (bits >= 64) return val;
    const mask: u64 = (@as(u64, 1) << @intCast(bits)) - 1;
    return val & mask;
}

pub fn canonicalizeF32(v: f32) u32 {
    if (std.math.isNan(v)) return canonical_f32_nan;
    return @bitCast(v);
}

pub fn canonicalizeF64(v: f64) u64 {
    if (std.math.isNan(v)) return canonical_f64_nan;
    return @bitCast(v);
}

pub fn fromLiteral(lit: module_mod.Literal, ty_id: ids.TypeId, pool: *const types.TypePool) error{UnsupportedType}!RuntimeValue {
    return fromLiteralForTarget(lit, ty_id, pool, 64);
}

pub fn fromLiteralForTarget(
    lit: module_mod.Literal,
    ty_id: ids.TypeId,
    pool: *const types.TypePool,
    pointer_bits: u16,
) error{UnsupportedType}!RuntimeValue {
    const ty_data = pool.get(ty_id) orelse return error.UnsupportedType;
    switch (lit) {
        .boolean => |b| {
            if (ty_data != .bool) return error.UnsupportedType;
            return .{ .bool_val = b };
        },
        .int => |v| {
            const raw_bits: u128 = @bitCast(v);
            return switch (ty_data) {
                .i8 => .{ .i8_val = @truncate(raw_bits) },
                .i16 => .{ .i16_val = @truncate(raw_bits) },
                .i32 => .{ .i32_val = @truncate(raw_bits) },
                .i64 => .{ .i64_val = @truncate(raw_bits) },
                .isize => .{ .isize_val = maskForBits(@truncate(raw_bits), pointer_bits) },
                else => error.UnsupportedType,
            };
        },
        .float_f64 => |f| {
            return switch (ty_data) {
                .f32 => .{ .f32_bits = canonicalizeF32(@floatCast(f)) },
                .f64 => .{ .f64_bits = canonicalizeF64(f) },
                else => error.UnsupportedType,
            };
        },
        .float_bits => |fb| {
            return switch (ty_data) {
                .f32 => .{ .f32_bits = @truncate(fb.bits) },
                .f64 => .{ .f64_bits = fb.bits },
                else => error.UnsupportedType,
            };
        },
        .null_ptr => {
            return switch (ty_data) {
                .ptr => .{ .ptr_val = .null_ptr },
                .fnptr => .{ .fnptr_val = .{ .func_idx = std.math.maxInt(u32) } },
                else => error.UnsupportedType,
            };
        },
    }
}

pub fn encodeScalarBytes(
    val: RuntimeValue,
    target: target_mod.Target,
    out_buf: []u8,
    out_tag: *?memory.StoredPtrTag,
) error{UnsupportedType}!usize {
    const endian = target.endian;
    out_tag.* = null;
    switch (val) {
        .bool_val => |b| {
            out_buf[0] = if (b) 1 else 0;
            return 1;
        },
        .i8_val => |v| {
            out_buf[0] = v;
            return 1;
        },
        .i16_val => |v| {
            std.mem.writeInt(u16, out_buf[0..2], v, endian);
            return 2;
        },
        .i32_val => |v| {
            std.mem.writeInt(u32, out_buf[0..4], v, endian);
            return 4;
        },
        .i64_val => |v| {
            std.mem.writeInt(u64, out_buf[0..8], v, endian);
            return 8;
        },
        .isize_val => |v| {
            const pbytes = target.pointerBytes();
            if (pbytes == 4) {
                std.mem.writeInt(u32, out_buf[0..4], @truncate(v), endian);
            } else {
                std.mem.writeInt(u64, out_buf[0..8], v, endian);
            }
            return pbytes;
        },
        .f32_bits => |v| {
            std.mem.writeInt(u32, out_buf[0..4], v, endian);
            return 4;
        },
        .f64_bits => |v| {
            std.mem.writeInt(u64, out_buf[0..8], v, endian);
            return 8;
        },
        .ptr_val => |p| {
            const pbytes = target.pointerBytes();
            if (pbytes == 4) {
                std.mem.writeInt(u32, out_buf[0..4], @truncate(p.addr), endian);
            } else {
                std.mem.writeInt(u64, out_buf[0..8], p.addr, endian);
            }
            out_tag.* = .{ .len = @intCast(pbytes), .kind = .{ .data_ptr = p } };
            return pbytes;
        },
        .fnptr_val => |fp| {
            const pbytes = target.pointerBytes();
            const synth: u64 = if (fp.func_idx == std.math.maxInt(u32)) 0 else 0x8000_0000 + @as(u64, fp.func_idx) * 16;
            if (pbytes == 4) {
                std.mem.writeInt(u32, out_buf[0..4], @truncate(synth), endian);
            } else {
                std.mem.writeInt(u64, out_buf[0..8], synth, endian);
            }
            out_tag.* = .{ .len = @intCast(pbytes), .kind = .{ .fn_ptr = fp } };
            return pbytes;
        },
    }
}

pub const DecodeResult = union(enum) {
    ok: RuntimeValue,
    violation: memory.MemoryViolation,
    unsupported: []const u8,
};

pub fn decodeScalarBytes(
    ty_data: types.TypeData,
    target: target_mod.Target,
    data: []const u8,
    tag: ?memory.StoredPtrTag,
) DecodeResult {
    const endian = target.endian;
    return switch (ty_data) {
        .bool => switch (data[0]) {
            0 => .{ .ok = .{ .bool_val = false } },
            1 => .{ .ok = .{ .bool_val = true } },
            else => .{ .violation = .invalid_bool_repr },
        },
        .i8 => .{ .ok = .{ .i8_val = data[0] } },
        .i16 => .{ .ok = .{ .i16_val = std.mem.readInt(u16, data[0..2], endian) } },
        .i32 => .{ .ok = .{ .i32_val = std.mem.readInt(u32, data[0..4], endian) } },
        .i64 => .{ .ok = .{ .i64_val = std.mem.readInt(u64, data[0..8], endian) } },
        .isize => blk: {
            const v: u64 = if (target.pointerBytes() == 4)
                std.mem.readInt(u32, data[0..4], endian)
            else
                std.mem.readInt(u64, data[0..8], endian);
            break :blk .{ .ok = .{ .isize_val = v } };
        },
        .f32 => .{ .ok = .{ .f32_bits = std.mem.readInt(u32, data[0..4], endian) } },
        .f64 => .{ .ok = .{ .f64_bits = std.mem.readInt(u64, data[0..8], endian) } },
        .ptr => blk: {
            if (tag) |t| {
                if (t.kind == .data_ptr) break :blk .{ .ok = .{ .ptr_val = t.kind.data_ptr } };
            }
            const addr: u64 = if (target.pointerBytes() == 4)
                std.mem.readInt(u32, data[0..4], endian)
            else
                std.mem.readInt(u64, data[0..8], endian);
            break :blk .{ .ok = .{ .ptr_val = .{ .alloc_id = 0, .offset = 0, .addr = addr, .has_provenance = false } } };
        },
        .fnptr => blk: {
            if (tag) |t| {
                if (t.kind == .fn_ptr) break :blk .{ .ok = .{ .fnptr_val = t.kind.fn_ptr } };
            }
            break :blk .{ .ok = .{ .fnptr_val = .{ .func_idx = std.math.maxInt(u32) } } };
        },
        else => .{ .unsupported = "load type unsupported in M01 scalar/memory interpreter" },
    };
}

pub fn roundEvenF32(bits: u32) u32 {
    const x: f32 = @bitCast(bits);
    if (std.math.isNan(x)) return canonical_f32_nan;
    if (std.math.isInf(x) or x == 0.0) return bits;
    const ax = @abs(x);
    if (ax >= 8388608.0) return bits;
    const fl = @floor(ax);
    const frac = ax - fl;
    const res_abs: f32 = if (frac > 0.5)
        fl + 1.0
    else if (frac < 0.5)
        fl
    else if (@rem(fl, 2.0) == 0.0)
        fl
    else
        fl + 1.0;
    const res_bits: u32 = @bitCast(res_abs);
    return (bits & 0x8000_0000) | (res_bits & 0x7fff_ffff);
}

pub fn roundEvenF64(bits: u64) u64 {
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

pub fn fminF32(a_bits: u32, b_bits: u32, num_mode: bool) u32 {
    const a: f32 = @bitCast(a_bits);
    const b: f32 = @bitCast(b_bits);
    const a_nan = std.math.isNan(a);
    const b_nan = std.math.isNan(b);
    if (a_nan or b_nan) {
        if (!num_mode or (a_nan and b_nan)) return canonical_f32_nan;
        return if (a_nan) b_bits else a_bits;
    }
    if (a == 0.0 and b == 0.0) {
        return if ((a_bits & 0x8000_0000) != 0) a_bits else b_bits;
    }
    return if (a < b) a_bits else b_bits;
}

pub fn fmaxF32(a_bits: u32, b_bits: u32, num_mode: bool) u32 {
    const a: f32 = @bitCast(a_bits);
    const b: f32 = @bitCast(b_bits);
    const a_nan = std.math.isNan(a);
    const b_nan = std.math.isNan(b);
    if (a_nan or b_nan) {
        if (!num_mode or (a_nan and b_nan)) return canonical_f32_nan;
        return if (a_nan) b_bits else a_bits;
    }
    if (a == 0.0 and b == 0.0) {
        return if ((a_bits & 0x8000_0000) == 0) a_bits else b_bits;
    }
    return if (a > b) a_bits else b_bits;
}

pub fn fminF64(a_bits: u64, b_bits: u64, num_mode: bool) u64 {
    const a: f64 = @bitCast(a_bits);
    const b: f64 = @bitCast(b_bits);
    const a_nan = std.math.isNan(a);
    const b_nan = std.math.isNan(b);
    if (a_nan or b_nan) {
        if (!num_mode or (a_nan and b_nan)) return canonical_f64_nan;
        return if (a_nan) b_bits else a_bits;
    }
    if (a == 0.0 and b == 0.0) {
        return if ((a_bits & 0x8000_0000_0000_0000) != 0) a_bits else b_bits;
    }
    return if (a < b) a_bits else b_bits;
}

pub fn fmaxF64(a_bits: u64, b_bits: u64, num_mode: bool) u64 {
    const a: f64 = @bitCast(a_bits);
    const b: f64 = @bitCast(b_bits);
    const a_nan = std.math.isNan(a);
    const b_nan = std.math.isNan(b);
    if (a_nan or b_nan) {
        if (!num_mode or (a_nan and b_nan)) return canonical_f64_nan;
        return if (a_nan) b_bits else a_bits;
    }
    if (a == 0.0 and b == 0.0) {
        return if ((a_bits & 0x8000_0000_0000_0000) == 0) a_bits else b_bits;
    }
    return if (a > b) a_bits else b_bits;
}

pub fn fpToSignedInt(comptime Float: type, comptime SInt: type, val: Float, saturating: bool) error{InvalidConversion}!SInt {
    if (std.math.isNan(val)) {
        return if (saturating) 0 else error.InvalidConversion;
    }
    const bits = @typeInfo(SInt).int.bits;
    const min_bound: Float = -std.math.ldexp(@as(Float, 1.0), bits - 1);
    const upper_excl: Float = std.math.ldexp(@as(Float, 1.0), bits - 1);
    if (std.math.isInf(val)) {
        if (!saturating) return error.InvalidConversion;
        return if (val < 0.0) std.math.minInt(SInt) else std.math.maxInt(SInt);
    }
    const t = @trunc(val);
    if (t < min_bound) {
        return if (saturating) std.math.minInt(SInt) else error.InvalidConversion;
    }
    if (t >= upper_excl) {
        return if (saturating) std.math.maxInt(SInt) else error.InvalidConversion;
    }
    return @intFromFloat(t);
}

pub fn fpToUnsignedInt(comptime Float: type, comptime UInt: type, val: Float, saturating: bool) error{InvalidConversion}!UInt {
    if (std.math.isNan(val)) {
        return if (saturating) 0 else error.InvalidConversion;
    }
    const bits = @typeInfo(UInt).int.bits;
    const upper_excl: Float = std.math.ldexp(@as(Float, 1.0), bits);
    if (std.math.isInf(val)) {
        if (!saturating) return error.InvalidConversion;
        return if (val < 0.0) 0 else std.math.maxInt(UInt);
    }
    const t = @trunc(val);
    if (t < 0.0) {
        return if (saturating) 0 else error.InvalidConversion;
    }
    if (t >= upper_excl) {
        return if (saturating) std.math.maxInt(UInt) else error.InvalidConversion;
    }
    return @intFromFloat(t);
}

test "fp roundeven, fmin/fmax, and fp-to-int boundaries" {
    try std.testing.expectEqual(@as(u32, @bitCast(@as(f32, 2.0))), roundEvenF32(@bitCast(@as(f32, 2.5))));
    try std.testing.expectEqual(@as(u32, @bitCast(@as(f32, 4.0))), roundEvenF32(@bitCast(@as(f32, 3.5))));
    try std.testing.expectEqual(@as(u32, 0x8000_0000), roundEvenF32(@bitCast(@as(f32, -0.5))));
    try std.testing.expectEqual(canonical_f32_nan, roundEvenF32(0x7fc0_1234));

    const neg_zero: u32 = 0x8000_0000;
    const pos_zero: u32 = 0x0000_0000;
    try std.testing.expectEqual(neg_zero, fminF32(pos_zero, neg_zero, false));
    try std.testing.expectEqual(pos_zero, fmaxF32(neg_zero, pos_zero, false));
    try std.testing.expectEqual(canonical_f32_nan, fminF32(0x7fc0_1234, @bitCast(@as(f32, 1.0)), false));
    try std.testing.expectEqual(@as(u32, @bitCast(@as(f32, 1.0))), fminF32(0x7fc0_1234, @bitCast(@as(f32, 1.0)), true));

    try std.testing.expectEqual(@as(i32, -2147483648), try fpToSignedInt(f32, i32, -2147483648.0, false));
    try std.testing.expectError(error.InvalidConversion, fpToSignedInt(f32, i32, 2147483648.0, false));
    try std.testing.expectEqual(@as(i32, 2147483647), try fpToSignedInt(f32, i32, 2147483648.0, true));
    try std.testing.expectEqual(@as(u32, 0), try fpToUnsignedInt(f32, u32, -0.9, false));
    try std.testing.expectError(error.InvalidConversion, fpToUnsignedInt(f32, u32, -1.0, false));
    try std.testing.expectEqual(@as(u32, 0), try fpToUnsignedInt(f32, u32, std.math.nan(f32), true));
}
