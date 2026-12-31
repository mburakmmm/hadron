const std = @import("std");
const unwind = @import("../../codegen/unwind.zig");
const stack_map = @import("../../codegen/stack_map.zig");
const lines = @import("../../codegen/lines.zig");
const builtin = @import("builtin");
const ids = @import("../../core/ids.zig");
const types = @import("../../hir/types.zig");
const fp_canon = @import("../../target/fp_canon.zig");
const opcodes = @import("../../hir/opcodes.zig");
const module_mod = @import("../../hir/module.zig");
const target_mod = @import("../../target/target.zig");
const layout_mod = @import("../../target/layout.zig");
const features_mod = @import("../../target/features.zig");
const math_helpers = @import("../../target/math_helpers.zig");
const mir = @import("../../mir/mir.zig");
const parallel_copy = @import("../../mir/parallel_copy.zig");
const abi = @import("abi.zig");
const encoder = @import("encoder.zig");

pub const EmittedX64Function = struct {
    allocator: std.mem.Allocator,
    code: []u8,
    fixups: []encoder.SymFixup,
    /// Null: the measurement backend records nothing.
    unwind: ?unwind.Table = null,
    lines: ?lines.Table = null,
    stack_map: ?stack_map.Table = null,

    pub fn deinit(self: *EmittedX64Function) void {
        if (self.unwind) |*t| t.deinit();
        if (self.stack_map) |*t| t.deinit();
        if (self.lines) |*l| l.deinit();
        self.allocator.free(self.code);
        self.allocator.free(self.fixups);
    }
};

pub const CodegenError = error{
    ModuleNotVerified,
    UnsupportedTarget,
    UnsupportedInstruction,
    UnsupportedAbiSignature,
    UnsupportedTailCall,
    FunctionIsDeclaration,
    LayoutOverflow,
    OutOfMemory,
};

fn isGpScalar(data: types.TypeData) bool {
    return switch (data) {
        .bool, .i8, .i16, .i32, .i64, .isize, .ptr, .fnptr => true,
        else => false,
    };
}

fn isHalfFp(data: types.TypeData) bool {
    return data == .f16 or data == .bf16;
}

fn isFpScalar(data: types.TypeData) bool {
    return switch (data) {
        .f32, .f64 => true,
        else => false,
    };
}

const VecDesc = struct {
    elem: types.TypeData,
    elem_bytes: u32,
    lanes: u32,
    total_bytes: u32,
};

fn vecInfo(pool: *const types.TypePool, ty_id: ids.TypeId) ?VecDesc {
    const data = pool.get(ty_id) orelse return null;
    if (data != .vec) return null;
    const elem_data = pool.get(data.vec.elem) orelse return null;
    const elem_bytes: u32 = switch (elem_data) {
        .i8 => 1,
        .i16 => 2,
        .i32, .f32 => 4,
        .i64, .f64 => 8,
        else => return null,
    };
    const total = std.math.mul(u32, elem_bytes, data.vec.lanes) catch return null;
    if (total != 16 and total != 32) return null;
    return .{
        .elem = elem_data,
        .elem_bytes = elem_bytes,
        .lanes = data.vec.lanes,
        .total_bytes = total,
    };
}

fn memSizeForBytes(b: u32) encoder.MemSize {
    return switch (b) {
        1 => .b8,
        2 => .b16,
        4 => .b32,
        else => .b64,
    };
}

fn intBitWidth(pool: *const types.TypePool, ty_id: ids.TypeId, target: target_mod.Target) u8 {
    const data = pool.get(ty_id) orelse return 64;
    return switch (data) {
        .bool => 1,
        .i8 => 8,
        .i16 => 16,
        .i32 => 32,
        .i64 => 64,
        .isize, .ptr, .fnptr => @intCast(target.pointer_bits),
        else => 64,
    };
}

/// `rax` (u64) -> `xmm0` as f32/f64 with round-to-nearest-even. Values with bit 63 set are
/// halved with the low bit folded in as a sticky bit, converted signed, then doubled: exact
/// because the halving keeps every bit that influences the final rounding. Clobbers rcx, rdx.
fn emitU64ToFp(xb: *encoder.X64Buffer, fw: encoder.FpWidth) !void {
    try emitU64ToFpRegs(xb, fw, .rax, .rdx, .xmm0);
}

/// dst = (fp) val for an unsigned 64-bit `val` (round to nearest even). Clobbers `val` and `tmp`.
pub fn emitU64ToFpRegs(xb: *encoder.X64Buffer, fw: encoder.FpWidth, val: abi.Gpr, tmp: abi.Gpr, dst: abi.Xmm) !void {
    try xb.testGpr(.w64, val, val);
    const js_big = try xb.jccRel32LocalPlaceholder(.s);
    try xb.cvtsi2sFresh(fw, .w64, dst, val);
    const jmp_done = try xb.jmpRel32LocalPlaceholder();
    xb.patchRel32At(js_big, xb.currentOffset());
    // Halve with round-to-odd (keep the shifted-out bit sticky), convert, double.
    try xb.movGpr(.w64, tmp, val);
    try xb.shrImm(.w64, tmp, 1);
    try xb.andImm32(.w64, val, 1);
    try xb.orGpr(.w64, tmp, val);
    try xb.cvtsi2sFresh(fw, .w64, dst, tmp);
    try xb.addFp(fw, dst, dst);
    xb.patchRel32At(jmp_done, xb.currentOffset());
}

/// `xmm0` (f64; f32 sources are widened exactly first) -> `rax` per HIR `fptosi`/`fptoui`:
/// truncate toward zero; NaN, infinities and out-of-range results trap (`ud2`) or, for the
/// saturating forms, clamp (NaN = 0). Range bounds are exact f64 powers of two, so the
/// checks are exact. Clobbers rcx, xmm1.
fn emitFpToIntChecked(xb: *encoder.X64Buffer, bits: u8, signed: bool, saturating: bool) !void {
    try emitFpToIntCheckedRegs(xb, bits, signed, saturating, .xmm0, .xmm1, .rax, .rcx);
}

/// dst = fptosi/fptoui(.saturating) of the f64 in `src` (HIR §4: trap or clamp, NaN = 0 when
/// saturating). Clobbers `src`, `tx` and `tg`; `dst` holds the 64-bit sign/zero-extended result.
pub fn emitFpToIntCheckedRegs(xb: *encoder.X64Buffer, bits: u8, signed: bool, saturating: bool, src: abi.Xmm, tx: abi.Xmm, dst: abi.Gpr, tg: abi.Gpr) !void {
    const n: u6 = @intCast(bits - 1);
    // Valid iff lo_excl < x (or lo_incl <= x for i64, whose exclusive bound is not an f64) and x < hi.
    const lo: f64 = if (!signed) -1.0 else if (bits == 64) -0x1p63 else -@as(f64, @floatFromInt(@as(u64, 1) << n)) - 1.0;
    const lo_inclusive = signed and bits == 64;
    const hi: f64 = if (signed) @floatFromInt(@as(u64, 1) << n) else if (bits == 64) 0x1p64 else @floatFromInt(@as(u64, 1) << @as(u6, @intCast(bits)));
    const min_val: u64 = if (signed) (@as(u64, std.math.maxInt(u64)) << n) else 0;
    const max_val: u64 = if (signed) (@as(u64, 1) << n) - 1 else if (bits == 64) std.math.maxInt(u64) else (@as(u64, 1) << @as(u6, @intCast(bits))) - 1;

    try xb.ucomis(.f64, src, src);
    const jp_nan = try xb.jccRel32LocalPlaceholder(.p);
    try xb.movImm64(tg, @bitCast(lo));
    try xb.movGprToXmm(.w64, tx, tg);
    try xb.ucomis(.f64, src, tx);
    const j_low = try xb.jccRel32LocalPlaceholder(if (lo_inclusive) .b else .be);
    try xb.movImm64(tg, @bitCast(hi));
    try xb.movGprToXmm(.w64, tx, tg);
    try xb.ucomis(.f64, src, tx);
    const j_high = try xb.jccRel32LocalPlaceholder(.ae);

    if (!signed and bits == 64) {
        // [2^63, 2^64): subtract 2^63 exactly, convert, then set bit 63.
        try xb.movImm64(tg, @bitCast(@as(f64, 0x1p63)));
        try xb.movGprToXmm(.w64, tx, tg);
        try xb.ucomis(.f64, src, tx);
        const jb_small = try xb.jccRel32LocalPlaceholder(.b);
        try xb.subFp(.f64, src, tx);
        try xb.cvttfp2si(.w64, .f64, dst, src);
        try xb.movImm64(tg, 0x8000_0000_0000_0000);
        try xb.xorGpr(.w64, dst, tg);
        const jmp_conv_done = try xb.jmpRel32LocalPlaceholder();
        xb.patchRel32At(jb_small, xb.currentOffset());
        try xb.cvttfp2si(.w64, .f64, dst, src);
        xb.patchRel32At(jmp_conv_done, xb.currentOffset());
    } else {
        try xb.cvttfp2si(.w64, .f64, dst, src);
    }

    if (!saturating) {
        const jmp_ok = try xb.jmpRel32LocalPlaceholder();
        xb.patchRel32At(jp_nan, xb.currentOffset());
        xb.patchRel32At(j_low, xb.currentOffset());
        xb.patchRel32At(j_high, xb.currentOffset());
        try xb.ud2();
        xb.patchRel32At(jmp_ok, xb.currentOffset());
        return;
    }
    const jmp_done0 = try xb.jmpRel32LocalPlaceholder();
    xb.patchRel32At(jp_nan, xb.currentOffset());
    try xb.movImm64(dst, 0);
    const jmp_done1 = try xb.jmpRel32LocalPlaceholder();
    xb.patchRel32At(j_low, xb.currentOffset());
    try xb.movImm64(dst, min_val);
    const jmp_done2 = try xb.jmpRel32LocalPlaceholder();
    xb.patchRel32At(j_high, xb.currentOffset());
    try xb.movImm64(dst, max_val);
    xb.patchRel32At(jmp_done0, xb.currentOffset());
    xb.patchRel32At(jmp_done1, xb.currentOffset());
    xb.patchRel32At(jmp_done2, xb.currentOffset());
}

fn widthForBits(bits: u8) encoder.Width {
    return if (bits == 64) .w64 else .w32;
}

fn memSizeForType(pool: *const types.TypePool, ty_id: ids.TypeId, target: target_mod.Target) ?encoder.MemSize {
    const data = pool.get(ty_id) orelse return null;
    return switch (data) {
        .bool, .i8 => .b8,
        .i16, .f16, .bf16 => .b16,
        .i32 => .b32,
        .i64 => .b64,
        .isize, .ptr, .fnptr => if (target.pointer_bits == 64) .b64 else .b32,
        else => null,
    };
}

fn alignUpU32(val: u32, alignment: u32) u32 {
    const a = @max(@as(u32, 1), alignment);
    return (val + (a - 1)) & ~(a - 1);
}

fn literalBits(lit: module_mod.Literal, ty_data: types.TypeData) u64 {
    return switch (lit) {
        .boolean => |b| if (b) 1 else 0,
        .null_ptr => 0,
        .int => |v| blk: {
            var raw: u64 = @truncate(@as(u128, @bitCast(v)));
            if (ty_data == .i8) raw &= 0xff else if (ty_data == .i16) raw &= 0xffff;
            break :blk raw;
        },
        .float_f64 => |f| if (ty_data == .f16)
            math_helpers.f64BitsToF16(@bitCast(f))
        else if (ty_data == .bf16)
            math_helpers.f64BitsToBf16(@bitCast(f))
        else if (ty_data == .f32) blk: {
            const f32v: f32 = @floatCast(f);
            break :blk @as(u32, @bitCast(f32v));
        } else @bitCast(f),
        .float_bits => |fb| fb.bits,
    };
}

fn loadGprOperand(
    xb: *encoder.X64Buffer,
    mod: *const module_mod.Module,
    slot_off: []const i32,
    op: module_mod.Operand,
    expected_ty: ids.TypeId,
    dst: abi.Gpr,
    bits: u8,
) !void {
    const w = widthForBits(bits);
    switch (op) {
        .value => |v| {
            const off = slot_off[v.toIndex().?];
            try xb.loadGpr(if (w == .w64) .b64 else .b32, dst, .rbp, -off);
        },
        .literal => |lit| {
            const data = mod.types.get(expected_ty).?;
            const raw = literalBits(lit, data);
            try xb.movImm64(dst, raw);
        },
    }
}

fn loadXmmOperand(
    xb: *encoder.X64Buffer,
    mod: *const module_mod.Module,
    slot_off: []const i32,
    op: module_mod.Operand,
    expected_ty: ids.TypeId,
    dst: abi.Xmm,
) !void {
    const data = mod.types.get(expected_ty).?;
    if (data == .vec) {
        const off = slot_off[op.value.toIndex().?];
        try xb.movdquLoad(dst, .rbp, -off);
        return;
    }
    const fw: encoder.FpWidth = if (data == .f64) .f64 else .f32;
    switch (op) {
        .value => |v| {
            const off = slot_off[v.toIndex().?];
            try xb.loadXmm(fw, dst, .rbp, -off);
        },
        .literal => |lit| {
            const bits = literalBits(lit, data);
            try xb.movImm64(.r10, bits);
            try xb.movGprToXmm(if (fw == .f64) .w64 else .w32, dst, .r10);
        },
    }
}

fn storeGprResult(xb: *encoder.X64Buffer, slot_off: []const i32, res_val: ids.ValueId, bits: u8, src: abi.Gpr) !void {
    const off = slot_off[res_val.toIndex().?];
    if (bits == 8) {
        try xb.movzx8(src, src);
    } else if (bits == 16) {
        try xb.movzx16(src, src);
    }
    try xb.storeGpr(if (bits == 64) .b64 else .b32, .rbp, -off, src);
}

fn storeXmmResult(xb: *encoder.X64Buffer, mod: *const module_mod.Module, func: *const module_mod.Function, slot_off: []const i32, res_val: ids.ValueId, src: abi.Xmm) !void {
    const ty_data = mod.types.get(func.values.items[res_val.toIndex().?].ty).?;
    const off = slot_off[res_val.toIndex().?];
    if (ty_data == .vec) {
        try xb.movdquStore(.rbp, -off, src);
        return;
    }
    const fw: encoder.FpWidth = if (ty_data == .f64) .f64 else .f32;
    try xb.storeXmm(fw, .rbp, -off, src);
}

