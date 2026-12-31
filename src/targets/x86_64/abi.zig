const std = @import("std");
const ids = @import("../../core/ids.zig");
const types = @import("../../hir/types.zig");
const target_mod = @import("../../target/target.zig");
const features_mod = @import("../../target/features.zig");
const layout_mod = @import("../../target/layout.zig");

pub const Gpr = enum(u4) {
    rax = 0,
    rcx = 1,
    rdx = 2,
    rbx = 3,
    rsp = 4,
    rbp = 5,
    rsi = 6,
    rdi = 7,
    r8 = 8,
    r9 = 9,
    r10 = 10,
    r11 = 11,
    r12 = 12,
    r13 = 13,
    r14 = 14,
    r15 = 15,
};

pub const Xmm = enum(u4) {
    xmm0 = 0,
    xmm1 = 1,
    xmm2 = 2,
    xmm3 = 3,
    xmm4 = 4,
    xmm5 = 5,
    xmm6 = 6,
    xmm7 = 7,
    xmm8 = 8,
    xmm9 = 9,
    xmm10 = 10,
    xmm11 = 11,
    xmm12 = 12,
    xmm13 = 13,
    xmm14 = 14,
    xmm15 = 15,
};

/// Explicit x86-64 ISA feature flags (shared with `target/features.zig`).
pub const X86_64Features = features_mod.X86_64Features;

pub const sysv_gpr_arg_regs = [_]Gpr{ .rdi, .rsi, .rdx, .rcx, .r8, .r9 };
pub const sysv_xmm_arg_regs = [_]Xmm{ .xmm0, .xmm1, .xmm2, .xmm3, .xmm4, .xmm5, .xmm6, .xmm7 };
pub const sysv_callee_saved_gprs = [_]Gpr{ .rbx, .rbp, .r12, .r13, .r14, .r15 };
pub const sysv_scratch_gprs = [_]Gpr{ .r10, .r11 };
pub const sysv_scratch_xmms = [_]Xmm{ .xmm14, .xmm15 };

pub const win64_gpr_arg_regs = [_]Gpr{ .rcx, .rdx, .r8, .r9 };
pub const win64_xmm_arg_regs = [_]Xmm{ .xmm0, .xmm1, .xmm2, .xmm3 };
pub const win64_callee_saved_gprs = [_]Gpr{ .rbx, .rbp, .rdi, .rsi, .r12, .r13, .r14, .r15 };
pub const win64_callee_saved_xmms = [_]Xmm{
    .xmm6, .xmm7, .xmm8, .xmm9, .xmm10, .xmm11, .xmm12, .xmm13, .xmm14, .xmm15,
};
pub const win64_scratch_gprs = [_]Gpr{ .r10, .r11 };
pub const win64_scratch_xmms = [_]Xmm{ .xmm4, .xmm5 };

pub const ArgLocation = union(enum) {
    gpr: Gpr,
    xmm: Xmm,
    stack: struct {
        offset: u32,
        size: u32,
        @"align": u32,
    },
};

pub const AbiError = error{
    UnsupportedAbiTarget,
    UnsupportedAbiSignature,
    LayoutOverflow,
    OutOfMemory,
};

pub const CallSignature = struct {
    allocator: std.mem.Allocator,
    params: []ArgLocation,
    results: []ArgLocation,
    stack_bytes: u32,
    needs_varargs_al: bool,
    /// Variadic callee. SysV: `al` holds `vector_args`; Win64: floats go into the integer register too.
    variadic: bool = false,
    vector_args: u8 = 0,

    pub fn deinit(self: *CallSignature) void {
        self.allocator.free(self.params);
        self.allocator.free(self.results);
    }
};

fn isGpScalar(data: types.TypeData) bool {
    return switch (data) {
        .bool, .i8, .i16, .i32, .i64, .isize, .ptr, .fnptr => true,
        else => false,
    };
}

fn isFpScalar(data: types.TypeData) bool {
    return switch (data) {
        .f32, .f64 => true,
        else => false,
    };
}

