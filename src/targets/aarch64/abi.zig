const std = @import("std");
const ids = @import("../../core/ids.zig");
const types = @import("../../hir/types.zig");
const target_mod = @import("../../target/target.zig");
const layout_mod = @import("../../target/layout.zig");

pub const RegBank = enum(u8) {
    gpr,
    fp,
    flags,
};

/// Physical register identifier for AArch64.
/// For GPR: 0..30 = x0..x30, 31 = sp, 32 = xzr.
/// For FP:  0..31 = v0..v31.
/// For flags: 0 = nzcv.
pub const PReg = struct {
    bank: RegBank,
    index: u8,

    pub const sp_index: u8 = 31;
    pub const xzr_index: u8 = 32;

    pub fn gpr(idx: u8) PReg {
        std.debug.assert(idx <= 30);
        return .{ .bank = .gpr, .index = idx };
    }

    pub const sp: PReg = .{ .bank = .gpr, .index = sp_index };
    pub const xzr: PReg = .{ .bank = .gpr, .index = xzr_index };
    pub const fp_reg: PReg = .{ .bank = .gpr, .index = 29 };
    pub const lr_reg: PReg = .{ .bank = .gpr, .index = 30 };
    pub const ip0: PReg = .{ .bank = .gpr, .index = 16 };
    pub const ip1: PReg = .{ .bank = .gpr, .index = 17 };
    pub const platform_x18: PReg = .{ .bank = .gpr, .index = 18 };
    pub const nzcv: PReg = .{ .bank = .flags, .index = 0 };

    pub fn fp(idx: u8) PReg {
        std.debug.assert(idx <= 31);
        return .{ .bank = .fp, .index = idx };
    }

    pub fn hwEncoding(self: PReg) u5 {
        return switch (self.bank) {
            .gpr => if (self.index >= 31) 31 else @intCast(self.index),
            .fp => @intCast(self.index),
            .flags => 0,
        };
    }

    pub fn eql(a: PReg, b: PReg) bool {
        return a.bank == b.bank and a.index == b.index;
    }
};

/// Apple ARM64 reserves x18 (platform), x15/x16/x17 (scratch), x29 (FP), x30 (LR), sp, xzr.
pub fn isAllocatableGpr(abi: target_mod.Abi, idx: u8) bool {
    if (idx <= 14) return true;
    if (idx >= 15 and idx <= 17) return false; // reserved scratch registers (x16/x17/x15)
    if (idx == 18) return abi != .apple_arm64; // Apple ARM64 strictly reserves x18
    if (idx >= 19 and idx <= 28) return true;
    return false;
}

pub fn isAllocatableFp(idx: u8) bool {
    return idx < 29; // reserve v29/v30/v31 as FP scratch registers
}

pub const gpr_scratch_regs = [_]PReg{ PReg.ip0, PReg.ip1, PReg.gpr(15) };
pub const fp_scratch_regs = [_]PReg{ PReg.fp(30), PReg.fp(31), PReg.fp(29) };

pub fn isCalleeSavedGpr(idx: u8) bool {
    return idx >= 19 and idx <= 28;
}

pub fn isCalleeSavedFp(idx: u8) bool {
    return idx >= 8 and idx <= 15;
}

/// Includes x18: no ABI preserves it across a call, and AAPCS64 Linux lets a callee use it.
pub const caller_saved_gpr_mask: u32 = blk: {
    var mask: u32 = 0;
    var i: u5 = 0;
    while (i <= 18) : (i += 1) mask |= (@as(u32, 1) << i);
    mask |= (@as(u32, 1) << 30);
    break :blk mask;
};

pub const callee_saved_gpr_indices = [_]u8{ 19, 20, 21, 22, 23, 24, 25, 26, 27, 28 };
pub const callee_saved_fp_indices = [_]u8{ 8, 9, 10, 11, 12, 13, 14, 15 };

pub const caller_saved_fp_mask: u32 = 0xffff_00ff; // v0..v7 and v16..v31 caller-saved (d8..d15 preserved)