fn emitEdgeMoves(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    xb: *encoder.X64Buffer,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    slot_off: []const i32,
    edge: module_mod.Edge,
) !void {
    const scratch_xmm0: abi.Xmm = if (target.abi == .win64) .xmm4 else .xmm14;
    const scratch_xmm1: abi.Xmm = if (target.abi == .win64) .xmm5 else .xmm15;
    const dst_blk = &func.blocks.items[edge.target.toIndex().?];
    const edge_ops = edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);
    if (edge_ops.len == 0) return;

    var gpr_moves: std.ArrayList(parallel_copy.ParallelMove) = .empty;
    defer gpr_moves.deinit(allocator);
    var fp_moves: std.ArrayList(parallel_copy.ParallelMove) = .empty;
    defer fp_moves.deinit(allocator);

    for (edge_ops, dst_blk.params.items) |eo, bp| {
        if (eo != .value) continue;
        const dst_off: u32 = @intCast(slot_off[bp.toIndex().?]);
        const src_off: u32 = @intCast(slot_off[eo.value.toIndex().?]);
        const bp_ty = func.values.items[bp.toIndex().?].ty;
        const data = mod.types.get(bp_ty).?;
        if (data == .vec) {
            const vd = vecInfo(&mod.types, bp_ty).?;
            try fp_moves.append(allocator, .{ .dst = .{ .stack = dst_off }, .src = .{ .stack = src_off }, .class = .vec128 });
            if (vd.total_bytes == 32) {
                try fp_moves.append(allocator, .{ .dst = .{ .stack = dst_off - 16 }, .src = .{ .stack = src_off - 16 }, .class = .vec128 });
            }
        } else if (data == .i128) {
            try gpr_moves.append(allocator, .{ .dst = .{ .stack = dst_off }, .src = .{ .stack = src_off }, .class = .gpr64 });
            try gpr_moves.append(allocator, .{ .dst = .{ .stack = dst_off - 8 }, .src = .{ .stack = src_off - 8 }, .class = .gpr64 });
        } else if (isFpScalar(data)) {
            const rc: mir.RegClass = if (data == .f64) .fp64 else .fp32;
            try fp_moves.append(allocator, .{ .dst = .{ .stack = dst_off }, .src = .{ .stack = src_off }, .class = rc });
        } else {
            const rc: mir.RegClass = if (data == .i64 or data == .isize or data == .ptr or data == .fnptr) .gpr64 else .gpr32;
            try gpr_moves.append(allocator, .{ .dst = .{ .stack = dst_off }, .src = .{ .stack = src_off }, .class = rc });
        }
    }

    const gpr_seq = try parallel_copy.resolveParallelMoves(allocator, gpr_moves.items, .{ .reg = .{ .vreg = @fromBackingInt(@intCast(0)) } });
    defer allocator.free(gpr_seq);
    // Note: stack->stack direct cycles use r10/xmm14 via direct [rbp - off] transfers.
    for (gpr_seq) |mv| {
        const dst_loc = mv.dst;
        const src_loc = mv.src;
        switch (dst_loc) {
            .stack => |ds| switch (src_loc) {
                .stack => |ss| {
                    if (ds == ss) continue;
                    try xb.loadGpr(.b64, .r10, .rbp, -@as(i32, @intCast(ss)));
                    try xb.storeGpr(.b64, .rbp, -@as(i32, @intCast(ds)), .r10);
                },
                .reg => try xb.storeGpr(.b64, .rbp, -@as(i32, @intCast(ds)), .r11),
                .imm => unreachable,
            },
            .reg => switch (src_loc) {
                .stack => |ss| try xb.loadGpr(.b64, .r11, .rbp, -@as(i32, @intCast(ss))),
                else => unreachable,
            },
            .imm => unreachable,
        }
    }

    const fp_seq = try parallel_copy.resolveParallelMoves(allocator, fp_moves.items, .{ .reg = .{ .vreg = @fromBackingInt(@intCast(1)) } });
    defer allocator.free(fp_seq);
    for (fp_seq) |mv| {
        if (mv.class == .vec128) {
            switch (mv.dst) {
                .stack => |ds| switch (mv.src) {
                    .stack => |ss| {
                        if (ds == ss) continue;
                        try xb.movdquLoad(scratch_xmm0, .rbp, -@as(i32, @intCast(ss)));
                        try xb.movdquStore(.rbp, -@as(i32, @intCast(ds)), scratch_xmm0);
                    },
                    .reg => try xb.movdquStore(.rbp, -@as(i32, @intCast(ds)), scratch_xmm1),
                    .imm => unreachable,
                },
                .reg => switch (mv.src) {
                    .stack => |ss| try xb.movdquLoad(scratch_xmm1, .rbp, -@as(i32, @intCast(ss))),
                    else => unreachable,
                },
                .imm => unreachable,
            }
            continue;
        }
        const fw: encoder.FpWidth = if (mv.class == .fp64) .f64 else .f32;
        switch (mv.dst) {
            .stack => |ds| switch (mv.src) {
                .stack => |ss| {
                    if (ds == ss) continue;
                    try xb.loadXmm(fw, scratch_xmm0, .rbp, -@as(i32, @intCast(ss)));
                    try xb.storeXmm(fw, .rbp, -@as(i32, @intCast(ds)), scratch_xmm0);
                },
                .reg => try xb.storeXmm(fw, .rbp, -@as(i32, @intCast(ds)), scratch_xmm1),
                .imm => unreachable,
            },
            .reg => switch (mv.src) {
                .stack => |ss| try xb.loadXmm(fw, scratch_xmm1, .rbp, -@as(i32, @intCast(ss))),
                else => unreachable,
            },
            .imm => unreachable,
        }
    }

    // Materialize literal edge arguments AFTER parallel value copies complete.
    for (edge_ops, dst_blk.params.items) |eo, bp| {
        if (eo != .literal) continue;
        const dst_off = slot_off[bp.toIndex().?];
        const bp_ty = func.values.items[bp.toIndex().?].ty;
        const data = mod.types.get(bp_ty).?;
        const bits = literalBits(eo.literal, data);
        if (isFpScalar(data)) {
            const fw: encoder.FpWidth = if (data == .f64) .f64 else .f32;
            try xb.movImm64(.r10, bits);
            try xb.movGprToXmm(if (fw == .f64) .w64 else .w32, scratch_xmm0, .r10);
            try xb.storeXmm(fw, .rbp, -dst_off, scratch_xmm0);
        } else {
            try xb.movImm64(.r10, bits);
            try xb.storeGpr(.b64, .rbp, -dst_off, .r10);
        }
    }
}

fn icmpToCond(op: opcodes.Opcode) encoder.Cond {
    return switch (op) {
        .icmp_eq, .ptrcmp_eq => .e,
        .icmp_ne, .ptrcmp_ne => .ne,
        .icmp_slt => .l,
        .icmp_sle => .le,
        .icmp_sgt => .g,
        .icmp_sge => .ge,
        .icmp_ult, .ptrcmp_lt => .b,
        .icmp_ule, .ptrcmp_le => .be,
        .icmp_ugt, .ptrcmp_gt => .a,
        .icmp_uge, .ptrcmp_ge => .ae,
        else => unreachable,
    };
}

fn copyStackBytes(xb: *encoder.X64Buffer, dst_off: i32, src_off: i32, total_bytes: u32) !void {
    if (dst_off == src_off) return;
    var chunk: i32 = 0;
    while (chunk < @as(i32, @intCast(total_bytes))) : (chunk += 16) {
        try xb.movdquLoad(.xmm0, .rbp, src_off + chunk);
        try xb.movdquStore(.rbp, dst_off + chunk, .xmm0);
    }
}

fn emitVec128SseBinop(
    xb: *encoder.X64Buffer,
    features: abi.X86_64Features,
    hop: opcodes.Opcode,
    elem: types.TypeData,
    dst_off: i32,
    lhs_off: i32,
    rhs_off: i32,
) CodegenError!void {
    if (hop == .mul and (elem == .i8 or elem == .i64 or (elem == .i32 and !features.sse4_1))) {
        const elem_bytes: u32 = if (elem == .i8) 1 else if (elem == .i32) 4 else 8;
        const ms = memSizeForBytes(elem_bytes);
        const w: encoder.Width = if (elem == .i64) .w64 else .w32;
        const lanes: i32 = @intCast(16 / elem_bytes);
        var i: i32 = 0;
        while (i < lanes) : (i += 1) {
            const disp_off = i * @as(i32, @intCast(elem_bytes));
            try xb.loadGpr(ms, .rax, .rbp, lhs_off + disp_off);
            try xb.loadGpr(ms, .rcx, .rbp, rhs_off + disp_off);
            try xb.imulGpr(w, .rax, .rcx);
            try xb.storeGpr(ms, .rbp, dst_off + disp_off, .rax);
        }
        return;
    }

    try xb.movdquLoad(.xmm0, .rbp, lhs_off);
    try xb.movdquLoad(.xmm1, .rbp, rhs_off);
    switch (hop) {
        .add => switch (elem) {
            .i8 => try xb.paddb(.xmm0, .xmm1),
            .i16 => try xb.paddw(.xmm0, .xmm1),
            .i32 => try xb.paddd(.xmm0, .xmm1),
            .i64 => try xb.paddq(.xmm0, .xmm1),
            else => return error.UnsupportedInstruction,
        },
        .sub => switch (elem) {
            .i8 => try xb.psubb(.xmm0, .xmm1),
            .i16 => try xb.psubw(.xmm0, .xmm1),
            .i32 => try xb.psubd(.xmm0, .xmm1),
            .i64 => try xb.psubq(.xmm0, .xmm1),
            else => return error.UnsupportedInstruction,
        },
        .mul => switch (elem) {
            .i16 => try xb.pmullw(.xmm0, .xmm1),
            .i32 => try xb.pmulld(.xmm0, .xmm1),
            else => unreachable,
        },
        .bit_and => try xb.pand(.xmm0, .xmm1),
        .bit_or => try xb.por(.xmm0, .xmm1),
        .bit_xor => try xb.pxor(.xmm0, .xmm1),
        .fadd => if (elem == .f64) try xb.addpd(.xmm0, .xmm1) else try xb.addps(.xmm0, .xmm1),
        .fsub => if (elem == .f64) try xb.subpd(.xmm0, .xmm1) else try xb.subps(.xmm0, .xmm1),
        .fmul => if (elem == .f64) try xb.mulpd(.xmm0, .xmm1) else try xb.mulps(.xmm0, .xmm1),
        .fdiv => if (elem == .f64) try xb.divpd(.xmm0, .xmm1) else try xb.divps(.xmm0, .xmm1),
        else => return error.UnsupportedInstruction,
    }
    try xb.movdquStore(.rbp, dst_off, .xmm0);
}

fn emitVec128SseUnop(
    xb: *encoder.X64Buffer,
    hop: opcodes.Opcode,
    elem: types.TypeData,
    dst_off: i32,
    src_off: i32,
) CodegenError!void {
    try xb.movdquLoad(.xmm1, .rbp, src_off);
    switch (hop) {
        .neg => {
            try xb.pxor(.xmm0, .xmm0);
            switch (elem) {
                .i8 => try xb.psubb(.xmm0, .xmm1),
                .i16 => try xb.psubw(.xmm0, .xmm1),
                .i32 => try xb.psubd(.xmm0, .xmm1),
                .i64 => try xb.psubq(.xmm0, .xmm1),
                else => return error.UnsupportedInstruction,
            }
        },
        .bit_not => {
            try xb.movImm64(.r10, ~@as(u64, 0));
            try xb.movGprToXmm(.w64, .xmm0, .r10);
            try xb.punpcklqdq(.xmm0, .xmm0);
            try xb.pxor(.xmm0, .xmm1);
        },
        .fsqrt => {
            if (elem == .f64) try xb.sqrtpd(.xmm0, .xmm1) else try xb.sqrtps(.xmm0, .xmm1);
        },
        .fneg => {
            const mask_word: u64 = if (elem == .f64) 0x8000_0000_0000_0000 else 0x8000_0000_8000_0000;
            try xb.movImm64(.r10, mask_word);
            try xb.movGprToXmm(.w64, .xmm0, .r10);
            try xb.punpcklqdq(.xmm0, .xmm0);
            try xb.pxor(.xmm0, .xmm1);
        },
        .fabs => {
            const mask_word: u64 = if (elem == .f64) 0x7fff_ffff_ffff_ffff else 0x7fff_ffff_7fff_ffff;
            try xb.movImm64(.r10, mask_word);
            try xb.movGprToXmm(.w64, .xmm0, .r10);
            try xb.punpcklqdq(.xmm0, .xmm0);
            try xb.pand(.xmm0, .xmm1);
        },
        else => return error.UnsupportedInstruction,
    }
    try xb.movdquStore(.rbp, dst_off, .xmm0);
}

/// Rewrites every NaN lane of the f32/f64 scalar or vector stored at `[rbp + disp]` to the
/// canonical positive quiet NaN (HIR §5.2). Clobbers xmm0-xmm2 and r10.
fn canonicalizeNanSlot(xb: *encoder.X64Buffer, mod: *const module_mod.Module, ty: ids.TypeId, disp: i32) !void {
    const is64 = (fp_canon.fpFormat(&mod.types, ty) orelse return error.UnsupportedInstruction) == .f64;
    const fw: encoder.FpWidth = if (is64) .f64 else .f32;
    const elem_bytes: u32 = if (is64) 8 else 4;
    const total: u32 = switch (mod.types.get(ty).?) {
        .vec => |v| std.math.mul(u32, elem_bytes, v.lanes) catch return error.UnsupportedInstruction,
        else => elem_bytes,
    };
    var pos: u32 = 0;
    if (mod.types.get(ty).? == .vec) {
        while (pos + 16 <= total) : (pos += 16) {
            const d = disp + @as(i32, @intCast(pos));
            try xb.movdquLoad(.xmm0, .rbp, d);
            try xb.movdqaReg(.xmm1, .xmm0);
            try xb.cmpUnordPacked(fw, .xmm1, .xmm0); // xmm1 = NaN-lane mask
            try xb.movImm64(.r10, if (is64) fp_canon.canonical_f64 else (@as(u64, fp_canon.canonical_f32) << 32) | fp_canon.canonical_f32);
            try xb.movGprToXmm(.w64, .xmm2, .r10);
            try xb.punpcklqdq(.xmm2, .xmm2);
            try xb.pand(.xmm2, .xmm1);
            try xb.pandn(.xmm1, .xmm0);
            try xb.por(.xmm1, .xmm2);
            try xb.movdquStore(.rbp, d, .xmm1);
        }
    }
    while (pos < total) : (pos += elem_bytes) {
        const d = disp + @as(i32, @intCast(pos));
        try xb.loadXmm(fw, .xmm0, .rbp, d);
        try xb.ucomis(fw, .xmm0, .xmm0);
        const j_ordered = try xb.jccRel32LocalPlaceholder(.np);
        try xb.movImm64(.r10, if (is64) fp_canon.canonical_f64 else fp_canon.canonical_f32);
        try xb.storeGpr(if (is64) .b64 else .b32, .rbp, d, .r10);
        xb.patchRel32At(j_ordered, xb.currentOffset());
    }
}

fn emitStrictScalarFminMax(xb: *encoder.X64Buffer, fw: encoder.FpWidth, is_max: bool) !void {
    try emitStrictScalarFminMaxRegs(xb, fw, is_max, .xmm0, .xmm1, .rax);
}

/// a = fmin/fmax(a, b) with HIR semantics (NaN -> canonical NaN, -0 < +0). Clobbers g.
pub fn emitStrictScalarFminMaxRegs(xb: *encoder.X64Buffer, fw: encoder.FpWidth, is_max: bool, a: abi.Xmm, b: abi.Xmm, g: abi.Gpr) !void {
    try xb.ucomis(fw, a, b);
    const j_differ = try xb.jccRel32LocalPlaceholder(.ne); // neither equal nor unordered
    const j_nan = try xb.jccRel32LocalPlaceholder(.p);
    try emitMinMaxOfEqual(xb, is_max, a, b);
    const j_done1 = try xb.jmpRel32LocalPlaceholder();
    xb.patchRel32At(j_nan, xb.currentOffset());
    try xb.movImm64(g, if (fw == .f64) 0x7ff8_0000_0000_0000 else 0x7fc0_0000);
    try xb.movGprToXmm(if (fw == .f64) .w64 else .w32, a, g);
    const j_done2 = try xb.jmpRel32LocalPlaceholder();
    xb.patchRel32At(j_differ, xb.currentOffset());
    try xb.minMaxFp(fw, is_max, a, b);
    const end = xb.currentOffset();
    xb.patchRel32At(j_done1, end);
    xb.patchRel32At(j_done2, end);
}

/// Values that compare equal have the same bits, or are zeros: the sign is what is left to choose.
pub fn emitMinMaxOfEqual(xb: *encoder.X64Buffer, is_max: bool, a: abi.Xmm, b: abi.Xmm) !void {
    if (is_max) try xb.pand(a, b) else try xb.por(a, b);
}