pub fn isVec128(target: target_mod.Target, pool: *const types.TypePool, ty_id: ids.TypeId) bool {
    const data = pool.get(ty_id) orelse return false;
    if (data != .vec) return false;
    const elem_data = pool.get(data.vec.elem) orelse return false;
    switch (elem_data) {
        .i8, .i16, .i32, .i64, .f32, .f64 => {},
        else => return false,
    }
    const tl = layout_mod.layoutOf(target, pool, ty_id) catch return false;
    return tl.size == 16;
}

/// 256-bit vectors, which only cross calls in `ymm` registers (AVX2).
pub fn isVec256(target: target_mod.Target, pool: *const types.TypePool, ty_id: ids.TypeId) bool {
    const data = pool.get(ty_id) orelse return false;
    if (data != .vec) return false;
    switch (pool.get(data.vec.elem) orelse return false) {
        .i8, .i16, .i32, .i64, .f32, .f64 => {},
        else => return false,
    }
    return (layout_mod.layoutOf(target, pool, ty_id) catch return false).size == 32;
}

fn alignUpU32(val: u32, alignment: u32) u32 {
    const a = @max(@as(u32, 1), alignment);
    return (val + (a - 1)) & ~(a - 1);
}

/// Classifies SysV AMD64 or Win64 parameter and return value locations.
pub fn classifySignature(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    pool: *const types.TypePool,
    param_tys: []const ids.TypeId,
    result_tys: []const ids.TypeId,
    cc: types.CallingConv,
    param_exts: []const types.AbiExt,
    result_exts: []const types.AbiExt,
) AbiError!CallSignature {
    return classifyCall(allocator, target, pool, param_tys, result_tys, cc, param_exts, result_exts, null);
}