pub const ArgLocation = union(enum) {
    reg: PReg,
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
    clobber_gpr_mask: u32,
    clobber_fp_mask: u32,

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

fn alignUpU32(val: u32, alignment: u32) u32 {
    const a = @max(@as(u32, 1), alignment);
    return (val + (a - 1)) & ~(a - 1);
}

/// Formats an exported/imported symbol name according to platform decoration (leading `_` on Mach-O).
pub fn formatSymbolName(allocator: std.mem.Allocator, target: target_mod.Target, name: []const u8) error{OutOfMemory}![]u8 {
    if (target.object_format == .macho) {
        const buf = try allocator.alloc(u8, name.len + 1);
        buf[0] = '_';
        @memcpy(buf[1..], name);
        return buf;
    }
    return allocator.dupe(u8, name);
}

/// Classifies parameter and return value locations under Apple ARM64 / AAPCS64 rules.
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
    if (target.arch != .aarch64) return error.UnsupportedAbiTarget;
    if (cc == .gpu_kernel) return error.UnsupportedAbiSignature;
    if (cc == .c and result_tys.len > 1) for (0..result_tys.len) |i| {
        if (!types.extAtSlice(result_exts, i).isPlacement()) return error.UnsupportedAbiSignature;
    };

    const params = try allocator.alloc(ArgLocation, param_tys.len);
    errdefer allocator.free(params);
    const results = try allocator.alloc(ArgLocation, result_tys.len);
    errdefer allocator.free(results);

    var ngrn: u8 = 0; // x0..x7
    var nsrn: u8 = 0; // v0..v7
    var nsaa: u32 = 0;

    for (param_tys, 0..) |ty_id, i| {
        const data = pool.get(ty_id) orelse return error.UnsupportedAbiSignature;
        const ext = types.extAtSlice(param_exts, i);
        if (ext == .result_ptr) {
            params[i] = .{ .reg = PReg.gpr(8) };
            continue;
        }
        if (target.abi == .apple_arm64 and i >= fixed orelse param_tys.len) {
            // Apple passes them on the stack only, each from a multiple of 8.
            ngrn = 8;
            nsrn = 8;
            if (ext != .part_next) nsaa = alignUpU32(nsaa, 8);
        }
        if (ext == .part16 and isGpScalar(data)) {
            // An even register (Apple: any) and its neighbour, or the stack at a multiple of 16.
            if (target.abi != .apple_arm64) ngrn = (ngrn + 1) & ~@as(u8, 1);
            if (ngrn + 2 > 8) {
                ngrn = 8;
                nsaa = alignUpU32(nsaa, 16);
            }
        } else if (ext == .part or ext == .part16) {
            // A struct gets registers for all its pieces; otherwise it closes the bank for the rest.
            var n: u8 = 1;
            while (i + n < param_tys.len and types.extAtSlice(param_exts, i + n) == .part_next) n += 1;
            const bank = if (isGpScalar(data)) &ngrn else &nsrn;
            if (bank.* + n > 8) {
                bank.* = 8;
                if (target.abi != .apple_arm64) nsaa = alignUpU32(nsaa, 8);
            }
        }
        // The floats of a struct lie next to each other, unlike separate ones on AAPCS64 Linux.
        const packed_float = (ext == .part or ext == .part_next) and isFpScalar(data);
        if (isGpScalar(data)) {
            if (ngrn < 8) {
                params[i] = .{ .reg = PReg.gpr(ngrn) };
                ngrn += 1;
            } else {
                const tl = layout_mod.layoutOf(target, pool, ty_id) catch return error.UnsupportedAbiSignature;
                const slot_size: u32 = if (target.abi == .apple_arm64) @intCast(tl.size) else 8;
                const slot_align: u32 = if (target.abi == .apple_arm64) tl.@"align" else 8;
                nsaa = alignUpU32(nsaa, slot_align);
                params[i] = .{ .stack = .{ .offset = nsaa, .size = slot_size, .@"align" = slot_align } };
                nsaa += slot_size;
            }
        } else if (isFpScalar(data) or isVec128(target, pool, ty_id)) {
            if (nsrn < 8) {
                params[i] = .{ .reg = PReg.fp(nsrn) };
                nsrn += 1;
            } else {
                const tl = layout_mod.layoutOf(target, pool, ty_id) catch return error.UnsupportedAbiSignature;
                const natural = target.abi == .apple_arm64 or packed_float;
                const slot_size: u32 = if (isVec128(target, pool, ty_id)) 16 else if (natural) @intCast(tl.size) else 8;
                // A vector in a packed struct has the alignment of the struct; Apple: only where the
                // callee has no parameter for it.
                const loose = (target.abi != .apple_arm64 or i >= fixed orelse param_tys.len) and (ext == .part or ext == .part_next);
                const slot_align: u32 = if (isVec128(target, pool, ty_id)) (if (loose) 8 else 16) else if (natural) tl.@"align" else 8;
                nsaa = alignUpU32(nsaa, slot_align);
                params[i] = .{ .stack = .{ .offset = nsaa, .size = slot_size, .@"align" = slot_align } };
                nsaa += slot_size;
            }
        } else {
            return error.UnsupportedAbiSignature;
        }
    }

    var res_gpr: u8 = 0;
    var res_fp: u8 = 0;
    for (result_tys, 0..) |ty_id, i| {
        const data = pool.get(ty_id) orelse return error.UnsupportedAbiSignature;
        if (isGpScalar(data)) {
            if (res_gpr >= 8) return error.UnsupportedAbiSignature;
            results[i] = .{ .reg = PReg.gpr(res_gpr) };
            res_gpr += 1;
        } else if (isFpScalar(data) or isVec128(target, pool, ty_id)) {
            if (res_fp >= 8) return error.UnsupportedAbiSignature;
            results[i] = .{ .reg = PReg.fp(res_fp) };
            res_fp += 1;
        } else {
            return error.UnsupportedAbiSignature;
        }
    }

    return .{
        .allocator = allocator,
        .params = params,
        .results = results,
        .stack_bytes = alignUpU32(nsaa, 16),
        .clobber_gpr_mask = caller_saved_gpr_mask,
        .clobber_fp_mask = caller_saved_fp_mask,
    };
}