/// Compiles one verified HIR function into SysV or Win64 x86-64 baseline machine code.
pub fn compileFunction(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    features: abi.X86_64Features,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
) CodegenError!EmittedX64Function {
    if (!mod.isVerified()) return error.ModuleNotVerified;
    if (target.arch != .x86_64 or (target.abi != .sysv and target.abi != .win64)) return error.UnsupportedTarget;
    if (func.is_declaration) return error.FunctionIsDeclaration;
    if (!features.sse2) return error.UnsupportedTarget;

    // 256-bit values at a call: only the MIR backend.
    for (func.values.items) |v| if (abi.isVec256(target, &mod.types, v.ty) and switch (v.def) {
        .func_param => true,
        .inst_result => |d| func.insts.items[d.inst.toIndex().?].alive and opcodes.fromId(func.insts.items[d.inst.toIndex().?].opcode).? == .call,
        .block_param => false,
    }) return error.UnsupportedAbiSignature;
    for (func.result_types.items) |t| if (abi.isVec256(target, &mod.types, t)) return error.UnsupportedAbiSignature;

    // 1. Validate all value types and assign aligned home slots under [rbp - off].
    const slot_off = try allocator.alloc(i32, func.values.items.len);
    defer allocator.free(slot_off);
    var frame_cursor: u32 = 0;

    for (func.values.items, 0..) |val, v_idx| {
        const data = mod.types.get(val.ty) orelse return error.UnsupportedInstruction;
        if (vecInfo(&mod.types, val.ty)) |vd| {
            frame_cursor = alignUpU32(frame_cursor, vd.total_bytes);
            frame_cursor += vd.total_bytes;
            slot_off[v_idx] = @intCast(frame_cursor);
        } else if (data == .i128) {
            frame_cursor = alignUpU32(frame_cursor, 16);
            frame_cursor += 16;
            slot_off[v_idx] = @intCast(frame_cursor);
        } else {
            if (!isGpScalar(data) and !isFpScalar(data) and !isHalfFp(data)) return error.UnsupportedInstruction;
            frame_cursor = alignUpU32(frame_cursor, 8);
            frame_cursor += 8;
            slot_off[v_idx] = @intCast(frame_cursor);
        }
    }

    // Reserve frame space for `stackalloc` instructions and track max outgoing call stack bytes.
    const stackalloc_off = try allocator.alloc(i32, func.insts.items.len);
    defer allocator.free(stackalloc_off);
    @memset(stackalloc_off, 0);

    var max_out_stack: u32 = 0;
    var scratch_ops: std.ArrayList(module_mod.Operand) = .empty;
    defer scratch_ops.deinit(allocator);

    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            const inst = func.insts.items[iid.toIndex().?];
            if (!inst.alive) continue;
            const hop = opcodes.fromId(inst.opcode).?;

            scratch_ops.clearRetainingCapacity();
            const ops: []const module_mod.Operand = if (func.instRichOperands(iid)) |rich|
                rich
            else blk2: {
                const v_ops = func.instOperands(iid) orelse &.{};
                try scratch_ops.ensureUnusedCapacity(allocator, v_ops.len);
                for (v_ops) |v| scratch_ops.appendAssumeCapacity(.{ .value = v });
                break :blk2 scratch_ops.items;
            };

            if (hop == .stackalloc) {
                if (ops[0] != .literal) return error.UnsupportedInstruction;
                const count: u64 = @intCast(ops[0].literal.int);
                const tl = layout_mod.layoutOf(target, &mod.types, inst.ty) catch return error.LayoutOverflow;
                const total = std.math.mul(u64, tl.size, count) catch return error.LayoutOverflow;
                const sz = std.math.cast(u32, @max(@as(u64, 1), total)) orelse return error.LayoutOverflow;
                const extra = func.instExtra(iid) orelse .none;
                const algn: u32 = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null) extra.mem_attrs.align_bytes.? else tl.@"align";
                frame_cursor = alignUpU32(frame_cursor, @max(@as(u32, 8), algn));
                frame_cursor += alignUpU32(sz, 8);
                stackalloc_off[iid.toIndex().?] = @intCast(frame_cursor);
            } else if (hop == .call or hop == .call_indirect) {
                var p_tys: std.ArrayList(ids.TypeId) = .empty;
                defer p_tys.deinit(allocator);
                var r_tys: std.ArrayList(ids.TypeId) = .empty;
                defer r_tys.deinit(allocator);
                var p_exts: std.ArrayList(types.AbiExt) = .empty;
                defer p_exts.deinit(allocator);
                var r_exts: std.ArrayList(types.AbiExt) = .empty;
                defer r_exts.deinit(allocator);
                var cc: types.CallingConv = .internal;
                var variadic = false;
                if (hop == .call_indirect) {
                    const fn_ty = mod.types.get(func.values.items[ops[0].value.toIndex().?].ty).?.fnptr;
                    cc = fn_ty.cc;
                    variadic = fn_ty.variadic;
                    try p_tys.appendSlice(allocator, mod.types.listSlice(fn_ty.params));
                    try r_tys.appendSlice(allocator, mod.types.listSlice(fn_ty.results));
                    for (0..p_tys.items.len) |i| try p_exts.append(allocator, mod.types.extAt(fn_ty.param_exts, i));
                    for (0..r_tys.items.len) |i| try r_exts.append(allocator, mod.types.extAt(fn_ty.result_exts, i));
                } else {
                    const extra = func.instExtra(iid).?;
                    for (mod.functions.items) |*f| {
                        if (ids.SymbolId.eql(f.name, extra.symbol)) {
                            cc = f.cc;
                            variadic = f.variadic;
                            for (f.params.items) |pv| try p_tys.append(allocator, f.values.items[pv.toIndex().?].ty);
                            try r_tys.appendSlice(allocator, f.result_types.items);
                            try p_exts.appendSlice(allocator, f.param_exts.items);
                            try r_exts.appendSlice(allocator, f.result_exts.items);
                            break;
                        }
                    }
                }
                const fixed = p_tys.items.len;
                if (variadic) try mod.types.appendVarargs(allocator, inst.ty, &p_tys, &p_exts);
                var csig = abi.classifyCall(allocator, target, &mod.types, p_tys.items, r_tys.items, cc, p_exts.items, r_exts.items, if (variadic) fixed else null) catch return error.UnsupportedAbiSignature;
                defer csig.deinit();
                max_out_stack = @max(max_out_stack, csig.stack_bytes);
            } else if ((hop == .memcpy or hop == .memmove or hop == .memset) and target.abi == .win64) {
                max_out_stack = @max(max_out_stack, 32);
            }
        }
    }

    const func_uses_ymm: bool = blk_ymm: {
        for (func.block_order.items) |bid| {
            const blk = &func.blocks.items[bid.toIndex().?];
            if (!blk.alive) continue;
            for (blk.insts.items) |iid| {
                const inst = func.insts.items[iid.toIndex().?];
                if (!inst.alive) continue;
                const hop = opcodes.fromId(inst.opcode).?;
                const res = func.instResults(iid) orelse &.{};
                if (res.len > 0) {
                    if (vecInfo(&mod.types, func.values.items[res[0].toIndex().?].ty)) |vd| {
                        if (vd.total_bytes == 32) {
                            const fp = (vd.elem == .f32 or vd.elem == .f64);
                            if (features.avx2 or (features.avx and fp) or (hop == .fma and features.fma)) {
                                break :blk_ymm true;
                            }
                        }
                    }
                }
            }
        }
        break :blk_ymm false;
    };

    const total_frame = alignUpU32(frame_cursor + max_out_stack, 16);

    var xb = encoder.X64Buffer.init(allocator);
    errdefer xb.deinit();
    xb.vex128 = features.avx;

    // 2. Emit prologue (push rbp keeps rsp 16-byte aligned; Win64 touches guard pages >= 4096B).
    try xb.pushGpr(.rbp);
    try xb.movGpr(.w64, .rbp, .rsp);
    if (total_frame > 0) {
        if (target.abi == .win64 and total_frame >= 4096) {
            const pages = total_frame / 4096;
            const rem = total_frame % 4096;
            try xb.movImm32(.r10, pages);
            const probe_lp = xb.currentOffset();
            try xb.subImm32(.w64, .rsp, 4096);
            try xb.storeGpr(.b32, .rsp, 0, .rax);
            try xb.subImm32(.w32, .r10, 1);
            const jnz_probe = try xb.jccRel32LocalPlaceholder(.ne);
            xb.patchRel32At(jnz_probe, probe_lp);
            if (rem > 0) {
                try xb.subImm32(.w64, .rsp, @intCast(rem));
            }
        } else {
            try xb.subImm32(.w64, .rsp, @intCast(total_frame));
        }
    }

    // 3. Spill incoming SysV parameters into their home slots.
    var fn_p_tys: std.ArrayList(ids.TypeId) = .empty;
    defer fn_p_tys.deinit(allocator);
    for (func.params.items) |pv| try fn_p_tys.append(allocator, func.values.items[pv.toIndex().?].ty);
    var fn_sig = abi.classifySignature(allocator, target, &mod.types, fn_p_tys.items, func.result_types.items, func.cc, func.param_exts.items, func.result_exts.items) catch return error.UnsupportedAbiSignature;
    defer fn_sig.deinit();

    for (func.params.items, fn_p_tys.items, fn_sig.params) |pv, p_ty, loc| {
        const off = slot_off[pv.toIndex().?];
        const data = mod.types.get(p_ty).?;
        switch (loc) {
            .gpr => |gpr| {
                const bits = intBitWidth(&mod.types, p_ty, target);
                try xb.movGpr(.w64, .rax, gpr);
                if (bits == 8) try xb.movzx8(.rax, .rax) else if (bits == 16) try xb.movzx16(.rax, .rax);
                try xb.storeGpr(.b64, .rbp, -off, .rax);
            },
            .xmm => |xmm| {
                if (data == .vec) {
                    try xb.movdquStore(.rbp, -off, xmm);
                } else {
                    const fw: encoder.FpWidth = if (data == .f64) .f64 else .f32;
                    try xb.storeXmm(fw, .rbp, -off, xmm);
                }
            },
            .stack => |st| {
                const caller_off: i32 = 16 + @as(i32, @intCast(st.offset));
                if (data == .vec) {
                    try xb.movdquLoad(.xmm0, .rbp, caller_off);
                    try xb.movdquStore(.rbp, -off, .xmm0);
                } else if (data == .i128) {
                    try xb.loadGpr(.b64, .rax, .rbp, caller_off);
                    try xb.storeGpr(.b64, .rbp, -off, .rax);
                    try xb.loadGpr(.b64, .rax, .rbp, caller_off + 8);
                    try xb.storeGpr(.b64, .rbp, -off + 8, .rax);
                } else if (isFpScalar(data)) {
                    const fw: encoder.FpWidth = if (data == .f64) .f64 else .f32;
                    try xb.loadXmm(fw, .xmm0, .rbp, caller_off);
                    try xb.storeXmm(fw, .rbp, -off, .xmm0);
                } else {
                    const ms = memSizeForType(&mod.types, p_ty, target).?;
                    try xb.loadGpr(ms, .rax, .rbp, caller_off);
                    try xb.storeGpr(.b64, .rbp, -off, .rax);
                }
            },
        }
    }

    const block_offsets = try allocator.alloc(u32, func.blocks.items.len);
    defer allocator.free(block_offsets);
    @memset(block_offsets, 0);

    // 4. Lower blocks and instructions.
    // HIR §5.2: NaN-producing FP results with bit-observing uses are canonicalized in their stack
    // slot before the next instruction of the block reads them (SSE default NaN is negative and
    // input NaN payloads propagate).
    const nan_plan = fp_canon.plan(allocator, mod, func) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.UnsupportedInstruction,
    };
    defer allocator.free(nan_plan);
    var pending_canon: ?ids.ValueId = null;
    for (func.block_order.items, 0..) |hir_blk_id, ord_idx| {
        const b_idx = hir_blk_id.toIndex().?;
        const hir_blk = &func.blocks.items[b_idx];
        if (!hir_blk.alive) continue;

        block_offsets[b_idx] = xb.currentOffset();

        // HIR §5.2 / P3.5: raw FP block parameters with bit-observing uses are canonicalized in
        // their slots at block entry; the incoming edges copied them unchanged.
        for (hir_blk.params.items) |bp| {
            const pi = bp.toIndex().?;
            if (nan_plan[pi]) try canonicalizeNanSlot(&xb, mod, func.values.items[pi].ty, -slot_off[pi]);
        }

        const next_live_blk: ?ids.BlockId = blk: {
            var k = ord_idx + 1;
            while (k < func.block_order.items.len) : (k += 1) {
                const nb = func.block_order.items[k];
                if (func.blocks.items[nb.toIndex().?].alive) break :blk nb;
            }
            break :blk null;
        };

        for (hir_blk.insts.items) |inst_id| {
            const inst = func.insts.items[inst_id.toIndex().?];
            if (!inst.alive) continue;
            const hop = opcodes.fromId(inst.opcode).?;
            const results = func.instResults(inst_id) orelse &.{};
            const extra = func.instExtra(inst_id) orelse .none;

            if (pending_canon) |pv| {
                try canonicalizeNanSlot(&xb, mod, func.values.items[pv.toIndex().?].ty, -slot_off[pv.toIndex().?]);
                pending_canon = null;
            }
            if (results.len == 1 and nan_plan[results[0].toIndex().?]) pending_canon = results[0];

            scratch_ops.clearRetainingCapacity();
            const ops: []const module_mod.Operand = if (func.instRichOperands(inst_id)) |rich|
                rich
            else blk2: {
                const v_ops = func.instOperands(inst_id) orelse &.{};
                try scratch_ops.ensureUnusedCapacity(allocator, v_ops.len);
                for (v_ops) |v| scratch_ops.appendAssumeCapacity(.{ .value = v });
                break :blk2 scratch_ops.items;
            };

            switch (hop) {
                .const_op => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const data = mod.types.get(res_ty).?;
                    if (data == .i128) {
                        const off = -slot_off[dst_val.toIndex().?];
                        const u: u128 = @bitCast(ops[0].literal.int);
                        const lo: u64 = @truncate(u);
                        const hi: u64 = @truncate(u >> 64);
                        try xb.movImm64(.rax, lo);
                        try xb.storeGpr(.b64, .rbp, off, .rax);
                        try xb.movImm64(.rax, hi);
                        try xb.storeGpr(.b64, .rbp, off + 8, .rax);
                    } else if (isHalfFp(data)) {
                        const bits: u64 = literalBits(ops[0].literal, data) & 0xffff;
                        try xb.movImm64(.rax, bits);
                        try storeGprResult(&xb, slot_off, dst_val, 16, .rax);
                    } else if (isFpScalar(data)) {
                        try loadXmmOperand(&xb, mod, slot_off, ops[0], res_ty, .xmm0);
                        try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                    } else {
                        const bits = intBitWidth(&mod.types, res_ty, target);
                        try loadGprOperand(&xb, mod, slot_off, ops[0], res_ty, .rax, bits);
                        try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                    }
                },

                .add, .sub, .mul, .bit_and, .bit_or, .bit_xor => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    if (mod.types.get(res_ty).? == .i128) {
                        if (hop == .mul) return error.UnsupportedInstruction;
                        const dst_off = -slot_off[dst_val.toIndex().?];
                        const loadHalf = struct {
                            fn go(xbuf: *encoder.X64Buffer, soff: []const i32, operand: module_mod.Operand, hi: bool, reg: abi.Gpr) !void {
                                switch (operand) {
                                    .value => |v| {
                                        const o = -soff[v.toIndex().?] + @as(i32, if (hi) 8 else 0);
                                        try xbuf.loadGpr(.b64, reg, .rbp, o);
                                    },
                                    .literal => |lit| {
                                        const u: u128 = @bitCast(lit.int);
                                        const half: u64 = if (hi) @truncate(u >> 64) else @truncate(u);
                                        try xbuf.movImm64(reg, half);
                                    },
                                }
                            }
                        }.go;
                        if (hop == .add or hop == .sub) {
                            try loadHalf(&xb, slot_off, ops[0], false, .rax);
                            try loadHalf(&xb, slot_off, ops[1], false, .rcx);
                            if (hop == .add) try xb.addGpr(.w64, .rax, .rcx) else try xb.subGpr(.w64, .rax, .rcx);
                            try xb.storeGpr(.b64, .rbp, dst_off, .rax);
                            try loadHalf(&xb, slot_off, ops[0], true, .rax);
                            try loadHalf(&xb, slot_off, ops[1], true, .rcx);
                            if (hop == .add) try xb.adcGpr(.w64, .rax, .rcx) else try xb.sbbGpr(.w64, .rax, .rcx);
                            try xb.storeGpr(.b64, .rbp, dst_off + 8, .rax);
                        } else {
                            for ([_]bool{ false, true }) |is_hi| {
                                try loadHalf(&xb, slot_off, ops[0], is_hi, .rax);
                                try loadHalf(&xb, slot_off, ops[1], is_hi, .rcx);
                                switch (hop) {
                                    .bit_and => try xb.andGpr(.w64, .rax, .rcx),
                                    .bit_or => try xb.orGpr(.w64, .rax, .rcx),
                                    .bit_xor => try xb.xorGpr(.w64, .rax, .rcx),
                                    else => unreachable,
                                }
                                try xb.storeGpr(.b64, .rbp, dst_off + @as(i32, if (is_hi) 8 else 0), .rax);
                            }
                        }
                        continue;
                    }
                    if (vecInfo(&mod.types, res_ty)) |vd| {
                        const dst_off = -slot_off[dst_val.toIndex().?];
                        const lhs_off = -slot_off[ops[0].value.toIndex().?];
                        const rhs_off = -slot_off[ops[1].value.toIndex().?];
                        const use_avx2_256 = (vd.total_bytes == 32 and features.avx2 and (hop == .bit_and or hop == .bit_or or hop == .bit_xor or ((hop == .add or hop == .sub) and (vd.elem == .i32 or vd.elem == .i64)) or (hop == .mul and vd.elem == .i32)));
                        if (use_avx2_256) {
                            try xb.vmovdquLoad256(.xmm0, .rbp, lhs_off);
                            try xb.vmovdquLoad256(.xmm1, .rbp, rhs_off);
                            switch (hop) {
                                .add => if (vd.elem == .i64) try xb.vpaddq256(.xmm0, .xmm0, .xmm1) else try xb.vpaddd256(.xmm0, .xmm0, .xmm1),
                                .sub => if (vd.elem == .i64) try xb.vpsubq256(.xmm0, .xmm0, .xmm1) else try xb.vpsubd256(.xmm0, .xmm0, .xmm1),
                                .mul => try xb.vpmulld256(.xmm0, .xmm0, .xmm1),
                                .bit_and => try xb.vpand256(.xmm0, .xmm0, .xmm1),
                                .bit_or => try xb.vpor256(.xmm0, .xmm0, .xmm1),
                                .bit_xor => try xb.vpxor256(.xmm0, .xmm0, .xmm1),
                                else => unreachable,
                            }
                            try xb.vmovdquStore256(.rbp, dst_off, .xmm0);
                        } else {
                            var chunk: i32 = 0;
                            while (chunk < @as(i32, @intCast(vd.total_bytes))) : (chunk += 16) {
                                try emitVec128SseBinop(&xb, features, hop, vd.elem, dst_off + chunk, lhs_off + chunk, rhs_off + chunk);
                            }
                        }
                        continue;
                    }
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const w = widthForBits(bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], res_ty, .rax, bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], res_ty, .rcx, bits);
                    switch (hop) {
                        .add => try xb.addGpr(w, .rax, .rcx),
                        .sub => try xb.subGpr(w, .rax, .rcx),
                        .mul => try xb.imulGpr(w, .rax, .rcx),
                        .bit_and => try xb.andGpr(w, .rax, .rcx),
                        .bit_or => try xb.orGpr(w, .rax, .rcx),
                        .bit_xor => try xb.xorGpr(w, .rax, .rcx),
                        else => unreachable,
                    }
                    try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                },

                .sdiv, .udiv, .srem, .urem => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const is_signed = (hop == .sdiv or hop == .srem);
                    const is_rem = (hop == .srem or hop == .urem);
                    const w = widthForBits(bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], res_ty, .rax, bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], res_ty, .rcx, bits);

                    if (is_signed and (bits == 8 or bits == 16)) {
                        if (bits == 8) {
                            try xb.movsx8(.w32, .rax, .rax);
                            try xb.movsx8(.w32, .rcx, .rcx);
                        } else {
                            try xb.movsx16(.w32, .rax, .rax);
                            try xb.movsx16(.w32, .rcx, .rcx);
                        }
                    }

                    // Div-by-zero trap -> ud2
                    try xb.testGpr(w, .rcx, .rcx);
                    const jnz_ok = try xb.jccRel32LocalPlaceholder(.ne);
                    try xb.ud2();
                    xb.patchRel32At(jnz_ok, xb.currentOffset());

                    if (is_signed) {
                        // Signed INT_MIN / -1 trap
                        try xb.cmpImm32(w, .rcx, -1);
                        const jne_ok = try xb.jccRel32LocalPlaceholder(.ne);
                        const min_u: u64 = switch (bits) {
                            8 => @bitCast(@as(i64, std.math.minInt(i8))),
                            16 => @bitCast(@as(i64, std.math.minInt(i16))),
                            32 => @as(u32, @bitCast(@as(i32, std.math.minInt(i32)))),
                            64 => @bitCast(@as(i64, std.math.minInt(i64))),
                            else => unreachable,
                        };
                        try xb.movImm64(.rdx, min_u);
                        try xb.cmpGpr(w, .rax, .rdx);
                        const jne_ok2 = try xb.jccRel32LocalPlaceholder(.ne);
                        try xb.ud2();
                        const ok_off = xb.currentOffset();
                        xb.patchRel32At(jne_ok, ok_off);
                        xb.patchRel32At(jne_ok2, ok_off);

                        if (w == .w64) try xb.cqo() else try xb.cdq();
                        try xb.idivGpr(w, .rcx);
                    } else {
                        try xb.movImm32(.rdx, 0);
                        try xb.divGpr(w, .rcx);
                    }
                    try storeGprResult(&xb, slot_off, dst_val, bits, if (is_rem) .rdx else .rax);
                },

                .neg, .bit_not, .bswap => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    if (mod.types.get(res_ty).? == .i128) {
                        if (hop == .bswap) return error.UnsupportedInstruction;
                        const dst_off = -slot_off[dst_val.toIndex().?];
                        const src_off = -slot_off[ops[0].value.toIndex().?];
                        if (hop == .neg) {
                            try xb.loadGpr(.b64, .rcx, .rbp, src_off);
                            try xb.movImm32(.rax, 0);
                            try xb.subGpr(.w64, .rax, .rcx);
                            try xb.storeGpr(.b64, .rbp, dst_off, .rax);
                            try xb.loadGpr(.b64, .rcx, .rbp, src_off + 8);
                            try xb.movImm32(.rax, 0);
                            try xb.sbbGpr(.w64, .rax, .rcx);
                            try xb.storeGpr(.b64, .rbp, dst_off + 8, .rax);
                        } else {
                            for ([_]i32{ 0, 8 }) |d| {
                                try xb.loadGpr(.b64, .rax, .rbp, src_off + d);
                                try xb.notGpr(.w64, .rax);
                                try xb.storeGpr(.b64, .rbp, dst_off + d, .rax);
                            }
                        }
                        continue;
                    }
                    if (vecInfo(&mod.types, res_ty)) |vd| {
                        if (hop == .bswap) return error.UnsupportedInstruction;
                        const dst_off = -slot_off[dst_val.toIndex().?];
                        const src_off = -slot_off[ops[0].value.toIndex().?];
                        var chunk: i32 = 0;
                        while (chunk < @as(i32, @intCast(vd.total_bytes))) : (chunk += 16) {
                            try emitVec128SseUnop(&xb, hop, vd.elem, dst_off + chunk, src_off + chunk);
                        }
                        continue;
                    }
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const w = widthForBits(bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], res_ty, .rax, bits);
                    switch (hop) {
                        .neg => try xb.negGpr(w, .rax),
                        .bit_not => if (bits == 1) try xb.xorImm32(.w32, .rax, 1) else try xb.notGpr(w, .rax),
                        .bswap => {
                            if (bits == 16) {
                                try xb.bswap(.w32, .rax);
                                try xb.movImm32(.rcx, 16);
                                try xb.shrCl(.w32, .rax);
                            } else {
                                try xb.bswap(w, .rax);
                            }
                        },
                        else => unreachable,
                    }
                    try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                },

                .shl, .lshr, .ashr, .rotl, .rotr => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const w = widthForBits(bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], res_ty, .rax, bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], res_ty, .rcx, bits);

                    if (hop == .shl or hop == .lshr or hop == .ashr) {
                        try xb.cmpImm32(w, .rcx, bits);
                        const jb_ok = try xb.jccRel32LocalPlaceholder(.b);
                        try xb.ud2();
                        xb.patchRel32At(jb_ok, xb.currentOffset());
                    }

                    if (hop == .ashr and (bits == 8 or bits == 16)) {
                        if (bits == 8) try xb.movsx8(.w32, .rax, .rax) else try xb.movsx16(.w32, .rax, .rax);
                    }

                    switch (hop) {
                        .shl => try xb.shlCl(w, .rax),
                        .lshr => try xb.shrCl(w, .rax),
                        .ashr => try xb.sarCl(w, .rax),
                        // 8/16-bit rotates must use the operand-sized form (H02 fuzz regression).
                        .rotl => if (bits < 32) try xb.rotNarrowRaxCl(if (bits == 8) .b8 else .b16, false) else try xb.rolCl(w, .rax),
                        .rotr => if (bits < 32) try xb.rotNarrowRaxCl(if (bits == 8) .b8 else .b16, true) else try xb.rorCl(w, .rax),
                        else => unreachable,
                    }
                    try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                },

                .clz, .ctz, .popcnt, .bitrev => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const w = widthForBits(bits);
                    // Use volatile `r10` (avoid `rsi` which is callee-saved on Win64).
                    try loadGprOperand(&xb, mod, slot_off, ops[0], res_ty, .r10, bits);
                    // Narrow operands are counted on their zero-extended value; LZCNT/TZCNT/POPCNT
                    // are used only when the CPU profile has them (on CPUs without LZCNT the
                    // encoding silently executes as BSR), else baseline BSR/BSF/SWAR sequences.
                    if (bits == 8) try xb.movzx8(.r10, .r10) else if (bits == 16) try xb.movzx16(.r10, .r10);
                    switch (hop) {
                        .clz => if (features.lzcnt) {
                            try xb.lzcnt(w, .rax, .r10);
                            if (bits < 32) try xb.subImm32(.w32, .rax, 32 - @as(i32, bits));
                        } else {
                            try xb.movImm32(.rax, bits);
                            try xb.testGpr(w, .r10, .r10);
                            const jz_done = try xb.jccRel32LocalPlaceholder(.e);
                            try xb.bsr(w, .rax, .r10);
                            try xb.movImm32(.rcx, bits - 1);
                            try xb.subGpr(.w32, .rcx, .rax);
                            try xb.movGpr(.w32, .rax, .rcx);
                            xb.patchRel32At(jz_done, xb.currentOffset());
                        },
                        .ctz => if (bits < 32) {
                            // A sentinel bit at position `bits` makes ctz(0) = bits and the source nonzero.
                            try xb.movImm32(.rcx, @as(u32, 1) << @intCast(bits));
                            try xb.orGpr(.w32, .r10, .rcx);
                            if (features.bmi1) try xb.tzcnt(.w32, .rax, .r10) else try xb.bsf(.w32, .rax, .r10);
                        } else if (features.bmi1) {
                            try xb.tzcnt(w, .rax, .r10);
                        } else {
                            try xb.movImm32(.rax, bits);
                            try xb.testGpr(w, .r10, .r10);
                            const jz_done = try xb.jccRel32LocalPlaceholder(.e);
                            try xb.bsf(w, .rax, .r10);
                            xb.patchRel32At(jz_done, xb.currentOffset());
                        },
                        .popcnt => if (features.popcnt) {
                            try xb.popcnt(w, .rax, .r10);
                        } else {
                            // 64-bit SWAR popcount of the zero-extended value (clobbers rcx, rdx, r9).
                            try xb.movGpr(.w64, .rax, .r10);
                            try xb.movGpr(.w64, .rdx, .rax);
                            try xb.movImm32(.rcx, 1);
                            try xb.shrCl(.w64, .rdx);
                            try xb.movImm64(.r9, 0x5555_5555_5555_5555);
                            try xb.andGpr(.w64, .rdx, .r9);
                            try xb.subGpr(.w64, .rax, .rdx);
                            try xb.movGpr(.w64, .rdx, .rax);
                            try xb.movImm64(.r9, 0x3333_3333_3333_3333);
                            try xb.andGpr(.w64, .rax, .r9);
                            try xb.movImm32(.rcx, 2);
                            try xb.shrCl(.w64, .rdx);
                            try xb.andGpr(.w64, .rdx, .r9);
                            try xb.addGpr(.w64, .rax, .rdx);
                            try xb.movGpr(.w64, .rdx, .rax);
                            try xb.movImm32(.rcx, 4);
                            try xb.shrCl(.w64, .rdx);
                            try xb.addGpr(.w64, .rax, .rdx);
                            try xb.movImm64(.r9, 0x0f0f_0f0f_0f0f_0f0f);
                            try xb.andGpr(.w64, .rax, .r9);
                            try xb.movImm64(.r9, 0x0101_0101_0101_0101);
                            try xb.imulGpr(.w64, .rax, .r9);
                            try xb.movImm32(.rcx, 56);
                            try xb.shrCl(.w64, .rax);
                        },
                        .bitrev => {
                            // Software bit-reverse loop over `bits` iterations (`r9` = counter, `rcx` = 1).
                            try xb.movImm32(.rax, 0);
                            try xb.movImm32(.r9, bits);
                            try xb.movImm32(.rcx, 1);
                            const lp_off = xb.currentOffset();
                            try xb.shlCl(.w64, .rax);
                            try xb.movGpr(.w64, .rdx, .r10);
                            try xb.andGpr(.w64, .rdx, .rcx);
                            try xb.orGpr(.w64, .rax, .rdx);
                            try xb.shrCl(.w64, .r10);
                            try xb.subImm32(.w32, .r9, 1);
                            const jnz_lp = try xb.jccRel32LocalPlaceholder(.ne);
                            xb.patchRel32At(jnz_lp, lp_off);
                        },
                        else => unreachable,
                    }
                    try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                },

                .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge, .ptrcmp_eq, .ptrcmp_ne, .ptrcmp_lt, .ptrcmp_le, .ptrcmp_gt, .ptrcmp_ge => {
                    const dst_val = results[0];
                    const cmp_ty = if (ops[0] == .value)
                        func.values.items[ops[0].value.toIndex().?].ty
                    else
                        func.values.items[ops[1].value.toIndex().?].ty;
                    if (mod.types.get(cmp_ty).? == .i128) {
                        if (hop != .icmp_eq and hop != .icmp_ne) return error.UnsupportedInstruction;
                        const a_off = if (ops[0] == .value) -slot_off[ops[0].value.toIndex().?] else 0;
                        const b_off = if (ops[1] == .value) -slot_off[ops[1].value.toIndex().?] else 0;
                        const readHalf = struct {
                            fn go(xbuf: *encoder.X64Buffer, operand: module_mod.Operand, off_val: i32, hi: bool, reg: abi.Gpr) !void {
                                switch (operand) {
                                    .value => try xbuf.loadGpr(.b64, reg, .rbp, off_val + @as(i32, if (hi) 8 else 0)),
                                    .literal => |lit| {
                                        const u: u128 = @bitCast(lit.int);
                                        try xbuf.movImm64(reg, if (hi) @truncate(u >> 64) else @truncate(u));
                                    },
                                }
                            }
                        }.go;
                        try readHalf(&xb, ops[0], a_off, false, .rax);
                        try readHalf(&xb, ops[1], b_off, false, .rcx);
                        try xb.xorGpr(.w64, .rax, .rcx);
                        try readHalf(&xb, ops[0], a_off, true, .rdx);
                        try readHalf(&xb, ops[1], b_off, true, .rcx);
                        try xb.xorGpr(.w64, .rdx, .rcx);
                        try xb.orGpr(.w64, .rax, .rdx);
                        try xb.testGpr(.w64, .rax, .rax);
                        try xb.setcc(if (hop == .icmp_eq) .e else .ne, .rax);
                        try xb.movzx8(.rax, .rax);
                        try storeGprResult(&xb, slot_off, dst_val, 32, .rax);
                        continue;
                    }
                    const bits = intBitWidth(&mod.types, cmp_ty, target);
                    const w = widthForBits(bits);
                    const is_signed_cmp = (hop == .icmp_slt or hop == .icmp_sle or hop == .icmp_sgt or hop == .icmp_sge);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], cmp_ty, .rax, bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], cmp_ty, .rcx, bits);
                    if (is_signed_cmp and (bits == 8 or bits == 16)) {
                        if (bits == 8) {
                            try xb.movsx8(.w32, .rax, .rax);
                            try xb.movsx8(.w32, .rcx, .rcx);
                        } else {
                            try xb.movsx16(.w32, .rax, .rax);
                            try xb.movsx16(.w32, .rcx, .rcx);
                        }
                    }
                    try xb.cmpGpr(w, .rax, .rcx);
                    try xb.setcc(icmpToCond(hop), .rax);
                    try xb.movzx8(.rax, .rax);
                    try storeGprResult(&xb, slot_off, dst_val, 32, .rax);
                },

                .select => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const data = mod.types.get(res_ty).?;
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.bool_id, .rcx, 8);
                    try xb.testGpr(.w32, .rcx, .rcx);
                    if (data == .i128) {
                        const dst_off = -slot_off[dst_val.toIndex().?];
                        const copyHalf = struct {
                            fn go(xbuf: *encoder.X64Buffer, soff: []const i32, operand: module_mod.Operand, d_off: i32) !void {
                                for ([_]i32{ 0, 8 }) |d| {
                                    switch (operand) {
                                        .value => |v| try xbuf.loadGpr(.b64, .rax, .rbp, -soff[v.toIndex().?] + d),
                                        .literal => |lit| {
                                            const u: u128 = @bitCast(lit.int);
                                            try xbuf.movImm64(.rax, if (d == 8) @truncate(u >> 64) else @truncate(u));
                                        },
                                    }
                                    try xbuf.storeGpr(.b64, .rbp, d_off + d, .rax);
                                }
                            }
                        }.go;
                        const jz_f = try xb.jccRel32LocalPlaceholder(.e);
                        try copyHalf(&xb, slot_off, ops[1], dst_off);
                        const jmp_d = try xb.jmpRel32LocalPlaceholder();
                        xb.patchRel32At(jz_f, xb.currentOffset());
                        try copyHalf(&xb, slot_off, ops[2], dst_off);
                        xb.patchRel32At(jmp_d, xb.currentOffset());
                    } else if (isFpScalar(data)) {
                        const fw: encoder.FpWidth = if (data == .f64) .f64 else .f32;
                        try loadXmmOperand(&xb, mod, slot_off, ops[1], res_ty, .xmm0);
                        try loadXmmOperand(&xb, mod, slot_off, ops[2], res_ty, .xmm1);
                        const jnz_t = try xb.jccRel32LocalPlaceholder(.ne);
                        try xb.movFp(fw, .xmm0, .xmm1);
                        xb.patchRel32At(jnz_t, xb.currentOffset());
                        try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                    } else {
                        const bits = intBitWidth(&mod.types, res_ty, target);
                        const w = widthForBits(bits);
                        try loadGprOperand(&xb, mod, slot_off, ops[2], res_ty, .rax, bits);
                        try loadGprOperand(&xb, mod, slot_off, ops[1], res_ty, .rdx, bits);
                        try xb.testGpr(.w32, .rcx, .rcx);
                        try xb.cmovcc(w, .ne, .rax, .rdx);
                        try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                    }
                },

                .guard => {
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.bool_id, .rax, 8);
                    try xb.testGpr(.w32, .rax, .rax);
                    const jnz_ok = try xb.jccRel32LocalPlaceholder(.ne);
                    try xb.ud2();
                    xb.patchRel32At(jnz_ok, xb.currentOffset());
                },

                .add_checked_s, .add_checked_u, .sub_checked_s, .sub_checked_u => {
                    const dst_val = results[0];
                    const dst_ovf = results[1];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const w = widthForBits(bits);
                    const is_add = (hop == .add_checked_s or hop == .add_checked_u);
                    const is_signed = (hop == .add_checked_s or hop == .sub_checked_s);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], res_ty, .rax, bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], res_ty, .rcx, bits);
                    if (is_add) try xb.addGpr(w, .rax, .rcx) else try xb.subGpr(w, .rax, .rcx);
                    try xb.setcc(if (is_signed) .o else .b, .rdx);
                    try xb.movzx8(.rdx, .rdx);
                    try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                    try storeGprResult(&xb, slot_off, dst_ovf, 8, .rdx);
                },

                .add_trap_s, .add_trap_u, .sub_trap_s, .sub_trap_u, .mul_trap_s, .mul_trap_u => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const w = widthForBits(bits);
                    const is_signed = (hop == .add_trap_s or hop == .sub_trap_s or hop == .mul_trap_s);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], res_ty, .rax, bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], res_ty, .rcx, bits);
                    switch (hop) {
                        .add_trap_s, .add_trap_u => try xb.addGpr(w, .rax, .rcx),
                        .sub_trap_s, .sub_trap_u => try xb.subGpr(w, .rax, .rcx),
                        .mul_trap_s, .mul_trap_u => try xb.imulGpr(w, .rax, .rcx),
                        else => unreachable,
                    }
                    const ok_cond: encoder.Cond = if (is_signed) .no else .ae;
                    const jok = try xb.jccRel32LocalPlaceholder(ok_cond);
                    try xb.ud2();
                    xb.patchRel32At(jok, xb.currentOffset());
                    try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                },

                .fadd, .fsub, .fmul, .fdiv => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    if (vecInfo(&mod.types, res_ty)) |vd| {
                        const dst_off = -slot_off[dst_val.toIndex().?];
                        const lhs_off = -slot_off[ops[0].value.toIndex().?];
                        const rhs_off = -slot_off[ops[1].value.toIndex().?];
                        if (vd.total_bytes == 32 and features.avx) {
                            try xb.vmovdquLoad256(.xmm0, .rbp, lhs_off);
                            try xb.vmovdquLoad256(.xmm1, .rbp, rhs_off);
                            switch (hop) {
                                .fadd => if (vd.elem == .f64) try xb.vaddpd256(.xmm0, .xmm0, .xmm1) else try xb.vaddps256(.xmm0, .xmm0, .xmm1),
                                .fsub => if (vd.elem == .f64) try xb.vsubpd256(.xmm0, .xmm0, .xmm1) else try xb.vsubps256(.xmm0, .xmm0, .xmm1),
                                .fmul => if (vd.elem == .f64) try xb.vmulpd256(.xmm0, .xmm0, .xmm1) else try xb.vmulps256(.xmm0, .xmm0, .xmm1),
                                .fdiv => if (vd.elem == .f64) try xb.vdivpd256(.xmm0, .xmm0, .xmm1) else try xb.vdivps256(.xmm0, .xmm0, .xmm1),
                                else => unreachable,
                            }
                            try xb.vmovdquStore256(.rbp, dst_off, .xmm0);
                        } else {
                            var chunk: i32 = 0;
                            while (chunk < @as(i32, @intCast(vd.total_bytes))) : (chunk += 16) {
                                try emitVec128SseBinop(&xb, features, hop, vd.elem, dst_off + chunk, lhs_off + chunk, rhs_off + chunk);
                            }
                        }
                        continue;
                    }
                    const fw: encoder.FpWidth = if (mod.types.get(res_ty).? == .f64) .f64 else .f32;
                    try loadXmmOperand(&xb, mod, slot_off, ops[0], res_ty, .xmm0);
                    try loadXmmOperand(&xb, mod, slot_off, ops[1], res_ty, .xmm1);
                    switch (hop) {
                        .fadd => try xb.addFp(fw, .xmm0, .xmm1),
                        .fsub => try xb.subFp(fw, .xmm0, .xmm1),
                        .fmul => try xb.mulFp(fw, .xmm0, .xmm1),
                        .fdiv => try xb.divFp(fw, .xmm0, .xmm1),
                        else => unreachable,
                    }
                    try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                },

                .fmin, .fmax, .fminnum, .fmaxnum => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const res_td = mod.types.get(res_ty).?;
                    if (res_td != .f32 and res_td != .f64) return error.UnsupportedInstruction;
                    const fw: encoder.FpWidth = if (res_td == .f64) .f64 else .f32;
                    const is_max = (hop == .fmax or hop == .fmaxnum);
                    try loadXmmOperand(&xb, mod, slot_off, ops[0], res_ty, .xmm0);
                    try loadXmmOperand(&xb, mod, slot_off, ops[1], res_ty, .xmm1);
                    if (hop == .fmin or hop == .fmax) {
                        try emitStrictScalarFminMax(&xb, fw, is_max);
                    } else {
                        // Exactly one NaN (quiet or signaling) selects the numeric operand.
                        try xb.ucomis(fw, .xmm0, .xmm0);
                        const j_a_nan = try xb.jccRel32LocalPlaceholder(.p);
                        try xb.ucomis(fw, .xmm1, .xmm1);
                        const j_b_nan = try xb.jccRel32LocalPlaceholder(.p);
                        try emitStrictScalarFminMax(&xb, fw, is_max);
                        const j_done = try xb.jmpRel32LocalPlaceholder();
                        xb.patchRel32At(j_a_nan, xb.currentOffset());
                        try xb.movFp(fw, .xmm0, .xmm1); // both NaN: NaN, canonicalized by the NaN plan
                        const end_off = xb.currentOffset();
                        xb.patchRel32At(j_b_nan, end_off);
                        xb.patchRel32At(j_done, end_off);
                    }
                    try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                },

                .ffloor, .fceil, .ftrunc, .froundeven => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const res_td = mod.types.get(res_ty).?;
                    // Exact integral rounding needs SSE4.1 ROUNDSS/SD; baseline x86-64 is rejected.
                    if ((res_td != .f32 and res_td != .f64) or !features.sse4_1) return error.UnsupportedInstruction;
                    const fw: encoder.FpWidth = if (res_td == .f64) .f64 else .f32;
                    const mode: u8 = switch (hop) {
                        .froundeven => 0x8,
                        .ffloor => 0x9,
                        .fceil => 0xa,
                        else => 0xb,
                    };
                    try loadXmmOperand(&xb, mod, slot_off, ops[0], res_ty, .xmm1);
                    try xb.roundScalar(fw, .xmm0, .xmm1, mode);
                    try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                },

                .fsqrt, .fneg, .fabs => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const res_td = mod.types.get(res_ty).?;
                    if (isHalfFp(res_td)) {
                        if (hop != .fneg and hop != .fabs) return error.UnsupportedInstruction;
                        try xb.loadGpr(.b16, .rax, .rbp, -slot_off[ops[0].value.toIndex().?]);
                        try xb.movImm32(.rcx, if (hop == .fneg) 0x8000 else 0x7fff);
                        if (hop == .fneg) try xb.xorGpr(.w32, .rax, .rcx) else try xb.andGpr(.w32, .rax, .rcx);
                        try storeGprResult(&xb, slot_off, dst_val, 16, .rax);
                        continue;
                    }
                    if (vecInfo(&mod.types, res_ty)) |vd| {
                        const dst_off = -slot_off[dst_val.toIndex().?];
                        const src_off = -slot_off[ops[0].value.toIndex().?];
                        if (hop == .fsqrt and vd.total_bytes == 32 and features.avx) {
                            try xb.vmovdquLoad256(.xmm1, .rbp, src_off);
                            if (vd.elem == .f64) try xb.vsqrtpd256(.xmm0, .xmm1) else try xb.vsqrtps256(.xmm0, .xmm1);
                            try xb.vmovdquStore256(.rbp, dst_off, .xmm0);
                        } else {
                            var chunk: i32 = 0;
                            while (chunk < @as(i32, @intCast(vd.total_bytes))) : (chunk += 16) {
                                try emitVec128SseUnop(&xb, hop, vd.elem, dst_off + chunk, src_off + chunk);
                            }
                        }
                        continue;
                    }
                    const fw: encoder.FpWidth = if (mod.types.get(res_ty).? == .f64) .f64 else .f32;
                    try loadXmmOperand(&xb, mod, slot_off, ops[0], res_ty, .xmm0);
                    switch (hop) {
                        .fsqrt => try xb.sqrtFp(fw, .xmm0, .xmm0),
                        .fneg => {
                            try xb.movImm64(.r10, if (fw == .f64) 0x8000_0000_0000_0000 else 0x8000_0000);
                            try xb.movGprToXmm(if (fw == .f64) .w64 else .w32, .xmm1, .r10);
                            try xb.xorFp(fw, .xmm0, .xmm1);
                        },
                        .fabs => {
                            try xb.movImm64(.r10, if (fw == .f64) 0x7fff_ffff_ffff_ffff else 0x7fff_ffff);
                            try xb.movGprToXmm(if (fw == .f64) .w64 else .w32, .xmm1, .r10);
                            // bitwise AND via GPR cleanly on scalar bit representation
                            try xb.movXmmToGpr(if (fw == .f64) .w64 else .w32, .rax, .xmm0);
                            try xb.andGpr(if (fw == .f64) .w64 else .w32, .rax, .r10);
                            try xb.movGprToXmm(if (fw == .f64) .w64 else .w32, .xmm0, .rax);
                        },
                        else => unreachable,
                    }
                    try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                },

                .fma => {
                    if (!features.fma) return error.UnsupportedInstruction;
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const res_td = mod.types.get(res_ty).?;
                    if (isFpScalar(res_td)) {
                        try loadXmmOperand(&xb, mod, slot_off, ops[0], res_ty, .xmm0);
                        try loadXmmOperand(&xb, mod, slot_off, ops[1], res_ty, .xmm1);
                        try loadXmmOperand(&xb, mod, slot_off, ops[2], res_ty, .xmm2);
                        if (res_td == .f64) try xb.vfmadd213pd(false, .xmm0, .xmm1, .xmm2) else try xb.vfmadd213ps(false, .xmm0, .xmm1, .xmm2);
                        try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                        continue;
                    }
                    const vd = vecInfo(&mod.types, res_ty) orelse return error.UnsupportedInstruction;
                    const dst_off = -slot_off[dst_val.toIndex().?];
                    const a_off = -slot_off[ops[0].value.toIndex().?];
                    const b_off = -slot_off[ops[1].value.toIndex().?];
                    const c_off = -slot_off[ops[2].value.toIndex().?];
                    const l256 = (vd.total_bytes == 32);
                    if (l256) {
                        try xb.vmovdquLoad256(.xmm0, .rbp, a_off);
                        try xb.vmovdquLoad256(.xmm1, .rbp, b_off);
                        try xb.vmovdquLoad256(.xmm2, .rbp, c_off);
                        if (vd.elem == .f64) try xb.vfmadd213pd(true, .xmm0, .xmm1, .xmm2) else try xb.vfmadd213ps(true, .xmm0, .xmm1, .xmm2);
                        try xb.vmovdquStore256(.rbp, dst_off, .xmm0);
                    } else {
                        try xb.movdquLoad(.xmm0, .rbp, a_off);
                        try xb.movdquLoad(.xmm1, .rbp, b_off);
                        try xb.movdquLoad(.xmm2, .rbp, c_off);
                        if (vd.elem == .f64) try xb.vfmadd213pd(false, .xmm0, .xmm1, .xmm2) else try xb.vfmadd213ps(false, .xmm0, .xmm1, .xmm2);
                        try xb.movdquStore(.rbp, dst_off, .xmm0);
                    }
                },

                .fcmp_oeq, .fcmp_one, .fcmp_olt, .fcmp_ole, .fcmp_ogt, .fcmp_oge, .fcmp_ord, .fcmp_ueq, .fcmp_une, .fcmp_ult, .fcmp_ule, .fcmp_ugt, .fcmp_uge, .fcmp_uno => {
                    const dst_val = results[0];
                    const cmp_ty = func.values.items[ops[0].value.toIndex().?].ty;
                    const fw: encoder.FpWidth = if (mod.types.get(cmp_ty).? == .f64) .f64 else .f32;
                    try loadXmmOperand(&xb, mod, slot_off, ops[0], cmp_ty, .xmm0);
                    try loadXmmOperand(&xb, mod, slot_off, ops[1], cmp_ty, .xmm1);
                    try xb.ucomis(fw, .xmm0, .xmm1);
                    switch (hop) {
                        .fcmp_uno => try xb.setcc(.p, .rax),
                        .fcmp_ord => try xb.setcc(.np, .rax),
                        .fcmp_ogt => try xb.setcc(.a, .rax),
                        .fcmp_oge => try xb.setcc(.ae, .rax),
                        .fcmp_ult => try xb.setcc(.b, .rax),
                        .fcmp_ule => try xb.setcc(.be, .rax),
                        .fcmp_oeq => {
                            try xb.setcc(.e, .rax);
                            try xb.setcc(.np, .rcx);
                            try xb.andGpr(.w32, .rax, .rcx);
                        },
                        .fcmp_une => {
                            try xb.setcc(.ne, .rax);
                            try xb.setcc(.p, .rcx);
                            try xb.orGpr(.w32, .rax, .rcx);
                        },
                        .fcmp_one => try xb.setcc(.ne, .rax), // true if != and checks unordered below:
                        .fcmp_ueq => try xb.setcc(.e, .rax),
                        else => {
                            // Swap operands for ordered < / <= and unordered > / >= cleanly.
                            try xb.ucomis(fw, .xmm1, .xmm0);
                            const cc: encoder.Cond = switch (hop) {
                                .fcmp_olt => .a,
                                .fcmp_ole => .ae,
                                .fcmp_ugt => .b,
                                .fcmp_uge => .be,
                                else => unreachable,
                            };
                            try xb.setcc(cc, .rax);
                        },
                    }
                    if (hop == .fcmp_one) {
                        try xb.setcc(.np, .rcx);
                        try xb.andGpr(.w32, .rax, .rcx);
                    }
                    try xb.movzx8(.rax, .rax);
                    try storeGprResult(&xb, slot_off, dst_val, 32, .rax);
                },

                .trunc, .zext, .sext, .booltoint, .inttobool, .sitofp, .uitofp, .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating, .fpext, .fptrunc, .fpconvert, .bitcast, .ptrtoint, .inttoptr, .addrspacecast => {
                    const dst_val = results[0];
                    const dst_ty = func.values.items[dst_val.toIndex().?].ty;
                    const dst_data = mod.types.get(dst_ty).?;
                    const dst_bits = intBitWidth(&mod.types, dst_ty, target);
                    const src_val = ops[0].value;
                    const src_ty = func.values.items[src_val.toIndex().?].ty;
                    // `isize` converts like the fixed-width integer of the target pointer width.
                    const src_data = if (mod.types.get(src_ty).? == .isize) @as(types.TypeData, if (target.pointer_bits == 64) .i64 else .i32) else mod.types.get(src_ty).?;
                    const src_bits = intBitWidth(&mod.types, src_ty, target);

                    if (dst_data == .i128 or src_data == .i128) {
                        const dst_off = -slot_off[dst_val.toIndex().?];
                        const src_off = -slot_off[src_val.toIndex().?];
                        switch (hop) {
                            .trunc => {
                                try xb.loadGpr(.b64, .rax, .rbp, src_off);
                                try storeGprResult(&xb, slot_off, dst_val, dst_bits, .rax);
                            },
                            .zext => {
                                try loadGprOperand(&xb, mod, slot_off, ops[0], src_ty, .rax, src_bits);
                                try xb.storeGpr(.b64, .rbp, dst_off, .rax);
                                try xb.movImm32(.rax, 0);
                                try xb.storeGpr(.b64, .rbp, dst_off + 8, .rax);
                            },
                            .sext => {
                                try loadGprOperand(&xb, mod, slot_off, ops[0], src_ty, .rax, src_bits);
                                switch (src_data) {
                                    .i8 => try xb.movsx8(.w64, .rax, .rax),
                                    .i16 => try xb.movsx16(.w64, .rax, .rax),
                                    .i32 => try xb.movsxd(.rax, .rax),
                                    .i64 => {},
                                    else => return error.UnsupportedInstruction,
                                }
                                try xb.cqo();
                                try xb.storeGpr(.b64, .rbp, dst_off, .rax);
                                try xb.storeGpr(.b64, .rbp, dst_off + 8, .rdx);
                            },
                            else => return error.UnsupportedInstruction,
                        }
                        continue;
                    }

                    switch (hop) {
                        .trunc, .ptrtoint, .inttoptr, .addrspacecast, .booltoint, .zext => {
                            try loadGprOperand(&xb, mod, slot_off, ops[0], src_ty, .rax, src_bits);
                            try storeGprResult(&xb, slot_off, dst_val, dst_bits, .rax);
                        },
                        .inttobool => {
                            try loadGprOperand(&xb, mod, slot_off, ops[0], src_ty, .rax, src_bits);
                            try xb.testGpr(widthForBits(src_bits), .rax, .rax);
                            try xb.setcc(.ne, .rax);
                            try xb.movzx8(.rax, .rax);
                            try storeGprResult(&xb, slot_off, dst_val, 32, .rax);
                        },
                        .sext => {
                            try loadGprOperand(&xb, mod, slot_off, ops[0], src_ty, .rax, src_bits);
                            switch (src_data) {
                                .i8 => try xb.movsx8(widthForBits(dst_bits), .rax, .rax),
                                .i16 => try xb.movsx16(widthForBits(dst_bits), .rax, .rax),
                                .i32 => if (dst_bits == 64) try xb.movsxd(.rax, .rax),
                                .i64 => if (dst_bits != 64) return error.UnsupportedInstruction,
                                else => return error.UnsupportedInstruction,
                            }
                            try storeGprResult(&xb, slot_off, dst_val, dst_bits, .rax);
                        },
                        .sitofp, .uitofp => {
                            if (vecInfo(&mod.types, dst_ty)) |dst_vd| {
                                const src_vd = vecInfo(&mod.types, src_ty) orelse return error.UnsupportedInstruction;
                                if (hop == .sitofp and src_vd.elem == .i32 and dst_vd.elem == .f32 and src_vd.lanes == dst_vd.lanes) {
                                    var chunk: i32 = 0;
                                    while (chunk < @as(i32, @intCast(dst_vd.total_bytes))) : (chunk += 16) {
                                        try xb.movdquLoad(.xmm1, .rbp, -slot_off[src_val.toIndex().?] + chunk);
                                        try xb.cvtdq2ps(.xmm0, .xmm1);
                                        try xb.movdquStore(.rbp, -slot_off[dst_val.toIndex().?] + chunk, .xmm0);
                                    }
                                    continue;
                                }
                                return error.UnsupportedInstruction;
                            }
                            if (dst_data != .f32 and dst_data != .f64) return error.UnsupportedInstruction;
                            try loadGprOperand(&xb, mod, slot_off, ops[0], src_ty, .rax, src_bits);
                            if (hop == .sitofp) {
                                if (src_bits == 8) try xb.movsx8(.w64, .rax, .rax) else if (src_bits == 16) try xb.movsx16(.w64, .rax, .rax) else if (src_bits == 32) try xb.movsxd(.rax, .rax);
                            }
                            const fw: encoder.FpWidth = if (dst_data == .f64) .f64 else .f32;
                            if (hop == .uitofp and src_bits == 64) {
                                try emitU64ToFp(&xb, fw);
                            } else {
                                try xb.cvtsi2s(fw, .w64, .xmm0, .rax);
                            }
                            try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                        },
                        .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating => {
                            if (src_data != .f32 and src_data != .f64) return error.UnsupportedInstruction;
                            if (vecInfo(&mod.types, dst_ty) != null) return error.UnsupportedInstruction;
                            if (dst_bits != 8 and dst_bits != 16 and dst_bits != 32 and dst_bits != 64) return error.UnsupportedInstruction;
                            try loadXmmOperand(&xb, mod, slot_off, ops[0], src_ty, .xmm0);
                            if (src_data == .f32) try xb.cvtss2sd(.xmm0, .xmm0);
                            try emitFpToIntChecked(
                                &xb,
                                dst_bits,
                                hop == .fptosi or hop == .fptosi_saturating,
                                hop == .fptosi_saturating or hop == .fptoui_saturating,
                            );
                            try storeGprResult(&xb, slot_off, dst_val, dst_bits, .rax);
                        },
                        .fpext, .fptrunc, .fpconvert => {
                            if (src_data == .f32 and dst_data == .f64) {
                                try loadXmmOperand(&xb, mod, slot_off, ops[0], src_ty, .xmm0);
                                try xb.cvtss2sd(.xmm0, .xmm0);
                                try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                            } else if (src_data == .f64 and dst_data == .f32) {
                                try loadXmmOperand(&xb, mod, slot_off, ops[0], src_ty, .xmm0);
                                try xb.cvtsd2ss(.xmm0, .xmm0);
                                try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                            } else if (src_data == .bf16 and (dst_data == .f32 or dst_data == .f64)) {
                                // bf16 -> f32: shift << 16, canonicalize NaN to 0x7fc00000
                                try xb.loadGpr(.b16, .rax, .rbp, -slot_off[src_val.toIndex().?]);
                                try xb.movGpr(.w32, .rcx, .rax);
                                try xb.movImm32(.rdx, 0x7fff);
                                try xb.andGpr(.w32, .rcx, .rdx);
                                try xb.cmpImm32(.w32, .rcx, 0x7f80);
                                const jbe_not_nan = try xb.jccRel32LocalPlaceholder(.be);
                                try xb.movImm32(.rax, 0x7fc0_0000);
                                const jmp_done = try xb.jmpRel32LocalPlaceholder();
                                xb.patchRel32At(jbe_not_nan, xb.currentOffset());
                                try xb.movImm32(.rcx, 16);
                                try xb.shlCl(.w32, .rax);
                                xb.patchRel32At(jmp_done, xb.currentOffset());
                                try xb.movGprToXmm(.w32, .xmm0, .rax);
                                if (dst_data == .f64) try xb.cvtss2sd(.xmm0, .xmm0);
                                try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                            } else if (src_data == .f32 and dst_data == .bf16) {
                                // f32 -> bf16 exact RNE, NaN -> 0x7fc0
                                try loadXmmOperand(&xb, mod, slot_off, ops[0], src_ty, .xmm0);
                                try xb.ucomis(.f32, .xmm0, .xmm0);
                                const jp_nan = try xb.jccRel32LocalPlaceholder(.p);
                                try xb.movXmmToGpr(.w32, .rax, .xmm0);
                                try xb.movGpr(.w32, .r10, .rax);
                                try xb.movImm32(.rcx, 16);
                                try xb.shrCl(.w32, .r10);
                                try xb.movImm32(.rdx, 1);
                                try xb.andGpr(.w32, .r10, .rdx);
                                try xb.addImm32(.w32, .r10, 0x7fff);
                                try xb.addGpr(.w32, .rax, .r10);
                                try xb.shrCl(.w32, .rax);
                                const jmp_done = try xb.jmpRel32LocalPlaceholder();
                                xb.patchRel32At(jp_nan, xb.currentOffset());
                                try xb.movImm32(.rax, 0x7fc0);
                                xb.patchRel32At(jmp_done, xb.currentOffset());
                                try storeGprResult(&xb, slot_off, dst_val, 16, .rax);
                            } else {
                                return error.UnsupportedInstruction;
                            }
                        },
                        .bitcast => {
                            if (vecInfo(&mod.types, src_ty)) |svd| {
                                const dvd = vecInfo(&mod.types, dst_ty) orelse return error.UnsupportedInstruction;
                                if (svd.total_bytes != dvd.total_bytes) return error.UnsupportedInstruction;
                                try copyStackBytes(&xb, -slot_off[dst_val.toIndex().?], -slot_off[src_val.toIndex().?], svd.total_bytes);
                            } else if (isFpScalar(src_data) and isGpScalar(dst_data)) {
                                const fw: encoder.FpWidth = if (src_data == .f64) .f64 else .f32;
                                try loadXmmOperand(&xb, mod, slot_off, ops[0], src_ty, .xmm0);
                                try xb.movXmmToGpr(if (fw == .f64) .w64 else .w32, .rax, .xmm0);
                                try storeGprResult(&xb, slot_off, dst_val, dst_bits, .rax);
                            } else if (isGpScalar(src_data) and isFpScalar(dst_data)) {
                                const fw: encoder.FpWidth = if (dst_data == .f64) .f64 else .f32;
                                try loadGprOperand(&xb, mod, slot_off, ops[0], src_ty, .rax, src_bits);
                                try xb.movGprToXmm(if (fw == .f64) .w64 else .w32, .xmm0, .rax);
                                try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                            } else if ((isHalfFp(src_data) or src_data == .i16) and (isHalfFp(dst_data) or dst_data == .i16)) {
                                try xb.loadGpr(.b16, .rax, .rbp, -slot_off[src_val.toIndex().?]);
                                try storeGprResult(&xb, slot_off, dst_val, 16, .rax);
                            } else {
                                try loadGprOperand(&xb, mod, slot_off, ops[0], src_ty, .rax, src_bits);
                                try storeGprResult(&xb, slot_off, dst_val, dst_bits, .rax);
                            }
                        },
                        else => unreachable,
                    }
                },

                .addr => {
                    const dst_val = results[0];
                    const sym_name = mod.symbols.resolve(extra.symbol).?;
                    if (mod.tlsGlobal(extra.symbol) != null) return error.UnsupportedInstruction; // measurement backend
                    try xb.leaRipRel(.rax, sym_name, mod.needsGot(target.object_format, .x86_64, extra.symbol, false));
                    try storeGprResult(&xb, slot_off, dst_val, 64, .rax);
                },

                .stackalloc => {
                    const dst_val = results[0];
                    const sa_off = stackalloc_off[inst_id.toIndex().?];
                    try xb.leaDisp(.rax, .rbp, -sa_off);
                    try storeGprResult(&xb, slot_off, dst_val, 64, .rax);
                },

                .ptradd => {
                    const dst_val = results[0];
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.ptr_host_id, .rax, 64);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], types.TypePool.isize_id, .rcx, 64);
                    try xb.addGpr(.w64, .rax, .rcx);
                    try storeGprResult(&xb, slot_off, dst_val, 64, .rax);
                },

                .ptrindex => {
                    const dst_val = results[0];
                    const tl = layout_mod.layoutOf(target, &mod.types, inst.ty) catch return error.LayoutOverflow;
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.ptr_host_id, .rax, 64);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], types.TypePool.isize_id, .rcx, 64);
                    try xb.movImm64(.rdx, tl.size);
                    try xb.imulGpr(.w64, .rcx, .rdx);
                    try xb.addGpr(.w64, .rax, .rcx);
                    try storeGprResult(&xb, slot_off, dst_val, 64, .rax);
                },

                .fieldaddr => {
                    const dst_val = results[0];
                    const f_off = layout_mod.fieldOffset(target, &mod.types, inst.ty, extra.field_index) catch return error.LayoutOverflow;
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.ptr_host_id, .rax, 64);
                    try xb.movImm64(.rcx, f_off);
                    try xb.addGpr(.w64, .rax, .rcx);
                    try storeGprResult(&xb, slot_off, dst_val, 64, .rax);
                },

                .load => {
                    const dst_val = results[0];
                    const ty_data = mod.types.get(inst.ty).?;
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.ptr_host_id, .r10, 64);
                    if (ty_data == .i128) {
                        const dst_off = -slot_off[dst_val.toIndex().?];
                        try xb.loadGpr(.b64, .rax, .r10, 0);
                        try xb.storeGpr(.b64, .rbp, dst_off, .rax);
                        try xb.loadGpr(.b64, .rax, .r10, 8);
                        try xb.storeGpr(.b64, .rbp, dst_off + 8, .rax);
                    } else if (vecInfo(&mod.types, inst.ty)) |vd| {
                        const dst_off = -slot_off[dst_val.toIndex().?];
                        if (vd.total_bytes == 32 and features.avx) {
                            try xb.vmovdquLoad256(.xmm0, .r10, 0);
                            try xb.vmovdquStore256(.rbp, dst_off, .xmm0);
                        } else {
                            var chunk: i32 = 0;
                            while (chunk < @as(i32, @intCast(vd.total_bytes))) : (chunk += 16) {
                                try xb.movdquLoad(.xmm0, .r10, chunk);
                                try xb.movdquStore(.rbp, dst_off + chunk, .xmm0);
                            }
                        }
                    } else if (isFpScalar(ty_data)) {
                        const fw: encoder.FpWidth = if (ty_data == .f64) .f64 else .f32;
                        try xb.loadXmm(fw, .xmm0, .r10, 0);
                        try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                    } else {
                        const ms = memSizeForType(&mod.types, inst.ty, target) orelse return error.UnsupportedInstruction;
                        const bits = intBitWidth(&mod.types, inst.ty, target);
                        try xb.loadGpr(ms, .rax, .r10, 0);
                        try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                    }
                },

                .store => {
                    const val_id = ops[1].value;
                    const val_ty = func.values.items[val_id.toIndex().?].ty;
                    const val_data = mod.types.get(val_ty).?;
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.ptr_host_id, .r10, 64);
                    if (val_data == .i128) {
                        const src_off = -slot_off[val_id.toIndex().?];
                        try xb.loadGpr(.b64, .rax, .rbp, src_off);
                        try xb.storeGpr(.b64, .r10, 0, .rax);
                        try xb.loadGpr(.b64, .rax, .rbp, src_off + 8);
                        try xb.storeGpr(.b64, .r10, 8, .rax);
                    } else if (vecInfo(&mod.types, val_ty)) |vd| {
                        const src_off = -slot_off[val_id.toIndex().?];
                        if (vd.total_bytes == 32 and features.avx) {
                            try xb.vmovdquLoad256(.xmm0, .rbp, src_off);
                            try xb.vmovdquStore256(.r10, 0, .xmm0);
                        } else {
                            var chunk: i32 = 0;
                            while (chunk < @as(i32, @intCast(vd.total_bytes))) : (chunk += 16) {
                                try xb.movdquLoad(.xmm0, .rbp, src_off + chunk);
                                try xb.movdquStore(.r10, chunk, .xmm0);
                            }
                        }
                    } else if (isFpScalar(val_data)) {
                        const fw: encoder.FpWidth = if (val_data == .f64) .f64 else .f32;
                        try loadXmmOperand(&xb, mod, slot_off, ops[1], val_ty, .xmm0);
                        try xb.storeXmm(fw, .r10, 0, .xmm0);
                    } else {
                        const ms = memSizeForType(&mod.types, val_ty, target) orelse return error.UnsupportedInstruction;
                        const bits = intBitWidth(&mod.types, val_ty, target);
                        try loadGprOperand(&xb, mod, slot_off, ops[1], val_ty, .rax, bits);
                        try xb.storeGpr(ms, .r10, 0, .rax);
                    }
                },

                .memcpy, .memmove, .memset => {
                    const helper: []const u8 = switch (hop) {
                        .memcpy => "memcpy",
                        .memmove => "memmove",
                        .memset => "memset",
                        else => unreachable,
                    };
                    const a1_ty = if (hop == .memset) types.TypePool.i8_id else types.TypePool.ptr_host_id;
                    const r0: abi.Gpr = if (target.abi == .win64) .rcx else .rdi;
                    const r1: abi.Gpr = if (target.abi == .win64) .rdx else .rsi;
                    const r2: abi.Gpr = if (target.abi == .win64) .r8 else .rdx;
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.ptr_host_id, r0, 64);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], a1_ty, r1, if (hop == .memset) 8 else 64);
                    try loadGprOperand(&xb, mod, slot_off, ops[2], types.TypePool.isize_id, r2, 64);
                    try xb.callRel32(helper);
                },

                .call, .call_indirect => {
                    if (mod.types.isTailCall(inst.ty)) return error.UnsupportedTailCall; // measurement backend
                    if (mod.types.safepointRoots(inst.ty) != null) return error.UnsupportedInstruction;
                    const is_indirect = (hop == .call_indirect);
                    var p_tys: std.ArrayList(ids.TypeId) = .empty;
                    defer p_tys.deinit(allocator);
                    var p_exts: std.ArrayList(types.AbiExt) = .empty;
                    defer p_exts.deinit(allocator);
                    var r_tys: std.ArrayList(ids.TypeId) = .empty;
                    defer r_tys.deinit(allocator);
                    var r_exts: std.ArrayList(types.AbiExt) = .empty;
                    defer r_exts.deinit(allocator);
                    var cc: types.CallingConv = .internal;
                    var variadic = false;
                    var sym_name: []const u8 = "";

                    if (is_indirect) {
                        const fn_ty = mod.types.get(func.values.items[ops[0].value.toIndex().?].ty).?.fnptr;
                        cc = fn_ty.cc;
                        variadic = fn_ty.variadic;
                        const p_slice = mod.types.listSlice(fn_ty.params);
                        try p_tys.appendSlice(allocator, p_slice);
                        for (0..p_slice.len) |i| try p_exts.append(allocator, mod.types.extAt(fn_ty.param_exts, i));
                        try r_tys.appendSlice(allocator, mod.types.listSlice(fn_ty.results));
                        for (0..r_tys.items.len) |i| try r_exts.append(allocator, mod.types.extAt(fn_ty.result_exts, i));
                    } else {
                        sym_name = mod.symbols.resolve(extra.symbol).?;
                        for (mod.functions.items) |*f| {
                            if (ids.SymbolId.eql(f.name, extra.symbol)) {
                                cc = f.cc;
                                variadic = f.variadic;
                                for (f.params.items, 0..) |pv, i| {
                                    try p_tys.append(allocator, f.values.items[pv.toIndex().?].ty);
                                    try p_exts.append(allocator, f.paramExt(i));
                                }
                                try r_tys.appendSlice(allocator, f.result_types.items);
                                try r_exts.appendSlice(allocator, f.result_exts.items);
                                break;
                            }
                        }
                    }

                    const fixed = p_tys.items.len;
                    if (variadic) try mod.types.appendVarargs(allocator, inst.ty, &p_tys, &p_exts);
                    var csig = abi.classifyCall(allocator, target, &mod.types, p_tys.items, r_tys.items, cc, p_exts.items, r_exts.items, if (variadic) fixed else null) catch return error.UnsupportedAbiSignature;
                    defer csig.deinit();

                    const arg_ops = if (is_indirect) ops[1..] else ops;
                    const call_scratch_xmm: abi.Xmm = if (target.abi == .win64) .xmm4 else .xmm14;
                    // Materialize stack args first, then GPR & XMM register args (no register aliasing because values live in [rbp - off]).
                    for (arg_ops, p_tys.items, p_exts.items, csig.params) |ao, p_ty, p_ext, loc| {
                        if (loc != .stack) continue;
                        const data = mod.types.get(p_ty).?;
                        const sp_off: i32 = @intCast(loc.stack.offset);
                        if (abi.isVec256(target, &mod.types, p_ty)) return error.UnsupportedAbiSignature;
                        if (data == .vec) {
                            try loadXmmOperand(&xb, mod, slot_off, ao, p_ty, call_scratch_xmm);
                            try xb.movdquStore(.rsp, sp_off, call_scratch_xmm);
                        } else if (data == .i128) {
                            return error.UnsupportedAbiSignature;
                        } else if (isFpScalar(data)) {
                            const fw: encoder.FpWidth = if (data == .f64) .f64 else .f32;
                            try loadXmmOperand(&xb, mod, slot_off, ao, p_ty, call_scratch_xmm);
                            try xb.storeXmm(fw, .rsp, sp_off, call_scratch_xmm);
                        } else {
                            const bits = intBitWidth(&mod.types, p_ty, target);
                            try loadGprOperand(&xb, mod, slot_off, ao, p_ty, .r10, bits);
                            if (target.abi == .sysv and cc == .c and (bits == 8 or bits == 16)) {
                                switch (p_ext) {
                                    .signext => if (bits == 8) try xb.movsx8(.w32, .r10, .r10) else try xb.movsx16(.w32, .r10, .r10),
                                    .zeroext => if (bits == 8) try xb.movzx8(.r10, .r10) else try xb.movzx16(.r10, .r10),
                                    else => {},
                                }
                            }
                            try xb.storeGpr(.b64, .rsp, sp_off, .r10);
                        }
                    }

                    for (arg_ops, p_tys.items, p_exts.items, csig.params, 0..) |ao, p_ty, p_ext, loc, k| {
                        const data = mod.types.get(p_ty).?;
                        switch (loc) {
                            .gpr => |gpr| {
                                const bits = intBitWidth(&mod.types, p_ty, target);
                                try loadGprOperand(&xb, mod, slot_off, ao, p_ty, gpr, bits);
                                if (target.abi == .sysv and cc == .c and (bits == 8 or bits == 16)) {
                                    switch (p_ext) {
                                        .signext => if (bits == 8) try xb.movsx8(.w32, gpr, gpr) else try xb.movsx16(.w32, gpr, gpr),
                                        .zeroext => if (bits == 8) try xb.movzx8(gpr, gpr) else try xb.movzx16(gpr, gpr),
                                        else => {},
                                    }
                                }
                            },
                            .xmm => |xmm| {
                                if (abi.isVec256(target, &mod.types, p_ty)) return error.UnsupportedAbiSignature;
                                try loadXmmOperand(&xb, mod, slot_off, ao, p_ty, xmm);
                                if (csig.variadic and target.abi == .win64) try xb.movXmmToGpr(.w64, abi.win64_gpr_arg_regs[k], xmm);
                            },
                            .stack => {},
                        }
                        _ = data;
                    }

                    if (func_uses_ymm) {
                        try xb.vzeroupper();
                    }
                    if (csig.needs_varargs_al) {
                        try xb.movImm32(.rax, csig.vector_args);
                    }
                    if (is_indirect) {
                        try loadGprOperand(&xb, mod, slot_off, ops[0], func.values.items[ops[0].value.toIndex().?].ty, .r11, 64);
                        try xb.callReg(.r11);
                    } else {
                        try xb.callRel32(sym_name);
                    }

                    for (results, csig.results) |rv, loc| {
                        const r_ty = func.values.items[rv.toIndex().?].ty;
                        switch (loc) {
                            .gpr => |gpr| try storeGprResult(&xb, slot_off, rv, intBitWidth(&mod.types, r_ty, target), gpr),
                            .xmm => |xmm| try storeXmmResult(&xb, mod, func, slot_off, rv, xmm),
                            .stack => unreachable,
                        }
                    }
                },

                .jump => {
                    try emitEdgeMoves(allocator, target, &xb, mod, func, slot_off, extra.jump);
                    if (next_live_blk == null or !ids.BlockId.eql(extra.jump.target, next_live_blk.?)) {
                        try xb.jmpRel32(@intCast(extra.jump.target.toIndex().?));
                    }
                },

                .branch => {
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.bool_id, .rax, 8);
                    try xb.testGpr(.w32, .rax, .rax);
                    const else_edge = extra.branch.else_edge;
                    const then_edge = extra.branch.then_edge;

                    const then_args = then_edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);
                    const else_args = else_edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);

                    if (then_args.len == 0 and else_args.len == 0) {
                        try xb.jccRel32(.ne, @intCast(then_edge.target.toIndex().?));
                        if (next_live_blk == null or !ids.BlockId.eql(else_edge.target, next_live_blk.?)) {
                            try xb.jmpRel32(@intCast(else_edge.target.toIndex().?));
                        }
                    } else {
                        const jz_else = try xb.jccRel32LocalPlaceholder(.e);
                        try emitEdgeMoves(allocator, target, &xb, mod, func, slot_off, then_edge);
                        try xb.jmpRel32(@intCast(then_edge.target.toIndex().?));
                        xb.patchRel32At(jz_else, xb.currentOffset());
                        try emitEdgeMoves(allocator, target, &xb, mod, func, slot_off, else_edge);
                        if (next_live_blk == null or !ids.BlockId.eql(else_edge.target, next_live_blk.?)) {
                            try xb.jmpRel32(@intCast(else_edge.target.toIndex().?));
                        }
                    }
                },

                .switch_term => {
                    const scr_ty = func.values.items[ops[0].value.toIndex().?].ty;
                    const scr_bits = intBitWidth(&mod.types, scr_ty, target);
                    const w = widthForBits(scr_bits);
                    const cases = extra.switch_data.cases.slice(module_mod.SwitchCase, func.switch_cases.items);
                    for (cases) |c| {
                        try loadGprOperand(&xb, mod, slot_off, ops[0], scr_ty, .rax, scr_bits);
                        try loadGprOperand(&xb, mod, slot_off, .{ .literal = c.value }, scr_ty, .rcx, scr_bits);
                        try xb.cmpGpr(w, .rax, .rcx);
                        const jne_skip = try xb.jccRel32LocalPlaceholder(.ne);
                        try emitEdgeMoves(allocator, target, &xb, mod, func, slot_off, c.edge);
                        try xb.jmpRel32(@intCast(c.edge.target.toIndex().?));
                        xb.patchRel32At(jne_skip, xb.currentOffset());
                    }
                    try emitEdgeMoves(allocator, target, &xb, mod, func, slot_off, extra.switch_data.default_edge);
                    if (next_live_blk == null or !ids.BlockId.eql(extra.switch_data.default_edge.target, next_live_blk.?)) {
                        try xb.jmpRel32(@intCast(extra.switch_data.default_edge.target.toIndex().?));
                    }
                },

                .ret => {
                    for (ops, func.result_types.items, fn_sig.results) |rv_op, r_ty, loc| {
                        switch (loc) {
                            .gpr => |gpr| try loadGprOperand(&xb, mod, slot_off, rv_op, r_ty, gpr, intBitWidth(&mod.types, r_ty, target)),
                            .xmm => |xmm| try loadXmmOperand(&xb, mod, slot_off, rv_op, r_ty, xmm),
                            .stack => unreachable,
                        }
                    }
                    if (func_uses_ymm) {
                        try xb.vzeroupper();
                    }
                    if (total_frame > 0) {
                        try xb.addImm32(.w64, .rsp, @intCast(total_frame));
                    }
                    try xb.popGpr(.rbp);
                    try xb.ret();
                },

                .trap => try xb.ud2(),

                .splat => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const vd = vecInfo(&mod.types, res_ty) orelse return error.UnsupportedInstruction;
                    const elem_ty = mod.types.get(res_ty).?.vec.elem;
                    const dst_off = -slot_off[dst_val.toIndex().?];
                    const is_fp = (vd.elem == .f32 or vd.elem == .f64);
                    if (vd.total_bytes == 32 and (features.avx2 or (features.avx and is_fp)) and (vd.elem_bytes == 4 or vd.elem_bytes == 8)) {
                        if (is_fp) {
                            try loadXmmOperand(&xb, mod, slot_off, ops[0], elem_ty, .xmm1);
                            if (vd.elem_bytes == 8) try xb.vbroadcastsd256(.xmm0, .xmm1) else try xb.vbroadcastss256(.xmm0, .xmm1);
                        } else {
                            try loadGprOperand(&xb, mod, slot_off, ops[0], elem_ty, .rax, @intCast(vd.elem_bytes * 8));
                            try xb.movGprToXmm(if (vd.elem_bytes == 8) .w64 else .w32, .xmm1, .rax);
                            if (vd.elem_bytes == 8) try xb.vpbroadcastq256(.xmm0, .xmm1) else try xb.vpbroadcastd256(.xmm0, .xmm1);
                        }
                        try xb.vmovdquStore256(.rbp, dst_off, .xmm0);
                    } else {
                        if (is_fp) {
                            try loadXmmOperand(&xb, mod, slot_off, ops[0], elem_ty, .xmm0);
                            try xb.movXmmToGpr(if (vd.elem_bytes == 8) .w64 else .w32, .rax, .xmm0);
                        } else {
                            try loadGprOperand(&xb, mod, slot_off, ops[0], elem_ty, .rax, @intCast(vd.elem_bytes * 8));
                        }
                        const ms = memSizeForBytes(vd.elem_bytes);
                        var lane: i32 = 0;
                        while (lane < @as(i32, @intCast(vd.lanes))) : (lane += 1) {
                            try xb.storeGpr(ms, .rbp, dst_off + lane * @as(i32, @intCast(vd.elem_bytes)), .rax);
                        }
                    }
                },

                .extractlane => {
                    const dst_val = results[0];
                    const vec_ty = func.values.items[ops[0].value.toIndex().?].ty;
                    const vd = vecInfo(&mod.types, vec_ty) orelse return error.UnsupportedInstruction;
                    const src_off = -slot_off[ops[0].value.toIndex().?];
                    const is_fp = (vd.elem == .f32 or vd.elem == .f64);

                    if (ops[1] == .literal) {
                        const idx = ops[1].literal.int;
                        if (idx < 0 or idx >= vd.lanes) {
                            try xb.ud2();
                            continue;
                        }
                        const byte_disp = src_off + @as(i32, @intCast(idx)) * @as(i32, @intCast(vd.elem_bytes));
                        if (is_fp) {
                            const fw: encoder.FpWidth = if (vd.elem == .f64) .f64 else .f32;
                            try xb.loadXmm(fw, .xmm0, .rbp, byte_disp);
                            try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                        } else {
                            try xb.loadGpr(memSizeForBytes(vd.elem_bytes), .rax, .rbp, byte_disp);
                            try storeGprResult(&xb, slot_off, dst_val, @intCast(vd.elem_bytes * 8), .rax);
                        }
                    } else {
                        const idx_ty = func.values.items[ops[1].value.toIndex().?].ty;
                        const idx_bits = intBitWidth(&mod.types, idx_ty, target);
                        try loadGprOperand(&xb, mod, slot_off, ops[1], idx_ty, .rcx, idx_bits);
                        try xb.cmpImm32(widthForBits(idx_bits), .rcx, @intCast(vd.lanes));
                        const j_ok = try xb.jccRel32LocalPlaceholder(.b);
                        try xb.ud2();
                        xb.patchRel32At(j_ok, xb.currentOffset());
                        if (idx_bits < 64) {
                            // Clear upper bits in rcx when index was 8/16/32 bits (`mov ecx, ecx` via movGpr w32).
                            try xb.movGpr(.w32, .rcx, .rcx);
                        }
                        try xb.movImm64(.rdx, vd.elem_bytes);
                        try xb.imulGpr(.w64, .rcx, .rdx);
                        try xb.leaDisp(.r10, .rbp, src_off);
                        try xb.addGpr(.w64, .r10, .rcx);
                        if (is_fp) {
                            const fw: encoder.FpWidth = if (vd.elem == .f64) .f64 else .f32;
                            try xb.loadXmm(fw, .xmm0, .r10, 0);
                            try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                        } else {
                            try xb.loadGpr(memSizeForBytes(vd.elem_bytes), .rax, .r10, 0);
                            try storeGprResult(&xb, slot_off, dst_val, @intCast(vd.elem_bytes * 8), .rax);
                        }
                    }
                },

                .insertlane => {
                    const dst_val = results[0];
                    const vec_ty = func.values.items[ops[0].value.toIndex().?].ty;
                    const vd = vecInfo(&mod.types, vec_ty) orelse return error.UnsupportedInstruction;
                    const elem_ty = mod.types.get(vec_ty).?.vec.elem;
                    const dst_off = -slot_off[dst_val.toIndex().?];
                    const src_off = -slot_off[ops[0].value.toIndex().?];
                    const is_fp = (vd.elem == .f32 or vd.elem == .f64);

                    if (ops[2] == .literal) {
                        const idx = ops[2].literal.int;
                        if (idx < 0 or idx >= vd.lanes) {
                            try xb.ud2();
                            continue;
                        }
                        try copyStackBytes(&xb, dst_off, src_off, vd.total_bytes);
                        const byte_disp = dst_off + @as(i32, @intCast(idx)) * @as(i32, @intCast(vd.elem_bytes));
                        if (is_fp) {
                            const fw: encoder.FpWidth = if (vd.elem == .f64) .f64 else .f32;
                            try loadXmmOperand(&xb, mod, slot_off, ops[1], elem_ty, .xmm0);
                            try xb.storeXmm(fw, .rbp, byte_disp, .xmm0);
                        } else {
                            try loadGprOperand(&xb, mod, slot_off, ops[1], elem_ty, .rax, @intCast(vd.elem_bytes * 8));
                            try xb.storeGpr(memSizeForBytes(vd.elem_bytes), .rbp, byte_disp, .rax);
                        }
                    } else {
                        const idx_ty = func.values.items[ops[2].value.toIndex().?].ty;
                        const idx_bits = intBitWidth(&mod.types, idx_ty, target);
                        try copyStackBytes(&xb, dst_off, src_off, vd.total_bytes);
                        try loadGprOperand(&xb, mod, slot_off, ops[2], idx_ty, .rcx, idx_bits);
                        try xb.cmpImm32(widthForBits(idx_bits), .rcx, @intCast(vd.lanes));
                        const j_ok = try xb.jccRel32LocalPlaceholder(.b);
                        try xb.ud2();
                        xb.patchRel32At(j_ok, xb.currentOffset());
                        if (idx_bits < 64) {
                            try xb.movGpr(.w32, .rcx, .rcx);
                        }
                        try xb.movImm64(.rdx, vd.elem_bytes);
                        try xb.imulGpr(.w64, .rcx, .rdx);
                        try xb.leaDisp(.r10, .rbp, dst_off);
                        try xb.addGpr(.w64, .r10, .rcx);
                        if (is_fp) {
                            const fw: encoder.FpWidth = if (vd.elem == .f64) .f64 else .f32;
                            try loadXmmOperand(&xb, mod, slot_off, ops[1], elem_ty, .xmm0);
                            try xb.storeXmm(fw, .r10, 0, .xmm0);
                        } else {
                            try loadGprOperand(&xb, mod, slot_off, ops[1], elem_ty, .rax, @intCast(vd.elem_bytes * 8));
                            try xb.storeGpr(memSizeForBytes(vd.elem_bytes), .r10, 0, .rax);
                        }
                    }
                },

                .shuffle => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const dst_vd = vecInfo(&mod.types, res_ty) orelse return error.UnsupportedInstruction;
                    const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                    const src_vd = vecInfo(&mod.types, src_ty) orelse return error.UnsupportedInstruction;
                    const dst_off = -slot_off[dst_val.toIndex().?];
                    const a_off = -slot_off[ops[0].value.toIndex().?];
                    const b_off = -slot_off[ops[1].value.toIndex().?];
                    const mask = extra.shuffle_mask.slice(u32, func.shuffle_indices.items);
                    const ms = memSizeForBytes(dst_vd.elem_bytes);
                    for (mask, 0..) |m_idx, i| {
                        const s_off = if (m_idx < src_vd.lanes) a_off else b_off;
                        const s_lane: i32 = @intCast(if (m_idx < src_vd.lanes) m_idx else m_idx - src_vd.lanes);
                        const eb: i32 = @intCast(dst_vd.elem_bytes);
                        try xb.loadGpr(ms, .rax, .rbp, s_off + s_lane * eb);
                        try xb.storeGpr(ms, .rbp, dst_off + @as(i32, @intCast(i)) * eb, .rax);
                    }
                },

                .reduce_add => {
                    const dst_val = results[0];
                    const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                    const vd = vecInfo(&mod.types, src_ty) orelse return error.UnsupportedInstruction;
                    const src_off = -slot_off[ops[0].value.toIndex().?];
                    const ms = memSizeForBytes(vd.elem_bytes);
                    const w: encoder.Width = if (vd.elem_bytes == 8) .w64 else .w32;
                    try xb.loadGpr(ms, .rax, .rbp, src_off);
                    var lane: i32 = 1;
                    while (lane < @as(i32, @intCast(vd.lanes))) : (lane += 1) {
                        try xb.loadGpr(ms, .rcx, .rbp, src_off + lane * @as(i32, @intCast(vd.elem_bytes)));
                        try xb.addGpr(w, .rax, .rcx);
                    }
                    try storeGprResult(&xb, slot_off, dst_val, @intCast(vd.elem_bytes * 8), .rax);
                },

                .reduce_fadd, .reduce_fmul, .reduce_fmin, .reduce_fmax => {
                    const dst_val = results[0];
                    const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                    const vd = vecInfo(&mod.types, src_ty) orelse return error.UnsupportedInstruction;
                    if (vd.elem != .f32 and vd.elem != .f64) return error.UnsupportedInstruction;
                    const fw: encoder.FpWidth = if (vd.elem == .f64) .f64 else .f32;
                    const src_off = -slot_off[ops[0].value.toIndex().?];
                    try xb.loadXmm(fw, .xmm0, .rbp, src_off);
                    var lane: i32 = 1;
                    while (lane < @as(i32, @intCast(vd.lanes))) : (lane += 1) {
                        try xb.loadXmm(fw, .xmm1, .rbp, src_off + lane * @as(i32, @intCast(vd.elem_bytes)));
                        switch (hop) {
                            .reduce_fadd => try xb.addFp(fw, .xmm0, .xmm1),
                            .reduce_fmul => try xb.mulFp(fw, .xmm0, .xmm1),
                            .reduce_fmin => try emitStrictScalarFminMax(&xb, fw, false),
                            .reduce_fmax => try emitStrictScalarFminMax(&xb, fw, true),
                            else => unreachable,
                        }
                    }
                    try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                },

                .fence => {
                    if (extra != .atomic_attrs) return error.UnsupportedInstruction;
                    const decision = features_mod.legalizeAtomicOp(target, hop, .void, extra.atomic_attrs.scope);
                    if (decision.action == .unsupported) return error.UnsupportedInstruction;
                    if (extra.atomic_attrs.order == .seq_cst) {
                        try xb.mfence();
                    }
                },

                .atomic_load => {
                    if (extra != .atomic_attrs) return error.UnsupportedInstruction;
                    const ty_data = mod.types.get(inst.ty) orelse .void;
                    const decision = features_mod.legalizeAtomicOp(target, hop, ty_data, extra.atomic_attrs.scope);
                    if (decision.action == .unsupported) return error.UnsupportedInstruction;
                    const dst_val = results[0];
                    const bits = intBitWidth(&mod.types, inst.ty, target);
                    const sz = memSizeForBytes(bits / 8);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.ptr_host_id, .rcx, 64);
                    try xb.loadGpr(sz, .rax, .rcx, 0);
                    try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                },

                .atomic_store => {
                    if (extra != .atomic_attrs) return error.UnsupportedInstruction;
                    const val_ty = func.values.items[ops[1].value.toIndex().?].ty;
                    const ty_data = mod.types.get(val_ty) orelse .void;
                    const decision = features_mod.legalizeAtomicOp(target, hop, ty_data, extra.atomic_attrs.scope);
                    if (decision.action == .unsupported) return error.UnsupportedInstruction;
                    const bits = intBitWidth(&mod.types, val_ty, target);
                    const sz = memSizeForBytes(bits / 8);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.ptr_host_id, .rcx, 64);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], val_ty, .rdx, bits);
                    if (extra.atomic_attrs.order == .seq_cst) {
                        try xb.xchgMemReg(sz, .rcx, .rdx);
                    } else {
                        try xb.storeGpr(sz, .rcx, 0, .rdx);
                    }
                },

                .atomic_rmw_xchg,
                .atomic_rmw_add,
                .atomic_rmw_sub,
                .atomic_rmw_and,
                .atomic_rmw_or,
                .atomic_rmw_xor,
                .atomic_rmw_min_s,
                .atomic_rmw_min_u,
                .atomic_rmw_max_s,
                .atomic_rmw_max_u,
                => {
                    if (extra != .atomic_attrs) return error.UnsupportedInstruction;
                    const dst_val = results[0];
                    const val_ty = func.values.items[ops[1].value.toIndex().?].ty;
                    const ty_data = mod.types.get(val_ty) orelse .void;
                    const decision = features_mod.legalizeAtomicOp(target, hop, ty_data, extra.atomic_attrs.scope);
                    if (decision.action == .unsupported) return error.UnsupportedInstruction;
                    const bits = intBitWidth(&mod.types, val_ty, target);
                    const sz = memSizeForBytes(bits / 8);
                    const w = widthForBits(bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.ptr_host_id, .rcx, 64);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], val_ty, .rdx, bits);

                    if (hop == .atomic_rmw_xchg) {
                        try xb.xchgMemReg(sz, .rcx, .rdx);
                        try storeGprResult(&xb, slot_off, dst_val, bits, .rdx);
                    } else if (hop == .atomic_rmw_add) {
                        try xb.lockXaddMemReg(sz, .rcx, .rdx);
                        try storeGprResult(&xb, slot_off, dst_val, bits, .rdx);
                    } else if (hop == .atomic_rmw_sub) {
                        try xb.negGpr(w, .rdx);
                        try xb.lockXaddMemReg(sz, .rcx, .rdx);
                        try storeGprResult(&xb, slot_off, dst_val, bits, .rdx);
                    } else {
                        // General CAS loop: rcx=ptr, rdx=rhs, rax=old, r8=new
                        try xb.loadGpr(sz, .rax, .rcx, 0);
                        const loop_off = xb.currentOffset();
                        try xb.movGpr(.w64, .r8, .rax);
                        switch (hop) {
                            .atomic_rmw_and => try xb.andGpr(w, .r8, .rdx),
                            .atomic_rmw_or => try xb.orGpr(w, .r8, .rdx),
                            .atomic_rmw_xor => try xb.xorGpr(w, .r8, .rdx),
                            .atomic_rmw_min_s, .atomic_rmw_max_s => {
                                if (bits == 8) {
                                    try xb.movsx8(.w32, .r9, .rax);
                                    try xb.movsx8(.w32, .r10, .rdx);
                                } else if (bits == 16) {
                                    try xb.movsx16(.w32, .r9, .rax);
                                    try xb.movsx16(.w32, .r10, .rdx);
                                } else {
                                    try xb.movGpr(w, .r9, .rax);
                                    try xb.movGpr(w, .r10, .rdx);
                                }
                                try xb.cmpGpr(w, .r9, .r10);
                                const cond: encoder.Cond = if (hop == .atomic_rmw_min_s) .g else .l;
                                try xb.cmovcc(w, cond, .r8, .rdx);
                            },
                            .atomic_rmw_min_u, .atomic_rmw_max_u => {
                                if (bits == 8) {
                                    try xb.movzx8(.r9, .rax);
                                    try xb.movzx8(.r10, .rdx);
                                } else if (bits == 16) {
                                    try xb.movzx16(.r9, .rax);
                                    try xb.movzx16(.r10, .rdx);
                                } else {
                                    try xb.movGpr(.w32, .r9, .rax);
                                    try xb.movGpr(.w32, .r10, .rdx);
                                }
                                try xb.cmpGpr(w, .r9, .r10);
                                const cond: encoder.Cond = if (hop == .atomic_rmw_min_u) .a else .b;
                                try xb.cmovcc(w, cond, .r8, .rdx);
                            },
                            else => unreachable,
                        }
                        try xb.lockCmpxchgMemReg(sz, .rcx, .r8);
                        const j_retry = try xb.jccRel32LocalPlaceholder(.ne);
                        xb.patchRel32At(j_retry, loop_off);
                        try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                    }
                },

                .atomic_cmpxchg, .atomic_cmpxchg_weak => {
                    if (extra != .atomic_attrs) return error.UnsupportedInstruction;
                    const obs_val = results[0];
                    const ok_val = results[1];
                    const val_ty = func.values.items[ops[1].value.toIndex().?].ty;
                    const ty_data = mod.types.get(val_ty) orelse .void;
                    const decision = features_mod.legalizeAtomicOp(target, hop, ty_data, extra.atomic_attrs.scope);
                    if (decision.action == .unsupported) return error.UnsupportedInstruction;
                    const bits = intBitWidth(&mod.types, val_ty, target);
                    const sz = memSizeForBytes(bits / 8);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.ptr_host_id, .rcx, 64);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], val_ty, .rax, bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[2], val_ty, .rdx, bits);
                    try xb.lockCmpxchgMemReg(sz, .rcx, .rdx);
                    try xb.setcc(.e, .r8);
                    try xb.movzx8(.r8, .r8);
                    try storeGprResult(&xb, slot_off, obs_val, bits, .rax);
                    try storeGprResult(&xb, slot_off, ok_val, 8, .r8);
                },

                else => return error.UnsupportedInstruction,
            }
        }
    }

    xb.patchBranches(block_offsets);

    const code = try xb.bytes.toOwnedSlice(allocator);
    const fixups = try xb.sym_fixups.toOwnedSlice(allocator);
    xb.deinit();
    return .{
        .allocator = allocator,
        .code = code,
        .fixups = fixups,
    };
}

