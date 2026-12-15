const std = @import("std");
const ids = @import("../../core/ids.zig");
const types = @import("../../hir/types.zig");
const opcodes = @import("../../hir/opcodes.zig");
const module_mod = @import("../../hir/module.zig");
const target_mod = @import("../../target/target.zig");
const layout_mod = @import("../../target/layout.zig");
const features_mod = @import("../../target/features.zig");
const mir = @import("../../mir/mir.zig");
const abi = @import("abi.zig");
const encoder = @import("encoder.zig");

/// Target-specific machine opcodes emitted into `mir.MInst.target_opcode` (when `op == .target_op`).
pub const AArch64Op = enum(u16) {
    add32 = 1,
    add64,
    sub32,
    sub64,
    mul32,
    mul64,
    neg32,
    neg64,
    sdiv32,
    sdiv64,
    udiv32,
    udiv64,
    msub32,
    msub64,
    and32,
    and64,
    orr32,
    orr64,
    eor32,
    eor64,
    mvn32,
    mvn64,
    lsl32,
    lsl64,
    lsr32,
    lsr64,
    asr32,
    asr64,
    ror32,
    ror64,
    clz32,
    clz64,
    rbit32,
    rbit64,
    rev32,
    rev64,
    popcnt32,
    popcnt64,
    cmp_set32,
    cmp_set64,
    csel32,
    csel64,
    fadd32,
    fadd64,
    fsub32,
    fsub64,
    fmul32,
    fmul64,
    fdiv32,
    fdiv64,
    fsqrt32,
    fsqrt64,
    fneg32,
    fneg64,
    fabs32,
    fabs64,
    fmadd32,
    fmadd64,
    fcopysign32,
    fcopysign64,
    fmin32,
    fmin64,
    fmax32,
    fmax64,
    fminnm32,
    fminnm64,
    fmaxnm32,
    fmaxnm64,
    frintm32,
    frintm64,
    frintp32,
    frintp64,
    frintz32,
    frintz64,
    frintn32,
    frintn64,
    fcmp_set32,
    fcmp_set64,
    fcmp_one32,
    fcmp_one64,
    fcmp_ueq32,
    fcmp_ueq64,
    fcsel32,
    fcsel64,
    fisnan32,
    fisnan64,
    fisinf32,
    fisinf64,
    fisfinite32,
    fisfinite64,
    fsignbit32,
    fsignbit64,
    sxtb32,
    sxth32,
    sxtb64,
    sxth64,
    sxtw64,
    uxtb32,
    uxth32,
    uxtw64,
    scvtf32,
    scvtf64,
    ucvtf32,
    ucvtf64,
    fcvtzs32,
    fcvtzs64,
    fcvtzu32,
    fcvtzu64,
    fcvtzs_sat32,
    fcvtzs_sat64,
    fcvtzu_sat32,
    fcvtzu_sat64,
    fcvt_s2d,
    fcvt_d2s,
    fmov_gpr_to_fp32,
    fmov_gpr_to_fp64,
    fmov_fp_to_gpr32,
    fmov_fp_to_gpr64,
    addr_sym,
    frame_addr,
    ldr8,
    ldr16,
    ldr32,
    ldr64,
    ldrf32,
    ldrf64,
    str8,
    str16,
    str32,
    str64,
    strf32,
    strf64,
    load_in_stack,
    store_out_stack,
    guard_trap,
    add_checked_s32,
    add_checked_s64,
    add_checked_u32,
    add_checked_u64,
    sub_checked_s32,
    sub_checked_s64,
    sub_checked_u32,
    sub_checked_u64,
    mul_checked_s32,
    mul_checked_s64,
    mul_checked_u32,
    mul_checked_u64,
    add_trap_s32,
    add_trap_s64,
    add_trap_u32,
    add_trap_u64,
    sub_trap_s32,
    sub_trap_s64,
    sub_trap_u32,
    sub_trap_u64,
    mul_trap_s32,
    mul_trap_s64,
    mul_trap_u32,
    mul_trap_u64,
    add_sat_s32,
    add_sat_s64,
    add_sat_u32,
    add_sat_u64,
    sub_sat_s32,
    sub_sat_s64,
    sub_sat_u32,
    sub_sat_u64,
    mul_sat_s32,
    mul_sat_s64,
    mul_sat_u32,
    mul_sat_u64,
    memcpy_call,
    memmove_call,
    memset_call,
};

pub const SelectError = error{
    ModuleNotVerified,
    UnsupportedTarget,
    UnsupportedInstruction,
    UnsupportedAbiSignature,
    FunctionIsDeclaration,
    LayoutOverflow,
    MirVerifyFailed,
    IdOverflow,
    OutOfMemory,
};

fn regClassForType(pool: *const types.TypePool, ty_id: ids.TypeId) ?mir.RegClass {
    const data = pool.get(ty_id) orelse return null;
    return switch (data) {
        .bool, .i8, .i16, .i32 => .gpr32,
        .i64, .isize, .ptr, .fnptr => .gpr64,
        .f32 => .fp32,
        .f64 => .fp64,
        else => null,
    };
}