test "apple arm64 reserved x18, symbol decoration, and stack arg packing" {
    try std.testing.expect(!isAllocatableGpr(.apple_arm64, 18));
    try std.testing.expect(!isAllocatableGpr(.apple_arm64, 16));
    try std.testing.expect(!isAllocatableGpr(.apple_arm64, 29));
    try std.testing.expect(isAllocatableGpr(.apple_arm64, 19));

    const sym = try formatSymbolName(std.testing.allocator, target_mod.Target.aarch64_macos, "puts");
    defer std.testing.allocator.free(sym);
    try std.testing.expectEqualStrings("_puts", sym);

    var pool = try types.TypePool.init(std.testing.allocator, .{});
    defer pool.deinit();

    // 10 i32 params: x0..x7 in registers, 9th & 10th pack at offsets 0 and 4 on Apple ARM64 vs 0 and 8 on AAPCS64.
    const params: [10]ids.TypeId = @splat(types.TypePool.i32_id);
    var sig_apple = try classifySignature(std.testing.allocator, target_mod.Target.aarch64_macos, &pool, &params, &.{types.TypePool.i32_id}, .c, &.{}, &.{});
    defer sig_apple.deinit();
    try std.testing.expect(PReg.eql(PReg.gpr(0), sig_apple.params[0].reg));
    try std.testing.expect(PReg.eql(PReg.gpr(7), sig_apple.params[7].reg));
    try std.testing.expectEqual(@as(u32, 0), sig_apple.params[8].stack.offset);
    try std.testing.expectEqual(@as(u32, 4), sig_apple.params[9].stack.offset);
    try std.testing.expectEqual(@as(u32, 16), sig_apple.stack_bytes);

    var sig_linux = try classifySignature(std.testing.allocator, target_mod.Target.aarch64_linux, &pool, &params, &.{types.TypePool.i32_id}, .c, &.{}, &.{});
    defer sig_linux.deinit();
    try std.testing.expectEqual(@as(u32, 0), sig_linux.params[8].stack.offset);
    try std.testing.expectEqual(@as(u32, 8), sig_linux.params[9].stack.offset);

    // Multi-result rejected for cc(c), accepted for cc(hir).
    try std.testing.expectError(
        error.UnsupportedAbiSignature,
        classifySignature(std.testing.allocator, target_mod.Target.aarch64_macos, &pool, &.{}, &.{ types.TypePool.i32_id, types.TypePool.bool_id }, .c, &.{}, &.{}),
    );
    var sig_hir = try classifySignature(std.testing.allocator, target_mod.Target.aarch64_macos, &pool, &.{}, &.{ types.TypePool.i32_id, types.TypePool.f64_id }, .internal, &.{}, &.{});
    defer sig_hir.deinit();
    try std.testing.expect(PReg.eql(PReg.gpr(0), sig_hir.results[0].reg));
    try std.testing.expect(PReg.eql(PReg.fp(0), sig_hir.results[1].reg));
}

test "M06/R01 variadic arguments: Apple on the stack, Linux as others" {
    const TP = types.TypePool;
    var pool = try TP.init(std.testing.allocator, .{});
    defer pool.deinit();
    const tys = [_]ids.TypeId{ TP.ptr_host_id, TP.i32_id, TP.f64_id, TP.i64_id, TP.i64_id, TP.f32_id, TP.f32_id, TP.i32_id };
    const exts = [_]types.AbiExt{ .none, .none, .none, .part16, .part_next, .part, .part_next, .none };
    var apple = try classifyCall(std.testing.allocator, .aarch64_macos, &pool, &tys, &.{}, .c, &exts, &.{}, 1);
    defer apple.deinit();
    try std.testing.expectEqual(PReg.gpr(0), apple.params[0].reg);
    for ([_]u32{ 0, 8, 16, 24, 32, 36, 40 }, apple.params[1..]) |off, loc| try std.testing.expectEqual(off, loc.stack.offset);
    var linux = try classifyCall(std.testing.allocator, .aarch64_linux, &pool, &tys, &.{}, .c, &exts, &.{}, 1);
    defer linux.deinit();
    const want = [_]PReg{ PReg.gpr(0), PReg.gpr(1), PReg.fp(0), PReg.gpr(2), PReg.gpr(3), PReg.fp(1), PReg.fp(2), PReg.gpr(4) };
    for (want, linux.params) |w, loc| try std.testing.expectEqual(w, loc.reg);
}