test "x86-64 scalar O0 compilation -> ELF64 verified with /usr/bin/objdump" {
    const context = @import("../../core/context.zig");
    const diag = @import("../../core/diag.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");
    const image = @import("../../object/image.zig");
    const elf = @import("../../object/elf.zig");

    const src =
        \\hir 0.1
        \\module @x64_test
        \\global @g_c: i64 [readonly] = 11
        \\extern func @ext_fn(%x: i64) -> i64 [cc(c)]
        \\func @sum(%n: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    jump loop(0, 0)
        \\loop(%i: i64, %acc: i64):
        \\    %more = icmp.ult %i, %n
        \\    branch %more, body, exit(%acc)
        \\body:
        \\    %next = add %i, 1
        \\    %total = add %acc, %i
        \\    jump loop(%next, %total)
        \\exit(%res: i64):
        \\    ret %res
        \\}
        \\func @arith_fp(%a: f64, %b: f64, %x: i64) -> f64 [cc(c), export] {
        \\entry:
        \\    %xf = sitofp.f64 %x
        \\    %s = fadd %a, %b
        \\    %o = fmul %s, %xf
        \\    ret %o
        \\}
        \\func @caller(%a: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %p = addr @g_c
        \\    %cv = load.i64 %p [align(8)]
        \\    %e = call @ext_fn(%cv)
        \\    %s = call @sum(%a)
        \\    %out = add %e, %s
        \\    ret %out
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    var img = image.EncodedImage.init(std.testing.allocator, target_mod.Target.x86_64_linux);
    defer img.deinit();

    const s_ro = try img.addSection(.rodata, ".rodata", 8);
    var c_bytes: [8]u8 = undefined;
    std.mem.writeInt(u64, &c_bytes, 11, .little);
    try img.sections.items[s_ro].bytes.appendSlice(std.testing.allocator, &c_bytes);
    const sym_gc = try img.addSymbol(.{ .name = "g_c", .binding = .local, .section_index = s_ro, .offset = 0, .size = 8 });
    const sym_ext = try img.addSymbol(.{ .name = "ext_fn", .binding = .extern_undef });

    const s_text = try img.addSection(.text, ".text", 16);
    var fn_syms: std.StringHashMap(u32) = std.StringHashMap(u32).init(std.testing.allocator);
    defer fn_syms.deinit();
    try fn_syms.put("g_c", sym_gc);
    try fn_syms.put("ext_fn", sym_ext);

    var emitted_fixups: std.ArrayList(encoder.SymFixup) = .empty;
    defer emitted_fixups.deinit(std.testing.allocator);

    for (mod.functions.items) |*f| {
        if (f.is_declaration) continue;
        var ef = try compileFunction(std.testing.allocator, target_mod.Target.x86_64_linux, abi.X86_64Features.baseline(), &mod, f);
        defer ef.deinit();
        const off = img.sections.items[s_text].bytes.items.len;
        try img.sections.items[s_text].bytes.appendSlice(std.testing.allocator, ef.code);
        const fname = mod.symbols.resolve(f.name).?;
        const sidx = try img.addSymbol(.{ .name = fname, .binding = .global, .section_index = s_text, .offset = off, .size = ef.code.len });
        try fn_syms.put(fname, sidx);
        for (ef.fixups) |fx| {
            try emitted_fixups.append(std.testing.allocator, .{
                .offset = @as(u32, @intCast(off)) + fx.offset,
                .kind = fx.kind,
                .symbol_name = fx.symbol_name,
                .addend = fx.addend,
            });
        }
    }
    for (emitted_fixups.items) |fx| {
        try img.addFixup(.{
            .section_index = s_text,
            .offset = fx.offset,
            .kind = fx.kind,
            .target_symbol = fn_syms.get(fx.symbol_name).?,
            .addend = fx.addend,
        });
    }

    const obj = try elf.writeObject(std.testing.allocator, &img);
    defer std.testing.allocator.free(obj);

    if (builtin.os.tag == .macos) {
        var tmp = std.testing.tmpDir(.{});
        defer tmp.cleanup();
        try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "x64_mod.o", .data = obj });
        const od = try std.process.run(std.testing.allocator, std.testing.io, .{
            .argv = &.{ "/usr/bin/objdump", "-h", "-t", "-r", "-d", "x64_mod.o" },
            .cwd = .{ .dir = tmp.dir },
        });
        defer std.testing.allocator.free(od.stdout);
        defer std.testing.allocator.free(od.stderr);
        try std.testing.expect(od.term == .exited and od.term.exited == 0);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "elf64-x86-64") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "R_X86_64_PLT32") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "R_X86_64_PC32") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "arith_fp") != null);
    }
}