/// `fixed`: how many of the arguments a variadic callee has parameters for.
pub fn classifyCall(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    pool: *const types.TypePool,
    param_tys: []const ids.TypeId,
    result_tys: []const ids.TypeId,
    cc: types.CallingConv,
    /// Marks of `opt/aggregates.zig`; may be shorter than the lists.
    param_exts: []const types.AbiExt,
    result_exts: []const types.AbiExt,
    fixed: ?usize,
) AbiError!CallSignature {
    if (target.arch != .x86_64 or (target.abi != .sysv and target.abi != .win64)) {
        return error.UnsupportedAbiTarget;
    }
    if (cc == .gpu_kernel) return error.UnsupportedAbiSignature;
    if (cc == .c and result_tys.len > 1) for (0..result_tys.len) |i| {
        if (!types.extAtSlice(result_exts, i).isPlacement()) return error.UnsupportedAbiSignature;
    };

    const params = try allocator.alloc(ArgLocation, param_tys.len);
    errdefer allocator.free(params);
    const results = try allocator.alloc(ArgLocation, result_tys.len);
    errdefer allocator.free(results);

    const is_win64 = (target.abi == .win64);
    var ngrn: usize = 0;
    var nsrn: usize = 0;
    // Win64 reserves 32-byte home/shadow space before stack arguments at [rsp + 32].
    var stack_off: u32 = if (is_win64) 32 else 0;

    // SysV: a struct gets registers for all its eightbytes or for none.
    var spilled = false;
    for (param_tys, 0..) |ty_id, i| {
        const data = pool.get(ty_id) orelse return error.UnsupportedAbiSignature;
        const ext = types.extAtSlice(param_exts, i);
        if (ext == .part or ext == .part16) {
            var gp: usize = 0;
            var fp: usize = 0;
            var k = i;
            while (k < param_tys.len and (k == i or types.extAtSlice(param_exts, k) == .part_next)) : (k += 1) {
                if (isGpScalar(pool.get(param_tys[k]) orelse return error.UnsupportedAbiSignature)) gp += 1 else fp += 1;
            }
            spilled = ngrn + gp > sysv_gpr_arg_regs.len or nsrn + fp > sysv_xmm_arg_regs.len;
        } else if (ext != .part_next) spilled = ext == .on_stack or ext == .on_stack16;
        if (spilled and (ext == .part16 or ext == .on_stack16)) stack_off = alignUpU32(stack_off, 16);
        const vec128 = !is_win64 and isVec128(target, pool, ty_id);
        const vec256 = !is_win64 and isVec256(target, pool, ty_id);
        if (!isGpScalar(data) and !isFpScalar(data) and !vec128 and !vec256) return error.UnsupportedAbiSignature;

        // GCC and LLVM disagree on these.
        if (vec256 and fixed != null) return error.UnsupportedAbiSignature;
        if (is_win64) {
            if (i < 4) {
                params[i] = if (isGpScalar(data))
                    .{ .gpr = win64_gpr_arg_regs[i] }
                else
                    .{ .xmm = win64_xmm_arg_regs[i] };
            } else {
                const tl = layout_mod.layoutOf(target, pool, ty_id) catch return error.UnsupportedAbiSignature;
                stack_off = alignUpU32(stack_off, 8);
                params[i] = .{ .stack = .{ .offset = stack_off, .size = @intCast(tl.size), .@"align" = 8 } };
                stack_off += 8;
            }
        } else if (isGpScalar(data)) {
            if (!spilled and ngrn < sysv_gpr_arg_regs.len) {
                params[i] = .{ .gpr = sysv_gpr_arg_regs[ngrn] };
                ngrn += 1;
            } else {
                const tl = layout_mod.layoutOf(target, pool, ty_id) catch return error.UnsupportedAbiSignature;
                stack_off = alignUpU32(stack_off, 8);
                params[i] = .{ .stack = .{ .offset = stack_off, .size = @intCast(tl.size), .@"align" = 8 } };
                stack_off += 8;
            }
        } else {
            if (!spilled and nsrn < sysv_xmm_arg_regs.len) {
                params[i] = .{ .xmm = sysv_xmm_arg_regs[nsrn] };
                nsrn += 1;
            } else {
                // The callee may expect a multiple of 32, which no frame here promises.
                if (vec256) return error.UnsupportedAbiSignature;
                const tl = layout_mod.layoutOf(target, pool, ty_id) catch return error.UnsupportedAbiSignature;
                const slot_size: u32 = if (vec128) 16 else 8;
                // In a struct the alignment is that of the struct, which its first piece has.
                const slot_align: u32 = if (vec128 and !ext.isPlacement()) 16 else 8;
                stack_off = alignUpU32(stack_off, slot_align);
                params[i] = .{ .stack = .{ .offset = stack_off, .size = @intCast(tl.size), .@"align" = slot_align } };
                stack_off += slot_size;
            }
        }
    }

    const gp_ret_regs = [_]Gpr{ .rax, .rdx };
    const fp_ret_regs = [_]Xmm{ .xmm0, .xmm1 };
    var ret_gp: usize = 0;
    var ret_fp: usize = 0;

    for (result_tys, 0..) |ty_id, i| {
        const data = pool.get(ty_id) orelse return error.UnsupportedAbiSignature;
        const vector = isVec128(target, pool, ty_id) or isVec256(target, pool, ty_id);
        if (isGpScalar(data)) {
            if (ret_gp >= gp_ret_regs.len) return error.UnsupportedAbiSignature;
            results[i] = .{ .gpr = gp_ret_regs[ret_gp] };
            ret_gp += 1;
        } else if (isFpScalar(data) or vector) {
            if (ret_fp >= fp_ret_regs.len) return error.UnsupportedAbiSignature;
            results[i] = .{ .xmm = fp_ret_regs[ret_fp] };
            ret_fp += 1;
        } else {
            return error.UnsupportedAbiSignature;
        }
    }

    return .{
        .allocator = allocator,
        .params = params,
        .results = results,
        .stack_bytes = alignUpU32(stack_off, 16),
        .needs_varargs_al = (cc == .c and target.abi == .sysv),
        .variadic = fixed != null,
        .vector_args = if (fixed != null) @intCast(nsrn) else 0,
    };
}

