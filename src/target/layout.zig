const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const target_mod = @import("target.zig");

pub const TypeLayout = struct {
    size: u64,
    @"align": u32,
};

pub const LayoutError = error{
    InvalidType,
    VoidHasNoLayout,
    ScalableTypeHasNoStaticLayout,
    FieldIndexOutOfBounds,
    LayoutOverflow,
};

fn alignUp(val: u64, alignment: u32) LayoutError!u64 {
    std.debug.assert(alignment > 0 and std.math.isPowerOfTwo(alignment));
    const mask: u64 = @as(u64, alignment) - 1;
    const added = std.math.add(u64, val, mask) catch return error.LayoutOverflow;
    return added & ~mask;
}

/// Computes target-specific size and alignment per HIR §3.1.
pub fn layoutOf(target: target_mod.Target, pool: *const types.TypePool, ty_id: ids.TypeId) LayoutError!TypeLayout {
    const data = pool.get(ty_id) orelse return error.InvalidType;
    return switch (data) {
        .void => error.VoidHasNoLayout,
        .bool, .i8 => .{ .size = 1, .@"align" = 1 },
        .i16, .f16, .bf16 => .{ .size = 2, .@"align" = 2 },
        .i32, .f32 => .{ .size = 4, .@"align" = 4 },
        .i64, .f64 => .{ .size = 8, .@"align" = 8 },
        .i128, .f128 => .{ .size = 16, .@"align" = 16 },
        .isize, .ptr, .fnptr => .{
            .size = target.pointerBytes(),
            .@"align" = target.pointer_align,
        },
        .svec => error.ScalableTypeHasNoStaticLayout,
        .vec => |v| blk: {
            const elem_layout = try layoutOf(target, pool, v.elem);
            const total_size = std.math.mul(u64, elem_layout.size, v.lanes) catch return error.LayoutOverflow;
            // Vector alignment matches natural total size rounded up to next power-of-two, capped at 16 bytes.
            const raw_align_u64: u64 = std.math.ceilPowerOfTwo(u64, @max(@as(u64, elem_layout.@"align"), total_size)) catch 16;
            const vec_align: u32 = @intCast(@min(@as(u64, 16), raw_align_u64));
            break :blk .{ .size = total_size, .@"align" = vec_align };
        },
        .array => |a| blk: {
            const elem_layout = try layoutOf(target, pool, a.elem);
            const stride = try alignUp(elem_layout.size, elem_layout.@"align");
            const total_size = std.math.mul(u64, stride, a.len) catch return error.LayoutOverflow;
            break :blk .{ .size = total_size, .@"align" = elem_layout.@"align" };
        },
        .struct_type => |s| blk: {
            const fields = pool.listSlice(s.fields);
            if (fields.len == 0) break :blk .{ .size = 0, .@"align" = 1 };

            var offset: u64 = 0;
            var max_align: u32 = 1;
            for (fields) |field_ty| {
                const fl = try layoutOf(target, pool, field_ty);
                if (!s.packed_layout) {
                    offset = try alignUp(offset, fl.@"align");
                    if (fl.@"align" > max_align) max_align = fl.@"align";
                }
                offset = std.math.add(u64, offset, fl.size) catch return error.LayoutOverflow;
            }
            if (!s.packed_layout) {
                offset = try alignUp(offset, max_align);
            }
            break :blk .{ .size = offset, .@"align" = max_align };
        },
    };
}

/// Computes the byte offset of `field_index` inside a struct or packed struct.
pub fn fieldOffset(target: target_mod.Target, pool: *const types.TypePool, struct_ty_id: ids.TypeId, field_index: u32) LayoutError!u64 {
    const data = pool.get(struct_ty_id) orelse return error.InvalidType;
    if (data != .struct_type) return error.InvalidType;

    const s = data.struct_type;
    const fields = pool.listSlice(s.fields);
    if (field_index >= fields.len) return error.FieldIndexOutOfBounds;

    var offset: u64 = 0;
    for (fields, 0..) |field_ty, idx| {
        const fl = try layoutOf(target, pool, field_ty);
        if (!s.packed_layout) {
            offset = try alignUp(offset, fl.@"align");
        }
        if (idx == field_index) return offset;
        offset = std.math.add(u64, offset, fl.size) catch return error.LayoutOverflow;
    }
    unreachable;
}

test "target layouts for 64-bit vs 32-bit, structs, packed structs, arrays, and overflow" {
    var pool = try types.TypePool.init(std.testing.allocator, .{});
    defer pool.deinit();

    const t64 = target_mod.Target.aarch64_macos;
    const t32: target_mod.Target = .{
        .arch = .x86_64,
        .os = .linux,
        .abi = .sysv,
        .object_format = .elf,
        .endian = .little,
        .pointer_bits = 32,
        .pointer_align = 4,
        .canonical_triple = "test-32",
    };

    try std.testing.expectEqual(TypeLayout{ .size = 8, .@"align" = 8 }, try layoutOf(t64, &pool, types.TypePool.ptr_host_id));
    try std.testing.expectEqual(TypeLayout{ .size = 4, .@"align" = 4 }, try layoutOf(t32, &pool, types.TypePool.ptr_host_id));

    const st_unpacked = try pool.internStruct(&.{ types.TypePool.i8_id, types.TypePool.i64_id, types.TypePool.i8_id }, false);
    try std.testing.expectEqual(TypeLayout{ .size = 24, .@"align" = 8 }, try layoutOf(t64, &pool, st_unpacked));
    try std.testing.expectEqual(@as(u64, 0), try fieldOffset(t64, &pool, st_unpacked, 0));
    try std.testing.expectEqual(@as(u64, 8), try fieldOffset(t64, &pool, st_unpacked, 1));
    try std.testing.expectEqual(@as(u64, 16), try fieldOffset(t64, &pool, st_unpacked, 2));

    const st_packed = try pool.internStruct(&.{ types.TypePool.i8_id, types.TypePool.i64_id, types.TypePool.i8_id }, true);
    try std.testing.expectEqual(TypeLayout{ .size = 10, .@"align" = 1 }, try layoutOf(t64, &pool, st_packed));
    try std.testing.expectEqual(@as(u64, 1), try fieldOffset(t64, &pool, st_packed, 1));
    try std.testing.expectEqual(@as(u64, 9), try fieldOffset(t64, &pool, st_packed, 2));

    const arr0 = try pool.internArray(0, types.TypePool.i32_id);
    try std.testing.expectEqual(TypeLayout{ .size = 0, .@"align" = 4 }, try layoutOf(t64, &pool, arr0));

    const arr_huge = try pool.internArray(std.math.maxInt(u64), types.TypePool.i64_id);
    try std.testing.expectError(error.LayoutOverflow, layoutOf(t64, &pool, arr_huge));
    try std.testing.expectError(error.VoidHasNoLayout, layoutOf(t64, &pool, types.TypePool.void_id));
}