test "x86_64 bitrev uses r9 loop counter and constant rcx=1 shift count" {
    const context = @import("../../core/context.zig");
    const diag = @import("../../core/diag.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @bitrev_reg
        \\func @rev64(%x: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %r = bitrev %x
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

    var ef = try compileFunction(std.testing.allocator, target_mod.Target.x86_64_linux, abi.X86_64Features.baseline(), &mod, &mod.functions.items[0]);
    defer ef.deinit();

    // Expect `mov r9d, 64; mov ecx, 1` (`41 b9 40 00 00 00 b9 01 00 00 00`) immediately followed by `shl rax, cl` (`48 d3 e0`).
    const seq = [_]u8{ 0x41, 0xb9, 0x40, 0x00, 0x00, 0x00, 0xb9, 0x01, 0x00, 0x00, 0x00, 0x48, 0xd3, 0xe0 };
    try std.testing.expect(std.mem.indexOf(u8, ef.code, &seq) != null);
}

test "x86-64 Win64 O0 compilation -> COFF verified with /usr/bin/objdump" {
    const context = @import("../../core/context.zig");
    const diag = @import("../../core/diag.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");
    const image = @import("../../object/image.zig");
    const coff = @import("../../object/coff.zig");

    const src =
        \\hir 0.1
        \\module @win64_test
        \\global @win_bias: i64 [readonly] = 17
        \\extern func @ext_win(%a: i64, %b: f64, %c: i64, %d: f64, %e: i64) -> i64 [cc(c)]
        \\func @caller_win(%x: i64, %y: f64) -> i64 [cc(c), export] {
        \\entry:
        \\    %r = call @ext_win(%x, %y, 3, 2.5, 9)
        \\    %p = addr @win_bias
        \\    %b = load.i64 %p [align(8)]
        \\    %out = add %r, %b
        \\    ret %out
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    var img = image.EncodedImage.init(std.testing.allocator, target_mod.Target.x86_64_windows);
    defer img.deinit();
    const s_ro = try img.addSection(.rodata, ".rdata", 8);
    var c_bytes: [8]u8 = undefined;
    std.mem.writeInt(u64, &c_bytes, 17, .little);
    try img.sections.items[s_ro].bytes.appendSlice(std.testing.allocator, &c_bytes);
    const sym_bias = try img.addSymbol(.{ .name = "win_bias", .binding = .local, .section_index = s_ro, .offset = 0, .size = 8 });
    const sym_ext = try img.addSymbol(.{ .name = "ext_win", .binding = .extern_undef });

    const s_text = try img.addSection(.text, ".text", 16);
    var ef = try compileFunction(std.testing.allocator, target_mod.Target.x86_64_windows, abi.X86_64Features.baseline(), &mod, &mod.functions.items[1]);
    defer ef.deinit();
    try img.sections.items[s_text].bytes.appendSlice(std.testing.allocator, ef.code);
    _ = try img.addSymbol(.{ .name = "caller_win", .binding = .global, .section_index = s_text, .offset = 0, .size = ef.code.len });

    for (ef.fixups) |fx| {
        const tgt_sym = if (std.mem.eql(u8, fx.symbol_name, "win_bias")) sym_bias else sym_ext;
        try img.addFixup(.{
            .section_index = s_text,
            .offset = fx.offset,
            .kind = fx.kind,
            .target_symbol = tgt_sym,
            .addend = fx.addend,
        });
    }

    const obj = try coff.writeObject(std.testing.allocator, &img);
    defer std.testing.allocator.free(obj);

    if (builtin.os.tag == .macos) {
        var tmp = std.testing.tmpDir(.{});
        defer tmp.cleanup();
        try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "win64_mod.obj", .data = obj });
        const od = try std.process.run(std.testing.allocator, std.testing.io, .{
            .argv = &.{ "/usr/bin/objdump", "-h", "-t", "-r", "-d", "win64_mod.obj" },
            .cwd = .{ .dir = tmp.dir },
        });
        defer std.testing.allocator.free(od.stdout);
        defer std.testing.allocator.free(od.stderr);
        try std.testing.expect(od.term == .exited and od.term.exited == 0);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "coff-x86-64") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "IMAGE_REL_AMD64_REL32") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "caller_win") != null);
    }
}