test "SysV AMD64 argument classification (8 int + 10 fp) and cc(c) multi-result rejection" {
    var pool = try types.TypePool.init(std.testing.allocator, .{});
    defer pool.deinit();

    var p_tys: [18]ids.TypeId = undefined;
    for (0..8) |i| p_tys[i] = types.TypePool.i64_id;
    for (8..18) |i| p_tys[i] = types.TypePool.f64_id;

    var sig = try classifySignature(std.testing.allocator, target_mod.Target.x86_64_linux, &pool, &p_tys, &.{types.TypePool.i64_id}, .c, &.{}, &.{});
    defer sig.deinit();

    try std.testing.expectEqual(Gpr.rdi, sig.params[0].gpr);
    try std.testing.expectEqual(Gpr.r9, sig.params[5].gpr);
    try std.testing.expectEqual(@as(u32, 0), sig.params[6].stack.offset);
    try std.testing.expectEqual(@as(u32, 8), sig.params[7].stack.offset);
    try std.testing.expectEqual(Xmm.xmm0, sig.params[8].xmm);
    try std.testing.expectEqual(Xmm.xmm7, sig.params[15].xmm);
    try std.testing.expectEqual(@as(u32, 16), sig.params[16].stack.offset);
    try std.testing.expectEqual(@as(u32, 24), sig.params[17].stack.offset);
    try std.testing.expectEqual(@as(u32, 32), sig.stack_bytes);
    try std.testing.expectEqual(Gpr.rax, sig.results[0].gpr);

    try std.testing.expectError(
        error.UnsupportedAbiSignature,
        classifySignature(std.testing.allocator, target_mod.Target.x86_64_linux, &pool, &.{}, &.{ types.TypePool.i64_id, types.TypePool.bool_id }, .c, &.{}, &.{}),
    );
    var sig_hir = try classifySignature(std.testing.allocator, target_mod.Target.x86_64_linux, &pool, &.{}, &.{ types.TypePool.i64_id, types.TypePool.bool_id }, .internal, &.{}, &.{});
    defer sig_hir.deinit();
    try std.testing.expectEqual(Gpr.rax, sig_hir.results[0].gpr);
    try std.testing.expectEqual(Gpr.rdx, sig_hir.results[1].gpr);
}

test "Win64 positional argument classification (mixed int/fp, 32-byte shadow space, stack slots)" {
    var pool = try types.TypePool.init(std.testing.allocator, .{});
    defer pool.deinit();

    const p_tys = [_]ids.TypeId{
        types.TypePool.i64_id,
        types.TypePool.f64_id,
        types.TypePool.i32_id,
        types.TypePool.f32_id,
        types.TypePool.i64_id,
        types.TypePool.f64_id,
    };
    var sig = try classifySignature(std.testing.allocator, target_mod.Target.x86_64_windows, &pool, &p_tys, &.{types.TypePool.i64_id}, .c, &.{}, &.{});
    defer sig.deinit();

    try std.testing.expectEqual(Gpr.rcx, sig.params[0].gpr);
    try std.testing.expectEqual(Xmm.xmm1, sig.params[1].xmm);
    try std.testing.expectEqual(Gpr.r8, sig.params[2].gpr);
    try std.testing.expectEqual(Xmm.xmm3, sig.params[3].xmm);
    try std.testing.expectEqual(@as(u32, 32), sig.params[4].stack.offset);
    try std.testing.expectEqual(@as(u32, 40), sig.params[5].stack.offset);
    try std.testing.expectEqual(@as(u32, 48), sig.stack_bytes);
    try std.testing.expect(!sig.needs_varargs_al);
    try std.testing.expectEqual(Gpr.rax, sig.results[0].gpr);
}

test "M06/R01 variadic calls count their vector registers and refuse 256-bit vectors" {
    const TP = types.TypePool;
    var pool = try TP.init(std.testing.allocator, .{});
    defer pool.deinit();
    const tys = [_]ids.TypeId{ TP.ptr_host_id, TP.f64_id, TP.i32_id, TP.f64_id };
    for ([_]target_mod.Target{ .x86_64_linux, .x86_64_windows }) |t| {
        var sig = try classifyCall(std.testing.allocator, t, &pool, &tys, &.{}, .c, &.{}, &.{}, 1);
        defer sig.deinit();
        try std.testing.expect(sig.variadic);
        if (t.abi == .sysv) try std.testing.expectEqual(@as(u8, 2), sig.vector_args);
        var plain = try classifySignature(std.testing.allocator, t, &pool, &tys, &.{}, .c, &.{}, &.{});
        defer plain.deinit();
        try std.testing.expect(!plain.variadic and plain.vector_args == 0);
    }
    const wide = [_]ids.TypeId{ TP.ptr_host_id, try pool.internVec(8, TP.f32_id) };
    try std.testing.expectError(error.UnsupportedAbiSignature, classifyCall(std.testing.allocator, .x86_64_linux, &pool, &wide, &.{}, .c, &.{}, &.{}, 1));
}