fn is64BitClass(class: mir.RegClass) bool {
    return class == .gpr64 or class == .fp64;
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

fn emitZeroMaskIfSubword(mfunc: *mir.MFunction, blk_id: mir.MBlockId, val: mir.VReg, bits: u8) !mir.VReg {
    if (bits != 8 and bits != 16) return val;
    const masked = try mfunc.newVReg(.gpr32);
    const aop: AArch64Op = if (bits == 8) .uxtb32 else .uxth32;
    _ = try mfunc.appendInst(blk_id, targetInst(aop, false), &.{
        .{ .kind = .{ .reg = .{ .vreg = masked } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
        .{ .kind = .{ .reg = .{ .vreg = val } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
    });
    return masked;
}

fn emitSignExtendForOp(mfunc: *mir.MFunction, blk_id: mir.MBlockId, val: mir.VReg, bits: u8, dst_class: mir.RegClass) !mir.VReg {
    if (bits != 8 and bits != 16 and !(bits == 32 and dst_class == .gpr64)) return val;
    const ext = try mfunc.newVReg(dst_class);
    const aop: AArch64Op = switch (bits) {
        8 => if (dst_class == .gpr64) .sxtb64 else .sxtb32,
        16 => if (dst_class == .gpr64) .sxth64 else .sxth32,
        32 => .sxtw64,
        else => return val,
    };
    _ = try mfunc.appendInst(blk_id, targetInst(aop, false), &.{
        .{ .kind = .{ .reg = .{ .vreg = ext } }, .role = .def, .constraint = .{ .any_in_class = dst_class } },
        .{ .kind = .{ .reg = .{ .vreg = val } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
    });
    return ext;
}

fn icmpToCond(op: opcodes.Opcode) encoder.Cond {
    return switch (op) {
        .icmp_eq, .ptrcmp_eq => .eq,
        .icmp_ne, .ptrcmp_ne => .ne,
        .icmp_slt => .lt,
        .icmp_sle => .le,
        .icmp_sgt => .gt,
        .icmp_sge => .ge,
        .icmp_ult, .ptrcmp_lt => .cc,
        .icmp_ule, .ptrcmp_le => .ls,
        .icmp_ugt, .ptrcmp_gt => .hi,
        .icmp_uge, .ptrcmp_ge => .cs,
        else => unreachable,
    };
}

fn fcmpToCond(op: opcodes.Opcode) ?encoder.Cond {
    return switch (op) {
        .fcmp_oeq => .eq,
        .fcmp_olt => .mi,
        .fcmp_ole => .ls,
        .fcmp_ogt => .gt,
        .fcmp_oge => .ge,
        .fcmp_ord => .vc,
        .fcmp_uno => .vs,
        .fcmp_une => .ne,
        .fcmp_ult => .lt,
        .fcmp_ule => .le,
        .fcmp_ugt => .hi,
        .fcmp_uge => .pl,
        .fcmp_one, .fcmp_ueq => null, // require two condition tests on NZCV
        else => unreachable,
    };
}

fn targetInst(aop: AArch64Op, has_side_effects: bool) mir.MInst {
    return .{
        .op = .target_op,
        .target_opcode = @backingInt(aop),
        .has_side_effects = has_side_effects,
    };
}

fn materializeLiteral(
    mfunc: *mir.MFunction,
    blk_id: mir.MBlockId,
    lit: module_mod.Literal,
    ty_id: ids.TypeId,
    pool: *const types.TypePool,
) !mir.VReg {
    const class = regClassForType(pool, ty_id) orelse return error.UnsupportedInstruction;
    const dst = try mfunc.newVReg(class);
    const ty_data = pool.get(ty_id).?;

    switch (lit) {
        .boolean => |b| {
            _ = try mfunc.appendInst(blk_id, .{ .op = .const_int }, &.{
                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                .{ .kind = .{ .imm_i64 = if (b) 1 else 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
            });
        },
        .int => |v| {
            var raw: u64 = @truncate(@as(u128, @bitCast(v)));
            if (ty_data == .i8) raw &= 0xff else if (ty_data == .i16) raw &= 0xffff;
            _ = try mfunc.appendInst(blk_id, .{ .op = .const_int }, &.{
                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = class } },
                .{ .kind = .{ .imm_i64 = @bitCast(raw) }, .role = .use, .constraint = .{ .any_in_class = class } },
            });
        },
        .null_ptr => {
            _ = try mfunc.appendInst(blk_id, .{ .op = .const_int }, &.{
                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                .{ .kind = .{ .imm_i64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            });
        },
        .float_f64 => |f| {
            const bits: u64 = if (ty_data == .f32) blk: {
                const f32v: f32 = @floatCast(f);
                const u32b: u32 = if (std.math.isNan(f32v)) 0x7fc0_0000 else @bitCast(f32v);
                break :blk u32b;
            } else blk: {
                break :blk if (std.math.isNan(f)) 0x7ff8_0000_0000_0000 else @bitCast(f);
            };
            _ = try mfunc.appendInst(blk_id, .{ .op = .const_fp }, &.{
                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = class } },
                .{ .kind = .{ .imm_u64 = bits }, .role = .use, .constraint = .{ .any_in_class = class } },
            });
        },
        .float_bits => |fb| {
            _ = try mfunc.appendInst(blk_id, .{ .op = .const_fp }, &.{
                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = class } },
                .{ .kind = .{ .imm_u64 = fb.bits }, .role = .use, .constraint = .{ .any_in_class = class } },
            });
        },
    }
    return dst;
}

fn materializeOperand(
    mfunc: *mir.MFunction,
    blk_id: mir.MBlockId,
    op: module_mod.Operand,
    expected_ty: ids.TypeId,
    val_to_vreg: []const mir.VReg,
    pool: *const types.TypePool,
) !mir.VReg {
    return switch (op) {
        .value => |v| val_to_vreg[v.toIndex().?],
        .literal => |lit| try materializeLiteral(mfunc, blk_id, lit, expected_ty, pool),
    };
}

pub fn selectFunction(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    features: features_mod.AArch64Features,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
) SelectError!mir.MFunction {
    if (!mod.isVerified()) return error.ModuleNotVerified;
    if (target.arch != .aarch64) return error.UnsupportedTarget;
    if (func.is_declaration) return error.FunctionIsDeclaration;

    var mfunc = mir.MFunction.init(allocator, func.name);
    errdefer mfunc.deinit();

    // Map all HIR values to typed MIR virtual registers.
    const val_to_vreg = try allocator.alloc(mir.VReg, func.values.items.len);
    defer allocator.free(val_to_vreg);
    @memset(val_to_vreg, mir.VReg.invalid);

    const block_map = try allocator.alloc(mir.MBlockId, func.blocks.items.len);
    defer allocator.free(block_map);
    @memset(block_map, mir.MBlockId.invalid);

    for (func.block_order.items) |hir_blk_id| {
        const b_idx = hir_blk_id.toIndex().?;
        if (!func.blocks.items[b_idx].alive) continue;
        const mblk = try mfunc.createBlock();
        block_map[b_idx] = mblk;

        for (func.blocks.items[b_idx].params.items) |bp_val| {
            const p_ty = func.values.items[bp_val.toIndex().?].ty;
            const rc = regClassForType(&mod.types, p_ty) orelse return error.UnsupportedInstruction;
            const vr = try mfunc.addBlockParam(mblk, rc);
            val_to_vreg[bp_val.toIndex().?] = vr;
        }
    }

    for (func.values.items, 0..) |val, v_idx| {
        if (val_to_vreg[v_idx].isValid()) continue;
        const rc = regClassForType(&mod.types, val.ty) orelse return error.UnsupportedInstruction;
        val_to_vreg[v_idx] = try mfunc.newVReg(rc);
    }

    // Classify function ABI signature and materialize entry parameters.
    var param_tys: std.ArrayList(ids.TypeId) = .empty;
    defer param_tys.deinit(allocator);
    try param_tys.ensureUnusedCapacity(allocator, func.params.items.len);
    for (func.params.items) |p_val| {
        param_tys.appendAssumeCapacity(func.values.items[p_val.toIndex().?].ty);
    }

    var fn_sig = abi.classifySignature(allocator, target, &mod.types, param_tys.items, func.result_types.items, func.cc) catch |err| switch (err) {
        error.UnsupportedAbiTarget => return error.UnsupportedTarget,
        error.UnsupportedAbiSignature => return error.UnsupportedAbiSignature,
        error.LayoutOverflow => return error.LayoutOverflow,
        error.OutOfMemory => return error.OutOfMemory,
    };
    defer fn_sig.deinit();

    const entry_mblk = mfunc.block_order.items[0];
    for (func.params.items, param_tys.items, fn_sig.params) |p_val, p_ty, loc| {
        const dst_vr = val_to_vreg[p_val.toIndex().?];
        const rc = mfunc.vregs.items[dst_vr.toIndex().?];
        const p_bits = intBitWidth(&mod.types, p_ty, target);
        const param_target = if (p_bits == 8 or p_bits == 16) try mfunc.newVReg(.gpr32) else dst_vr;
        switch (loc) {
            .reg => |preg| {
                _ = try mfunc.appendInst(entry_mblk, .{ .op = .copy }, &.{
                    .{ .kind = .{ .reg = .{ .vreg = param_target } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                    .{ .kind = .{ .reg = .{ .preg = preg } }, .role = .use, .constraint = .{ .fixed = preg } },
                });
            },
            .stack => |st| {
                _ = try mfunc.appendInst(entry_mblk, targetInst(.load_in_stack, false), &.{
                    .{ .kind = .{ .reg = .{ .vreg = param_target } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                    .{ .kind = .{ .imm_u64 = st.offset }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    .{ .kind = .{ .imm_u64 = st.size }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                });
            },
        }
        if (p_bits == 8 or p_bits == 16) {
            const mask_op: AArch64Op = if (p_bits == 8) .uxtb32 else .uxth32;
            _ = try mfunc.appendInst(entry_mblk, targetInst(mask_op, false), &.{
                .{ .kind = .{ .reg = .{ .vreg = dst_vr } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                .{ .kind = .{ .reg = .{ .vreg = param_target } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
            });
        }
    }

    var scratch_ops: std.ArrayList(module_mod.Operand) = .empty;
    defer scratch_ops.deinit(allocator);

    for (func.block_order.items) |hir_blk_id| {
        const b_idx = hir_blk_id.toIndex().?;
        const hir_blk = &func.blocks.items[b_idx];
        if (!hir_blk.alive) continue;
        const cur_mblk = block_map[b_idx];

        for (hir_blk.insts.items) |inst_id| {
            const inst = func.insts.items[inst_id.toIndex().?];
            if (!inst.alive) continue;

            const hir_op = opcodes.fromId(inst.opcode).?;
            const results = func.instResults(inst_id) orelse &.{};
            const extra = func.instExtra(inst_id) orelse .none;

            scratch_ops.clearRetainingCapacity();
            const ops: []const module_mod.Operand = if (func.instRichOperands(inst_id)) |rich|
                rich
            else blk: {
                const v_ops = func.instOperands(inst_id) orelse &.{};
                try scratch_ops.ensureUnusedCapacity(allocator, v_ops.len);
                for (v_ops) |v| scratch_ops.appendAssumeCapacity(.{ .value = v });
                break :blk scratch_ops.items;
            };

            const primary_ty: ids.TypeId = if (results.len > 0)
                func.values.items[results[0].toIndex().?].ty
            else if (ops.len > 0 and ops[0] == .value)
                func.values.items[ops[0].value.toIndex().?].ty
            else
                inst.ty;
            const primary_ty_data = mod.types.get(primary_ty) orelse .void;
            const decision = features_mod.legalizeScalarOp(target, features, hir_op, primary_ty_data);
            if (decision.action == .unsupported) return error.UnsupportedInstruction;

            switch (hir_op) {
                .const_op => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const res_ty = func.values.items[results[0].toIndex().?].ty;
                    const tmp = try materializeLiteral(&mfunc, cur_mblk, ops[0].literal, res_ty, &mod.types);
                    const rc = mfunc.vregs.items[dst.toIndex().?];
                    _ = try mfunc.appendInst(cur_mblk, .{ .op = .copy }, &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = tmp } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                    });
                },

                .add, .sub, .mul, .sdiv, .udiv, .bit_and, .bit_or, .bit_xor, .shl, .lshr, .ashr, .rotr => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const res_ty = func.values.items[results[0].toIndex().?].ty;
                    const rc = mfunc.vregs.items[dst.toIndex().?];
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const is64 = is64BitClass(rc);
                    const raw_lhs = try materializeOperand(&mfunc, cur_mblk, ops[0], res_ty, val_to_vreg, &mod.types);
                    const raw_rhs = try materializeOperand(&mfunc, cur_mblk, ops[1], res_ty, val_to_vreg, &mod.types);

                    switch (hir_op) {
                        .add, .sub, .mul, .bit_and, .bit_or, .bit_xor => {
                            const aop: AArch64Op = switch (hir_op) {
                                .add => if (is64) .add64 else .add32,
                                .sub => if (is64) .sub64 else .sub32,
                                .mul => if (is64) .mul64 else .mul32,
                                .bit_and => if (is64) .and64 else .and32,
                                .bit_or => if (is64) .orr64 else .orr32,
                                .bit_xor => if (is64) .eor64 else .eor32,
                                else => unreachable,
                            };
                            if (bits == 8 or bits == 16) {
                                const tmp = try mfunc.newVReg(.gpr32);
                                _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = tmp } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = raw_lhs } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = raw_rhs } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                                const mask_op: AArch64Op = if (bits == 8) .uxtb32 else .uxth32;
                                _ = try mfunc.appendInst(cur_mblk, targetInst(mask_op, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = tmp } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                            } else {
                                _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                                    .{ .kind = .{ .reg = .{ .vreg = raw_lhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                                    .{ .kind = .{ .reg = .{ .vreg = raw_rhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                                });
                            }
                        },
                        .sdiv, .udiv => {
                            const is_signed = (hir_op == .sdiv);
                            const lhs = if (is_signed) try emitSignExtendForOp(&mfunc, cur_mblk, raw_lhs, bits, rc) else raw_lhs;
                            const rhs = if (is_signed) try emitSignExtendForOp(&mfunc, cur_mblk, raw_rhs, bits, rc) else raw_rhs;
                            const aop: AArch64Op = if (is_signed) (if (is64) .sdiv64 else .sdiv32) else (if (is64) .udiv64 else .udiv32);
                            const out_v = if (bits == 8 or bits == 16) try mfunc.newVReg(.gpr32) else dst;
                            _ = try mfunc.appendInst(cur_mblk, targetInst(aop, true), &.{
                                .{ .kind = .{ .reg = .{ .vreg = out_v } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                                .{ .kind = .{ .reg = .{ .vreg = lhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                                .{ .kind = .{ .reg = .{ .vreg = rhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                                .{ .kind = .{ .imm_u64 = bits }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                            if (bits == 8 or bits == 16) {
                                const mask_op: AArch64Op = if (bits == 8) .uxtb32 else .uxth32;
                                _ = try mfunc.appendInst(cur_mblk, targetInst(mask_op, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = out_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                            }
                        },
                        .shl, .lshr, .ashr => {
                            const lhs = if (hir_op == .ashr) try emitSignExtendForOp(&mfunc, cur_mblk, raw_lhs, bits, rc) else raw_lhs;
                            const aop: AArch64Op = switch (hir_op) {
                                .shl => if (is64) .lsl64 else .lsl32,
                                .lshr => if (is64) .lsr64 else .lsr32,
                                .ashr => if (is64) .asr64 else .asr32,
                                else => unreachable,
                            };
                            const out_v = if (bits == 8 or bits == 16) try mfunc.newVReg(.gpr32) else dst;
                            _ = try mfunc.appendInst(cur_mblk, targetInst(aop, true), &.{
                                .{ .kind = .{ .reg = .{ .vreg = out_v } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                                .{ .kind = .{ .reg = .{ .vreg = lhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                                .{ .kind = .{ .reg = .{ .vreg = raw_rhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                                .{ .kind = .{ .imm_u64 = bits }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                            if (bits == 8 or bits == 16) {
                                const mask_op: AArch64Op = if (bits == 8) .uxtb32 else .uxth32;
                                _ = try mfunc.appendInst(cur_mblk, targetInst(mask_op, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = out_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                            }
                        },
                        .rotr => {
                            if (bits == 8 or bits == 16) {
                                const mask_val = try materializeLiteral(&mfunc, cur_mblk, .{ .int = @as(i128, bits - 1) }, types.TypePool.i32_id, &mod.types);
                                const w_val = try materializeLiteral(&mfunc, cur_mblk, .{ .int = bits }, types.TypePool.i32_id, &mod.types);
                                const amt = try mfunc.newVReg(.gpr32);
                                _ = try mfunc.appendInst(cur_mblk, targetInst(.and32, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = amt } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = raw_rhs } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = mask_val } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                                const rev_amt = try mfunc.newVReg(.gpr32);
                                _ = try mfunc.appendInst(cur_mblk, targetInst(.sub32, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = rev_amt } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = w_val } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = amt } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                                const lo = try mfunc.newVReg(.gpr32);
                                _ = try mfunc.appendInst(cur_mblk, targetInst(.lsr32, true), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = raw_lhs } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = amt } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .imm_u64 = 32 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                                const hi = try mfunc.newVReg(.gpr32);
                                _ = try mfunc.appendInst(cur_mblk, targetInst(.lsl32, true), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = hi } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = raw_lhs } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = rev_amt } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .imm_u64 = 32 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                                const combined = try mfunc.newVReg(.gpr32);
                                _ = try mfunc.appendInst(cur_mblk, targetInst(.orr32, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = combined } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                                const mask_op: AArch64Op = if (bits == 8) .uxtb32 else .uxth32;
                                _ = try mfunc.appendInst(cur_mblk, targetInst(mask_op, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = combined } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                            } else {
                                _ = try mfunc.appendInst(cur_mblk, targetInst(if (is64) .ror64 else .ror32, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                                    .{ .kind = .{ .reg = .{ .vreg = raw_lhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                                    .{ .kind = .{ .reg = .{ .vreg = raw_rhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                                });
                            }
                        },
                        else => unreachable,
                    }
                },

                .rotl => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const res_ty = func.values.items[results[0].toIndex().?].ty;
                    const rc = mfunc.vregs.items[dst.toIndex().?];
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const is64 = is64BitClass(rc);
                    const lhs = try materializeOperand(&mfunc, cur_mblk, ops[0], res_ty, val_to_vreg, &mod.types);
                    const rhs = try materializeOperand(&mfunc, cur_mblk, ops[1], res_ty, val_to_vreg, &mod.types);

                    if (bits == 8 or bits == 16) {
                        const mask_val = try materializeLiteral(&mfunc, cur_mblk, .{ .int = @as(i128, bits - 1) }, types.TypePool.i32_id, &mod.types);
                        const w_val = try materializeLiteral(&mfunc, cur_mblk, .{ .int = bits }, types.TypePool.i32_id, &mod.types);
                        const amt = try mfunc.newVReg(.gpr32);
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.and32, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = amt } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = rhs } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = mask_val } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                        const rev_amt = try mfunc.newVReg(.gpr32);
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.sub32, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = rev_amt } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = w_val } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = amt } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                        const hi = try mfunc.newVReg(.gpr32);
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.lsl32, true), &.{
                            .{ .kind = .{ .reg = .{ .vreg = hi } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = lhs } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = amt } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .imm_u64 = 32 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                        const lo = try mfunc.newVReg(.gpr32);
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.lsr32, true), &.{
                            .{ .kind = .{ .reg = .{ .vreg = lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = lhs } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = rev_amt } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .imm_u64 = 32 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                        const combined = try mfunc.newVReg(.gpr32);
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.orr32, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = combined } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                        const mask_op: AArch64Op = if (bits == 8) .uxtb32 else .uxth32;
                        _ = try mfunc.appendInst(cur_mblk, targetInst(mask_op, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = combined } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                    } else {
                        const width_lit = try materializeLiteral(&mfunc, cur_mblk, .{ .int = bits }, res_ty, &mod.types);
                        const inv_amt = try mfunc.newVReg(rc);
                        _ = try mfunc.appendInst(cur_mblk, targetInst(if (is64) .sub64 else .sub32, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = inv_amt } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                            .{ .kind = .{ .reg = .{ .vreg = width_lit } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                            .{ .kind = .{ .reg = .{ .vreg = rhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        });
                        _ = try mfunc.appendInst(cur_mblk, targetInst(if (is64) .ror64 else .ror32, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                            .{ .kind = .{ .reg = .{ .vreg = lhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                            .{ .kind = .{ .reg = .{ .vreg = inv_amt } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        });
                    }
                },

                .add_checked_s,
                .add_checked_u,
                .sub_checked_s,
                .sub_checked_u,
                .mul_checked_s,
                .mul_checked_u,
                => {
                    const dst_val = val_to_vreg[results[0].toIndex().?];
                    const dst_ovf = val_to_vreg[results[1].toIndex().?];
                    const res_ty = func.values.items[results[0].toIndex().?].ty;
                    const rc = mfunc.vregs.items[dst_val.toIndex().?];
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const is64 = is64BitClass(rc);
                    const lhs = try materializeOperand(&mfunc, cur_mblk, ops[0], res_ty, val_to_vreg, &mod.types);
                    const rhs = try materializeOperand(&mfunc, cur_mblk, ops[1], res_ty, val_to_vreg, &mod.types);
                    const aop: AArch64Op = switch (hir_op) {
                        .add_checked_s => if (is64) .add_checked_s64 else .add_checked_s32,
                        .add_checked_u => if (is64) .add_checked_u64 else .add_checked_u32,
                        .sub_checked_s => if (is64) .sub_checked_s64 else .sub_checked_s32,
                        .sub_checked_u => if (is64) .sub_checked_u64 else .sub_checked_u32,
                        .mul_checked_s => if (is64) .mul_checked_s64 else .mul_checked_s32,
                        .mul_checked_u => if (is64) .mul_checked_u64 else .mul_checked_u32,
                        else => unreachable,
                    };
                    var mi = targetInst(aop, false);
                    mi.clobbers_flags = true;
                    _ = try mfunc.appendInst(cur_mblk, mi, &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst_val } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = dst_ovf } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                        .{ .kind = .{ .reg = .{ .vreg = lhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = rhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .imm_u64 = bits }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                    });
                },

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
                => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const res_ty = func.values.items[results[0].toIndex().?].ty;
                    const rc = mfunc.vregs.items[dst.toIndex().?];
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const is64 = is64BitClass(rc);
                    const is_trap = (hir_op == .add_trap_s or hir_op == .add_trap_u or hir_op == .sub_trap_s or hir_op == .sub_trap_u or hir_op == .mul_trap_s or hir_op == .mul_trap_u);
                    const lhs = try materializeOperand(&mfunc, cur_mblk, ops[0], res_ty, val_to_vreg, &mod.types);
                    const rhs = try materializeOperand(&mfunc, cur_mblk, ops[1], res_ty, val_to_vreg, &mod.types);
                    const aop: AArch64Op = switch (hir_op) {
                        .add_trap_s => if (is64) .add_trap_s64 else .add_trap_s32,
                        .add_trap_u => if (is64) .add_trap_u64 else .add_trap_u32,
                        .sub_trap_s => if (is64) .sub_trap_s64 else .sub_trap_s32,
                        .sub_trap_u => if (is64) .sub_trap_u64 else .sub_trap_u32,
                        .mul_trap_s => if (is64) .mul_trap_s64 else .mul_trap_s32,
                        .mul_trap_u => if (is64) .mul_trap_u64 else .mul_trap_u32,
                        .add_saturating_s => if (is64) .add_sat_s64 else .add_sat_s32,
                        .add_saturating_u => if (is64) .add_sat_u64 else .add_sat_u32,
                        .sub_saturating_s => if (is64) .sub_sat_s64 else .sub_sat_s32,
                        .sub_saturating_u => if (is64) .sub_sat_u64 else .sub_sat_u32,
                        .mul_saturating_s => if (is64) .mul_sat_s64 else .mul_sat_s32,
                        .mul_saturating_u => if (is64) .mul_sat_u64 else .mul_sat_u32,
                        else => unreachable,
                    };
                    var mi = targetInst(aop, is_trap);
                    mi.clobbers_flags = true;
                    _ = try mfunc.appendInst(cur_mblk, mi, &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = lhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = rhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .imm_u64 = bits }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                    });
                },

                .srem, .urem => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const res_ty = func.values.items[results[0].toIndex().?].ty;
                    const rc = mfunc.vregs.items[dst.toIndex().?];
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const is64 = is64BitClass(rc);
                    const is_signed = (hir_op == .srem);
                    const raw_lhs = try materializeOperand(&mfunc, cur_mblk, ops[0], res_ty, val_to_vreg, &mod.types);
                    const raw_rhs = try materializeOperand(&mfunc, cur_mblk, ops[1], res_ty, val_to_vreg, &mod.types);
                    const lhs = if (is_signed) try emitSignExtendForOp(&mfunc, cur_mblk, raw_lhs, bits, rc) else raw_lhs;
                    const rhs = if (is_signed) try emitSignExtendForOp(&mfunc, cur_mblk, raw_rhs, bits, rc) else raw_rhs;
                    const quot = try mfunc.newVReg(rc);
                    const div_op: AArch64Op = if (is_signed) (if (is64) .sdiv64 else .sdiv32) else (if (is64) .udiv64 else .udiv32);
                    const msub_op: AArch64Op = if (is64) .msub64 else .msub32;
                    _ = try mfunc.appendInst(cur_mblk, targetInst(div_op, true), &.{
                        .{ .kind = .{ .reg = .{ .vreg = quot } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = lhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = rhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .imm_u64 = bits }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                    });
                    const rem_v = if (bits == 8 or bits == 16) try mfunc.newVReg(.gpr32) else dst;
                    _ = try mfunc.appendInst(cur_mblk, targetInst(msub_op, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = rem_v } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = quot } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = rhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = lhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                    });
                    if (bits == 8 or bits == 16) {
                        const mask_op: AArch64Op = if (bits == 8) .uxtb32 else .uxth32;
                        _ = try mfunc.appendInst(cur_mblk, targetInst(mask_op, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = rem_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                    }
                },

                .neg, .bit_not, .clz, .ctz, .popcnt, .bswap, .bitrev => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const res_ty = func.values.items[results[0].toIndex().?].ty;
                    const rc = mfunc.vregs.items[dst.toIndex().?];
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const is64 = is64BitClass(rc);
                    const src = val_to_vreg[ops[0].value.toIndex().?];

                    if (hir_op == .ctz) {
                        if (bits == 8 or bits == 16) {
                            // Set bit at `bits` before rbit+clz so ctz(0) == bits.
                            const sent = try materializeLiteral(&mfunc, cur_mblk, .{ .int = @as(i128, 1) << @intCast(bits) }, types.TypePool.i32_id, &mod.types);
                            const guarded = try mfunc.newVReg(.gpr32);
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.orr32, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = guarded } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = sent } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                            const rev = try mfunc.newVReg(.gpr32);
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.rbit32, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = rev } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = guarded } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.clz32, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = rev } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                        } else {
                            const rev = try mfunc.newVReg(rc);
                            _ = try mfunc.appendInst(cur_mblk, targetInst(if (is64) .rbit64 else .rbit32, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = rev } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                                .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                            });
                            _ = try mfunc.appendInst(cur_mblk, targetInst(if (is64) .clz64 else .clz32, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                                .{ .kind = .{ .reg = .{ .vreg = rev } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                            });
                        }
                    } else if (hir_op == .clz and (bits == 8 or bits == 16)) {
                        const tmp = try mfunc.newVReg(.gpr32);
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.clz32, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = tmp } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                        const bias = try materializeLiteral(&mfunc, cur_mblk, .{ .int = @as(i128, 32 - bits) }, types.TypePool.i32_id, &mod.types);
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.sub32, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = tmp } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = bias } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                    } else if (hir_op == .bswap and bits == 16) {
                        const tmp = try mfunc.newVReg(.gpr32);
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.rev32, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = tmp } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                        const sh = try materializeLiteral(&mfunc, cur_mblk, .{ .int = 16 }, types.TypePool.i32_id, &mod.types);
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.lsr32, true), &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = tmp } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = sh } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .imm_u64 = 32 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                    } else if (hir_op == .bitrev and (bits == 8 or bits == 16)) {
                        const tmp = try mfunc.newVReg(.gpr32);
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.rbit32, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = tmp } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                        const sh = try materializeLiteral(&mfunc, cur_mblk, .{ .int = @as(i128, 32 - bits) }, types.TypePool.i32_id, &mod.types);
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.lsr32, true), &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = tmp } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = sh } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .imm_u64 = 32 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                    } else {
                        const aop: AArch64Op = switch (hir_op) {
                            .neg => if (is64) .neg64 else .neg32,
                            .bit_not => if (is64) .mvn64 else .mvn32,
                            .clz => if (is64) .clz64 else .clz32,
                            .popcnt => if (is64) .popcnt64 else .popcnt32,
                            .bswap => if (is64) .rev64 else .rev32,
                            .bitrev => if (is64) .rbit64 else .rbit32,
                            else => unreachable,
                        };
                        const out_v = if ((hir_op == .neg or hir_op == .bit_not) and (bits == 8 or bits == 16)) try mfunc.newVReg(.gpr32) else dst;
                        _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = out_v } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                            .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        });
                        if ((hir_op == .neg or hir_op == .bit_not) and (bits == 8 or bits == 16)) {
                            const mask_op: AArch64Op = if (bits == 8) .uxtb32 else .uxth32;
                            _ = try mfunc.appendInst(cur_mblk, targetInst(mask_op, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = out_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                        }
                    }
                },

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
                .ptrcmp_eq,
                .ptrcmp_ne,
                .ptrcmp_lt,
                .ptrcmp_le,
                .ptrcmp_gt,
                .ptrcmp_ge,
                => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const cmp_ty = if (ops[0] == .value)
                        func.values.items[ops[0].value.toIndex().?].ty
                    else
                        func.values.items[ops[1].value.toIndex().?].ty;
                    const cmp_rc = regClassForType(&mod.types, cmp_ty) orelse return error.UnsupportedInstruction;
                    const cmp_bits = intBitWidth(&mod.types, cmp_ty, target);
                    const is_signed_cmp = (hir_op == .icmp_slt or hir_op == .icmp_sle or hir_op == .icmp_sgt or hir_op == .icmp_sge);
                    const raw_lhs = try materializeOperand(&mfunc, cur_mblk, ops[0], cmp_ty, val_to_vreg, &mod.types);
                    const raw_rhs = try materializeOperand(&mfunc, cur_mblk, ops[1], cmp_ty, val_to_vreg, &mod.types);
                    const lhs = if (is_signed_cmp) try emitSignExtendForOp(&mfunc, cur_mblk, raw_lhs, cmp_bits, cmp_rc) else raw_lhs;
                    const rhs = if (is_signed_cmp) try emitSignExtendForOp(&mfunc, cur_mblk, raw_rhs, cmp_bits, cmp_rc) else raw_rhs;
                    const cond = icmpToCond(hir_op);
                    const aop: AArch64Op = if (is64BitClass(cmp_rc)) .cmp_set64 else .cmp_set32;
                    var mi = targetInst(aop, false);
                    mi.clobbers_flags = true;
                    _ = try mfunc.appendInst(cur_mblk, mi, &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                        .{ .kind = .{ .reg = .{ .vreg = lhs } }, .role = .use, .constraint = .{ .any_in_class = cmp_rc } },
                        .{ .kind = .{ .reg = .{ .vreg = rhs } }, .role = .use, .constraint = .{ .any_in_class = cmp_rc } },
                        .{ .kind = .{ .imm_u64 = @backingInt(cond) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                    });
                },

                .guard => {
                    const cond_v = try materializeOperand(&mfunc, cur_mblk, ops[0], types.TypePool.bool_id, val_to_vreg, &mod.types);
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.guard_trap, true), &.{
                        .{ .kind = .{ .reg = .{ .vreg = cond_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                    });
                },

                .select => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const res_ty = func.values.items[results[0].toIndex().?].ty;
                    const rc = mfunc.vregs.items[dst.toIndex().?];
                    const cond_v = try materializeOperand(&mfunc, cur_mblk, ops[0], types.TypePool.bool_id, val_to_vreg, &mod.types);
                    const t_v = try materializeOperand(&mfunc, cur_mblk, ops[1], res_ty, val_to_vreg, &mod.types);
                    const f_v = try materializeOperand(&mfunc, cur_mblk, ops[2], res_ty, val_to_vreg, &mod.types);
                    const aop: AArch64Op = switch (rc) {
                        .gpr32 => .csel32,
                        .gpr64 => .csel64,
                        .fp32 => .fcsel32,
                        .fp64 => .fcsel64,
                        else => return error.UnsupportedInstruction,
                    };
                    var mi = targetInst(aop, false);
                    mi.clobbers_flags = true;
                    _ = try mfunc.appendInst(cur_mblk, mi, &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = cond_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        .{ .kind = .{ .reg = .{ .vreg = t_v } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = f_v } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                    });
                },

                .fadd, .fsub, .fmul, .fdiv, .fcopysign, .fmin, .fmax, .fminnum, .fmaxnum => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const res_ty = func.values.items[results[0].toIndex().?].ty;
                    const rc = mfunc.vregs.items[dst.toIndex().?];
                    const is64 = (rc == .fp64);
                    const lhs = try materializeOperand(&mfunc, cur_mblk, ops[0], res_ty, val_to_vreg, &mod.types);
                    const rhs = try materializeOperand(&mfunc, cur_mblk, ops[1], res_ty, val_to_vreg, &mod.types);
                    const aop: AArch64Op = switch (hir_op) {
                        .fadd => if (is64) .fadd64 else .fadd32,
                        .fsub => if (is64) .fsub64 else .fsub32,
                        .fmul => if (is64) .fmul64 else .fmul32,
                        .fdiv => if (is64) .fdiv64 else .fdiv32,
                        .fcopysign => if (is64) .fcopysign64 else .fcopysign32,
                        .fmin => if (is64) .fmin64 else .fmin32,
                        .fmax => if (is64) .fmax64 else .fmax32,
                        .fminnum => if (is64) .fminnm64 else .fminnm32,
                        .fmaxnum => if (is64) .fmaxnm64 else .fmaxnm32,
                        else => unreachable,
                    };
                    _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = lhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = rhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                    });
                },

                .fsqrt, .fneg, .fabs, .ffloor, .fceil, .ftrunc, .froundeven => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const rc = mfunc.vregs.items[dst.toIndex().?];
                    const is64 = (rc == .fp64);
                    const src = val_to_vreg[ops[0].value.toIndex().?];
                    const aop: AArch64Op = switch (hir_op) {
                        .fsqrt => if (is64) .fsqrt64 else .fsqrt32,
                        .fneg => if (is64) .fneg64 else .fneg32,
                        .fabs => if (is64) .fabs64 else .fabs32,
                        .ffloor => if (is64) .frintm64 else .frintm32,
                        .fceil => if (is64) .frintp64 else .frintp32,
                        .ftrunc => if (is64) .frintz64 else .frintz32,
                        .froundeven => if (is64) .frintn64 else .frintn32,
                        else => unreachable,
                    };
                    _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                    });
                },

                .fisnan, .fisinf, .fisfinite, .fsignbit => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const src = val_to_vreg[ops[0].value.toIndex().?];
                    const src_rc = mfunc.vregs.items[src.toIndex().?];
                    const is64 = (src_rc == .fp64);
                    const aop: AArch64Op = switch (hir_op) {
                        .fisnan => if (is64) .fisnan64 else .fisnan32,
                        .fisinf => if (is64) .fisinf64 else .fisinf32,
                        .fisfinite => if (is64) .fisfinite64 else .fisfinite32,
                        .fsignbit => if (is64) .fsignbit64 else .fsignbit32,
                        else => unreachable,
                    };
                    var mi = targetInst(aop, false);
                    mi.clobbers_flags = true;
                    _ = try mfunc.appendInst(cur_mblk, mi, &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                        .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = src_rc } },
                    });
                },

                .fma => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const res_ty = func.values.items[results[0].toIndex().?].ty;
                    const rc = mfunc.vregs.items[dst.toIndex().?];
                    const a = val_to_vreg[ops[0].value.toIndex().?];
                    const b = try materializeOperand(&mfunc, cur_mblk, ops[1], res_ty, val_to_vreg, &mod.types);
                    const c = try materializeOperand(&mfunc, cur_mblk, ops[2], res_ty, val_to_vreg, &mod.types);
                    const aop: AArch64Op = if (rc == .fp64) .fmadd64 else .fmadd32;
                    _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = a } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = b } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = c } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                    });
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
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const cmp_ty = func.values.items[ops[0].value.toIndex().?].ty;
                    const cmp_rc = regClassForType(&mod.types, cmp_ty).?;
                    const lhs = val_to_vreg[ops[0].value.toIndex().?];
                    const rhs = try materializeOperand(&mfunc, cur_mblk, ops[1], cmp_ty, val_to_vreg, &mod.types);
                    const aop: AArch64Op = if (hir_op == .fcmp_one)
                        (if (cmp_rc == .fp64) .fcmp_one64 else .fcmp_one32)
                    else if (hir_op == .fcmp_ueq)
                        (if (cmp_rc == .fp64) .fcmp_ueq64 else .fcmp_ueq32)
                    else if (cmp_rc == .fp64)
                        .fcmp_set64
                    else
                        .fcmp_set32;
                    const cond_imm: u64 = if (fcmpToCond(hir_op)) |c| @backingInt(c) else 0;
                    var mi = targetInst(aop, false);
                    mi.clobbers_flags = true;
                    _ = try mfunc.appendInst(cur_mblk, mi, &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                        .{ .kind = .{ .reg = .{ .vreg = lhs } }, .role = .use, .constraint = .{ .any_in_class = cmp_rc } },
                        .{ .kind = .{ .reg = .{ .vreg = rhs } }, .role = .use, .constraint = .{ .any_in_class = cmp_rc } },
                        .{ .kind = .{ .imm_u64 = cond_imm }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                    });
                },

                .trunc, .zext, .sext, .booltoint, .inttobool, .sitofp, .uitofp, .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating, .fpext, .fptrunc, .bitcast, .ptrtoint, .inttoptr, .addrspacecast => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const dst_ty = func.values.items[results[0].toIndex().?].ty;
                    const dst_data = mod.types.get(dst_ty).?;
                    const dst_bits = intBitWidth(&mod.types, dst_ty, target);
                    const dst_rc = mfunc.vregs.items[dst.toIndex().?];
                    const src = val_to_vreg[ops[0].value.toIndex().?];
                    const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                    const src_data = mod.types.get(src_ty).?;
                    const src_bits = intBitWidth(&mod.types, src_ty, target);
                    const src_rc = mfunc.vregs.items[src.toIndex().?];

                    switch (hir_op) {
                        .trunc, .ptrtoint, .inttoptr, .addrspacecast, .booltoint => {
                            if (hir_op == .trunc and (dst_bits == 8 or dst_bits == 16)) {
                                const mask_op: AArch64Op = if (dst_bits == 8) .uxtb32 else .uxth32;
                                _ = try mfunc.appendInst(cur_mblk, targetInst(mask_op, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                            } else if (src_rc == .gpr64 and dst_rc == .gpr32) {
                                _ = try mfunc.appendInst(cur_mblk, .{ .op = .copy }, &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                            } else if (src_rc == .gpr32 and dst_rc == .gpr64) {
                                _ = try mfunc.appendInst(cur_mblk, targetInst(.uxtw64, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                                    .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                            } else {
                                _ = try mfunc.appendInst(cur_mblk, .{ .op = .copy }, &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                                    .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = src_rc } },
                                });
                            }
                        },
                        .inttobool => {
                            const zero = try materializeLiteral(&mfunc, cur_mblk, .{ .int = 0 }, src_ty, &mod.types);
                            const aop: AArch64Op = if (is64BitClass(src_rc)) .cmp_set64 else .cmp_set32;
                            var mi = targetInst(aop, false);
                            mi.clobbers_flags = true;
                            _ = try mfunc.appendInst(cur_mblk, mi, &.{
                                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = src_rc } },
                                .{ .kind = .{ .reg = .{ .vreg = zero } }, .role = .use, .constraint = .{ .any_in_class = src_rc } },
                                .{ .kind = .{ .imm_u64 = @backingInt(encoder.Cond.ne) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                        },
                        .zext => {
                            const aop: AArch64Op = switch (src_data) {
                                .i8 => .uxtb32,
                                .i16 => .uxth32,
                                .i32 => .uxtw64,
                                else => return error.UnsupportedInstruction,
                            };
                            _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                                .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = src_rc } },
                            });
                        },
                        .sext => {
                            const aop: AArch64Op = switch (src_data) {
                                .i8 => if (dst_rc == .gpr64) .sxtb64 else .sxtb32,
                                .i16 => if (dst_rc == .gpr64) .sxth64 else .sxth32,
                                .i32 => .sxtw64,
                                else => return error.UnsupportedInstruction,
                            };
                            const out_v = if (dst_bits == 16) try mfunc.newVReg(.gpr32) else dst;
                            _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = out_v } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                                .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = src_rc } },
                            });
                            if (dst_bits == 16) {
                                _ = try mfunc.appendInst(cur_mblk, targetInst(.uxth32, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = out_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                            }
                        },
                        .sitofp, .uitofp => {
                            const is_signed = (hir_op == .sitofp);
                            const conv_src = if (is_signed) try emitSignExtendForOp(&mfunc, cur_mblk, src, src_bits, src_rc) else src;
                            const aop: AArch64Op = if (dst_rc == .fp64)
                                (if (is_signed) .scvtf64 else .ucvtf64)
                            else
                                (if (is_signed) .scvtf32 else .ucvtf32);
                            _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                                .{ .kind = .{ .reg = .{ .vreg = conv_src } }, .role = .use, .constraint = .{ .any_in_class = src_rc } },
                            });
                        },
                        .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating => {
                            const is_signed = (hir_op == .fptosi or hir_op == .fptosi_saturating);
                            const is_sat = (hir_op == .fptosi_saturating or hir_op == .fptoui_saturating);
                            const aop: AArch64Op = if (is_sat)
                                (if (is64BitClass(dst_rc)) (if (is_signed) .fcvtzs_sat64 else .fcvtzu_sat64) else (if (is_signed) .fcvtzs_sat32 else .fcvtzu_sat32))
                            else
                                (if (is64BitClass(dst_rc)) (if (is_signed) .fcvtzs64 else .fcvtzu64) else (if (is_signed) .fcvtzs32 else .fcvtzu32));
                            var mi = targetInst(aop, !is_sat);
                            mi.clobbers_flags = true;
                            _ = try mfunc.appendInst(cur_mblk, mi, &.{
                                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                                .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = src_rc } },
                                .{ .kind = .{ .imm_u64 = dst_bits }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .imm_u64 = @as(u64, if (src_rc == .fp64) 64 else 32) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                        },
                        .fpext => {
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.fcvt_s2d, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .fp64 } },
                                .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .fp32 } },
                            });
                        },
                        .fptrunc => {
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.fcvt_d2s, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .fp32 } },
                                .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .fp64 } },
                            });
                        },
                        .bitcast => {
                            if (src_rc == dst_rc) {
                                _ = try mfunc.appendInst(cur_mblk, .{ .op = .copy }, &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                                    .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = src_rc } },
                                });
                            } else {
                                const aop: AArch64Op = if (src_rc == .gpr32 and dst_rc == .fp32)
                                    .fmov_gpr_to_fp32
                                else if (src_rc == .gpr64 and dst_rc == .fp64)
                                    .fmov_gpr_to_fp64
                                else if (src_rc == .fp32 and dst_rc == .gpr32)
                                    .fmov_fp_to_gpr32
                                else
                                    .fmov_fp_to_gpr64;
                                _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                                    .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = src_rc } },
                                });
                            }
                            _ = dst_data;
                        },
                        else => unreachable,
                    }
                },

                .addr => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.addr_sym, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .symbol = extra.symbol }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                },

                .stackalloc => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    if (ops[0] != .literal) return error.UnsupportedInstruction;
                    const count: u64 = @intCast(ops[0].literal.int);
                    const tl = layout_mod.layoutOf(target, &mod.types, inst.ty) catch return error.LayoutOverflow;
                    const total = std.math.mul(u64, tl.size, count) catch return error.LayoutOverflow;
                    const size_u32 = std.math.cast(u32, total) orelse return error.LayoutOverflow;
                    const align_bytes = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null) extra.mem_attrs.align_bytes.? else tl.@"align";
                    const slot = try mfunc.addFrameSlot(@max(@as(u32, 1), size_u32), align_bytes);
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.frame_addr, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .frame_slot = slot }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                },

                .ptradd => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const base = val_to_vreg[ops[0].value.toIndex().?];
                    const off = try materializeOperand(&mfunc, cur_mblk, ops[1], types.TypePool.isize_id, val_to_vreg, &mod.types);
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.add64, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = base } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = off } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                },

                .ptrindex => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const base = val_to_vreg[ops[0].value.toIndex().?];
                    const idx_v = try materializeOperand(&mfunc, cur_mblk, ops[1], types.TypePool.isize_id, val_to_vreg, &mod.types);
                    const tl = layout_mod.layoutOf(target, &mod.types, inst.ty) catch return error.LayoutOverflow;
                    const stride_v = try materializeLiteral(&mfunc, cur_mblk, .{ .int = @intCast(tl.size) }, types.TypePool.isize_id, &mod.types);
                    const scaled = try mfunc.newVReg(.gpr64);
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.mul64, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = scaled } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = idx_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = stride_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.add64, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = base } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = scaled } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                },

                .fieldaddr => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const base = val_to_vreg[ops[0].value.toIndex().?];
                    const f_off = layout_mod.fieldOffset(target, &mod.types, inst.ty, extra.field_index) catch return error.LayoutOverflow;
                    const off_v = try materializeLiteral(&mfunc, cur_mblk, .{ .int = @intCast(f_off) }, types.TypePool.isize_id, &mod.types);
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.add64, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = base } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = off_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                },

                .load => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const ptr_v = val_to_vreg[ops[0].value.toIndex().?];
                    const dst_rc = mfunc.vregs.items[dst.toIndex().?];
                    const load_data = mod.types.get(inst.ty).?;
                    const aop: AArch64Op = switch (load_data) {
                        .bool, .i8 => .ldr8,
                        .i16 => .ldr16,
                        .i32 => .ldr32,
                        .i64, .isize, .ptr, .fnptr => .ldr64,
                        .f32 => .ldrf32,
                        .f64 => .ldrf64,
                        else => return error.UnsupportedInstruction,
                    };
                    _ = try mfunc.appendInst(cur_mblk, targetInst(aop, true), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                        .{ .kind = .{ .reg = .{ .vreg = ptr_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                },

                .store => {
                    const ptr_v = val_to_vreg[ops[0].value.toIndex().?];
                    const val_v = val_to_vreg[ops[1].value.toIndex().?];
                    const val_ty = mod.types.get(func.values.items[ops[1].value.toIndex().?].ty).?;
                    const val_rc = mfunc.vregs.items[val_v.toIndex().?];
                    const aop: AArch64Op = switch (val_ty) {
                        .bool, .i8 => .str8,
                        .i16 => .str16,
                        .i32 => .str32,
                        .i64, .isize, .ptr, .fnptr => .str64,
                        .f32 => .strf32,
                        .f64 => .strf64,
                        else => return error.UnsupportedInstruction,
                    };
                    _ = try mfunc.appendInst(cur_mblk, targetInst(aop, true), &.{
                        .{ .kind = .{ .reg = .{ .vreg = ptr_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = val_v } }, .role = .use, .constraint = .{ .any_in_class = val_rc } },
                    });
                },

                .call, .call_indirect => {
                    const is_indirect = (hir_op == .call_indirect);
                    var call_param_tys: std.ArrayList(ids.TypeId) = .empty;
                    defer call_param_tys.deinit(allocator);
                    var call_res_tys: std.ArrayList(ids.TypeId) = .empty;
                    defer call_res_tys.deinit(allocator);
                    var call_cc: types.CallingConv = .internal;

                    if (is_indirect) {
                        const fn_ty_id = func.values.items[ops[0].value.toIndex().?].ty;
                        const fn_ty = mod.types.get(fn_ty_id).?.fnptr;
                        call_cc = fn_ty.cc;
                        try call_param_tys.appendSlice(allocator, mod.types.listSlice(fn_ty.params));
                        try call_res_tys.appendSlice(allocator, mod.types.listSlice(fn_ty.results));
                    } else {
                        var callee_opt: ?*const module_mod.Function = null;
                        for (mod.functions.items) |*f| {
                            if (ids.SymbolId.eql(f.name, extra.symbol)) {
                                callee_opt = f;
                                break;
                            }
                        }
                        const callee = callee_opt.?;
                        call_cc = callee.cc;
                        for (callee.params.items) |pv| try call_param_tys.append(allocator, callee.values.items[pv.toIndex().?].ty);
                        try call_res_tys.appendSlice(allocator, callee.result_types.items);
                    }

                    var csig = abi.classifySignature(allocator, target, &mod.types, call_param_tys.items, call_res_tys.items, call_cc) catch {
                        return error.UnsupportedAbiSignature;
                    };
                    defer csig.deinit();

                    const arg_ops = if (is_indirect) ops[1..] else ops;
                    var call_mops: std.ArrayList(mir.MOperand) = .empty;
                    defer call_mops.deinit(allocator);

                    if (is_indirect) {
                        const fn_vr = val_to_vreg[ops[0].value.toIndex().?];
                        try call_mops.append(allocator, .{
                            .kind = .{ .reg = .{ .vreg = fn_vr } },
                            .role = .use,
                            .constraint = .{ .any_in_class = .gpr64 },
                        });
                    } else {
                        try call_mops.append(allocator, .{
                            .kind = .{ .symbol = extra.symbol },
                            .role = .use,
                            .constraint = .{ .any_in_class = .gpr64 },
                        });
                    }

                    for (arg_ops, call_param_tys.items, csig.params) |arg_op, p_ty, loc| {
                        const arg_vr = try materializeOperand(&mfunc, cur_mblk, arg_op, p_ty, val_to_vreg, &mod.types);
                        const rc = mfunc.vregs.items[arg_vr.toIndex().?];
                        switch (loc) {
                            .reg => |preg| try call_mops.append(allocator, .{
                                .kind = .{ .reg = .{ .vreg = arg_vr } },
                                .role = .use,
                                .constraint = .{ .fixed = preg },
                            }),
                            .stack => |st| {
                                _ = try mfunc.appendInst(cur_mblk, targetInst(.store_out_stack, true), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = arg_vr } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                                    .{ .kind = .{ .imm_u64 = st.offset }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                    .{ .kind = .{ .imm_u64 = st.size }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                            },
                        }
                    }

                    for (results, csig.results) |res_id, loc| {
                        const res_vr = val_to_vreg[res_id.toIndex().?];
                        try call_mops.append(allocator, .{
                            .kind = .{ .reg = .{ .vreg = res_vr } },
                            .role = .def,
                            .constraint = .{ .fixed = loc.reg },
                        });
                    }

                    mfunc.has_calls = true;
                    mfunc.outgoing_arg_bytes = @max(mfunc.outgoing_arg_bytes, csig.stack_bytes);
                    _ = try mfunc.appendInst(cur_mblk, .{
                        .op = .call,
                        .clobber_gpr_mask = csig.clobber_gpr_mask,
                        .clobber_fp_mask = csig.clobber_fp_mask,
                        .clobbers_flags = true,
                        .is_call = true,
                        .has_side_effects = true,
                    }, call_mops.items);
                },

                .jump => {
                    const edge = extra.jump;
                    const dst_mblk = block_map[edge.target.toIndex().?];
                    const dst_hir_blk = &func.blocks.items[edge.target.toIndex().?];
                    const edge_ops = edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);

                    var edge_vregs: std.ArrayList(mir.VReg) = .empty;
                    defer edge_vregs.deinit(allocator);
                    for (edge_ops, dst_hir_blk.params.items) |eo, bp| {
                        const p_ty = func.values.items[bp.toIndex().?].ty;
                        try edge_vregs.append(allocator, try materializeOperand(&mfunc, cur_mblk, eo, p_ty, val_to_vreg, &mod.types));
                    }

                    _ = try mfunc.appendInst(cur_mblk, .{ .op = .jump, .is_terminator = true }, &.{
                        .{ .kind = .{ .block = dst_mblk }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                    try mfunc.addEdge(cur_mblk, dst_mblk, edge_vregs.items);
                },

                .branch => {
                    const cond_vr = try materializeOperand(&mfunc, cur_mblk, ops[0], types.TypePool.bool_id, val_to_vreg, &mod.types);
                    const then_edge = extra.branch.then_edge;
                    const else_edge = extra.branch.else_edge;
                    const then_mblk = block_map[then_edge.target.toIndex().?];
                    const else_mblk = block_map[else_edge.target.toIndex().?];

                    const then_hir = &func.blocks.items[then_edge.target.toIndex().?];
                    const else_hir = &func.blocks.items[else_edge.target.toIndex().?];

                    var then_vregs: std.ArrayList(mir.VReg) = .empty;
                    defer then_vregs.deinit(allocator);
                    for (then_edge.args.slice(module_mod.Operand, func.edge_arg_pool.items), then_hir.params.items) |eo, bp| {
                        const p_ty = func.values.items[bp.toIndex().?].ty;
                        try then_vregs.append(allocator, try materializeOperand(&mfunc, cur_mblk, eo, p_ty, val_to_vreg, &mod.types));
                    }

                    var else_vregs: std.ArrayList(mir.VReg) = .empty;
                    defer else_vregs.deinit(allocator);
                    for (else_edge.args.slice(module_mod.Operand, func.edge_arg_pool.items), else_hir.params.items) |eo, bp| {
                        const p_ty = func.values.items[bp.toIndex().?].ty;
                        try else_vregs.append(allocator, try materializeOperand(&mfunc, cur_mblk, eo, p_ty, val_to_vreg, &mod.types));
                    }

                    _ = try mfunc.appendInst(cur_mblk, .{ .op = .branch_cond, .is_terminator = true }, &.{
                        .{ .kind = .{ .reg = .{ .vreg = cond_vr } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        .{ .kind = .{ .block = then_mblk }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .block = else_mblk }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                    try mfunc.addEdge(cur_mblk, then_mblk, then_vregs.items);
                    try mfunc.addEdge(cur_mblk, else_mblk, else_vregs.items);
                },

                .ret => {
                    var ret_mops: std.ArrayList(mir.MOperand) = .empty;
                    defer ret_mops.deinit(allocator);
                    for (ops, func.result_types.items, fn_sig.results) |rv_op, r_ty, loc| {
                        const vr = try materializeOperand(&mfunc, cur_mblk, rv_op, r_ty, val_to_vreg, &mod.types);
                        try ret_mops.append(allocator, .{
                            .kind = .{ .reg = .{ .vreg = vr } },
                            .role = .use,
                            .constraint = .{ .fixed = loc.reg },
                        });
                    }
                    _ = try mfunc.appendInst(cur_mblk, .{ .op = .ret, .is_terminator = true }, ret_mops.items);
                },

                .memcpy, .memmove, .memset => {
                    const a0 = try materializeOperand(&mfunc, cur_mblk, ops[0], types.TypePool.ptr_host_id, val_to_vreg, &mod.types);
                    const a1_ty = if (hir_op == .memset) types.TypePool.i8_id else types.TypePool.ptr_host_id;
                    const a1 = try materializeOperand(&mfunc, cur_mblk, ops[1], a1_ty, val_to_vreg, &mod.types);
                    const a2 = try materializeOperand(&mfunc, cur_mblk, ops[2], types.TypePool.isize_id, val_to_vreg, &mod.types);
                    const helper_op: AArch64Op = switch (hir_op) {
                        .memcpy => .memcpy_call,
                        .memmove => .memmove_call,
                        .memset => .memset_call,
                        else => unreachable,
                    };
                    mfunc.has_calls = true;
                    _ = try mfunc.appendInst(cur_mblk, .{
                        .op = .call,
                        .target_opcode = @backingInt(helper_op),
                        .clobber_gpr_mask = abi.caller_saved_gpr_mask,
                        .clobber_fp_mask = abi.caller_saved_fp_mask,
                        .clobbers_flags = true,
                        .is_call = true,
                        .has_side_effects = true,
                    }, &.{
                        .{ .kind = .{ .imm_u64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = a0 } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
                        .{ .kind = .{ .reg = .{ .vreg = a1 } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(1) } },
                        .{ .kind = .{ .reg = .{ .vreg = a2 } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(2) } },
                    });
                },

                .switch_term => {
                    const scr_vr = val_to_vreg[ops[0].value.toIndex().?];
                    const scr_ty = func.values.items[ops[0].value.toIndex().?].ty;
                    const scr_rc = mfunc.vregs.items[scr_vr.toIndex().?];
                    const cases = extra.switch_data.cases.slice(module_mod.SwitchCase, func.switch_cases.items);
                    const def_edge = extra.switch_data.default_edge;
                    const def_mblk = block_map[def_edge.target.toIndex().?];
                    const def_hir = &func.blocks.items[def_edge.target.toIndex().?];

                    var def_vregs: std.ArrayList(mir.VReg) = .empty;
                    defer def_vregs.deinit(allocator);
                    for (def_edge.args.slice(module_mod.Operand, func.edge_arg_pool.items), def_hir.params.items) |eo, bp| {
                        const p_ty = func.values.items[bp.toIndex().?].ty;
                        try def_vregs.append(allocator, try materializeOperand(&mfunc, cur_mblk, eo, p_ty, val_to_vreg, &mod.types));
                    }

                    if (cases.len == 0) {
                        _ = try mfunc.appendInst(cur_mblk, .{ .op = .jump, .is_terminator = true }, &.{
                            .{ .kind = .{ .block = def_mblk }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        });
                        try mfunc.addEdge(cur_mblk, def_mblk, def_vregs.items);
                    } else {
                        var chain_blk = cur_mblk;
                        for (cases, 0..) |c, ci| {
                            const lit_v = try materializeLiteral(&mfunc, chain_blk, c.value, scr_ty, &mod.types);
                            const eq_v = try mfunc.newVReg(.gpr32);
                            var mi = targetInst(if (is64BitClass(scr_rc)) .cmp_set64 else .cmp_set32, false);
                            mi.clobbers_flags = true;
                            _ = try mfunc.appendInst(chain_blk, mi, &.{
                                .{ .kind = .{ .reg = .{ .vreg = eq_v } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = scr_vr } }, .role = .use, .constraint = .{ .any_in_class = scr_rc } },
                                .{ .kind = .{ .reg = .{ .vreg = lit_v } }, .role = .use, .constraint = .{ .any_in_class = scr_rc } },
                                .{ .kind = .{ .imm_u64 = @backingInt(encoder.Cond.eq) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });

                            const case_mblk = block_map[c.edge.target.toIndex().?];
                            const case_hir = &func.blocks.items[c.edge.target.toIndex().?];
                            var case_vregs: std.ArrayList(mir.VReg) = .empty;
                            defer case_vregs.deinit(allocator);
                            for (c.edge.args.slice(module_mod.Operand, func.edge_arg_pool.items), case_hir.params.items) |eo, bp| {
                                const p_ty = func.values.items[bp.toIndex().?].ty;
                                try case_vregs.append(allocator, try materializeOperand(&mfunc, chain_blk, eo, p_ty, val_to_vreg, &mod.types));
                            }

                            const is_last = (ci + 1 == cases.len);
                            const else_mblk = if (is_last) def_mblk else try mfunc.createBlock();

                            _ = try mfunc.appendInst(chain_blk, .{ .op = .branch_cond, .is_terminator = true }, &.{
                                .{ .kind = .{ .reg = .{ .vreg = eq_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .block = case_mblk }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                .{ .kind = .{ .block = else_mblk }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                            });
                            try mfunc.addEdge(chain_blk, case_mblk, case_vregs.items);
                            try mfunc.addEdge(chain_blk, else_mblk, if (is_last) def_vregs.items else &.{});
                            chain_blk = else_mblk;
                        }
                    }
                },

                .trap => {
                    _ = try mfunc.appendInst(cur_mblk, .{ .op = .trap, .is_terminator = true, .has_side_effects = true }, &.{
                        .{ .kind = .{ .symbol = extra.trap_code }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                    });
                },

                else => return error.UnsupportedInstruction,
            }
        }
    }

    mir.verifyMir(&mfunc, .{}) catch return error.MirVerifyFailed;
    return mfunc;
}

test "aarch64 selector lowers @sum, FP, memory/stackalloc, and rejects unsupported types" {
    const context = @import("../../core/context.zig");
    const diag = @import("../../core/diag.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @sel_test
        \\type @Pair = struct<i32, i64>
        \\func @sum(%n: i64) -> i64 {
        \\entry:
        \\    jump loop(0, 0)
        \\loop(%i: i64, %acc: i64):
        \\    %more = icmp.ult %i, %n
        \\    branch %more, body, exit(%acc)
        \\body:
        \\    %next = add %i, 1
        \\    %total = add %acc, %i
        \\    jump loop(%next, %total)
        \\exit(%result: i64):
        \\    ret %result
        \\}
        \\func @fp_mem(%a: f64, %b: f64) -> f64 {
        \\entry:
        \\    %p = stackalloc.@Pair 1 [align(8)]
        \\    %f1 = fieldaddr.@Pair %p, 1
        \\    %s = fadd %a, %b
        \\    %bits = bitcast.i64 %s
        \\    store %f1, %bits [align(8)]
        \\    %loaded = load.f64 %f1 [align(8)]
        \\    ret %loaded
        \\}
        \\func @wide(%a: i128, %b: i128) -> i128 {
        \\entry:
        \\    %r = add %a, %b
        \\    ret %r
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    const t = target_mod.Target.aarch64_macos;
    const f = features_mod.AArch64Features.appleBaseline();

    var mf_sum = try selectFunction(std.testing.allocator, t, f, &mod, &mod.functions.items[0]);
    defer mf_sum.deinit();
    try mir.verifyMir(&mf_sum, .{});
    try std.testing.expectEqual(@as(usize, 4), mf_sum.blocks.items.len);

    var mf_fp = try selectFunction(std.testing.allocator, t, f, &mod, &mod.functions.items[1]);
    defer mf_fp.deinit();
    try mir.verifyMir(&mf_fp, .{});
    try std.testing.expectEqual(@as(usize, 1), mf_fp.frame_slots.items.len);

    // Unsupported i128 cleanly rejected.
    try std.testing.expectError(
        error.UnsupportedInstruction,
        selectFunction(std.testing.allocator, t, f, &mod, &mod.functions.items[2]),
    );
}
