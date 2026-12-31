const std = @import("std");
const ids = @import("../../core/ids.zig");
const types = @import("../../hir/types.zig");
const fp_canon = @import("../../target/fp_canon.zig");
const cfg_mod = @import("../../opt/cfg.zig");
const loops_mod = @import("../../opt/loops.zig");
const div_facts_mod = @import("../../opt/div_facts.zig");
const opcodes = @import("../../hir/opcodes.zig");
const module_mod = @import("../../hir/module.zig");
const target_mod = @import("../../target/target.zig");
const layout_mod = @import("../../target/layout.zig");
const addr_fold = @import("../../target/addr_fold.zig");
const wide_int = @import("../../target/wide_int.zig");
const pair_fold = @import("../../target/pair_fold.zig");
const carry_link = @import("../../mir/carry_link.zig");
const features_mod = @import("../../target/features.zig");
const math_helpers = @import("../../target/math_helpers.zig");
const mir = @import("../../mir/mir.zig");
const roots_mod = @import("../../mir/roots.zig");
const jump_thread = @import("../../mir/jump_thread.zig");
const switch_lower = @import("../../mir/switch_lower.zig");
const abi = @import("abi.zig");
const encoder = @import("encoder.zig");

/// What a select makes of its second arm, and whether its condition is inverted (`csel`, `csinc`,
/// `csinv`, `csneg`). Written by `combines.foldSelectArms`.
pub const SelectElse = packed struct(u8) {
    pub const Op = enum(u2) { same, plus_one, bit_not, negated };
    op: Op = .same,
    inverted: bool = false,
    _: u5 = 0,
};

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
    /// `[def, use n, imm amount]`: a 32-bit value, zero-extended and shifted left (`ubfiz`).
    uxtw_lsl64,
    scvtf32,
    scvtf64,
    ucvtf32,
    ucvtf64,
    // Mixed widths: f32 from a 64-bit integer, f64 from a 32-bit integer.
    scvtf32_x,
    ucvtf32_x,
    scvtf64_w,
    ucvtf64_w,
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
    fcvt_h2s_gpr,
    fcvt_h2d_gpr,
    fcvt_s2h_gpr,
    fcvt_d2h_gpr,
    bf16_to_f32_gpr,
    f32_to_bf16_gpr,
    f64_to_bf16_gpr,
    fmov_gpr_to_fp32,
    fmov_gpr_to_fp64,
    fmov_fp_to_gpr32,
    fmov_fp_to_gpr64,
    addr_sym,
    /// Address of a thread-local variable of the program itself: [def dst, symbol].
    addr_tls,
    /// The same for one that may be in a shared library: [early_clobber_def dst, symbol, early_clobber_def t].
    addr_tls_extern,
    /// As a call that keeps nearly all registers: the descriptor of the variable knows how to find it.
    tls_call,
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
    /// Same for the arguments of our own caller, which a `tailcall` replaces.
    store_in_stack,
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
    ldr128,
    str128,
    vadd,
    vsub,
    /// [def dst, use a, use b, imm lane size, imm `VecSat`]
    vqaddsub,
    /// [def dst, use a, use acc?, imm VecSize of a | signed << 8]: `saddlp`/`uaddlp`, with `acc`
    /// `sadalp`/`uadalp`.
    vaddlp,
    /// [early_clobber_def dst, use a, use b, early_clobber_def t, imm VecSize of a | signed << 8]:
    /// sums of neighbouring full products (`smull`, `smull2`, `addp`).
    vmulpair,
    /// [def dst, use a, use b, use acc, imm signed]: `sdot`/`udot`.
    vdot,
    /// [def dst, use a, imm VecSize of a | signed << 8 | high << 9]: `sshll`/`ushll` by 0.
    vwiden,
    /// [def dst, use a, use b, imm as `vwiden`]: `smull`/`umull`.
    vmull,
    /// [def dst, use a, use b, use acc, imm VecSize | signed << 8 | high << 9 | long << 10 | sub << 11]:
    /// `smlal`/`umlal` (`long`), `mla` or `mls`.
    vmla,
    /// [early_clobber_def dst, use a, use b, imm VecSize of dst | `VecNarrow` << 8 | shift << 16].
    vnarrow,
    /// [def dst, use a, use b, imm VecSize]: `uabd`.
    vabd,
    /// [def dst, use a, imm VecSize]
    vabs,
    vmul,
    vneg,
    vand,
    vorr,
    veor,
    vnot,
    vfadd32,
    vfadd64,
    vfsub32,
    vfsub64,
    vfmul32,
    vfmul64,
    vfdiv32,
    vfdiv64,
    vfsqrt32,
    vfsqrt64,
    vfcopysign32,
    vfcopysign64,
    /// [def dst(f64x2), use a(f32x4), imm high]: `fcvtl`/`fcvtl2`
    vfcvtl,
    /// [early_clobber_def dst(f32x4), use a(f64x2), use b(f64x2)]: `fcvtn`, `fcvtn2`
    vfcvtn,
    /// HIR §5.2: def = canonical-NaN(use); scalar f32/f64 and 128-bit f32x4/f64x2.
    fcanon32,
    fcanon64,
    vfcanon32,
    vfcanon64,
    /// P6.V2: def = FPCR, which then has its default-NaN bit set: every NaN result is the canonical
    /// one. `default_nan_off` puts the old FPCR back.
    default_nan_on,
    default_nan_off,
    vfneg32,
    vfneg64,
    vfabs32,
    vfabs64,
    vfmla32,
    vfmla64,
    vfmin32,
    vfmin64,
    vfmax32,
    vfmax64,
    vdup_gpr,
    vdup_fp,
    /// `[def, word]`: a constant one instruction can make (`encoder.vecImm`), without its register.
    vec_imm,
    vins_gpr,
    vins_fp,
    vins_dyn_gpr,
    vins_dyn_fp,
    vextract_gpr,
    vextract_fp,
    vextract_dyn_gpr,
    vextract_dyn_fp,
    vshuffle128,
    vreduce_add,
    vreduce_fstrict,
    /// Lane-mask compare: dst, a, b, imm = `VecCmp` | VecSize << 8.
    vcmp,
    /// [def dst, use a, use b, imm kind | size << 8]: SMIN/SMAX/UMIN/UMAX (kind: `VecMinMax`).
    vminmax,
    /// dst = mask ? a : b (lane-wise), operands dst, mask, a, b.
    vbsl,
    vmask_any,
    vmask_all,
    /// Integer horizontal reduction: dst, src, imm = `VecIntReduce` | VecSize << 8.
    vreduce_int,
    vscvtf32,
    vucvtf32,
    vscvtf64,
    vucvtf64,
    vfcvtzs32,
    vfcvtzs64,
    vfcvtzu32,
    vfcvtzu64,
    fence,
    atomic_load,
    atomic_store,
    atomic_rmw,
    atomic_cmpxchg,
    /// [def dst, use index, early_clobber_def t]: the address that the `jump_table` ending this block
    /// goes to.
    switch_target,
    // M05P/P3.2 immediate and addressing forms.
    /// `[def, use n, imm imm12, imm shift12]`: `add rd, rn, #imm12{, lsl #12}`.
    add_imm32,
    add_imm64,
    /// `[def, use n, imm imm12, imm shift12]`: `sub rd, rn, #imm12{, lsl #12}`.
    sub_imm32,
    sub_imm64,
    /// `[def bool, use n, imm imm12, imm shift12, imm cmn, imm cond]`: `cmp`/`cmn n, #imm` + `cset`.
    cmp_set_imm32,
    cmp_set_imm64,
    /// `[def, use base, use idx, imm amount]`: `add rd, base, idx, lsl #amount`.
    add_lsl64,
    /// `[def, use n, use m, use a]`: `madd rd, n, m, a` (`n * m + a`).
    madd64,
    /// P6.R16c (produced by `combines.foldChains`): compares joined by `and`/`or`, from the left:
    /// `[def bool, (use n, use m | imm12) * links, imm ChainLink * 8, imm cond of the last]`.
    cmp_chain,
    // M05P/P3.1 (produced by `mir/branch_fuse`): select with its compare folded in:
    // [def, use t, use f, imm compare op (cmp_set*/cmp_set_imm*), <compare operands>];
    // the compare may be `fcmp_set*` too.
    csel_cmp32,
    csel_cmp64,
    fcsel_cmp32,
    fcsel_cmp64,
    // M05P/P4.3 follow-up: shift by a constant in-range amount, `LSL/LSR/ASR #n` (UBFM/SBFM).
    // [def, use src, imm ShiftImmKind, imm amount, imm is64]. No range check, so no trap.
    shift_imm,
    /// M05P/P4.4: vector shift by a splat constant below the lane width: `SHL/USHR/SSHR Vd.T, Vn.T, #n`.
    /// [def dst, use src, imm ShiftImmKind | VecSize << 8 | amount << 16]. Amount 0 is `SHL #0`.
    vshift_imm,
    /// P6.R15: [def dst, use src, use amounts, imm VecSize | signed << 8]: `USHL/SSHL Vd.T, Vn.T, Vm.T`.
    vshift_reg,
    // M05P/A64Q: logical bitmask immediates, 32-bit madd, and shifted-register ALU.
    /// `[def, use rn, imm raw_val]`: `and/orr/eor rd, rn, #bitmask`.
    and_imm32,
    and_imm64,
    orr_imm32,
    orr_imm64,
    eor_imm32,
    eor_imm64,
    /// `[def, use n, use m, use a]`: `madd wd, wn, wm, wa`.
    madd32,
    /// `[def, use rn, use rm, imm AluShiftOp, imm AluShiftKind, imm amount]`.
    alu_shift32,
    alu_shift64,
    /// `[def, use n, use m]`: `umulh xd, xn, xm` (high 64 bits of the unsigned 128-bit product).
    umulh64,
    /// P6.R14 link of a carry chain, `[def sum, early_clobber_def carry | imm 0, use a, use b | imm 0,
    /// use carry in | imm 0, imm carry_link.Mode]`: `a + b + carry in` or `a - b - carry in`.
    add_carry,
    /// `[def, use n, use m]`: `smulh xd, xn, xm` (high 64 bits of the signed product).
    smulh64,
    /// `[def, use n, use count, imm ShiftImmKind]`: `lslv/lsrv/asrv xd, xn, xm` without the HIR
    /// range trap; the hardware uses count mod 64 (i128 expansion, range checked once).
    shiftv64,
};

/// Kind operand of `AArch64Op.shift_imm`.
/// `ubfx`: the amount operand is `lsb | width << 8`.
pub const ShiftImmKind = enum(u8) { lsl, lsr, asr, ror, ubfx };

/// `x >> amt` behind `v` when the amount is a constant below the width.
fn shiftRightConst(func: *const module_mod.Function, v: ids.ValueId, bits: u32) ?struct { x: ids.ValueId, amt: u64 } {
    const def = func.values.items[v.toIndex().?].def;
    if (def != .inst_result) return null;
    const iid = def.inst_result.inst;
    if (opcodes.fromId(func.insts.items[iid.toIndex().?].opcode) != .lshr) return null;
    var buf: [2]module_mod.Operand = undefined;
    const ops = addr_fold.instOps(func, iid, &buf) orelse return null;
    if (ops[0] != .value) return null;
    const amt = @as(u128, @bitCast(intConstOf(func, ops[1]) orelse return null)) & ((@as(u128, 1) << @intCast(bits)) - 1);
    return if (amt < bits) .{ .x = ops[0].value, .amt = @intCast(amt) } else null;
}

/// P6.R1a: `dst = x` rotated right by `amount` modulo the width. A narrow value is written twice
/// side by side, and the result is the bit field that starts at the amount.
fn emitRotateRightConst(mfunc: *mir.MFunction, blk: mir.MBlockId, dst: mir.VReg, x: mir.VReg, bits: u32, amount: i128) !void {
    const amt: u64 = @intCast(@as(u128, @bitCast(amount)) & (bits - 1));
    if (bits == 32 or bits == 64) {
        const rc: mir.RegClass = if (bits == 64) .gpr64 else .gpr32;
        _ = try mfunc.appendInst(blk, targetInst(.shift_imm, false), &.{ vregDef(dst, rc), vregUse(x, rc), immOp(@backingInt(ShiftImmKind.ror)), immOp(amt), immOp(@intFromBool(bits == 64)) });
        return;
    }
    const twice = try mfunc.newVReg(.gpr32);
    _ = try mfunc.appendInst(blk, targetInst(.alu_shift32, false), &.{
        vregDef(twice, .gpr32),                       vregUse(x, .gpr32),
        vregUse(x, .gpr32),                           immOp(@backingInt(AluShiftOp.orr)),
        immOp(@backingInt(encoder.AluShiftKind.lsl)), immOp(bits),
    });
    _ = try mfunc.appendInst(blk, targetInst(.shift_imm, false), &.{ vregDef(dst, .gpr32), vregUse(twice, .gpr32), immOp(@backingInt(ShiftImmKind.ubfx)), immOp(amt | @as(u64, bits) << 8), immOp(0) });
}

/// Operation operand of `AArch64Op.alu_shift32/64`.
pub const AluShiftOp = enum(u8) { add, sub, @"and", orr, eor };

pub const SelectError = error{
    ModuleNotVerified,
    UnsupportedTarget,
    UnsupportedInstruction,
    UnsupportedAbiSignature,
    UnsupportedTailCall,
    FunctionIsDeclaration,
    LayoutOverflow,
    MirVerifyFailed,
    IdOverflow,
    OutOfMemory,
};

fn vecSizeForElemData(data: types.TypeData) ?encoder.VecSize {
    return switch (data) {
        .i8 => .b16,
        .i16 => .h8,
        .i32, .f32 => .s4,
        .i64, .f64 => .d2,
        else => null,
    };
}

/// Compare kinds of `.vcmp` (lane masks); `*_u` FP kinds are the unordered predicates.
/// One compare of a `cmp_chain`, 8 bits each from the low end.
pub const ChainLink = packed struct(u8) {
    cond: u4 = 0,
    wide: bool = false,
    fp: bool = false,
    /// `cmn` with the immediate.
    negated: bool = false,
    /// Joined to the links before it by `or`, not `and`.
    any: bool = false,

    pub const max = 8;

    pub fn at(imms: u64, k: usize) ChainLink {
        return @bitCast(@as(u8, @truncate(imms >> @intCast(8 * k))));
    }
};

pub const VecCmp = enum(u8) { eq, ne, sgt, sge, slt, sle, ugt, uge, ult, ule, oeq, one, ogt, oge, olt, ole, ord, ueq, une, ugt_u, uge_u, ult_u, ule_u, uno };
/// Saturating kinds of `.vqaddsub`.
pub const VecSat = enum(u8) { sqadd, uqadd, sqsub, uqsub };
pub const VecMinMax = enum(u8) { smin, smax, umin, umax };
pub const VecIntReduce = enum(u8) { and_, or_, xor, mul, min_s, min_u, max_s, max_u };

/// `vec<N, bool>` is held in a vec128 register as N all-ones/zero lanes of 128/N bits, the form
/// NEON compares produce. Returns that lane size, or null for other types.
fn maskVecSize(pool: *const types.TypePool, ty_id: ids.TypeId) ?encoder.VecSize {
    const td = pool.get(ty_id) orelse return null;
    if (td != .vec) return null;
    const e = pool.get(td.vec.elem) orelse return null;
    if (e != .bool) return null;
    return switch (td.vec.lanes) {
        16 => .b16,
        8 => .h8,
        4 => .s4,
        2 => .d2,
        else => null,
    };
}

fn isMaskValue(func: *const module_mod.Function, pool: *const types.TypePool, op: module_mod.Operand) bool {
    return switch (op) {
        .value => |v| maskVecSize(pool, func.values.items[v.toIndex().?].ty) != null,
        .literal => false,
    };
}

fn regClassForType(pool: *const types.TypePool, ty_id: ids.TypeId) ?mir.RegClass {
    const data = pool.get(ty_id) orelse return null;
    return switch (data) {
        .bool, .i8, .i16, .i32, .f16, .bf16 => .gpr32,
        .i64, .isize, .ptr, .fnptr => .gpr64,
        .f32 => .fp32,
        .f64 => .fp64,
        .vec => |v| blk: {
            const elem_data = pool.get(v.elem) orelse break :blk null;
            const elem_bits: u32 = switch (elem_data) {
                .i8 => 8,
                .i16 => 16,
                .i32, .f32 => 32,
                .i64, .f64 => 64,
                // Lane masks: each lane all-ones/zero at the width of the compared lanes.
                .bool => if (maskVecSize(pool, ty_id) != null) 128 / v.lanes else break :blk null,
                else => break :blk null,
            };
            if (elem_bits * v.lanes == 128) break :blk .vec128;
            break :blk null;
        },
        else => null,
    };
}

const I128Pair = struct {
    /// Halves known to be zero (operands only).
    zero: wide_int.Zero = .{},
    lo: mir.VReg,
    hi: mir.VReg,
};

fn splitU128(val: i128) struct { lo: u64, hi: u64 } {
    const u: u128 = @bitCast(val);
    return .{
        .lo = @truncate(u),
        .hi = @truncate(u >> 64),
    };
}

fn materializeI128Operand(
    mfunc: *mir.MFunction,
    blk_id: mir.MBlockId,
    operand: module_mod.Operand,
    i128_pairs: []const ?I128Pair,
) !I128Pair {
    switch (operand) {
        .value => |v| return i128_pairs[v.toIndex().?].?,
        .literal => |lit| {
            const parts = splitU128(lit.int);
            const lo = try mfunc.newVReg(.gpr64);
            const hi = try mfunc.newVReg(.gpr64);
            _ = try mfunc.appendInst(blk_id, .{ .op = .const_int }, &.{
                .{ .kind = .{ .reg = .{ .vreg = lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                .{ .kind = .{ .imm_i64 = @bitCast(parts.lo) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            });
            _ = try mfunc.appendInst(blk_id, .{ .op = .const_int }, &.{
                .{ .kind = .{ .reg = .{ .vreg = hi } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                .{ .kind = .{ .imm_i64 = @bitCast(parts.hi) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            });
            return .{ .lo = lo, .hi = hi };
        },
    }
}

fn emitAdd128Expanded(mfunc: *mir.MFunction, blk_id: mir.MBlockId, dst: I128Pair, a0: I128Pair, b0: I128Pair) !void {
    const swap = a0.zero.lo or (a0.zero.hi and !b0.zero.lo);
    const a = if (swap) b0 else a0;
    const b = if (swap) a0 else b0;
    if (b.zero.lo) { // no carry
        try copy64(mfunc, blk_id, dst.lo, a.lo);
        return if (b.zero.hi) copy64(mfunc, blk_id, dst.hi, a.hi) else if (a.zero.hi) copy64(mfunc, blk_id, dst.hi, b.hi) else op3_64(mfunc, blk_id, .add64, dst.hi, a.hi, b.hi);
    }
    const tmp_lo = try mfunc.newVReg(.gpr64);
    _ = try mfunc.appendInst(blk_id, targetInst(.add64, false), &.{
        .{ .kind = .{ .reg = .{ .vreg = tmp_lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = a.lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = b.lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    const carry32 = try mfunc.newVReg(.gpr32);
    var mi_c = targetInst(.cmp_set64, false);
    mi_c.clobbers_flags = true;
    _ = try mfunc.appendInst(blk_id, mi_c, &.{
        .{ .kind = .{ .reg = .{ .vreg = carry32 } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
        .{ .kind = .{ .reg = .{ .vreg = tmp_lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = a.lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_u64 = @backingInt(encoder.Cond.cc) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
    });
    const carry64 = try mfunc.newVReg(.gpr64);
    _ = try mfunc.appendInst(blk_id, targetInst(.uxtw64, false), &.{
        .{ .kind = .{ .reg = .{ .vreg = carry64 } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = carry32 } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
    });
    const tmp_hi = if (b.zero.hi) a.hi else try mfunc.newVReg(.gpr64);
    if (!b.zero.hi) try op3_64(mfunc, blk_id, .add64, tmp_hi, a.hi, b.hi);
    _ = try mfunc.appendInst(blk_id, .{ .op = .copy }, &.{
        .{ .kind = .{ .reg = .{ .vreg = dst.lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = tmp_lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mfunc.appendInst(blk_id, targetInst(.add64, false), &.{
        .{ .kind = .{ .reg = .{ .vreg = dst.hi } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = tmp_hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = carry64 } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
}

fn vregDef64(v: mir.VReg) mir.MOperand {
    return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } };
}
fn vregUse64(v: mir.VReg) mir.MOperand {
    return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
}
fn immU(v: u64) mir.MOperand {
    return .{ .kind = .{ .imm_u64 = v }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } };
}
fn const64(mfunc: *mir.MFunction, blk_id: mir.MBlockId, v: u64) !mir.VReg {
    const r = try mfunc.newVReg(.gpr64);
    _ = try mfunc.appendInst(blk_id, .{ .op = .const_int }, &.{ vregDef64(r), .{ .kind = .{ .imm_i64 = @bitCast(v) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } } });
    return r;
}
fn op3_64(mfunc: *mir.MFunction, blk_id: mir.MBlockId, aop: AArch64Op, d: mir.VReg, x: mir.VReg, y: mir.VReg) !void {
    _ = try mfunc.appendInst(blk_id, targetInst(aop, false), &.{ vregDef64(d), vregUse64(x), vregUse64(y) });
}
fn appendLink(mfunc: *mir.MFunction, blk_id: mir.MBlockId, sub: bool, once: bool, d: mir.VReg, out: ?mir.VReg, a: mir.VReg, b: ?mir.VReg, in: ?mir.VReg) !void {
    var mi = targetInst(.add_carry, false);
    mi.clobbers_flags = true;
    var o: mir.MOperand = immU(0);
    if (out) |v| {
        o = vregDef64(v);
        o.role = .early_clobber_def;
    }
    _ = try mfunc.appendInst(blk_id, mi, &.{ vregDef64(d), o, vregUse64(a), if (b) |v| vregUse64(v) else immU(0), if (in) |v| vregUse64(v) else immU(0), immU(@bitCast(carry_link.Mode{ .sub = sub, .once = once })) });
    mfunc.has_carry_links = true;
}
fn copy64(mfunc: *mir.MFunction, blk_id: mir.MBlockId, d: mir.VReg, x: mir.VReg) !void {
    _ = try mfunc.appendInst(blk_id, .{ .op = .copy }, &.{ vregDef64(d), vregUse64(x) });
}

/// i128 `mul` (mod 2^128): lo = a_lo * b_lo; hi = umulh(a_lo, b_lo) + a_lo * b_hi + a_hi * b_lo.
fn emitMul128(mfunc: *mir.MFunction, blk_id: mir.MBlockId, dst: I128Pair, a: I128Pair, b: I128Pair) !void {
    const h = try mfunc.newVReg(.gpr64);
    try op3_64(mfunc, blk_id, .umulh64, h, a.lo, b.lo);
    // The cross products with an empty high half are zero.
    var high = h;
    for ([_]bool{ b.zero.hi, a.zero.hi }, [_][2]mir.VReg{ .{ a.lo, b.hi }, .{ a.hi, b.lo } }) |zero, f| {
        if (zero) continue;
        const h1 = try mfunc.newVReg(.gpr64);
        _ = try mfunc.appendInst(blk_id, targetInst(.madd64, false), &.{ vregDef64(h1), vregUse64(f[0]), vregUse64(f[1]), vregUse64(high) });
        high = h1;
    }
    try copy64(mfunc, blk_id, dst.hi, high);
    try op3_64(mfunc, blk_id, .mul64, dst.lo, a.lo, b.lo);
}

/// i128 `shl` / `lshr` / `ashr` from 64-bit halves. HIR: the amount is an unsigned i128 and an
/// amount >= 128 traps (`invalid_shift`). A literal amount below 128 expands with immediate
/// shifts; otherwise one guard checks the range and the result is selected branch-free from
/// register shifts (which use the count mod 64).
fn emitShift128(mfunc: *mir.MFunction, blk_id: mir.MBlockId, hop: opcodes.Opcode, dst: I128Pair, a: I128Pair, n: I128Pair, amount: module_mod.Operand) !void {
    const H = struct {
        fn imm(m: *mir.MFunction, b: mir.MBlockId, k: ShiftImmKind, x: mir.VReg, amt: u64) !mir.VReg {
            const d = try m.newVReg(.gpr64);
            _ = try m.appendInst(b, targetInst(.shift_imm, false), &.{ vregDef64(d), vregUse64(x), immU(@backingInt(k)), immU(amt), immU(1) });
            return d;
        }
        fn reg(m: *mir.MFunction, b: mir.MBlockId, k: ShiftImmKind, x: mir.VReg, cnt: mir.VReg) !mir.VReg {
            const d = try m.newVReg(.gpr64);
            _ = try m.appendInst(b, targetInst(.shiftv64, false), &.{ vregDef64(d), vregUse64(x), vregUse64(cnt), immU(@backingInt(k)) });
            return d;
        }
        fn orr(m: *mir.MFunction, b: mir.MBlockId, x: mir.VReg, y: mir.VReg) !mir.VReg {
            const d = try m.newVReg(.gpr64);
            try op3_64(m, b, .orr64, d, x, y);
            return d;
        }
        fn cmp(m: *mir.MFunction, b: mir.MBlockId, x: mir.VReg, y: mir.VReg, cond: encoder.Cond) !mir.VReg {
            const d = try m.newVReg(.gpr32);
            var mi = targetInst(.cmp_set64, false);
            mi.clobbers_flags = true;
            _ = try m.appendInst(b, mi, &.{ .{ .kind = .{ .reg = .{ .vreg = d } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } }, vregUse64(x), vregUse64(y), immU(@backingInt(cond)) });
            return d;
        }
        fn sel(m: *mir.MFunction, b: mir.MBlockId, d: mir.VReg, cond: mir.VReg, t: mir.VReg, f: mir.VReg) !void {
            var mi = targetInst(.csel64, false);
            mi.clobbers_flags = true;
            _ = try m.appendInst(b, mi, &.{ vregDef64(d), .{ .kind = .{ .reg = .{ .vreg = cond } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } }, vregUse64(t), vregUse64(f) });
        }
    };
    const right: ShiftImmKind = if (hop == .ashr) .asr else .lsr;
    if (amount == .literal) {
        const k: u128 = @bitCast(amount.literal.int);
        if (k < 128) {
            const kk: u64 = @intCast(k);
            if (kk == 0) {
                try copy64(mfunc, blk_id, dst.lo, a.lo);
                try copy64(mfunc, blk_id, dst.hi, a.hi);
            } else if (hop == .shl) {
                if (kk < 64) {
                    try copy64(mfunc, blk_id, dst.lo, try H.imm(mfunc, blk_id, .lsl, a.lo, kk));
                    try copy64(mfunc, blk_id, dst.hi, try H.orr(mfunc, blk_id, try H.imm(mfunc, blk_id, .lsl, a.hi, kk), try H.imm(mfunc, blk_id, .lsr, a.lo, 64 - kk)));
                } else {
                    try copy64(mfunc, blk_id, dst.hi, if (kk == 64) a.lo else try H.imm(mfunc, blk_id, .lsl, a.lo, kk - 64));
                    try copy64(mfunc, blk_id, dst.lo, try const64(mfunc, blk_id, 0));
                }
            } else {
                if (kk < 64) {
                    try copy64(mfunc, blk_id, dst.lo, try H.orr(mfunc, blk_id, try H.imm(mfunc, blk_id, .lsr, a.lo, kk), try H.imm(mfunc, blk_id, .lsl, a.hi, 64 - kk)));
                    try copy64(mfunc, blk_id, dst.hi, try H.imm(mfunc, blk_id, right, a.hi, kk));
                } else {
                    try copy64(mfunc, blk_id, dst.lo, if (kk == 64) a.hi else try H.imm(mfunc, blk_id, right, a.hi, kk - 64));
                    try copy64(mfunc, blk_id, dst.hi, if (hop == .ashr) try H.imm(mfunc, blk_id, .asr, a.hi, 63) else try const64(mfunc, blk_id, 0));
                }
            }
            return;
        }
    }
    const zero = try const64(mfunc, blk_id, 0);
    // Trap unless n_hi == 0 and n_lo <u 128.
    const hi_ok = try H.cmp(mfunc, blk_id, n.hi, zero, .eq);
    const lo_ok = try H.cmp(mfunc, blk_id, n.lo, try const64(mfunc, blk_id, 128), .cc);
    const ok = try mfunc.newVReg(.gpr32);
    _ = try mfunc.appendInst(blk_id, targetInst(.and32, false), &.{
        .{ .kind = .{ .reg = .{ .vreg = ok } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
        .{ .kind = .{ .reg = .{ .vreg = hi_ok } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        .{ .kind = .{ .reg = .{ .vreg = lo_ok } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
    });
    _ = try mfunc.appendInst(blk_id, targetInst(.guard_trap, true), &.{.{ .kind = .{ .reg = .{ .vreg = ok } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } }});
    const big = try H.cmp(mfunc, blk_id, n.lo, try const64(mfunc, blk_id, 64), .cs);
    // Register shifts use the count mod 64: s = n_lo, and ~n_lo mod 64 == 63 - s, so
    // (x >> 1) >> ~n_lo == x >> (64 - s) for s != 0 and 0 for s == 0.
    const inv = try mfunc.newVReg(.gpr64);
    _ = try mfunc.appendInst(blk_id, targetInst(.mvn64, false), &.{ vregDef64(inv), vregUse64(n.lo) });
    if (hop == .shl) {
        const t_lo = try H.reg(mfunc, blk_id, .lsl, a.lo, n.lo);
        const x1 = try H.reg(mfunc, blk_id, .lsl, a.hi, n.lo);
        const y2 = try H.reg(mfunc, blk_id, .lsr, try H.imm(mfunc, blk_id, .lsr, a.lo, 1), inv);
        const t_hi = try H.orr(mfunc, blk_id, x1, y2);
        try H.sel(mfunc, blk_id, dst.lo, big, zero, t_lo);
        try H.sel(mfunc, blk_id, dst.hi, big, t_lo, t_hi);
    } else {
        const t_hi = try H.reg(mfunc, blk_id, right, a.hi, n.lo);
        const x1 = try H.reg(mfunc, blk_id, .lsr, a.lo, n.lo);
        const y2 = try H.reg(mfunc, blk_id, .lsl, try H.imm(mfunc, blk_id, .lsl, a.hi, 1), inv);
        const t_lo = try H.orr(mfunc, blk_id, x1, y2);
        const fill = if (hop == .ashr) try H.imm(mfunc, blk_id, .asr, a.hi, 63) else zero;
        try H.sel(mfunc, blk_id, dst.lo, big, t_hi, t_lo);
        try H.sel(mfunc, blk_id, dst.hi, big, fill, t_hi);
    }
}

fn emitSub128Expanded(mfunc: *mir.MFunction, blk_id: mir.MBlockId, dst: I128Pair, a: I128Pair, b: I128Pair) !void {
    const borrow32 = try mfunc.newVReg(.gpr32);
    var mi_b = targetInst(.cmp_set64, false);
    mi_b.clobbers_flags = true;
    _ = try mfunc.appendInst(blk_id, mi_b, &.{
        .{ .kind = .{ .reg = .{ .vreg = borrow32 } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
        .{ .kind = .{ .reg = .{ .vreg = a.lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = b.lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_u64 = @backingInt(encoder.Cond.cc) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
    });
    const borrow64 = try mfunc.newVReg(.gpr64);
    _ = try mfunc.appendInst(blk_id, targetInst(.uxtw64, false), &.{
        .{ .kind = .{ .reg = .{ .vreg = borrow64 } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = borrow32 } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
    });
    const tmp_hi = if (b.zero.hi) a.hi else try mfunc.newVReg(.gpr64);
    if (!b.zero.hi) try op3_64(mfunc, blk_id, .sub64, tmp_hi, a.hi, b.hi);
    _ = try mfunc.appendInst(blk_id, targetInst(.sub64, false), &.{
        .{ .kind = .{ .reg = .{ .vreg = dst.lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = a.lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = b.lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mfunc.appendInst(blk_id, targetInst(.sub64, false), &.{
        .{ .kind = .{ .reg = .{ .vreg = dst.hi } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = tmp_hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = borrow64 } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
}

fn is64BitClass(class: mir.RegClass) bool {
    return class == .gpr64 or class == .fp64;
}

fn isizeAsFixed(data: types.TypeData, target: target_mod.Target) types.TypeData {
    return if (data == .isize) (if (target.pointer_bits == 64) .i64 else .i32) else data;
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

/// Last operand of `sdiv*`/`udiv*`: operand width, and in bits 8..15 what `div_facts` proved.
fn divImm(bits: u8, fact: div_facts_mod.Fact) u64 {
    return @as(u64, bits) | @as(u64, @as(u8, @bitCast(fact))) << 8;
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

fn selectVecCompare(
    mfunc: *mir.MFunction,
    blk: mir.MBlockId,
    kind: VecCmp,
    func: *const module_mod.Function,
    pool: *const types.TypePool,
    ops: []const module_mod.Operand,
    results: []const ids.ValueId,
    val_to_vreg: []const mir.VReg,
) !void {
    if (ops.len != 2 or ops[0] != .value or ops[1] != .value) return error.UnsupportedInstruction;
    const op_ty = func.values.items[ops[0].value.toIndex().?].ty;
    const elem = pool.get(pool.get(op_ty).?.vec.elem).?;
    const is_fp = elem == .f32 or elem == .f64;
    if (is_fp != (@backingInt(kind) >= @backingInt(VecCmp.oeq))) return error.UnsupportedInstruction;
    const sz = vecSizeForElemData(elem) orelse return error.UnsupportedInstruction;
    const dst = val_to_vreg[results[0].toIndex().?];
    const a = val_to_vreg[ops[0].value.toIndex().?];
    const b = val_to_vreg[ops[1].value.toIndex().?];
    if (mfunc.vregs.items[a.toIndex().?] != .vec128 or mfunc.vregs.items[dst.toIndex().?] != .vec128) return error.UnsupportedInstruction;
    _ = try mfunc.appendInst(blk, targetInst(.vcmp, false), &.{
        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
        .{ .kind = .{ .reg = .{ .vreg = a } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
        .{ .kind = .{ .reg = .{ .vreg = b } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
        .{ .kind = .{ .imm_u64 = @as(u64, @backingInt(kind)) | (@as(u64, @backingInt(sz)) << 8) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
    });
}

/// End of the last stack argument.
fn stackEnd(params: []const abi.ArgLocation) u32 {
    var end: u32 = 0;
    for (params) |loc| if (loc == .stack) {
        end = @max(end, loc.stack.offset + loc.stack.size);
    };
    return end;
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
            if (ty_data == .f16 or ty_data == .bf16) {
                const bits: u16 = if (ty_data == .f16)
                    math_helpers.f64BitsToF16(@bitCast(f))
                else
                    math_helpers.f64BitsToBf16(@bitCast(f));
                _ = try mfunc.appendInst(blk_id, .{ .op = .const_int }, &.{
                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                    .{ .kind = .{ .imm_i64 = bits }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                });
                return dst;
            }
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
            if (ty_data == .f16 or ty_data == .bf16) {
                _ = try mfunc.appendInst(blk_id, .{ .op = .const_int }, &.{
                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                    .{ .kind = .{ .imm_i64 = @intCast(fb.bits & 0xffff) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                });
                return dst;
            }
            _ = try mfunc.appendInst(blk_id, .{ .op = .const_fp }, &.{
                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = class } },
                .{ .kind = .{ .imm_u64 = fb.bits }, .role = .use, .constraint = .{ .any_in_class = class } },
            });
        },
    }
    return dst;
}

// --- M05P/P3.2: immediate operands and addressing-mode folding ---

const intConstOf = addr_fold.intConstOf;
const signedAt = addr_fold.signedAt;

const ArithImm = struct { imm12: u32, shift12: bool };

/// Encodable add/sub immediate: `0..4095`, or a multiple of 4096 up to `4095 << 12`.
fn arithImm(v: u64) ?ArithImm {
    if (v <= 0xfff) return .{ .imm12 = @intCast(v), .shift12 = false };
    if (v & 0xfff == 0 and (v >> 12) <= 0xfff) return .{ .imm12 = @intCast(v >> 12), .shift12 = true };
    return null;
}

/// Signed immediate `sv` as `op #imm` (`negate` false) or the opposite op `#-sv` (`negate` true).
fn signedArithImm(sv: i64) ?struct { imm: ArithImm, negate: bool } {
    if (sv >= 0) return .{ .imm = arithImm(@intCast(sv)) orelse return null, .negate = false };
    if (sv == std.math.minInt(i64)) return null;
    return .{ .imm = arithImm(@intCast(-sv)) orelse return null, .negate = true };
}

/// Folded address of a load/store: `[base, idx{, lsl #log2(access)}]` or `[base, #off]`.
const AddrMode = union(enum) {
    reg: struct { base: ids.ValueId, idx: ids.ValueId, scaled: bool },
    uoff: struct { base: ids.ValueId, off: u32 },
};

/// Access size of a load/store of `ty` that has a register-offset/unsigned-offset form.
fn accessSize(pool: *const types.TypePool, ty: ids.TypeId) ?u32 {
    const td = pool.get(ty) orelse return null;
    return switch (td) {
        .bool, .i8 => 1,
        .i16, .f16, .bf16 => 2,
        .i32, .f32 => 4,
        .i64, .isize, .ptr, .fnptr, .f64 => 8,
        .vec => if (regClassForType(pool, ty) == .vec128) 16 else null,
        else => null,
    };
}

fn uoffMode(base: ids.ValueId, off: i128, access: u32) ?AddrMode {
    if (off < 0 or off > std.math.maxInt(u32)) return null;
    const o: u32 = @intCast(off);
    if (o % access != 0 or o / access > 0xfff) return null;
    return .{ .uoff = .{ .base = base, .off = o } };
}

/// Addressing mode that absorbs the `ptrindex`/`ptradd`/`fieldaddr` defining `ptr` for an access
/// of `access` bytes, or null when the address must be computed into a register.
fn addrModeFor(target: target_mod.Target, mod: *const module_mod.Module, func: *const module_mod.Function, ptr: ids.ValueId, access: u32) ?AddrMode {
    var buf: [2]module_mod.Operand = undefined;
    const d = addr_fold.addrDef(func, ptr, &buf) orelse return null;
    const inst = func.insts.items[d.inst.toIndex().?];
    const base = d.ops[0].value;
    switch (d.op) {
        .ptrindex, .ptradd => {
            if (d.ops.len != 2) return null;
            const stride: u64 = if (d.op == .ptradd) 1 else (layout_mod.layoutOf(target, &mod.types, inst.ty) catch return null).size;
            if (intConstOf(func, d.ops[1])) |k| {
                const off = std.math.mul(i128, k, @intCast(stride)) catch return null;
                return uoffMode(base, off, access);
            }
            if (d.ops[1] != .value) return null;
            if (stride == access) return .{ .reg = .{ .base = base, .idx = d.ops[1].value, .scaled = access != 1 } };
            if (stride == 1) return .{ .reg = .{ .base = base, .idx = d.ops[1].value, .scaled = false } };
            return null;
        },
        .fieldaddr => {
            if (d.ops.len != 1) return null;
            const extra = func.instExtra(d.inst) orelse return null;
            if (extra != .field_index) return null;
            const off = layout_mod.fieldOffset(target, &mod.types, inst.ty, extra.field_index) catch return null;
            return uoffMode(base, off, access);
        },
        else => return null,
    }
}

/// `addr_fold.computeFolds` policy: the access has a register/immediate-offset form.
const AddrFolder = struct {
    target: target_mod.Target,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,

    pub fn foldable(self: AddrFolder, ptr: ids.ValueId, access_ty: ids.TypeId) bool {
        const a = accessSize(&self.mod.types, access_ty) orelse return false;
        return addrModeFor(self.target, self.mod, self.func, ptr, a) != null;
    }
};

/// Trailing load/store operands for `mode` (see `emit.emitLdSt`).
fn addrOperands(mode: AddrMode, val_to_vreg: []const mir.VReg, base_out: *mir.VReg, buf: *[2]mir.MOperand) []const mir.MOperand {
    switch (mode) {
        .reg => |r| {
            base_out.* = val_to_vreg[r.base.toIndex().?];
            buf[0] = .{ .kind = .{ .reg = .{ .vreg = val_to_vreg[r.idx.toIndex().?] } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
            buf[1] = .{ .kind = .{ .imm_u64 = @intFromBool(r.scaled) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } };
            return buf[0..2];
        },
        .uoff => |u| {
            base_out.* = val_to_vreg[u.base.toIndex().?];
            if (u.off == 0) return buf[0..0];
            buf[0] = .{ .kind = .{ .imm_u64 = u.off }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } };
            return buf[0..1];
        },
    }
}

fn immOp(v: u64) mir.MOperand {
    return .{ .kind = .{ .imm_u64 = v }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } };
}

fn vregDef(v: mir.VReg, rc: mir.RegClass) mir.MOperand {
    return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .def, .constraint = .{ .any_in_class = rc } };
}

fn vregUse(v: mir.VReg, rc: mir.RegClass) mir.MOperand {
    return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .use, .constraint = .{ .any_in_class = rc } };
}

/// `dst = src + v` (64-bit) with an immediate when encodable, else through a register.
fn emitAddConst64(mfunc: *mir.MFunction, blk: mir.MBlockId, dst: mir.VReg, src: mir.VReg, v: i128, pool: *const types.TypePool) !void {
    if (v >= std.math.minInt(i64) and v <= std.math.maxInt(i64)) {
        if (signedArithImm(@intCast(v))) |si| {
            const aop: AArch64Op = if (si.negate) .sub_imm64 else .add_imm64;
            _ = try mfunc.appendInst(blk, targetInst(aop, false), &.{ vregDef(dst, .gpr64), vregUse(src, .gpr64), immOp(si.imm.imm12), immOp(@intFromBool(si.imm.shift12)) });
            return;
        }
    }
    const k = try materializeLiteral(mfunc, blk, .{ .int = v }, types.TypePool.isize_id, pool);
    _ = try mfunc.appendInst(blk, targetInst(.add64, false), &.{ vregDef(dst, .gpr64), vregUse(src, .gpr64), vregUse(k, .gpr64) });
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

fn emitAArch64FpConvert(
    mfunc: *mir.MFunction,
    blk_id: mir.MBlockId,
    dst: mir.VReg,
    dst_data: types.TypeData,
    src: mir.VReg,
    src_data: types.TypeData,
) !void {
    if (std.meta.activeTag(src_data) == std.meta.activeTag(dst_data)) {
        const rc = mfunc.vregs.items[dst.toIndex().?];
        _ = try mfunc.appendInst(blk_id, .{ .op = .copy }, &.{
            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = rc } },
            .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = rc } },
        });
        return;
    }

    const appendConv = struct {
        fn go(mf: *mir.MFunction, blk: mir.MBlockId, aop: AArch64Op, d: mir.VReg, d_rc: mir.RegClass, s: mir.VReg, s_rc: mir.RegClass, clobbers: bool) !void {
            var mi = targetInst(aop, false);
            mi.clobbers_flags = clobbers;
            _ = try mf.appendInst(blk, mi, &.{
                .{ .kind = .{ .reg = .{ .vreg = d } }, .role = .def, .constraint = .{ .any_in_class = d_rc } },
                .{ .kind = .{ .reg = .{ .vreg = s } }, .role = .use, .constraint = .{ .any_in_class = s_rc } },
            });
        }
    }.go;

    switch (src_data) {
        .f16 => switch (dst_data) {
            .f32 => try appendConv(mfunc, blk_id, .fcvt_h2s_gpr, dst, .fp32, src, .gpr32, true),
            .f64 => try appendConv(mfunc, blk_id, .fcvt_h2d_gpr, dst, .fp64, src, .gpr32, true),
            .bf16 => {
                const tmp32 = try mfunc.newVReg(.fp32);
                try appendConv(mfunc, blk_id, .fcvt_h2s_gpr, tmp32, .fp32, src, .gpr32, true);
                try appendConv(mfunc, blk_id, .f32_to_bf16_gpr, dst, .gpr32, tmp32, .fp32, true);
            },
            else => return error.UnsupportedInstruction,
        },
        .bf16 => switch (dst_data) {
            .f32 => try appendConv(mfunc, blk_id, .bf16_to_f32_gpr, dst, .fp32, src, .gpr32, true),
            .f64 => {
                const tmp32 = try mfunc.newVReg(.fp32);
                try appendConv(mfunc, blk_id, .bf16_to_f32_gpr, tmp32, .fp32, src, .gpr32, true);
                try appendConv(mfunc, blk_id, .fcvt_s2d, dst, .fp64, tmp32, .fp32, false);
            },
            .f16 => {
                const tmp32 = try mfunc.newVReg(.fp32);
                try appendConv(mfunc, blk_id, .bf16_to_f32_gpr, tmp32, .fp32, src, .gpr32, true);
                try appendConv(mfunc, blk_id, .fcvt_s2h_gpr, dst, .gpr32, tmp32, .fp32, true);
            },
            else => return error.UnsupportedInstruction,
        },
        .f32 => switch (dst_data) {
            .f16 => try appendConv(mfunc, blk_id, .fcvt_s2h_gpr, dst, .gpr32, src, .fp32, true),
            .bf16 => try appendConv(mfunc, blk_id, .f32_to_bf16_gpr, dst, .gpr32, src, .fp32, true),
            .f64 => try appendConv(mfunc, blk_id, .fcvt_s2d, dst, .fp64, src, .fp32, false),
            else => return error.UnsupportedInstruction,
        },
        .f64 => switch (dst_data) {
            .f16 => try appendConv(mfunc, blk_id, .fcvt_d2h_gpr, dst, .gpr32, src, .fp64, true),
            .bf16 => try appendConv(mfunc, blk_id, .f64_to_bf16_gpr, dst, .gpr32, src, .fp64, true),
            .f32 => try appendConv(mfunc, blk_id, .fcvt_d2s, dst, .fp32, src, .fp64, false),
            else => return error.UnsupportedInstruction,
        },
        else => return error.UnsupportedInstruction,
    }
}

fn appendEdgeArgVRegs(
    allocator: std.mem.Allocator,
    mfunc: *mir.MFunction,
    cur_mblk: mir.MBlockId,
    eo: module_mod.Operand,
    p_ty: ids.TypeId,
    val_to_vreg: []const mir.VReg,
    i128_pairs: []const ?I128Pair,
    pool: *const types.TypePool,
    out: *std.ArrayList(mir.VReg),
) !void {
    if (pool.get(p_ty).? == .i128) {
        const p = try materializeI128Operand(mfunc, cur_mblk, eo, i128_pairs);
        try out.append(allocator, p.lo);
        try out.append(allocator, p.hi);
    } else {
        try out.append(allocator, try materializeOperand(mfunc, cur_mblk, eo, p_ty, val_to_vreg, pool));
    }
}

/// The AArch64 side of `switch_lower.lower`. The scrutinee is zero-extended to 32 bits, or has 64.
const SwitchCtx = struct {
    allocator: std.mem.Allocator,
    mfunc: *mir.MFunction,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    block_map: []const mir.MBlockId,
    val_to_vreg: []const mir.VReg,
    i128_pairs: []const ?I128Pair,
    cases: []const module_mod.SwitchCase,
    default: module_mod.Edge,
    scr: mir.VReg,
    is64: bool,

    fn edgeOf(s: *SwitchCtx, e: u32) module_mod.Edge {
        return if (e == switch_lower.default_edge) s.default else s.cases[e].edge;
    }
    pub fn target(s: *SwitchCtx, e: u32) mir.MBlockId {
        return s.block_map[s.edgeOf(e).target.toIndex().?];
    }
    pub fn args(s: *SwitchCtx, b: mir.MBlockId, e: u32, out: *std.ArrayList(mir.VReg)) SelectError!void {
        out.clearRetainingCapacity();
        const edge = s.edgeOf(e);
        const params = s.func.blocks.items[edge.target.toIndex().?].params.items;
        for (edge.args.slice(module_mod.Operand, s.func.edge_arg_pool.items), params) |a, p| {
            try appendEdgeArgVRegs(s.allocator, s.mfunc, b, a, s.func.values.items[p.toIndex().?].ty, s.val_to_vreg, s.i128_pairs, &s.mod.types, out);
        }
    }
    pub fn hasLiteralArgs(s: *SwitchCtx, e: u32) bool {
        for (s.edgeOf(e).args.slice(module_mod.Operand, s.func.edge_arg_pool.items)) |a| if (a == .literal) return true;
        return false;
    }
    fn compare(s: *SwitchCtx, b: mir.MBlockId, a: mir.VReg, cond: encoder.Cond, is64: bool, v: u64) SelectError!mir.VReg {
        const d = try s.mfunc.newVReg(.gpr32);
        const rc: mir.RegClass = if (is64) .gpr64 else .gpr32;
        const sv: i64 = if (is64) @bitCast(v) else @as(i32, @bitCast(@as(u32, @truncate(v))));
        if (signedArithImm(sv)) |si| {
            var mi = targetInst(if (is64) .cmp_set_imm64 else .cmp_set_imm32, false);
            mi.clobbers_flags = true;
            _ = try s.mfunc.appendInst(b, mi, &.{
                vregDef(d, .gpr32),                         vregUse(a, rc),
                immOp(si.imm.imm12),                        immOp(@intFromBool(si.imm.shift12)),
                immOp(@intFromBool(si.negate and sv != 0)), immOp(@backingInt(cond)),
            });
        } else {
            const t = try s.mfunc.newVReg(rc);
            _ = try s.mfunc.appendInst(b, .{ .op = .const_int }, &.{ vregDef(t, rc), .{ .kind = .{ .imm_i64 = @bitCast(v) }, .role = .use, .constraint = .{ .any_in_class = rc } } });
            var mi = targetInst(if (is64) .cmp_set64 else .cmp_set32, false);
            mi.clobbers_flags = true;
            _ = try s.mfunc.appendInst(b, mi, &.{ vregDef(d, .gpr32), vregUse(a, rc), vregUse(t, rc), immOp(@backingInt(cond)) });
        }
        return d;
    }
    pub fn test_(s: *SwitchCtx, b: mir.MBlockId, below: bool, v: u64) SelectError!mir.VReg {
        return s.compare(b, s.scr, if (below) .cc else .eq, s.is64, v);
    }
    pub fn index(s: *SwitchCtx, b: mir.MBlockId, min: u64) SelectError!?mir.VReg {
        if (s.is64 and min == 0) return s.scr;
        const d = try s.mfunc.newVReg(.gpr64);
        if (min == 0) {
            _ = try s.mfunc.appendInst(b, targetInst(.uxtw64, false), &.{ vregDef(d, .gpr64), vregUse(s.scr, .gpr32) });
            return d;
        }
        const sv: i64 = if (s.is64) @bitCast(min) else @as(i32, @bitCast(@as(u32, @truncate(min))));
        const si = signedArithImm(sv) orelse return null;
        // The 32-bit forms clear the upper half.
        const aop: AArch64Op = if (si.negate) (if (s.is64) .add_imm64 else .add_imm32) else if (s.is64) .sub_imm64 else .sub_imm32;
        _ = try s.mfunc.appendInst(b, targetInst(aop, false), &.{
            vregDef(d, .gpr64), vregUse(s.scr, if (s.is64) .gpr64 else .gpr32), immOp(si.imm.imm12), immOp(@intFromBool(si.imm.shift12)),
        });
        return d;
    }
    pub fn above(s: *SwitchCtx, b: mir.MBlockId, idx: mir.VReg, max: u64) SelectError!mir.VReg {
        return s.compare(b, idx, .hi, true, max);
    }
    pub fn tableTarget(s: *SwitchCtx, b: mir.MBlockId, idx: mir.VReg) SelectError!mir.VReg {
        const d = try s.mfunc.newVReg(.gpr64);
        const t = try s.mfunc.newVReg(.gpr64);
        _ = try s.mfunc.appendInst(b, targetInst(.switch_target, false), &.{
            vregDef(d, .gpr64), vregUse(idx, .gpr64), .{ .kind = .{ .reg = .{ .vreg = t } }, .role = .early_clobber_def, .constraint = .{ .any_in_class = .gpr64 } },
        });
        return d;
    }
};

pub fn selectFunction(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    features: features_mod.AArch64Features,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
) SelectError!mir.MFunction {
    return selectFunctionWith(allocator, target, features, mod, func, .{});
}

pub const Options = struct {
    /// Code for an ELF shared library.
    shared: bool = false,
    /// P6.V2: fewest cases of a jump table. An indirect jump that follows its data is predicted worse
    /// than the few compares of a small switch.
    min_table_cases: u32 = switch_lower.table_min_cases,
    /// P6.V2: a function without calls that canonicalizes NaNs in nested loops lets the hardware do it
    /// (FPCR.DN) and restores FPCR before it returns. The switch costs about 17 ns on an M4.
    default_nan: bool = false,
};

/// Whether one of the values marked in `plan` is made in a loop inside another loop, or in any loop of a
/// function known to make many trips. Loops of the control
/// flow, not of the layout: the way back from a vector loop to a join in front of it is no loop.
fn inHotLoop(allocator: std.mem.Allocator, func: *const module_mod.Function, plan: []const bool) error{OutOfMemory}!bool {
    var cfg = try cfg_mod.CfgAnalysis.compute(allocator, func);
    defer cfg.deinit(allocator);
    if (!cfg.has_cycle or cfg.is_irreducible) return false;
    var li = try loops_mod.LoopInfo.compute(allocator, func, &cfg);
    defer li.deinit(allocator);
    if (li.skipped_irreducible) return false;
    const depth = try allocator.alloc(u8, func.blocks.items.len);
    defer allocator.free(depth);
    @memset(depth, 0);
    for (li.loops) |lp| {
        // The switch must not run again.
        if (lp.header == func.block_order.items[0]) return false;
        for (lp.body_blocks) |b| depth[b.toIndex().?] +|= 1;
    }
    // Around another loop it runs too seldom to pay.
    for (li.loops) |lp| {
        const inner = for (lp.body_blocks) |b| {
            if (depth[b.toIndex().?] > depth[lp.header.toIndex().?]) break false;
        } else true;
        if (!inner) for (lp.body_blocks) |b| {
            if (depth[b.toIndex().?] == depth[lp.header.toIndex().?]) depth[b.toIndex().?] = 0;
        };
    }
    for (plan, func.values.items[0..plan.len]) |needed, v| {
        if (!needed) continue;
        const b = switch (v.def) {
            .block_param => |bp| bp.block,
            .inst_result => |ir| func.insts.items[ir.inst.toIndex().?].block,
            .func_param => continue,
        };
        if (depth[b.toIndex().?] > @as(u8, if (func.default_nan) 0 else 1)) return true;
    }
    return false;
}

/// Whether other code runs before `func` returns.
fn leavesFunction(mod: *const module_mod.Module, func: *const module_mod.Function) bool {
    for (func.block_order.items) |bid| for (func.blocks.items[bid.toIndex().?].insts.items) |iid| {
        const inst = func.insts.items[iid.toIndex().?];
        if (!inst.alive) continue;
        switch (opcodes.fromId(inst.opcode) orelse return true) {
            .call, .call_indirect, .memcpy, .memmove, .memset => return true,
            .addr => if (mod.tlsGlobal(func.instExtra(iid).?.symbol) != null) return true,
            else => {},
        }
    };
    return false;
}

pub fn selectFunctionWith(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    features: features_mod.AArch64Features,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    opts: Options,
) SelectError!mir.MFunction {
    if (!mod.isVerified()) return error.ModuleNotVerified;
    if (target.arch != .aarch64) return error.UnsupportedTarget;
    if (func.is_declaration) return error.FunctionIsDeclaration;

    // Before anything of the MIR exists: its tables are the largest of the selector (peak heap).
    var div_facts = try div_facts_mod.compute(allocator, mod, func, target);
    defer div_facts.deinit(allocator);
    var mfunc = mir.MFunction.init(allocator, func.name);
    mfunc.has_locs = mod.locs.items.len > 0;
    mfunc.cur_loc = func.loc;
    mfunc.func_loc = func.loc;
    errdefer mfunc.deinit();
    var roots: roots_mod.Roots = .{};
    defer roots.deinit(allocator);
    // P6.S1: growing the largest list by copies held it twice.
    try mfunc.operand_pool.ensureTotalCapacity(allocator, func.insts.items.len * 6);

    // P6.R5: widening pairwise sums, dot products and FP conversions in halves.
    var pairs = try pair_fold.compute(allocator, func, &mod.types, .{ .aarch64 = .{ .dotprod = features.dotprod } });
    defer pairs.deinit(allocator);

    var clear_upper: addr_fold.ClearUpper = .{};
    defer clear_upper.deinit(allocator);

    // Map all HIR values to typed MIR virtual registers (or GPR pairs for i128).
    const val_to_vreg = try allocator.alloc(mir.VReg, func.values.items.len);
    defer allocator.free(val_to_vreg);
    @memset(val_to_vreg, mir.VReg.invalid);

    const i128_pairs = try allocator.alloc(?I128Pair, func.values.items.len);
    defer allocator.free(i128_pairs);
    @memset(i128_pairs, null);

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
            if (mod.types.get(p_ty).? == .i128) {
                const lo = try mfunc.addBlockParam(mblk, .gpr64);
                const hi = try mfunc.addBlockParam(mblk, .gpr64);
                i128_pairs[bp_val.toIndex().?] = .{ .lo = lo, .hi = hi };
            } else {
                const rc = regClassForType(&mod.types, p_ty) orelse return error.UnsupportedInstruction;
                const vr = try mfunc.addBlockParam(mblk, rc);
                val_to_vreg[bp_val.toIndex().?] = vr;
            }
        }
    }

    for (func.values.items, 0..) |val, v_idx| {
        if (val_to_vreg[v_idx].isValid() or i128_pairs[v_idx] != null) continue;
        if (mod.types.get(val.ty).? == .i128) {
            i128_pairs[v_idx] = .{
                .lo = try mfunc.newVReg(.gpr64),
                .hi = try mfunc.newVReg(.gpr64),
            };
        } else {
            const rc = regClassForType(&mod.types, val.ty) orelse {
                if (pairs.absorbs(val.def)) continue;
                return error.UnsupportedInstruction;
            };
            val_to_vreg[v_idx] = try mfunc.newVReg(rc);
        }
    }

    // Classify function ABI signature and materialize entry parameters.
    var param_tys: std.ArrayList(ids.TypeId) = .empty;
    defer param_tys.deinit(allocator);
    try param_tys.ensureUnusedCapacity(allocator, func.params.items.len);
    for (func.params.items) |p_val| {
        param_tys.appendAssumeCapacity(func.values.items[p_val.toIndex().?].ty);
    }

    var fn_sig = abi.classifySignature(allocator, target, &mod.types, param_tys.items, func.result_types.items, func.cc, func.param_exts.items, func.result_exts.items) catch |err| switch (err) {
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

    // HIR §5.2: NaN-producing FP results with bit-observing uses are computed into a raw vreg and
    // canonicalized into the value's vreg before the next instruction of the block.
    const canon_plan = fp_canon.planUses(allocator, mod, func, .{ .raw = true }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.UnsupportedInstruction,
    };
    const nan_plan = canon_plan.need;
    defer allocator.free(canon_plan.observed);
    defer allocator.free(nan_plan);
    // M05P/P3.5: materialize canonical-NaN constants once in the entry block when used in a loop
    // or >= 2 times.
    var hoist = fp_canon.computeHoistNeeds(mod, func, nan_plan);
    var old_fpcr: mir.VReg = .invalid;
    if (opts.default_nan and hoist.any() and !leavesFunction(mod, func) and try inHotLoop(allocator, func, nan_plan)) {
        // `fminnum`/`fmaxnum` of two NaNs is one of the operands, picked by a select: no arithmetic
        // makes it canonical, so they keep their own check.
        for (nan_plan, func.values.items[0..nan_plan.len]) |*need, v| {
            if (!need.*) continue;
            const op = if (v.def == .inst_result) opcodes.fromId(func.insts.items[v.def.inst_result.inst.toIndex().?].opcode) else null;
            need.* = op == .fminnum or op == .fmaxnum;
        }
        hoist = fp_canon.computeHoistNeeds(mod, func, nan_plan);
        old_fpcr = try mfunc.newVReg(.gpr64);
        _ = try mfunc.appendInst(entry_mblk, targetInst(.default_nan_on, true), &.{vregDef(old_fpcr, .gpr64)});
    }
    var canon_f32: mir.VReg = .invalid;
    var canon_f64: mir.VReg = .invalid;
    var canon_vf32: mir.VReg = .invalid;
    var canon_vf64: mir.VReg = .invalid;
    if (hoist.f32_scalar) {
        canon_f32 = try mfunc.newVReg(.fp32);
        _ = try mfunc.appendInst(entry_mblk, .{ .op = .const_fp }, &.{
            .{ .kind = .{ .reg = .{ .vreg = canon_f32 } }, .role = .def, .constraint = .{ .any_in_class = .fp32 } },
            .{ .kind = .{ .imm_u64 = fp_canon.canonical_f32 }, .role = .use, .constraint = .{ .any_in_class = .fp32 } },
        });
    }
    if (hoist.f64_scalar) {
        canon_f64 = try mfunc.newVReg(.fp64);
        _ = try mfunc.appendInst(entry_mblk, .{ .op = .const_fp }, &.{
            .{ .kind = .{ .reg = .{ .vreg = canon_f64 } }, .role = .def, .constraint = .{ .any_in_class = .fp64 } },
            .{ .kind = .{ .imm_u64 = fp_canon.canonical_f64 }, .role = .use, .constraint = .{ .any_in_class = .fp64 } },
        });
    }
    if (hoist.f32_vec) {
        const tmp = try mfunc.newVReg(.gpr32);
        canon_vf32 = try mfunc.newVReg(.vec128);
        _ = try mfunc.appendInst(entry_mblk, .{ .op = .const_int }, &.{
            .{ .kind = .{ .reg = .{ .vreg = tmp } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
            .{ .kind = .{ .imm_i64 = @intCast(fp_canon.canonical_f32) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        });
        _ = try mfunc.appendInst(entry_mblk, targetInst(.vdup_gpr, false), &.{
            .{ .kind = .{ .reg = .{ .vreg = canon_vf32 } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
            .{ .kind = .{ .reg = .{ .vreg = tmp } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
            .{ .kind = .{ .imm_u64 = @backingInt(encoder.VecSize.s4) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        });
    }
    if (hoist.f64_vec) {
        const tmp = try mfunc.newVReg(.gpr64);
        canon_vf64 = try mfunc.newVReg(.vec128);
        _ = try mfunc.appendInst(entry_mblk, .{ .op = .const_int }, &.{
            .{ .kind = .{ .reg = .{ .vreg = tmp } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_i64 = @intCast(fp_canon.canonical_f64) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mfunc.appendInst(entry_mblk, targetInst(.vdup_gpr, false), &.{
            .{ .kind = .{ .reg = .{ .vreg = canon_vf64 } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
            .{ .kind = .{ .reg = .{ .vreg = tmp } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_u64 = @backingInt(encoder.VecSize.d2) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        });
    }
    // M05P/P3.2: address computations absorbed into the addressing mode of every load/store using them.
    const fold_addr = try addr_fold.computeFolds(allocator, func, AddrFolder{ .target = target, .mod = mod, .func = func });
    defer allocator.free(fold_addr);
    var narrow: struct {
        vregs: []mir.VReg,
        pub fn drop(self: *@This(), t: ids.ValueId, src: ids.ValueId) void {
            self.vregs[t.toIndex().?] = self.vregs[src.toIndex().?];
        }
    } = .{ .vregs = val_to_vreg };
    try addr_fold.storeTruncs(allocator, &mod.types, func, &narrow);
    const PendingCanon = struct { value: usize, raw: mir.VReg, dst: mir.VReg, op: AArch64Op, class: mir.RegClass };
    var pending_canon: ?PendingCanon = null;
    // P6.R16d: the raw results of the values canonicalized in this block, for operands that may
    // read any NaN; while one instruction is selected they stand in `val_to_vreg`.
    const RawResult = struct { value: usize, raw: mir.VReg, dst: mir.VReg };
    // The latest ones only: every instruction of the block looks at them.
    const max_raws = 16;
    var raws: std.ArrayList(RawResult) = .empty;
    defer raws.deinit(allocator);

    for (func.block_order.items) |hir_blk_id| {
        const b_idx = hir_blk_id.toIndex().?;
        const hir_blk = &func.blocks.items[b_idx];
        if (!hir_blk.alive) continue;
        const cur_mblk = block_map[b_idx];
        for (raws.items) |r| val_to_vreg[r.value] = r.dst;
        raws.clearRetainingCapacity();

        // HIR §5.2 / P3.5: raw FP block parameters with bit-observing uses are canonicalized at
        // block entry; the incoming edges carried them unchanged.
        for (hir_blk.params.items) |bp| {
            const pi = bp.toIndex().?;
            if (!nan_plan[pi]) continue;
            const raw = val_to_vreg[pi];
            const class = mfunc.vregs.items[raw.toIndex().?];
            const is64 = fp_canon.fpFormat(&mod.types, func.values.items[pi].ty).? == .f64;
            const cop: AArch64Op = switch (class) {
                .fp32, .fp64 => if (is64) .fcanon64 else .fcanon32,
                .vec128 => if (is64) .vfcanon64 else .vfcanon32,
                else => return error.UnsupportedInstruction,
            };
            const dst = try mfunc.newVReg(class);
            const cv = switch (cop) {
                .fcanon32 => canon_f32,
                .fcanon64 => canon_f64,
                .vfcanon32 => canon_vf32,
                .vfcanon64 => canon_vf64,
                else => mir.VReg.invalid,
            };
            if (cv.isValid()) {
                _ = try mfunc.appendInst(cur_mblk, targetInst(cop, false), &.{
                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = class } },
                    .{ .kind = .{ .reg = .{ .vreg = raw } }, .role = .use, .constraint = .{ .any_in_class = class } },
                    .{ .kind = .{ .reg = .{ .vreg = cv } }, .role = .use, .constraint = .{ .any_in_class = class } },
                });
            } else {
                _ = try mfunc.appendInst(cur_mblk, targetInst(cop, false), &.{
                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = class } },
                    .{ .kind = .{ .reg = .{ .vreg = raw } }, .role = .use, .constraint = .{ .any_in_class = class } },
                });
            }
            val_to_vreg[pi] = dst;
            try raws.append(allocator, .{ .value = pi, .raw = raw, .dst = dst });
        }

        for (hir_blk.insts.items) |inst_id| {
            const inst = func.insts.items[inst_id.toIndex().?];
            if (!inst.alive) continue;

            const hir_op = opcodes.fromId(inst.opcode).?;
            const results = func.instResults(inst_id) orelse &.{};
            const extra = func.instExtra(inst_id) orelse .none;
            if (pairs.skip.contains(@intCast(inst_id.toIndex().?))) continue;

            if (pending_canon) |pc| {
                const cv = switch (pc.op) {
                    .fcanon32 => canon_f32,
                    .fcanon64 => canon_f64,
                    .vfcanon32 => canon_vf32,
                    .vfcanon64 => canon_vf64,
                    else => mir.VReg.invalid,
                };
                if (cv.isValid()) {
                    _ = try mfunc.appendInst(cur_mblk, targetInst(pc.op, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = pc.dst } }, .role = .def, .constraint = .{ .any_in_class = pc.class } },
                        .{ .kind = .{ .reg = .{ .vreg = pc.raw } }, .role = .use, .constraint = .{ .any_in_class = pc.class } },
                        .{ .kind = .{ .reg = .{ .vreg = cv } }, .role = .use, .constraint = .{ .any_in_class = pc.class } },
                    });
                } else {
                    _ = try mfunc.appendInst(cur_mblk, targetInst(pc.op, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = pc.dst } }, .role = .def, .constraint = .{ .any_in_class = pc.class } },
                        .{ .kind = .{ .reg = .{ .vreg = pc.raw } }, .role = .use, .constraint = .{ .any_in_class = pc.class } },
                    });
                }
                if (raws.items.len == max_raws) val_to_vreg[raws.items[0].value] = raws.items[0].dst;
                if (raws.items.len == max_raws) _ = raws.orderedRemove(0);
                try raws.append(allocator, .{ .value = pc.value, .raw = pc.raw, .dst = pc.dst });
                pending_canon = null;
            }
            mfunc.cur_loc = func.spanOf(inst_id).loc;
            if (raws.items.len > 0) {
                for (raws.items) |r| val_to_vreg[r.value] = r.dst;
                for (raws.items) |r| {
                    if (fp_canon.mayReadRaw(func, inst_id, hir_op, @fromBackingInt(@intCast(r.value)), canon_plan.observed) catch return error.UnsupportedInstruction) val_to_vreg[r.value] = r.raw;
                }
            }
            const fold = pairs.roots.get(@intCast(inst_id.toIndex().?));
            if (fold) |m| if (m.kind == .carry) {
                const b: ?mir.VReg = if (m.b.isValid()) val_to_vreg[m.b.toIndex().?] else if (m.b_const != 0) try const64(&mfunc, cur_mblk, m.b_const) else null;
                try appendLink(&mfunc, cur_mblk, m.sub, m.once, val_to_vreg[results[0].toIndex().?], if (m.out.isValid()) val_to_vreg[m.out.toIndex().?] else null, val_to_vreg[m.a.toIndex().?], b, if (m.acc.isValid()) val_to_vreg[m.acc.toIndex().?] else null);
                continue;
            };
            if (fold) |m| if (m.kind == .mulhi) {
                const b = if (m.b.isValid()) val_to_vreg[m.b.toIndex().?] else try const64(&mfunc, cur_mblk, m.b_const);
                try op3_64(&mfunc, cur_mblk, if (m.signed) .smulh64 else .umulh64, val_to_vreg[results[0].toIndex().?], val_to_vreg[m.a.toIndex().?], b);
                continue;
            };
            if (fold) |m| if (m.kind != .fp_wide and m.kind != .fp_narrow and m.kind != .masked_shift) {
                const dst = val_to_vreg[results[0].toIndex().?];
                const va = val_to_vreg[m.a.toIndex().?];
                const sz: encoder.VecSize = switch (m.bits) {
                    8 => .b16,
                    16 => .h8,
                    else => .s4,
                };
                const flags = immOp(@as(u64, @backingInt(sz)) | (@as(u64, @intFromBool(m.signed)) << 8));
                switch (m.kind) {
                    .pair => if (m.acc.isValid()) {
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.vaddlp, false), &.{ vregDef(dst, .vec128), vregUse(va, .vec128), vregUse(val_to_vreg[m.acc.toIndex().?], .vec128), flags });
                    } else {
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.vaddlp, false), &.{ vregDef(dst, .vec128), vregUse(va, .vec128), flags });
                    },
                    .mulpair => {
                        var d = vregDef(dst, .vec128);
                        d.role = .early_clobber_def;
                        var t = vregDef(try mfunc.newVReg(.vec128), .vec128);
                        t.role = .early_clobber_def;
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.vmulpair, false), &.{ d, vregUse(va, .vec128), vregUse(val_to_vreg[m.b.toIndex().?], .vec128), t, flags });
                    },
                    .dot8 => _ = try mfunc.appendInst(cur_mblk, targetInst(.vdot, false), &.{ vregDef(dst, .vec128), vregUse(va, .vec128), vregUse(val_to_vreg[m.b.toIndex().?], .vec128), vregUse(val_to_vreg[m.acc.toIndex().?], .vec128), immOp(@intFromBool(m.signed)) }),
                    .widen, .mull, .mla => {
                        const how = immOp(flags.kind.imm_u64 | (@as(u64, @intFromBool(m.high)) << 9) | (@as(u64, @intFromBool(m.kind == .mull)) << 10) | (@as(u64, @intFromBool(m.sub)) << 11));
                        if (m.acc.isValid()) {
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.vmla, false), &.{ vregDef(dst, .vec128), vregUse(va, .vec128), vregUse(val_to_vreg[m.b.toIndex().?], .vec128), vregUse(val_to_vreg[m.acc.toIndex().?], .vec128), how });
                        } else if (m.kind == .mull) {
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.vmull, false), &.{ vregDef(dst, .vec128), vregUse(va, .vec128), vregUse(val_to_vreg[m.b.toIndex().?], .vec128), how });
                        } else _ = try mfunc.appendInst(cur_mblk, targetInst(.vwiden, false), &.{ vregDef(dst, .vec128), vregUse(va, .vec128), how });
                    },
                    .narrow => {
                        const kind: encoder.VecNarrow = switch (m.sat) {
                            .none => .trunc,
                            .signed => .signed,
                            .unsigned => .signed_to_unsigned,
                        };
                        var d = vregDef(dst, .vec128);
                        d.role = .early_clobber_def;
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.vnarrow, false), &.{ d, vregUse(va, .vec128), vregUse(val_to_vreg[m.b.toIndex().?], .vec128), immOp(@as(u64, @backingInt(sz)) | (@as(u64, @backingInt(kind)) << 8) | (@as(u64, m.shift) << 16)) });
                    },
                    .absdiff => _ = try mfunc.appendInst(cur_mblk, targetInst(.vabd, false), &.{ vregDef(dst, .vec128), vregUse(va, .vec128), vregUse(val_to_vreg[m.b.toIndex().?], .vec128), immOp(@backingInt(sz)) }),
                    .abs => _ = try mfunc.appendInst(cur_mblk, targetInst(.vabs, false), &.{ vregDef(dst, .vec128), vregUse(va, .vec128), immOp(if (m.bits == 64) @backingInt(encoder.VecSize.d2) else @backingInt(sz)) }),
                    .fp_wide, .fp_narrow, .mulhi, .masked_shift, .carry, .sad => unreachable,
                }
                continue;
            };
            if (results.len == 1 and pairs.needsCanon(fold, nan_plan, results[0])) {
                const ri = results[0].toIndex().?;
                const dst = val_to_vreg[ri];
                const class = mfunc.vregs.items[dst.toIndex().?];
                const res_ty = func.values.items[ri].ty;
                const is64 = fp_canon.fpFormat(&mod.types, res_ty).? == .f64;
                const cop: ?AArch64Op = switch (class) {
                    .fp32, .fp64 => if (is64) .fcanon64 else .fcanon32,
                    .vec128 => if (is64) .vfcanon64 else .vfcanon32,
                    else => null,
                };
                if (cop) |op| {
                    const raw = try mfunc.newVReg(class);
                    val_to_vreg[ri] = raw;
                    pending_canon = .{ .value = ri, .raw = raw, .dst = dst, .op = op, .class = class };
                }
            }

            if (fold) |m| if (m.kind != .masked_shift) {
                const dst = val_to_vreg[results[0].toIndex().?];
                if (m.kind == .fp_wide) {
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.vfcvtl, false), &.{ vregDef(dst, .vec128), vregUse(val_to_vreg[m.a.toIndex().?], .vec128), immOp(@intFromBool(m.high)) });
                } else {
                    var d = vregDef(dst, .vec128);
                    d.role = .early_clobber_def;
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.vfcvtn, false), &.{ d, vregUse(val_to_vreg[m.a.toIndex().?], .vec128), vregUse(val_to_vreg[m.b.toIndex().?], .vec128) });
                }
                continue;
            };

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
            else if (hir_op == .atomic_store and ops.len >= 2 and ops[1] == .value)
                func.values.items[ops[1].value.toIndex().?].ty
            else if (ops.len > 0 and ops[0] == .value)
                func.values.items[ops[0].value.toIndex().?].ty
            else
                inst.ty;
            const primary_ty_data = mod.types.get(primary_ty) orelse .void;
            const is_atomic_op = (opcodes.info(hir_op).family == .atomic);
            const is_vec_op = (primary_ty_data == .vec or switch (hir_op) {
                .splat,
                .extractlane,
                .insertlane,
                .shuffle,
                .vselect,
                .reduce_add,
                .reduce_mul,
                .reduce_and,
                .reduce_or,
                .reduce_xor,
                .reduce_min_s,
                .reduce_min_u,
                .reduce_max_s,
                .reduce_max_u,
                .reduce_any,
                .reduce_all,
                .reduce_fadd,
                .reduce_fmul,
                .reduce_fmin,
                .reduce_fmax,
                .vload_masked,
                .vstore_masked,
                .gather,
                .scatter,
                => true,
                else => false,
            });
            if (is_atomic_op) {
                const scope: module_mod.AtomicScope = if (extra == .atomic_attrs) extra.atomic_attrs.scope else .system;
                const decision = features_mod.legalizeAtomicOp(target, hir_op, primary_ty_data, scope);
                if (decision.action == .unsupported) return error.UnsupportedInstruction;
            } else if (is_vec_op) {
                if (!features.fp or !features.neon) return error.UnsupportedInstruction;
            } else {
                const decision = features_mod.legalizeScalarOp(target, features, hir_op, primary_ty_data);
                if (decision.action == .unsupported) return error.UnsupportedInstruction;
                switch (hir_op) {
                    // No 128-bit form: `expand` rewrites these before selection.
                    .rotl, .rotr, .sdiv, .udiv, .srem, .urem, .popcnt, .clz, .ctz, .bswap, .bitrev, .sitofp, .uitofp, .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating, .add_saturating_s, .add_saturating_u, .sub_saturating_s, .sub_saturating_u, .mul_saturating_s, .mul_saturating_u, .add_trap_s, .add_trap_u, .sub_trap_s, .sub_trap_u, .mul_trap_s, .mul_trap_u, .add_checked_s, .add_checked_u, .sub_checked_s, .sub_checked_u, .mul_checked_s, .mul_checked_u => {
                        if (primary_ty_data == .i128) return error.UnsupportedInstruction;
                        for (results) |res| if (mod.types.get(func.values.items[res.toIndex().?].ty).? == .i128) return error.UnsupportedInstruction;
                        for (ops) |o| if (o == .value and mod.types.get(func.values.items[o.value.toIndex().?].ty).? == .i128) return error.UnsupportedInstruction;
                    },
                    else => {},
                }
            }

            // Lane masks have no memory/ABI representation here (HIR bool-vector storage is not the
            // register mask layout), so they may only flow between compares and their consumers.
            {
                const mask_result = results.len == 1 and maskVecSize(&mod.types, func.values.items[results[0].toIndex().?].ty) != null;
                var mask_operand = false;
                for (ops) |o| mask_operand = mask_operand or isMaskValue(func, &mod.types, o);
                const is_cmp = switch (hir_op) {
                    .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => true,
                    .fcmp_oeq, .fcmp_one, .fcmp_olt, .fcmp_ole, .fcmp_ogt, .fcmp_oge, .fcmp_ord, .fcmp_ueq, .fcmp_une, .fcmp_ult, .fcmp_ule, .fcmp_ugt, .fcmp_uge, .fcmp_uno => true,
                    else => false,
                };
                if (mask_result and !is_cmp and hir_op != .select) return error.UnsupportedInstruction;
                if (mask_operand and !(hir_op == .select or hir_op == .vselect or hir_op == .reduce_any or hir_op == .reduce_all)) return error.UnsupportedInstruction;
            }

            switch (hir_op) {
                .const_op => {
                    const res_idx = results[0].toIndex().?;
                    const res_ty = func.values.items[res_idx].ty;
                    if (mod.types.get(res_ty).? == .i128) {
                        const dst_p = i128_pairs[res_idx].?;
                        const parts = splitU128(ops[0].literal.int);
                        _ = try mfunc.appendInst(cur_mblk, .{ .op = .const_int }, &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst_p.lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                            .{ .kind = .{ .imm_i64 = @bitCast(parts.lo) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        });
                        _ = try mfunc.appendInst(cur_mblk, .{ .op = .const_int }, &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst_p.hi } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                            .{ .kind = .{ .imm_i64 = @bitCast(parts.hi) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        });
                        continue;
                    }
                    const dst = val_to_vreg[res_idx];
                    const rc = mfunc.vregs.items[dst.toIndex().?];
                    if (ops[0].literal == .int and (rc == .gpr32 or rc == .gpr64)) {
                        var raw: u64 = @truncate(@as(u128, @bitCast(ops[0].literal.int)));
                        const bits = intBitWidth(&mod.types, res_ty, target);
                        if (bits == 8 or bits == 16) raw &= (@as(u64, 1) << @intCast(bits)) - 1;
                        _ = try mfunc.appendInst(cur_mblk, .{ .op = .const_int }, &.{ vregDef(dst, rc), .{ .kind = .{ .imm_i64 = @bitCast(raw) }, .role = .use, .constraint = .{ .any_in_class = rc } } });
                        continue;
                    }
                    const tmp = try materializeLiteral(&mfunc, cur_mblk, ops[0].literal, res_ty, &mod.types);
                    _ = try mfunc.appendInst(cur_mblk, .{ .op = .copy }, &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = tmp } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                    });
                },

                .add, .sub, .mul, .sdiv, .udiv, .bit_and, .bit_or, .bit_xor, .shl, .lshr, .ashr, .rotr => {
                    const res_idx = results[0].toIndex().?;
                    const res_ty = func.values.items[res_idx].ty;
                    if (mod.types.get(res_ty).? == .i128) {
                        const dst_p = i128_pairs[res_idx].?;
                        var a_p = try materializeI128Operand(&mfunc, cur_mblk, ops[0], i128_pairs);
                        var b_p = try materializeI128Operand(&mfunc, cur_mblk, ops[1], i128_pairs);
                        a_p.zero = wide_int.zeroHalves(func, ops[0]);
                        b_p.zero = wide_int.zeroHalves(func, ops[1]);
                        switch (hir_op) {
                            .add => try emitAdd128Expanded(&mfunc, cur_mblk, dst_p, a_p, b_p),
                            .sub => try emitSub128Expanded(&mfunc, cur_mblk, dst_p, a_p, b_p),
                            .mul => try emitMul128(&mfunc, cur_mblk, dst_p, a_p, b_p),
                            .shl, .lshr, .ashr => try emitShift128(&mfunc, cur_mblk, hir_op, dst_p, a_p, b_p, ops[1]),
                            .bit_and, .bit_or, .bit_xor => {
                                const aop: AArch64Op = switch (hir_op) {
                                    .bit_and => .and64,
                                    .bit_or => .orr64,
                                    .bit_xor => .eor64,
                                    else => unreachable,
                                };
                                for ([_]mir.VReg{ dst_p.lo, dst_p.hi }, [_]mir.VReg{ a_p.lo, a_p.hi }, [_]mir.VReg{ b_p.lo, b_p.hi }, [_]bool{ a_p.zero.lo, a_p.zero.hi }, [_]bool{ b_p.zero.lo, b_p.zero.hi }) |d, x, y, zx, zy| {
                                    if (!zx and !zy) try op3_64(&mfunc, cur_mblk, aop, d, x, y) else if (hir_op == .bit_and) try copy64(&mfunc, cur_mblk, d, if (zx) x else y) else try copy64(&mfunc, cur_mblk, d, if (zx) y else x);
                                }
                            },
                            else => return error.UnsupportedInstruction,
                        }
                        continue;
                    }
                    const dst = val_to_vreg[res_idx];
                    const rc = mfunc.vregs.items[dst.toIndex().?];
                    if (rc == .vec128) {
                        const v_td = mod.types.get(res_ty).?.vec;
                        const vec_sz = vecSizeForElemData(mod.types.get(v_td.elem).?) orelse return error.UnsupportedInstruction;
                        if (hir_op == .shl or hir_op == .lshr or hir_op == .ashr) {
                            // Only amounts known to be in range: any other would need per-lane trap
                            // checks (HIR: amount >= W traps).
                            const lane_bits: u32 = @as(u32, 8) << @intCast(@backingInt(vec_sz));
                            if (addr_fold.lanesBelow(func, ops[1], @intCast(lane_bits))) {
                                var by = val_to_vreg[ops[1].value.toIndex().?];
                                if (hir_op != .shl) {
                                    const left = try mfunc.newVReg(.vec128);
                                    _ = try mfunc.appendInst(cur_mblk, targetInst(.vneg, false), &.{ vregDef(left, .vec128), vregUse(by, .vec128), immOp(@backingInt(vec_sz)) });
                                    by = left;
                                }
                                _ = try mfunc.appendInst(cur_mblk, targetInst(.vshift_reg, false), &.{ vregDef(dst, .vec128), vregUse(val_to_vreg[ops[0].value.toIndex().?], .vec128), vregUse(by, .vec128), immOp(@as(u64, @backingInt(vec_sz)) | (@as(u64, @intFromBool(hir_op == .ashr)) << 8)) });
                                continue;
                            }
                            const cv = addr_fold.splatIntConstOf(func, ops[1]) orelse return error.UnsupportedInstruction;
                            const amt: u128 = @as(u128, @bitCast(cv)) & ((@as(u128, 1) << @intCast(lane_bits)) - 1);
                            if (amt >= lane_bits) return error.UnsupportedInstruction;
                            const kind: ShiftImmKind = if (amt == 0) .lsl else switch (hir_op) {
                                .shl => .lsl,
                                .lshr => .lsr,
                                else => .asr,
                            };
                            const packed_imm: u64 = @as(u64, @backingInt(kind)) | (@as(u64, @backingInt(vec_sz)) << 8) | (@as(u64, @intCast(amt)) << 16);
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.vshift_imm, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
                                .{ .kind = .{ .reg = .{ .vreg = val_to_vreg[ops[0].value.toIndex().?] } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                                .{ .kind = .{ .imm_u64 = packed_imm }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                            continue;
                        }
                        if (hir_op == .mul) mul_const: {
                            // x * 2^k is a shift; without a 64-bit NEON multiply x * (2^k +- 1) is too.
                            const lane_bits: u32 = @as(u32, 8) << @intCast(@backingInt(vec_sz));
                            const ci: usize = if (addr_fold.splatIntConstOf(func, ops[1]) != null) 1 else 0;
                            const cv = addr_fold.splatIntConstOf(func, ops[ci]) orelse break :mul_const;
                            const shape = addr_fold.shiftAddConst(cv, lane_bits) orelse break :mul_const;
                            if ((shape.adjust != 0 and vec_sz != .d2) or ops[1 - ci] != .value) break :mul_const;
                            const x = val_to_vreg[ops[1 - ci].value.toIndex().?];
                            const shifted = if (shape.adjust == 0) dst else try mfunc.newVReg(.vec128);
                            const packed_imm: u64 = @as(u64, @backingInt(ShiftImmKind.lsl)) | (@as(u64, @backingInt(vec_sz)) << 8) | (@as(u64, shape.amount) << 16);
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.vshift_imm, false), &.{ vregDef(shifted, .vec128), vregUse(x, .vec128), immOp(packed_imm) });
                            if (shape.adjust != 0) _ = try mfunc.appendInst(cur_mblk, targetInst(if (shape.adjust > 0) .vadd else .vsub, false), &.{ vregDef(dst, .vec128), vregUse(shifted, .vec128), vregUse(x, .vec128), immOp(@backingInt(vec_sz)) });
                            continue;
                        }
                        const lhs = val_to_vreg[ops[0].value.toIndex().?];
                        const rhs = val_to_vreg[ops[1].value.toIndex().?];
                        const aop: AArch64Op = switch (hir_op) {
                            .add => .vadd,
                            .sub => .vsub,
                            .mul => .vmul,
                            .bit_and => .vand,
                            .bit_or => .vorr,
                            .bit_xor => .veor,
                            else => return error.UnsupportedInstruction,
                        };
                        _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
                            .{ .kind = .{ .reg = .{ .vreg = lhs } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                            .{ .kind = .{ .reg = .{ .vreg = rhs } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                            .{ .kind = .{ .imm_u64 = @backingInt(vec_sz) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                        continue;
                    }
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const is64 = is64BitClass(rc);
                    // P3.2: `x ± c` with an encodable constant becomes `add/sub rd, rn, #imm`.
                    // An 8- or 16-bit result is cut to its width behind it.
                    if ((hir_op == .add or hir_op == .sub) and bits >= 8 and bits <= 64) imm_blk: {
                        var x_op = ops[0];
                        var c = intConstOf(func, ops[1]);
                        if (c == null and hir_op == .add) {
                            c = intConstOf(func, ops[0]);
                            x_op = ops[1];
                        }
                        const cv = c orelse break :imm_blk;
                        if (x_op != .value) break :imm_blk;
                        const si = signedArithImm(signedAt(cv, bits)) orelse break :imm_blk;
                        const is_add = (hir_op == .add) != si.negate;
                        const aop: AArch64Op = if (is_add) (if (is64) .add_imm64 else .add_imm32) else (if (is64) .sub_imm64 else .sub_imm32);
                        const small = bits < 32;
                        const out = if (small) try mfunc.newVReg(rc) else dst;
                        _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                            vregDef(out, rc), vregUse(val_to_vreg[x_op.value.toIndex().?], rc), immOp(si.imm.imm12), immOp(@intFromBool(si.imm.shift12)),
                        });
                        if (small) _ = try mfunc.appendInst(cur_mblk, targetInst(if (bits == 8) .uxtb32 else .uxth32, false), &.{ vregDef(dst, rc), vregUse(out, rc) });
                        continue;
                    }
                    // M05P/A64Q: logical bitmask immediate folding (`and`/`orr`/`eor rd, rn, #bitmask`).
                    if (hir_op == .bit_and or hir_op == .bit_or or hir_op == .bit_xor) imm_blk: {
                        var c = intConstOf(func, ops[1]);
                        var x_op = ops[0];
                        if (c == null) {
                            c = intConstOf(func, ops[0]);
                            x_op = ops[1];
                        }
                        const cv = c orelse break :imm_blk;
                        if (x_op != .value) break :imm_blk;
                        const mask_u128: u128 = if (bits >= 64) std.math.maxInt(u64) else (@as(u128, 1) << @intCast(bits)) - 1;
                        const raw_val: u64 = @intCast(@as(u128, @bitCast(cv)) & mask_u128);
                        if (encoder.encodeLogicalImm(if (is64) .x64 else .w32, raw_val) == null) break :imm_blk;
                        // `(x >> c) & (2^k - 1)` reads one bit field.
                        if (hir_op == .bit_and and raw_val & (raw_val +% 1) == 0) if (shiftRightConst(func, x_op.value, bits)) |sh| {
                            const width = @min(@popCount(raw_val), bits - sh.amt);
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.shift_imm, false), &.{
                                vregDef(dst, rc),                      vregUse(val_to_vreg[sh.x.toIndex().?], rc),
                                immOp(@backingInt(ShiftImmKind.ubfx)), immOp(sh.amt | @as(u64, width) << 8),
                                immOp(@intFromBool(is64)),
                            });
                            continue;
                        };
                        const aop: AArch64Op = switch (hir_op) {
                            .bit_and => if (is64) .and_imm64 else .and_imm32,
                            .bit_or => if (is64) .orr_imm64 else .orr_imm32,
                            .bit_xor => if (is64) .eor_imm64 else .eor_imm32,
                            else => unreachable,
                        };
                        _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                            vregDef(dst, rc), vregUse(val_to_vreg[x_op.value.toIndex().?], rc), immOp(raw_val),
                        });
                        continue;
                    }
                    // M05P/A64Q2: constant `mul` strength reduction (`2^k` -> `lsl`, `2^k + 1` -> `add x, x, x, lsl #k`).
                    if (hir_op == .mul and (bits == 32 or bits == 64)) mul_blk: {
                        var c = intConstOf(func, ops[1]);
                        var x_op = ops[0];
                        if (c == null) {
                            c = intConstOf(func, ops[0]);
                            x_op = ops[1];
                        }
                        const cv = c orelse break :mul_blk;
                        if (x_op != .value) break :mul_blk;
                        const mask_u128: u128 = if (bits >= 64) std.math.maxInt(u64) else (@as(u128, 1) << @intCast(bits)) - 1;
                        const uval: u64 = @intCast(@as(u128, @bitCast(cv)) & mask_u128);
                        const x_v = val_to_vreg[x_op.value.toIndex().?];
                        if (uval >= 2 and (uval & (uval - 1)) == 0) {
                            const k: u6 = @intCast(@ctz(uval));
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.shift_imm, false), &.{
                                vregDef(dst, rc),                     vregUse(x_v, rc),
                                immOp(@backingInt(ShiftImmKind.lsl)), immOp(k),
                                immOp(@intFromBool(is64)),
                            });
                            continue;
                        }
                        if (uval >= 3 and ((uval - 1) & (uval - 2)) == 0) {
                            const k: u6 = @intCast(@ctz(uval - 1));
                            if (k < bits) {
                                const aop: AArch64Op = if (is64) .alu_shift64 else .alu_shift32;
                                _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                                    vregDef(dst, rc),                             vregUse(x_v, rc),
                                    vregUse(x_v, rc),                             immOp(@backingInt(AluShiftOp.add)),
                                    immOp(@backingInt(encoder.AluShiftKind.lsl)), immOp(k),
                                });
                                continue;
                            }
                        }
                    }
                    // A constant amount below the width cannot trap (HIR: amounts are unsigned, a
                    // shift by >= width traps): `LSL/LSR/ASR #n`, no range check. Out-of-range
                    // constants keep the checked register form below, which traps.
                    if (hir_op == .rotr) if (intConstOf(func, ops[1])) |cv| {
                        const lhs = try materializeOperand(&mfunc, cur_mblk, ops[0], res_ty, val_to_vreg, &mod.types);
                        try emitRotateRightConst(&mfunc, cur_mblk, dst, lhs, bits, cv);
                        continue;
                    };
                    if (hir_op == .shl or hir_op == .lshr or hir_op == .ashr) imm_blk: {
                        const cv = intConstOf(func, ops[1]) orelse break :imm_blk;
                        const amt: u128 = @as(u128, @bitCast(cv)) & ((@as(u128, 1) << @intCast(bits)) - 1);
                        if (amt >= bits) break :imm_blk;
                        const src_v = try materializeOperand(&mfunc, cur_mblk, ops[0], res_ty, val_to_vreg, &mod.types);
                        const lhs = if (hir_op == .ashr) try emitSignExtendForOp(&mfunc, cur_mblk, src_v, bits, rc) else src_v;
                        const kind: ShiftImmKind = switch (hir_op) {
                            .shl => .lsl,
                            .lshr => .lsr,
                            else => .asr,
                        };
                        const out_v = if (bits == 8 or bits == 16) try mfunc.newVReg(.gpr32) else dst;
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.shift_imm, false), &.{
                            vregDef(out_v, rc), vregUse(lhs, rc), immOp(@backingInt(kind)), immOp(@intCast(amt)), immOp(@intFromBool(is64)),
                        });
                        if (bits == 8 or bits == 16) {
                            const mask_op: AArch64Op = if (bits == 8) .uxtb32 else .uxth32;
                            _ = try mfunc.appendInst(cur_mblk, targetInst(mask_op, false), &.{ vregDef(dst, .gpr32), vregUse(out_v, .gpr32) });
                        }
                        continue;
                    }
                    const raw_lhs = try materializeOperand(&mfunc, cur_mblk, ops[0], res_ty, val_to_vreg, &mod.types);
                    const in_range = fold != null and fold.?.kind == .masked_shift;
                    const raw_rhs = if (in_range) val_to_vreg[fold.?.a.toIndex().?] else try materializeOperand(&mfunc, cur_mblk, ops[1], res_ty, val_to_vreg, &mod.types);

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
                                .{ .kind = .{ .imm_u64 = divImm(bits, div_facts.get(inst_id).fact) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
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
                            // The last operand is the width to check the amount against; 0: no check.
                            _ = try mfunc.appendInst(cur_mblk, targetInst(aop, !in_range), &.{
                                .{ .kind = .{ .reg = .{ .vreg = out_v } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                                .{ .kind = .{ .reg = .{ .vreg = lhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                                .{ .kind = .{ .reg = .{ .vreg = raw_rhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                                .{ .kind = .{ .imm_u64 = if (in_range) 0 else bits }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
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
                    if (rc == .vec128) return error.UnsupportedInstruction; // no vector lowering
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const is64 = is64BitClass(rc);
                    const lhs = try materializeOperand(&mfunc, cur_mblk, ops[0], res_ty, val_to_vreg, &mod.types);
                    if (intConstOf(func, ops[1])) |cv| {
                        try emitRotateRightConst(&mfunc, cur_mblk, dst, lhs, bits, -%cv);
                        continue;
                    }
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
                    if (rc == .vec128) return error.UnsupportedInstruction; // no vector lowering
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
                        .{ .kind = .{ .reg = .{ .vreg = try mfunc.newVReg(.gpr64) } }, .role = .early_clobber_def, .constraint = .{ .any_in_class = .gpr64 } },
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
                    if (rc == .vec128) {
                        const kind: VecSat = switch (hir_op) {
                            .add_saturating_s => .sqadd,
                            .add_saturating_u => .uqadd,
                            .sub_saturating_s => .sqsub,
                            .sub_saturating_u => .uqsub,
                            else => return error.UnsupportedInstruction, // no vector lowering
                        };
                        const vec_sz = vecSizeForElemData(mod.types.get(mod.types.get(res_ty).?.vec.elem).?) orelse return error.UnsupportedInstruction;
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.vqaddsub, false), &.{
                            vregDef(dst, .vec128),
                            vregUse(try materializeOperand(&mfunc, cur_mblk, ops[0], res_ty, val_to_vreg, &mod.types), .vec128),
                            vregUse(try materializeOperand(&mfunc, cur_mblk, ops[1], res_ty, val_to_vreg, &mod.types), .vec128),
                            immOp(@backingInt(vec_sz)),
                            immOp(@backingInt(kind)),
                        });
                        continue;
                    }
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const is64 = is64BitClass(rc);
                    const is_trap = (hir_op == .add_trap_s or hir_op == .add_trap_u or hir_op == .sub_trap_s or hir_op == .sub_trap_u or hir_op == .mul_trap_s or hir_op == .mul_trap_u);
                    // `adds`/`subs rd, rn, #imm`. A signed `x + -k` overflows exactly when `x - k` does.
                    if (is_trap and bits >= 32 and hir_op != .mul_trap_s and hir_op != .mul_trap_u) imm_blk: {
                        const signed = hir_op == .add_trap_s or hir_op == .sub_trap_s;
                        var add = hir_op == .add_trap_s or hir_op == .add_trap_u;
                        var x_op = ops[0];
                        var c = intConstOf(func, ops[1]);
                        if (c == null and add) {
                            c = intConstOf(func, ops[0]);
                            x_op = ops[1];
                        }
                        if (x_op != .value) break :imm_blk;
                        const si = signedArithImm(signedAt(c orelse break :imm_blk, bits)) orelse break :imm_blk;
                        if (si.negate and !signed) break :imm_blk;
                        add = add != si.negate;
                        const aop: AArch64Op = if (signed)
                            (if (add) (if (is64) .add_trap_s64 else .add_trap_s32) else if (is64) .sub_trap_s64 else .sub_trap_s32)
                        else
                            (if (add) (if (is64) .add_trap_u64 else .add_trap_u32) else if (is64) .sub_trap_u64 else .sub_trap_u32);
                        var mi = targetInst(aop, true);
                        mi.clobbers_flags = true;
                        _ = try mfunc.appendInst(cur_mblk, mi, &.{
                            vregDef(dst, rc), vregUse(val_to_vreg[x_op.value.toIndex().?], rc), immOp(si.imm.imm12), immOp(bits), immOp(@intFromBool(si.imm.shift12)),
                        });
                        continue;
                    }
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
                    // Instruction temps come from the allocator as early-clobber defs (trap: overflow
                    // flag + internal; saturate: flag + sign + internal), never from the scratch pool
                    // that spilled operands are reloaded into.
                    const t0 = try mfunc.newVReg(.gpr64);
                    const t1 = try mfunc.newVReg(.gpr64);
                    const ec: mir.OperandRole = .early_clobber_def;
                    const any64: mir.OperandConstraint = .{ .any_in_class = .gpr64 };
                    const base_ops = [_]mir.MOperand{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = lhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = .{ .vreg = rhs } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .imm_u64 = bits }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        .{ .kind = .{ .reg = .{ .vreg = t0 } }, .role = ec, .constraint = any64 },
                        .{ .kind = .{ .reg = .{ .vreg = t1 } }, .role = ec, .constraint = any64 },
                    };
                    if (is_trap) {
                        const add_sub = hir_op != .mul_trap_s and hir_op != .mul_trap_u;
                        _ = try mfunc.appendInst(cur_mblk, mi, base_ops[0..@as(usize, if (bits < 32) 6 else if (add_sub) 4 else 5)]);
                    } else {
                        const t2 = try mfunc.newVReg(.gpr64);
                        _ = try mfunc.appendInst(cur_mblk, mi, &(base_ops ++ [_]mir.MOperand{.{ .kind = .{ .reg = .{ .vreg = t2 } }, .role = ec, .constraint = any64 }}));
                    }
                },

                .srem, .urem => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const res_ty = func.values.items[results[0].toIndex().?].ty;
                    const rc = mfunc.vregs.items[dst.toIndex().?];
                    if (rc == .vec128) return error.UnsupportedInstruction; // no vector lowering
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
                        .{ .kind = .{ .imm_u64 = divImm(bits, div_facts.get(inst_id).fact) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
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
                    const res_idx = results[0].toIndex().?;
                    const res_ty = func.values.items[res_idx].ty;
                    if (mod.types.get(res_ty).? == .i128) {
                        const dst_p = i128_pairs[res_idx].?;
                        const src_p = i128_pairs[ops[0].value.toIndex().?].?;
                        switch (hir_op) {
                            .neg => {
                                const z_p = try materializeI128Operand(&mfunc, cur_mblk, .{ .literal = .{ .int = 0 } }, i128_pairs);
                                try emitSub128Expanded(&mfunc, cur_mblk, dst_p, z_p, src_p);
                            },
                            .bit_not => {
                                _ = try mfunc.appendInst(cur_mblk, targetInst(.mvn64, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst_p.lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                                    .{ .kind = .{ .reg = .{ .vreg = src_p.lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                });
                                _ = try mfunc.appendInst(cur_mblk, targetInst(.mvn64, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst_p.hi } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                                    .{ .kind = .{ .reg = .{ .vreg = src_p.hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                });
                            },
                            else => return error.UnsupportedInstruction,
                        }
                        continue;
                    }
                    const dst = val_to_vreg[res_idx];
                    const rc = mfunc.vregs.items[dst.toIndex().?];
                    if (rc == .vec128) {
                        const v_td = mod.types.get(res_ty).?.vec;
                        const vec_sz = vecSizeForElemData(mod.types.get(v_td.elem).?) orelse return error.UnsupportedInstruction;
                        const src = val_to_vreg[ops[0].value.toIndex().?];
                        const aop: AArch64Op = switch (hir_op) {
                            .neg => .vneg,
                            .bit_not => .vnot,
                            else => return error.UnsupportedInstruction,
                        };
                        _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
                            .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                            .{ .kind = .{ .imm_u64 = @backingInt(vec_sz) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                        continue;
                    }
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
                    } else if (hir_op == .bit_not and bits == 1) {
                        const one = try materializeLiteral(&mfunc, cur_mblk, .{ .int = 1 }, types.TypePool.i32_id, &mod.types);
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.eor32, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = one } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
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
                    if (maskVecSize(&mod.types, func.values.items[results[0].toIndex().?].ty) != null) {
                        const kind: VecCmp = switch (hir_op) {
                            .icmp_eq => .eq,
                            .icmp_ne => .ne,
                            .icmp_slt => .slt,
                            .icmp_sle => .sle,
                            .icmp_sgt => .sgt,
                            .icmp_sge => .sge,
                            .icmp_ult => .ult,
                            .icmp_ule => .ule,
                            .icmp_ugt => .ugt,
                            .icmp_uge => .uge,
                            else => return error.UnsupportedInstruction,
                        };
                        try selectVecCompare(&mfunc, cur_mblk, kind, func, &mod.types, ops, results, val_to_vreg);
                        continue;
                    }
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const cmp_ty = if (ops[0] == .value)
                        func.values.items[ops[0].value.toIndex().?].ty
                    else
                        func.values.items[ops[1].value.toIndex().?].ty;
                    if (mod.types.get(cmp_ty).? == .i128) {
                        const a_p = try materializeI128Operand(&mfunc, cur_mblk, ops[0], i128_pairs);
                        const b_p = try materializeI128Operand(&mfunc, cur_mblk, ops[1], i128_pairs);
                        if (hir_op == .icmp_eq or hir_op == .icmp_ne) {
                            const d_lo = try mfunc.newVReg(.gpr64);
                            const d_hi = try mfunc.newVReg(.gpr64);
                            const comb = try mfunc.newVReg(.gpr64);
                            const z64 = try materializeLiteral(&mfunc, cur_mblk, .{ .int = 0 }, types.TypePool.i64_id, &mod.types);
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.eor64, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = d_lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                                .{ .kind = .{ .reg = .{ .vreg = a_p.lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                .{ .kind = .{ .reg = .{ .vreg = b_p.lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                            });
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.eor64, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = d_hi } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                                .{ .kind = .{ .reg = .{ .vreg = a_p.hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                .{ .kind = .{ .reg = .{ .vreg = b_p.hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                            });
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.orr64, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = comb } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                                .{ .kind = .{ .reg = .{ .vreg = d_lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                .{ .kind = .{ .reg = .{ .vreg = d_hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                            });
                            var mi = targetInst(.cmp_set64, false);
                            mi.clobbers_flags = true;
                            _ = try mfunc.appendInst(cur_mblk, mi, &.{
                                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = comb } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                .{ .kind = .{ .reg = .{ .vreg = z64 } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                .{ .kind = .{ .imm_u64 = @backingInt(icmpToCond(hir_op)) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                        } else {
                            const hi_cond: encoder.Cond = switch (hir_op) {
                                .icmp_slt, .icmp_sle => .lt,
                                .icmp_sgt, .icmp_sge => .gt,
                                .icmp_ult, .icmp_ule => .cc,
                                .icmp_ugt, .icmp_uge => .hi,
                                else => unreachable,
                            };
                            const lo_cond: encoder.Cond = switch (hir_op) {
                                .icmp_slt, .icmp_ult => .cc,
                                .icmp_sle, .icmp_ule => .ls,
                                .icmp_sgt, .icmp_ugt => .hi,
                                .icmp_sge, .icmp_uge => .cs,
                                else => unreachable,
                            };
                            const eq_hi = try mfunc.newVReg(.gpr32);
                            const res_hi = try mfunc.newVReg(.gpr32);
                            const res_lo = try mfunc.newVReg(.gpr32);
                            var mi_eq = targetInst(.cmp_set64, false);
                            mi_eq.clobbers_flags = true;
                            _ = try mfunc.appendInst(cur_mblk, mi_eq, &.{
                                .{ .kind = .{ .reg = .{ .vreg = eq_hi } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = a_p.hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                .{ .kind = .{ .reg = .{ .vreg = b_p.hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                .{ .kind = .{ .imm_u64 = @backingInt(encoder.Cond.eq) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                            var mi_hi = targetInst(.cmp_set64, false);
                            mi_hi.clobbers_flags = true;
                            _ = try mfunc.appendInst(cur_mblk, mi_hi, &.{
                                .{ .kind = .{ .reg = .{ .vreg = res_hi } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = a_p.hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                .{ .kind = .{ .reg = .{ .vreg = b_p.hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                .{ .kind = .{ .imm_u64 = @backingInt(hi_cond) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                            var mi_lo = targetInst(.cmp_set64, false);
                            mi_lo.clobbers_flags = true;
                            _ = try mfunc.appendInst(cur_mblk, mi_lo, &.{
                                .{ .kind = .{ .reg = .{ .vreg = res_lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = a_p.lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                .{ .kind = .{ .reg = .{ .vreg = b_p.lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                .{ .kind = .{ .imm_u64 = @backingInt(lo_cond) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                            var mi_sel = targetInst(.csel32, false);
                            mi_sel.clobbers_flags = true;
                            _ = try mfunc.appendInst(cur_mblk, mi_sel, &.{
                                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = eq_hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = res_lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = res_hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                        }
                        continue;
                    }
                    const cmp_rc = regClassForType(&mod.types, cmp_ty) orelse return error.UnsupportedInstruction;
                    const cmp_bits = intBitWidth(&mod.types, cmp_ty, target);
                    const is_signed_cmp = (hir_op == .icmp_slt or hir_op == .icmp_sle or hir_op == .icmp_sgt or hir_op == .icmp_sge);
                    // P3.2: `icmp x, c` with an encodable constant becomes `cmp/cmn x, #imm` + `cset`.
                    // M05P/A64Q2: extend to unsigned/equality subword compares using zero-extended constant.
                    if ((cmp_bits == 32 or cmp_bits == 64 or (!is_signed_cmp and (cmp_bits == 8 or cmp_bits == 16))) and ops[0] == .value) imm_blk: {
                        const cv = intConstOf(func, ops[1]) orelse break :imm_blk;
                        const imm_val: i64 = if (cmp_bits == 8 or cmp_bits == 16) blk: {
                            const mask: u128 = (@as(u128, 1) << @intCast(cmp_bits)) - 1;
                            break :blk @as(i64, @intCast(@as(u128, @bitCast(cv)) & mask));
                        } else signedAt(cv, cmp_bits);
                        const si = signedArithImm(imm_val) orelse break :imm_blk;
                        const aop: AArch64Op = if (is64BitClass(cmp_rc)) .cmp_set_imm64 else .cmp_set_imm32;
                        var mi = targetInst(aop, false);
                        mi.clobbers_flags = true;
                        _ = try mfunc.appendInst(cur_mblk, mi, &.{
                            vregDef(dst, .gpr32),           vregUse(val_to_vreg[ops[0].value.toIndex().?], cmp_rc),
                            immOp(si.imm.imm12),            immOp(@intFromBool(si.imm.shift12)),
                            immOp(@intFromBool(si.negate)), immOp(@backingInt(icmpToCond(hir_op))),
                        });
                        continue;
                    }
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
                    const res_idx = results[0].toIndex().?;
                    const res_ty = func.values.items[res_idx].ty;
                    const cond_v = try materializeOperand(&mfunc, cur_mblk, ops[0], types.TypePool.bool_id, val_to_vreg, &mod.types);
                    if (mod.types.get(res_ty).? == .i128) {
                        const dst_p = i128_pairs[res_idx].?;
                        const t_p = try materializeI128Operand(&mfunc, cur_mblk, ops[1], i128_pairs);
                        const f_p = try materializeI128Operand(&mfunc, cur_mblk, ops[2], i128_pairs);
                        var mi_lo = targetInst(.csel64, false);
                        mi_lo.clobbers_flags = true;
                        _ = try mfunc.appendInst(cur_mblk, mi_lo, &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst_p.lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                            .{ .kind = .{ .reg = .{ .vreg = cond_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = t_p.lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                            .{ .kind = .{ .reg = .{ .vreg = f_p.lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        });
                        var mi_hi = targetInst(.csel64, false);
                        mi_hi.clobbers_flags = true;
                        _ = try mfunc.appendInst(cur_mblk, mi_hi, &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst_p.hi } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                            .{ .kind = .{ .reg = .{ .vreg = cond_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = t_p.hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                            .{ .kind = .{ .reg = .{ .vreg = f_p.hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        });
                        continue;
                    }
                    const dst = val_to_vreg[res_idx];
                    const rc = mfunc.vregs.items[dst.toIndex().?];
                    const t_v = try materializeOperand(&mfunc, cur_mblk, ops[1], res_ty, val_to_vreg, &mod.types);
                    const f_v = try materializeOperand(&mfunc, cur_mblk, ops[2], res_ty, val_to_vreg, &mod.types);
                    if (rc == .vec128) {
                        // No vector select on a flag: spread the condition over a mask, then `bsl`.
                        const ones = try mfunc.newVReg(.gpr32);
                        const zero = try mfunc.newVReg(.gpr32);
                        const w = try mfunc.newVReg(.gpr32);
                        const m = try mfunc.newVReg(.vec128);
                        _ = try mfunc.appendInst(cur_mblk, .{ .op = .const_int }, &.{ vregDef(ones, .gpr32), .{ .kind = .{ .imm_i64 = 0xffff_ffff }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } } });
                        _ = try mfunc.appendInst(cur_mblk, .{ .op = .const_int }, &.{ vregDef(zero, .gpr32), .{ .kind = .{ .imm_i64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } } });
                        var sel = targetInst(.csel32, false);
                        sel.clobbers_flags = true;
                        _ = try mfunc.appendInst(cur_mblk, sel, &.{ vregDef(w, .gpr32), vregUse(cond_v, .gpr32), vregUse(ones, .gpr32), vregUse(zero, .gpr32) });
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.vdup_gpr, false), &.{ vregDef(m, .vec128), vregUse(w, .gpr32), immU(@backingInt(encoder.VecSize.s4)) });
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.vbsl, false), &.{ vregDef(dst, .vec128), vregUse(m, .vec128), vregUse(t_v, .vec128), vregUse(f_v, .vec128) });
                        continue;
                    }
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
                    if (rc == .vec128) {
                        const elem_td = mod.types.get(mod.types.get(res_ty).?.vec.elem).?;
                        const is64_elem = (elem_td == .f64);
                        const lhs = val_to_vreg[ops[0].value.toIndex().?];
                        const rhs = val_to_vreg[ops[1].value.toIndex().?];
                        const aop: AArch64Op = switch (hir_op) {
                            .fadd => if (is64_elem) .vfadd64 else .vfadd32,
                            .fsub => if (is64_elem) .vfsub64 else .vfsub32,
                            .fmul => if (is64_elem) .vfmul64 else .vfmul32,
                            .fdiv => if (is64_elem) .vfdiv64 else .vfdiv32,
                            .fmin => if (is64_elem) .vfmin64 else .vfmin32,
                            .fmax => if (is64_elem) .vfmax64 else .vfmax32,
                            .fcopysign => if (is64_elem) .vfcopysign64 else .vfcopysign32,
                            else => return error.UnsupportedInstruction,
                        };
                        _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
                            .{ .kind = .{ .reg = .{ .vreg = lhs } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                            .{ .kind = .{ .reg = .{ .vreg = rhs } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                        });
                        continue;
                    }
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
                    const res_ty = func.values.items[results[0].toIndex().?].ty;
                    const res_td = mod.types.get(res_ty).?;
                    if (res_td == .f16 or res_td == .bf16) {
                        const src = val_to_vreg[ops[0].value.toIndex().?];
                        if (hir_op == .fneg) {
                            const mask = try materializeLiteral(&mfunc, cur_mblk, .{ .int = 0x8000 }, types.TypePool.i32_id, &mod.types);
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.eor32, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = mask } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                            continue;
                        } else if (hir_op == .fabs) {
                            const mask = try materializeLiteral(&mfunc, cur_mblk, .{ .int = 0x7fff }, types.TypePool.i32_id, &mod.types);
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.and32, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = mask } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                            continue;
                        }
                        return error.UnsupportedInstruction;
                    }
                    if (rc == .vec128) {
                        const is64_elem = (mod.types.get(mod.types.get(res_ty).?.vec.elem).? == .f64);
                        const src = val_to_vreg[ops[0].value.toIndex().?];
                        const aop: AArch64Op = switch (hir_op) {
                            .fsqrt => if (is64_elem) .vfsqrt64 else .vfsqrt32,
                            .fneg => if (is64_elem) .vfneg64 else .vfneg32,
                            .fabs => if (is64_elem) .vfabs64 else .vfabs32,
                            else => return error.UnsupportedInstruction,
                        };
                        _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
                            .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                        });
                        continue;
                    }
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
                    const src_td = mod.types.get(func.values.items[ops[0].value.toIndex().?].ty).?;
                    if (src_td == .f16 or src_td == .bf16) {
                        if (hir_op == .fsignbit) {
                            const sh = try materializeLiteral(&mfunc, cur_mblk, .{ .int = 15 }, types.TypePool.i32_id, &mod.types);
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.lsr32, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                .{ .kind = .{ .reg = .{ .vreg = sh } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                            continue;
                        }
                        return error.UnsupportedInstruction;
                    }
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
                    const aop: AArch64Op = if (rc == .vec128) blk: {
                        const elem_td = mod.types.get(mod.types.get(res_ty).?.vec.elem).?;
                        break :blk if (elem_td == .f64) .vfmla64 else .vfmla32;
                    } else if (rc == .fp64) .fmadd64 else .fmadd32;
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
                    if (maskVecSize(&mod.types, func.values.items[results[0].toIndex().?].ty) != null) {
                        const kind: VecCmp = switch (hir_op) {
                            .fcmp_oeq => .oeq,
                            .fcmp_one => .one,
                            .fcmp_olt => .olt,
                            .fcmp_ole => .ole,
                            .fcmp_ogt => .ogt,
                            .fcmp_oge => .oge,
                            .fcmp_ord => .ord,
                            .fcmp_ueq => .ueq,
                            .fcmp_une => .une,
                            .fcmp_ult => .ult_u,
                            .fcmp_ule => .ule_u,
                            .fcmp_ugt => .ugt_u,
                            .fcmp_uge => .uge_u,
                            .fcmp_uno => .uno,
                            else => unreachable,
                        };
                        try selectVecCompare(&mfunc, cur_mblk, kind, func, &mod.types, ops, results, val_to_vreg);
                        continue;
                    }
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

                .trunc, .zext, .sext, .booltoint, .inttobool, .sitofp, .uitofp, .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating, .fpext, .fptrunc, .fpconvert, .bitcast, .ptrtoint, .inttoptr, .addrspacecast => {
                    const dst_idx = results[0].toIndex().?;
                    const src_idx = ops[0].value.toIndex().?;
                    const dst_ty = func.values.items[dst_idx].ty;
                    const dst_data = mod.types.get(dst_ty).?;
                    const src_ty = func.values.items[src_idx].ty;
                    // `isize` converts like the fixed-width integer of the target pointer width.
                    const src_data = isizeAsFixed(mod.types.get(src_ty).?, target);

                    if (dst_data == .i128 or src_data == .i128) {
                        switch (hir_op) {
                            .trunc => {
                                const src_p = i128_pairs[src_idx].?;
                                const dst = val_to_vreg[dst_idx];
                                const dst_bits = intBitWidth(&mod.types, dst_ty, target);
                                const dst_rc = mfunc.vregs.items[dst.toIndex().?];
                                if (dst_bits == 8 or dst_bits == 16) {
                                    const mask_op: AArch64Op = if (dst_bits == 8) .uxtb32 else .uxth32;
                                    _ = try mfunc.appendInst(cur_mblk, targetInst(mask_op, false), &.{
                                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                        .{ .kind = .{ .reg = .{ .vreg = src_p.lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                    });
                                } else {
                                    _ = try mfunc.appendInst(cur_mblk, .{ .op = .copy }, &.{
                                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                                        .{ .kind = .{ .reg = .{ .vreg = src_p.lo } }, .role = .use, .constraint = .{ .any_in_class = dst_rc } },
                                    });
                                }
                            },
                            .zext => {
                                const dst_p = i128_pairs[dst_idx].?;
                                const src = val_to_vreg[src_idx];
                                switch (src_data) {
                                    .i8 => _ = try mfunc.appendInst(cur_mblk, targetInst(.uxtb32, false), &.{
                                        .{ .kind = .{ .reg = .{ .vreg = dst_p.lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                                        .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                    }),
                                    .i16 => _ = try mfunc.appendInst(cur_mblk, targetInst(.uxth32, false), &.{
                                        .{ .kind = .{ .reg = .{ .vreg = dst_p.lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                                        .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                    }),
                                    .i32 => _ = try mfunc.appendInst(cur_mblk, targetInst(.uxtw64, false), &.{
                                        .{ .kind = .{ .reg = .{ .vreg = dst_p.lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                                        .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                    }),
                                    .i64 => _ = try mfunc.appendInst(cur_mblk, .{ .op = .copy }, &.{
                                        .{ .kind = .{ .reg = .{ .vreg = dst_p.lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                                        .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                    }),
                                    else => return error.UnsupportedInstruction,
                                }
                                _ = try mfunc.appendInst(cur_mblk, .{ .op = .const_int }, &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst_p.hi } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                                    .{ .kind = .{ .imm_i64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                });
                            },
                            .sext => {
                                const dst_p = i128_pairs[dst_idx].?;
                                const src = val_to_vreg[src_idx];
                                switch (src_data) {
                                    .i8 => _ = try mfunc.appendInst(cur_mblk, targetInst(.sxtb64, false), &.{
                                        .{ .kind = .{ .reg = .{ .vreg = dst_p.lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                                        .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                    }),
                                    .i16 => _ = try mfunc.appendInst(cur_mblk, targetInst(.sxth64, false), &.{
                                        .{ .kind = .{ .reg = .{ .vreg = dst_p.lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                                        .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                    }),
                                    .i32 => _ = try mfunc.appendInst(cur_mblk, targetInst(.sxtw64, false), &.{
                                        .{ .kind = .{ .reg = .{ .vreg = dst_p.lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                                        .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                    }),
                                    .i64 => _ = try mfunc.appendInst(cur_mblk, .{ .op = .copy }, &.{
                                        .{ .kind = .{ .reg = .{ .vreg = dst_p.lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                                        .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                    }),
                                    else => return error.UnsupportedInstruction,
                                }
                                const sh63 = try materializeLiteral(&mfunc, cur_mblk, .{ .int = 63 }, types.TypePool.i64_id, &mod.types);
                                _ = try mfunc.appendInst(cur_mblk, targetInst(.asr64, true), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst_p.hi } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                                    .{ .kind = .{ .reg = .{ .vreg = dst_p.lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                    .{ .kind = .{ .reg = .{ .vreg = sh63 } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                    .{ .kind = .{ .imm_u64 = 64 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                            },
                            else => return error.UnsupportedInstruction,
                        }
                        continue;
                    }

                    const dst = val_to_vreg[dst_idx];
                    const dst_bits = intBitWidth(&mod.types, dst_ty, target);
                    const dst_rc = mfunc.vregs.items[dst.toIndex().?];
                    const src = val_to_vreg[src_idx];
                    const src_bits = intBitWidth(&mod.types, src_ty, target);
                    const src_rc = mfunc.vregs.items[src.toIndex().?];
                    if (hir_op == .trunc and dst.toIndex().? == src.toIndex().?) continue; // `addr_fold.storeTruncs`

                    switch (hir_op) {
                        .trunc, .ptrtoint, .inttoptr, .addrspacecast, .booltoint => {
                            if (dst_rc == .vec128 or src_rc == .vec128) return error.UnsupportedInstruction;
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
                            if (dst_rc == .vec128 or src_rc == .vec128) return error.UnsupportedInstruction;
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
                            if (dst_rc == .vec128 or src_rc == .vec128) return error.UnsupportedInstruction;
                            if (intBitWidth(&mod.types, src_ty, target) == intBitWidth(&mod.types, dst_ty, target)) {
                                // Equal widths only arise with `isize` (HIR.md §4): identity.
                                _ = try mfunc.appendInst(cur_mblk, .{ .op = .copy }, &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                                    .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = src_rc } },
                                });
                                continue;
                            }
                            if (src_data == .i32 and dst_rc == .gpr64 and try clear_upper.has(allocator, func, ops[0].value)) {
                                _ = try mfunc.appendInst(cur_mblk, .{ .op = .copy }, &.{ vregDef(dst, dst_rc), vregUse(src, src_rc) });
                                continue;
                            }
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
                            if (dst_rc == .vec128 or src_rc == .vec128) return error.UnsupportedInstruction;
                            if (intBitWidth(&mod.types, src_ty, target) == intBitWidth(&mod.types, dst_ty, target)) {
                                // Equal widths only arise with `isize` (HIR.md §4): identity.
                                _ = try mfunc.appendInst(cur_mblk, .{ .op = .copy }, &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                                    .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = src_rc } },
                                });
                                continue;
                            }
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
                            if (dst_rc == .vec128 or src_rc == .vec128) {
                                if (dst_rc != .vec128 or src_rc != .vec128) return error.UnsupportedInstruction;
                                const s_elem = mod.types.get(src_data.vec.elem).?;
                                const d_elem = mod.types.get(dst_data.vec.elem).?;
                                const aop: AArch64Op = if (s_elem == .i32 and d_elem == .f32)
                                    (if (is_signed) .vscvtf32 else .vucvtf32)
                                else if (s_elem == .i64 and d_elem == .f64)
                                    (if (is_signed) .vscvtf64 else .vucvtf64)
                                else
                                    return error.UnsupportedInstruction;
                                _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
                                    .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                                });
                                continue;
                            }
                            // The integer operand width follows the source type, not the FP result:
                            // i32 -> f64 must not read the upper half of an X register, and
                            // i64 -> f32 must not drop it (H02 fuzz regression).
                            const conv_src = if (is_signed) try emitSignExtendForOp(&mfunc, cur_mblk, src, src_bits, src_rc) else try emitZeroMaskIfSubword(&mfunc, cur_mblk, src, src_bits);
                            const src64 = is64BitClass(src_rc);
                            const aop: AArch64Op = if (dst_rc == .fp64)
                                (if (src64) (if (is_signed) AArch64Op.scvtf64 else .ucvtf64) else (if (is_signed) AArch64Op.scvtf64_w else .ucvtf64_w))
                            else
                                (if (src64) (if (is_signed) AArch64Op.scvtf32_x else .ucvtf32_x) else (if (is_signed) AArch64Op.scvtf32 else .ucvtf32));
                            _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                                .{ .kind = .{ .reg = .{ .vreg = conv_src } }, .role = .use, .constraint = .{ .any_in_class = src_rc } },
                            });
                        },
                        .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating => {
                            if (dst_rc == .vec128 or src_rc == .vec128) {
                                // The instruction clamps and makes 0 of a NaN, as the saturating forms want.
                                if (dst_rc != .vec128 or src_rc != .vec128 or hir_op == .fptosi or hir_op == .fptoui) return error.UnsupportedInstruction;
                                const s_elem = mod.types.get(src_data.vec.elem).?;
                                const d_elem = mod.types.get(dst_data.vec.elem).?;
                                const signed = hir_op == .fptosi_saturating;
                                const aop: AArch64Op = if (s_elem == .f32 and d_elem == .i32)
                                    (if (signed) .vfcvtzs32 else .vfcvtzu32)
                                else if (s_elem == .f64 and d_elem == .i64)
                                    (if (signed) .vfcvtzs64 else .vfcvtzu64)
                                else
                                    return error.UnsupportedInstruction;
                                _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
                                    .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                                });
                                continue;
                            }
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
                        .fpext, .fptrunc, .fpconvert => {
                            if (dst_rc == .vec128 or src_rc == .vec128) return error.UnsupportedInstruction;
                            try emitAArch64FpConvert(&mfunc, cur_mblk, dst, dst_data, src, src_data);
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
                        },
                        else => unreachable,
                    }
                },

                .addr => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    if (mod.tlsGlobal(extra.symbol)) |g| {
                        const sym: mir.MOperand = .{ .kind = .{ .symbol = extra.symbol }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
                        const def: mir.MOperand = .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } };
                        if (target.object_format == .macho or opts.shared) {
                            mfunc.has_calls = true;
                            _ = try mfunc.appendInst(cur_mblk, .{
                                .op = .call,
                                .target_opcode = @backingInt(AArch64Op.tls_call),
                                .clobber_gpr_mask = 1 << 0 | 1 << 1 | 1 << 16 | 1 << 17 | 1 << 30,
                                .clobbers_flags = true,
                                .is_call = true,
                                .has_side_effects = true,
                            }, &.{ sym, .{ .kind = def.kind, .role = .def, .constraint = .{ .fixed = abi.PReg.gpr(0) } } });
                        } else if (g.is_extern) {
                            const t = try mfunc.newVReg(.gpr64);
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.addr_tls_extern, false), &.{
                                .{ .kind = def.kind, .role = .early_clobber_def, .constraint = def.constraint },
                                sym,
                                .{ .kind = .{ .reg = .{ .vreg = t } }, .role = .early_clobber_def, .constraint = .{ .any_in_class = .gpr64 } },
                            });
                        } else _ = try mfunc.appendInst(cur_mblk, targetInst(.addr_tls, false), &.{ def, sym });
                        continue;
                    }
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.addr_sym, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .symbol = extra.symbol }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                },

                .stackalloc => {
                    mfunc.frame_exposed = true;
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
                    if (fold_addr[results[0].toIndex().?]) continue;
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const base = val_to_vreg[ops[0].value.toIndex().?];
                    if (intConstOf(func, ops[1])) |k| {
                        try emitAddConst64(&mfunc, cur_mblk, dst, base, k, &mod.types);
                        continue;
                    }
                    const off = try materializeOperand(&mfunc, cur_mblk, ops[1], types.TypePool.isize_id, val_to_vreg, &mod.types);
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.add64, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = base } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = off } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                },

                .ptrindex => {
                    if (fold_addr[results[0].toIndex().?]) continue;
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const base = val_to_vreg[ops[0].value.toIndex().?];
                    const tl = layout_mod.layoutOf(target, &mod.types, inst.ty) catch return error.LayoutOverflow;
                    if (intConstOf(func, ops[1])) |k| {
                        const off = std.math.mul(i128, k, @intCast(tl.size)) catch return error.LayoutOverflow;
                        try emitAddConst64(&mfunc, cur_mblk, dst, base, off, &mod.types);
                        continue;
                    }
                    const idx_v = try materializeOperand(&mfunc, cur_mblk, ops[1], types.TypePool.isize_id, val_to_vreg, &mod.types);
                    if (tl.size == 0) {
                        _ = try mfunc.appendInst(cur_mblk, .{ .op = .copy }, &.{ vregDef(dst, .gpr64), vregUse(base, .gpr64) });
                        continue;
                    }
                    if (std.math.isPowerOfTwo(tl.size) and tl.size <= (1 << 31)) {
                        // `base + idx << log2(size)` in one shifted-register add.
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.add_lsl64, false), &.{
                            vregDef(dst, .gpr64), vregUse(base, .gpr64), vregUse(idx_v, .gpr64), immOp(std.math.log2_int(u64, tl.size)),
                        });
                        continue;
                    }
                    const stride_v = try materializeLiteral(&mfunc, cur_mblk, .{ .int = @intCast(tl.size) }, types.TypePool.isize_id, &mod.types);
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.madd64, false), &.{
                        vregDef(dst, .gpr64), vregUse(idx_v, .gpr64), vregUse(stride_v, .gpr64), vregUse(base, .gpr64),
                    });
                },

                .fieldaddr => {
                    if (fold_addr[results[0].toIndex().?]) continue;
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const base = val_to_vreg[ops[0].value.toIndex().?];
                    const f_off = layout_mod.fieldOffset(target, &mod.types, inst.ty, extra.field_index) catch return error.LayoutOverflow;
                    if (f_off <= std.math.maxInt(i64)) {
                        try emitAddConst64(&mfunc, cur_mblk, dst, base, f_off, &mod.types);
                        continue;
                    }
                    const off_v = try materializeLiteral(&mfunc, cur_mblk, .{ .int = @intCast(f_off) }, types.TypePool.isize_id, &mod.types);
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.add64, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = base } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = off_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                },

                .load => {
                    const res_idx = results[0].toIndex().?;
                    const ptr_v = val_to_vreg[ops[0].value.toIndex().?];
                    const load_data = mod.types.get(inst.ty).?;
                    if (load_data == .i128) {
                        const dst_p = i128_pairs[res_idx].?;
                        const off8 = try materializeLiteral(&mfunc, cur_mblk, .{ .int = 8 }, types.TypePool.isize_id, &mod.types);
                        const ptr_hi = try mfunc.newVReg(.gpr64);
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.add64, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = ptr_hi } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                            .{ .kind = .{ .reg = .{ .vreg = ptr_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                            .{ .kind = .{ .reg = .{ .vreg = off8 } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        });
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.ldr64, true), &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst_p.lo } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                            .{ .kind = .{ .reg = .{ .vreg = ptr_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        });
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.ldr64, true), &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst_p.hi } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                            .{ .kind = .{ .reg = .{ .vreg = ptr_hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        });
                        continue;
                    }
                    const dst = val_to_vreg[res_idx];
                    const dst_rc = mfunc.vregs.items[dst.toIndex().?];
                    var addr_base = ptr_v;
                    var addr_buf: [2]mir.MOperand = undefined;
                    var addr_extra: []const mir.MOperand = &.{};
                    if (fold_addr[ops[0].value.toIndex().?]) {
                        const mode = addrModeFor(target, mod, func, ops[0].value, accessSize(&mod.types, inst.ty).?).?;
                        addr_extra = addrOperands(mode, val_to_vreg, &addr_base, &addr_buf);
                    }
                    const aop: AArch64Op = switch (load_data) {
                        .bool, .i8 => .ldr8,
                        .i16, .f16, .bf16 => .ldr16,
                        .i32 => .ldr32,
                        .i64, .isize, .ptr, .fnptr => .ldr64,
                        .f32 => .ldrf32,
                        .f64 => .ldrf64,
                        .vec => if (dst_rc == .vec128) .ldr128 else return error.UnsupportedInstruction,
                        else => return error.UnsupportedInstruction,
                    };
                    var ld_ops: [4]mir.MOperand = undefined;
                    ld_ops[0] = .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } };
                    ld_ops[1] = .{ .kind = .{ .reg = .{ .vreg = addr_base } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
                    @memcpy(ld_ops[2 .. 2 + addr_extra.len], addr_extra);
                    _ = try mfunc.appendInst(cur_mblk, targetInst(aop, true), ld_ops[0 .. 2 + addr_extra.len]);
                },

                .store => {
                    const ptr_v = val_to_vreg[ops[0].value.toIndex().?];
                    const val_idx = ops[1].value.toIndex().?;
                    const val_ty = mod.types.get(func.values.items[val_idx].ty).?;
                    if (val_ty == .i128) {
                        const val_p = i128_pairs[val_idx].?;
                        const off8 = try materializeLiteral(&mfunc, cur_mblk, .{ .int = 8 }, types.TypePool.isize_id, &mod.types);
                        const ptr_hi = try mfunc.newVReg(.gpr64);
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.add64, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = ptr_hi } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                            .{ .kind = .{ .reg = .{ .vreg = ptr_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                            .{ .kind = .{ .reg = .{ .vreg = off8 } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        });
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.str64, true), &.{
                            .{ .kind = .{ .reg = .{ .vreg = ptr_v } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                            .{ .kind = .{ .reg = .{ .vreg = val_p.lo } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        });
                        _ = try mfunc.appendInst(cur_mblk, targetInst(.str64, true), &.{
                            .{ .kind = .{ .reg = .{ .vreg = ptr_hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                            .{ .kind = .{ .reg = .{ .vreg = val_p.hi } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        });
                        continue;
                    }
                    const val_v = val_to_vreg[val_idx];
                    const val_rc = mfunc.vregs.items[val_v.toIndex().?];
                    var addr_base = ptr_v;
                    var addr_buf: [2]mir.MOperand = undefined;
                    var addr_extra: []const mir.MOperand = &.{};
                    if (fold_addr[ops[0].value.toIndex().?]) {
                        const mode = addrModeFor(target, mod, func, ops[0].value, accessSize(&mod.types, func.values.items[val_idx].ty).?).?;
                        addr_extra = addrOperands(mode, val_to_vreg, &addr_base, &addr_buf);
                    }
                    const aop: AArch64Op = switch (val_ty) {
                        .bool, .i8 => .str8,
                        .i16, .f16, .bf16 => .str16,
                        .i32 => .str32,
                        .i64, .isize, .ptr, .fnptr => .str64,
                        .f32 => .strf32,
                        .f64 => .strf64,
                        .vec => if (val_rc == .vec128) .str128 else return error.UnsupportedInstruction,
                        else => return error.UnsupportedInstruction,
                    };
                    var st_ops: [4]mir.MOperand = undefined;
                    st_ops[0] = .{ .kind = .{ .reg = .{ .vreg = addr_base } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
                    st_ops[1] = .{ .kind = .{ .reg = .{ .vreg = val_v } }, .role = .use, .constraint = .{ .any_in_class = val_rc } };
                    @memcpy(st_ops[2 .. 2 + addr_extra.len], addr_extra);
                    _ = try mfunc.appendInst(cur_mblk, targetInst(aop, true), st_ops[0 .. 2 + addr_extra.len]);
                },

                .call, .call_indirect => {
                    const is_indirect = (hir_op == .call_indirect);
                    var call_param_tys: std.ArrayList(ids.TypeId) = .empty;
                    defer call_param_tys.deinit(allocator);
                    var call_param_exts: std.ArrayList(types.AbiExt) = .empty;
                    defer call_param_exts.deinit(allocator);
                    var call_res_tys: std.ArrayList(ids.TypeId) = .empty;
                    defer call_res_tys.deinit(allocator);
                    var call_res_exts: std.ArrayList(types.AbiExt) = .empty;
                    defer call_res_exts.deinit(allocator);
                    var call_cc: types.CallingConv = .internal;
                    var variadic = false;

                    if (is_indirect) {
                        const fn_ty_id = func.values.items[ops[0].value.toIndex().?].ty;
                        const fn_ty = mod.types.get(fn_ty_id).?.fnptr;
                        call_cc = fn_ty.cc;
                        variadic = fn_ty.variadic;
                        const p_slice = mod.types.listSlice(fn_ty.params);
                        try call_param_tys.appendSlice(allocator, p_slice);
                        for (0..p_slice.len) |i| try call_param_exts.append(allocator, mod.types.extAt(fn_ty.param_exts, i));
                        const r_slice = mod.types.listSlice(fn_ty.results);
                        try call_res_tys.appendSlice(allocator, r_slice);
                        for (0..r_slice.len) |i| try call_res_exts.append(allocator, mod.types.extAt(fn_ty.result_exts, i));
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
                        variadic = callee.variadic;
                        for (callee.params.items, 0..) |pv, i| {
                            try call_param_tys.append(allocator, callee.values.items[pv.toIndex().?].ty);
                            try call_param_exts.append(allocator, callee.paramExt(i));
                        }
                        for (callee.result_types.items, 0..) |rt, i| {
                            try call_res_tys.append(allocator, rt);
                            try call_res_exts.append(allocator, callee.resultExt(i));
                        }
                    }

                    const fixed = call_param_tys.items.len;
                    if (variadic) try mod.types.appendVarargs(allocator, inst.ty, &call_param_tys, &call_param_exts);
                    var csig = abi.classifyCall(allocator, target, &mod.types, call_param_tys.items, call_res_tys.items, call_cc, call_param_exts.items, call_res_exts.items, if (variadic) fixed else null) catch {
                        return error.UnsupportedAbiSignature;
                    };
                    defer csig.deinit();

                    const tail = mod.types.isTailCall(inst.ty);
                    if (tail and (!func.tailReturns(inst_id) or stackEnd(csig.params) > stackEnd(fn_sig.params))) return error.UnsupportedTailCall;

                    const n_roots = mod.types.rootCount(inst.ty);
                    const arg_ops = ops[@intFromBool(is_indirect) .. ops.len - n_roots];
                    for (ops[ops.len - n_roots ..], 0..) |r, k| {
                        if (roots.has(cur_mblk, k, if (r == .value) r.value else null)) continue;
                        try roots.store(&mfunc, cur_mblk, k, try materializeOperand(&mfunc, cur_mblk, r, types.TypePool.ptr_host_id, val_to_vreg, &mod.types));
                    }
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

                    for (arg_ops, call_param_tys.items, call_param_exts.items, csig.params) |arg_op, p_ty, p_ext, loc| {
                        var arg_vr = try materializeOperand(&mfunc, cur_mblk, arg_op, p_ty, val_to_vreg, &mod.types);
                        const rc = mfunc.vregs.items[arg_vr.toIndex().?];
                        const p_bits = intBitWidth(&mod.types, p_ty, target);
                        switch (loc) {
                            .reg => |preg| {
                                if (target.abi == .apple_arm64 and call_cc == .c and (p_bits == 8 or p_bits == 16) and p_ext != .none) {
                                    const ext_op: AArch64Op = switch (p_ext) {
                                        .signext => if (p_bits == 8) .sxtb32 else .sxth32,
                                        .zeroext => if (p_bits == 8) .uxtb32 else .uxth32,
                                        else => unreachable,
                                    };
                                    const ext_vr = try mfunc.newVReg(.gpr32);
                                    _ = try mfunc.appendInst(cur_mblk, targetInst(ext_op, false), &.{
                                        .{ .kind = .{ .reg = .{ .vreg = ext_vr } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                        .{ .kind = .{ .reg = .{ .vreg = arg_vr } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                    });
                                    arg_vr = ext_vr;
                                }
                                try call_mops.append(allocator, .{
                                    .kind = .{ .reg = .{ .vreg = arg_vr } },
                                    .role = .use,
                                    .constraint = .{ .fixed = preg },
                                });
                            },
                            .stack => |st| {
                                _ = try mfunc.appendInst(cur_mblk, targetInst(if (tail) .store_in_stack else .store_out_stack, true), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = arg_vr } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                                    .{ .kind = .{ .imm_u64 = st.offset }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                                    .{ .kind = .{ .imm_u64 = st.size }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                            },
                        }
                    }

                    const NarrowFixup = struct { tmp: mir.VReg, dst: mir.VReg, op: AArch64Op };
                    var narrow_fixups: std.ArrayList(NarrowFixup) = .empty;
                    defer narrow_fixups.deinit(allocator);

                    // The results of a tail call are for our caller.
                    if (!tail) for (results[0 .. results.len - n_roots], call_res_tys.items, csig.results) |res_id, r_ty, loc| {
                        const res_vr = val_to_vreg[res_id.toIndex().?];
                        const r_bits = intBitWidth(&mod.types, r_ty, target);
                        if (call_cc == .c and (r_bits == 8 or r_bits == 16)) {
                            // C callees may return sign-extended (or garbage upper bits) for i8/i16;
                            // normalize back to HIR's signless zero-extended invariant.
                            const raw_vr = try mfunc.newVReg(.gpr32);
                            try narrow_fixups.append(allocator, .{
                                .tmp = raw_vr,
                                .dst = res_vr,
                                .op = if (r_bits == 8) .uxtb32 else .uxth32,
                            });
                            try call_mops.append(allocator, .{
                                .kind = .{ .reg = .{ .vreg = raw_vr } },
                                .role = .def,
                                .constraint = .{ .fixed = loc.reg },
                            });
                        } else {
                            try call_mops.append(allocator, .{
                                .kind = .{ .reg = .{ .vreg = res_vr } },
                                .role = .def,
                                .constraint = .{ .fixed = loc.reg },
                            });
                        }
                    };

                    for (0..n_roots) |k| try call_mops.append(allocator, roots.operand(k));
                    mfunc.has_calls = true;
                    if (tail) mfunc.has_tail_calls = true else mfunc.outgoing_arg_bytes = @max(mfunc.outgoing_arg_bytes, csig.stack_bytes);
                    const may_tail = n_roots == 0 and for (csig.params) |loc| {
                        if (loc == .stack) break false;
                    } else true;
                    _ = try mfunc.appendInst(cur_mblk, .{
                        .op = .call,
                        .may_tail = may_tail,
                        .must_tail = tail,
                        .safepoint = mod.types.safepointRoots(inst.ty) != null,
                        .clobber_gpr_mask = csig.clobber_gpr_mask,
                        .clobber_fp_mask = csig.clobber_fp_mask,
                        .clobbers_flags = true,
                        .is_call = true,
                        .has_side_effects = true,
                    }, call_mops.items);

                    if (tail) {
                        _ = try mfunc.appendInst(cur_mblk, .{ .op = .ret, .is_terminator = true }, &.{});
                        break;
                    }

                    for (results[results.len - n_roots ..], 0..) |r, k| try roots.load(&mfunc, cur_mblk, k, val_to_vreg[r.toIndex().?], r);
                    for (narrow_fixups.items) |fx| {
                        _ = try mfunc.appendInst(cur_mblk, targetInst(fx.op, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = fx.dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .reg = .{ .vreg = fx.tmp } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                    }
                },

                .jump => {
                    const edge = extra.jump;
                    const dst_mblk = block_map[edge.target.toIndex().?];
                    if (jump_thread.isCounted(func, edge)) mfunc.blocks.items[dst_mblk.toIndex().?].counted_loop = true;
                    const dst_hir_blk = &func.blocks.items[edge.target.toIndex().?];
                    const edge_ops = edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);

                    var edge_vregs: std.ArrayList(mir.VReg) = .empty;
                    defer edge_vregs.deinit(allocator);
                    for (edge_ops, dst_hir_blk.params.items) |eo, bp| {
                        const p_ty = func.values.items[bp.toIndex().?].ty;
                        try appendEdgeArgVRegs(allocator, &mfunc, cur_mblk, eo, p_ty, val_to_vreg, i128_pairs, &mod.types, &edge_vregs);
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
                        try appendEdgeArgVRegs(allocator, &mfunc, cur_mblk, eo, p_ty, val_to_vreg, i128_pairs, &mod.types, &then_vregs);
                    }

                    var else_vregs: std.ArrayList(mir.VReg) = .empty;
                    defer else_vregs.deinit(allocator);
                    for (else_edge.args.slice(module_mod.Operand, func.edge_arg_pool.items), else_hir.params.items) |eo, bp| {
                        const p_ty = func.values.items[bp.toIndex().?].ty;
                        try appendEdgeArgVRegs(allocator, &mfunc, cur_mblk, eo, p_ty, val_to_vreg, i128_pairs, &mod.types, &else_vregs);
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
                    for (ops, func.result_types.items, fn_sig.results, 0..) |rv_op, r_ty, loc, r_idx| {
                        var vr = try materializeOperand(&mfunc, cur_mblk, rv_op, r_ty, val_to_vreg, &mod.types);
                        if (target.abi == .apple_arm64 and func.cc == .c) {
                            const r_bits = intBitWidth(&mod.types, r_ty, target);
                            const r_ext = func.resultExt(r_idx);
                            if ((r_bits == 8 or r_bits == 16) and r_ext != .none) {
                                const ext_op: AArch64Op = switch (r_ext) {
                                    .signext => if (r_bits == 8) .sxtb32 else .sxth32,
                                    .zeroext => if (r_bits == 8) .uxtb32 else .uxth32,
                                    else => unreachable,
                                };
                                const ext_vr = try mfunc.newVReg(.gpr32);
                                _ = try mfunc.appendInst(cur_mblk, targetInst(ext_op, false), &.{
                                    .{ .kind = .{ .reg = .{ .vreg = ext_vr } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                                    .{ .kind = .{ .reg = .{ .vreg = vr } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                                });
                                vr = ext_vr;
                            }
                        }
                        try ret_mops.append(allocator, .{
                            .kind = .{ .reg = .{ .vreg = vr } },
                            .role = .use,
                            .constraint = .{ .fixed = loc.reg },
                        });
                    }
                    if (old_fpcr != mir.VReg.invalid) _ = try mfunc.appendInst(cur_mblk, targetInst(.default_nan_off, true), &.{vregUse(old_fpcr, .gpr64)});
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
                    const cases = extra.switch_data.cases.slice(module_mod.SwitchCase, func.switch_cases.items);
                    const scr_ty = func.values.items[ops[0].value.toIndex().?].ty;
                    const bits = intBitWidth(&mod.types, scr_ty, target);
                    if (bits > 64) return error.UnsupportedInstruction;
                    var sw: SwitchCtx = .{
                        .allocator = allocator,
                        .mfunc = &mfunc,
                        .mod = mod,
                        .func = func,
                        .block_map = block_map,
                        .val_to_vreg = val_to_vreg,
                        .i128_pairs = i128_pairs,
                        .cases = cases,
                        .default = extra.switch_data.default_edge,
                        .scr = val_to_vreg[ops[0].value.toIndex().?],
                        .is64 = bits == 64,
                    };
                    const list = try allocator.alloc(switch_lower.Case, cases.len);
                    defer allocator.free(list);
                    for (cases, list, 0..) |c, *l, k| l.* = .{ .value = switch_lower.pattern(c.value, bits) orelse return error.UnsupportedInstruction, .edge = @intCast(k) };
                    try switch_lower.lower(&sw, allocator, &mfunc, cur_mblk, list, opts.min_table_cases);
                },

                .trap => {
                    _ = try mfunc.appendInst(cur_mblk, .{ .op = .trap, .is_terminator = true, .has_side_effects = true }, &.{
                        .{ .kind = .{ .symbol = extra.trap_code }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                    });
                },

                .splat => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const res_ty = func.values.items[results[0].toIndex().?].ty;
                    if (mfunc.vregs.items[dst.toIndex().?] != .vec128) return error.UnsupportedInstruction;
                    const v_td = mod.types.get(res_ty).?.vec;
                    const elem_data = mod.types.get(v_td.elem).?;
                    const vec_sz = vecSizeForElemData(elem_data) orelse return error.UnsupportedInstruction;
                    const elem_v = try materializeOperand(&mfunc, cur_mblk, ops[0], v_td.elem, val_to_vreg, &mod.types);
                    const elem_rc = mfunc.vregs.items[elem_v.toIndex().?];
                    const aop: AArch64Op = if (elem_rc == .fp32 or elem_rc == .fp64) .vdup_fp else .vdup_gpr;
                    _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
                        .{ .kind = .{ .reg = .{ .vreg = elem_v } }, .role = .use, .constraint = .{ .any_in_class = elem_rc } },
                        .{ .kind = .{ .imm_u64 = @backingInt(vec_sz) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                    });
                },

                .extractlane => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const dst_rc = mfunc.vregs.items[dst.toIndex().?];
                    const vec_v = val_to_vreg[ops[0].value.toIndex().?];
                    const vec_ty = func.values.items[ops[0].value.toIndex().?].ty;
                    if (mfunc.vregs.items[vec_v.toIndex().?] != .vec128) return error.UnsupportedInstruction;
                    const v_td = mod.types.get(vec_ty).?.vec;
                    const elem_data = mod.types.get(v_td.elem).?;
                    const vec_sz = vecSizeForElemData(elem_data) orelse return error.UnsupportedInstruction;
                    const is_fp_elem = (elem_data == .f32 or elem_data == .f64);

                    if (ops[1] == .literal) {
                        const idx = ops[1].literal.int;
                        if (idx < 0 or idx >= v_td.lanes) {
                            _ = try mfunc.appendInst(cur_mblk, .{ .op = .trap, .has_side_effects = true }, &.{
                                .{ .kind = .{ .symbol = ids.SymbolId.invalid }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                            continue;
                        }
                        const aop: AArch64Op = if (is_fp_elem) .vextract_fp else .vextract_gpr;
                        _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                            .{ .kind = .{ .reg = .{ .vreg = vec_v } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                            .{ .kind = .{ .imm_u64 = @backingInt(vec_sz) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .imm_u64 = @intCast(idx) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                    } else {
                        const idx_v = val_to_vreg[ops[1].value.toIndex().?];
                        const idx_rc = mfunc.vregs.items[idx_v.toIndex().?];
                        const aop: AArch64Op = if (is_fp_elem) .vextract_dyn_fp else .vextract_dyn_gpr;
                        var mi = targetInst(aop, true);
                        mi.clobbers_flags = true;
                        _ = try mfunc.appendInst(cur_mblk, mi, &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                            .{ .kind = .{ .reg = .{ .vreg = vec_v } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                            .{ .kind = .{ .reg = .{ .vreg = idx_v } }, .role = .use, .constraint = .{ .any_in_class = idx_rc } },
                            .{ .kind = .{ .imm_u64 = @backingInt(vec_sz) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .imm_u64 = v_td.lanes }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                    }
                },

                .insertlane => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const vec_v = val_to_vreg[ops[0].value.toIndex().?];
                    const vec_ty = func.values.items[ops[0].value.toIndex().?].ty;
                    if (mfunc.vregs.items[dst.toIndex().?] != .vec128) return error.UnsupportedInstruction;
                    const v_td = mod.types.get(vec_ty).?.vec;
                    const elem_data = mod.types.get(v_td.elem).?;
                    const vec_sz = vecSizeForElemData(elem_data) orelse return error.UnsupportedInstruction;
                    const is_fp_elem = (elem_data == .f32 or elem_data == .f64);
                    const elem_v = try materializeOperand(&mfunc, cur_mblk, ops[1], v_td.elem, val_to_vreg, &mod.types);
                    const elem_rc = mfunc.vregs.items[elem_v.toIndex().?];

                    if (ops[2] == .literal) {
                        const idx = ops[2].literal.int;
                        if (idx < 0 or idx >= v_td.lanes) {
                            _ = try mfunc.appendInst(cur_mblk, .{ .op = .trap, .has_side_effects = true }, &.{
                                .{ .kind = .{ .symbol = ids.SymbolId.invalid }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            });
                            continue;
                        }
                        const aop: AArch64Op = if (is_fp_elem) .vins_fp else .vins_gpr;
                        _ = try mfunc.appendInst(cur_mblk, targetInst(aop, false), &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
                            .{ .kind = .{ .reg = .{ .vreg = vec_v } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                            .{ .kind = .{ .reg = .{ .vreg = elem_v } }, .role = .use, .constraint = .{ .any_in_class = elem_rc } },
                            .{ .kind = .{ .imm_u64 = @backingInt(vec_sz) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .imm_u64 = @intCast(idx) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                    } else {
                        const idx_v = val_to_vreg[ops[2].value.toIndex().?];
                        const idx_rc = mfunc.vregs.items[idx_v.toIndex().?];
                        const aop: AArch64Op = if (is_fp_elem) .vins_dyn_fp else .vins_dyn_gpr;
                        var mi = targetInst(aop, true);
                        mi.clobbers_flags = true;
                        _ = try mfunc.appendInst(cur_mblk, mi, &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
                            .{ .kind = .{ .reg = .{ .vreg = vec_v } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                            .{ .kind = .{ .reg = .{ .vreg = elem_v } }, .role = .use, .constraint = .{ .any_in_class = elem_rc } },
                            .{ .kind = .{ .reg = .{ .vreg = idx_v } }, .role = .use, .constraint = .{ .any_in_class = idx_rc } },
                            .{ .kind = .{ .imm_u64 = @backingInt(vec_sz) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                            .{ .kind = .{ .imm_u64 = v_td.lanes }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                    }
                },

                .shuffle => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    if (mfunc.vregs.items[dst.toIndex().?] != .vec128) return error.UnsupportedInstruction;
                    const va = val_to_vreg[ops[0].value.toIndex().?];
                    const vb = val_to_vreg[ops[1].value.toIndex().?];
                    if (mfunc.vregs.items[va.toIndex().?] != .vec128 or mfunc.vregs.items[vb.toIndex().?] != .vec128) {
                        return error.UnsupportedInstruction;
                    }
                    const res_ty = func.values.items[results[0].toIndex().?].ty;
                    const v_td = mod.types.get(res_ty).?.vec;
                    const vec_sz = vecSizeForElemData(mod.types.get(v_td.elem).?) orelse return error.UnsupportedInstruction;
                    const mask = extra.shuffle_mask.slice(u32, func.shuffle_indices.items);
                    var pack_lo: u64 = 0;
                    var pack_hi: u64 = 0;
                    for (mask, 0..) |m_idx, i| {
                        const byte_v: u64 = @intCast(m_idx & 0xff);
                        if (i < 8) {
                            pack_lo |= byte_v << @intCast(i * 8);
                        } else {
                            pack_hi |= byte_v << @intCast((i - 8) * 8);
                        }
                    }
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.vshuffle128, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
                        .{ .kind = .{ .reg = .{ .vreg = va } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                        .{ .kind = .{ .reg = .{ .vreg = vb } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                        .{ .kind = .{ .imm_u64 = @backingInt(vec_sz) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        .{ .kind = .{ .imm_u64 = pack_lo }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .imm_u64 = pack_hi }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                },

                .vselect => {
                    if (ops.len != 3 or ops[0] != .value or ops[1] != .value or ops[2] != .value) return error.UnsupportedInstruction;
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const m = val_to_vreg[ops[0].value.toIndex().?];
                    const a = val_to_vreg[ops[1].value.toIndex().?];
                    const b = val_to_vreg[ops[2].value.toIndex().?];
                    if (mfunc.vregs.items[dst.toIndex().?] != .vec128 or mfunc.vregs.items[m.toIndex().?] != .vec128) return error.UnsupportedInstruction;
                    // M05P/A64Q2: vselect(mask, a, 0) -> vand(mask, a) (integer splat 0 only, never -0.0).
                    if (addr_fold.splatIntConstOf(func, ops[2])) |cv| {
                        if (cv == 0) {
                            _ = try mfunc.appendInst(cur_mblk, targetInst(.vand, false), &.{
                                .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
                                .{ .kind = .{ .reg = .{ .vreg = m } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                                .{ .kind = .{ .reg = .{ .vreg = a } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                                immOp(@backingInt(encoder.VecSize.b16)),
                            });
                            continue;
                        }
                    }
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.vbsl, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
                        .{ .kind = .{ .reg = .{ .vreg = m } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                        .{ .kind = .{ .reg = .{ .vreg = a } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                        .{ .kind = .{ .reg = .{ .vreg = b } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                    });
                },

                .reduce_any, .reduce_all => {
                    if (!isMaskValue(func, &mod.types, ops[0])) return error.UnsupportedInstruction;
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const src = val_to_vreg[ops[0].value.toIndex().?];
                    var mi = targetInst(if (hir_op == .reduce_any) .vmask_any else .vmask_all, false);
                    mi.clobbers_flags = true;
                    _ = try mfunc.appendInst(cur_mblk, mi, &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                        .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                    });
                },

                .reduce_and, .reduce_or, .reduce_xor, .reduce_mul, .reduce_min_s, .reduce_min_u, .reduce_max_s, .reduce_max_u => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const dst_rc = mfunc.vregs.items[dst.toIndex().?];
                    const src = val_to_vreg[ops[0].value.toIndex().?];
                    const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                    if (mfunc.vregs.items[src.toIndex().?] != .vec128) return error.UnsupportedInstruction;
                    const elem_data = mod.types.get(mod.types.get(src_ty).?.vec.elem).?;
                    if (elem_data != .i8 and elem_data != .i16 and elem_data != .i32 and elem_data != .i64) return error.UnsupportedInstruction;
                    const vec_sz = vecSizeForElemData(elem_data) orelse return error.UnsupportedInstruction;
                    const kind: VecIntReduce = switch (hir_op) {
                        .reduce_and => .and_,
                        .reduce_or => .or_,
                        .reduce_xor => .xor,
                        .reduce_mul => .mul,
                        .reduce_min_s => .min_s,
                        .reduce_min_u => .min_u,
                        .reduce_max_s => .max_s,
                        .reduce_max_u => .max_u,
                        else => unreachable,
                    };
                    var mi = targetInst(.vreduce_int, false);
                    mi.clobbers_flags = true;
                    _ = try mfunc.appendInst(cur_mblk, mi, &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                        .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                        .{ .kind = .{ .imm_u64 = @as(u64, @backingInt(kind)) | (@as(u64, @backingInt(vec_sz)) << 8) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                    });
                },

                .reduce_add => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const dst_rc = mfunc.vregs.items[dst.toIndex().?];
                    const src = val_to_vreg[ops[0].value.toIndex().?];
                    const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                    if (mfunc.vregs.items[src.toIndex().?] != .vec128) return error.UnsupportedInstruction;
                    const elem_data = mod.types.get(mod.types.get(src_ty).?.vec.elem).?;
                    const vec_sz = vecSizeForElemData(elem_data) orelse return error.UnsupportedInstruction;
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.vreduce_add, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                        .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                        .{ .kind = .{ .imm_u64 = @backingInt(vec_sz) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                    });
                },

                .reduce_fadd, .reduce_fmul, .reduce_fmin, .reduce_fmax => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const dst_rc = mfunc.vregs.items[dst.toIndex().?];
                    const src = val_to_vreg[ops[0].value.toIndex().?];
                    if (mfunc.vregs.items[src.toIndex().?] != .vec128) return error.UnsupportedInstruction;
                    const kind_imm: u64 = switch (hir_op) {
                        .reduce_fadd => 0,
                        .reduce_fmul => 1,
                        .reduce_fmin => 2,
                        .reduce_fmax => 3,
                        else => unreachable,
                    };
                    const is64_elem = (dst_rc == .fp64);
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.vreduce_fstrict, false), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                        .{ .kind = .{ .reg = .{ .vreg = src } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
                        .{ .kind = .{ .imm_u64 = @intFromBool(is64_elem) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        .{ .kind = .{ .imm_u64 = kind_imm }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                    });
                },

                .fence => {
                    const ord = extra.atomic_attrs.order;
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.fence, true), &.{
                        .{ .kind = .{ .imm_u64 = @backingInt(ord) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                    });
                },

                .atomic_load => {
                    const attrs = extra.atomic_attrs;
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const dst_rc = mfunc.vregs.items[dst.toIndex().?];
                    const ptr_vr = val_to_vreg[ops[0].value.toIndex().?];
                    const sz_log2: u64 = switch (mod.types.get(inst.ty).?) {
                        .i8 => 0,
                        .i16 => 1,
                        .i32 => 2,
                        .i64 => 3,
                        else => return error.UnsupportedInstruction,
                    };
                    const meta_imm: u64 = sz_log2 | (@as(u64, @backingInt(attrs.order)) << 4);
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.atomic_load, true), &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .any_in_class = dst_rc } },
                        .{ .kind = .{ .reg = .{ .vreg = ptr_vr } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .imm_u64 = meta_imm }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                    });
                },

                .atomic_store => {
                    const attrs = extra.atomic_attrs;
                    const ptr_vr = val_to_vreg[ops[0].value.toIndex().?];
                    const val_vr = val_to_vreg[ops[1].value.toIndex().?];
                    const val_rc = mfunc.vregs.items[val_vr.toIndex().?];
                    const val_ty = func.values.items[ops[1].value.toIndex().?].ty;
                    const sz_log2: u64 = switch (mod.types.get(val_ty).?) {
                        .i8 => 0,
                        .i16 => 1,
                        .i32 => 2,
                        .i64 => 3,
                        else => return error.UnsupportedInstruction,
                    };
                    const meta_imm: u64 = sz_log2 | (@as(u64, @backingInt(attrs.order)) << 4);
                    _ = try mfunc.appendInst(cur_mblk, targetInst(.atomic_store, true), &.{
                        .{ .kind = .{ .reg = .{ .vreg = ptr_vr } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = val_vr } }, .role = .use, .constraint = .{ .any_in_class = val_rc } },
                        .{ .kind = .{ .imm_u64 = meta_imm }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                    });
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
                    const attrs = extra.atomic_attrs;
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const dst_rc = mfunc.vregs.items[dst.toIndex().?];
                    const ptr_vr = val_to_vreg[ops[0].value.toIndex().?];
                    const val_vr = val_to_vreg[ops[1].value.toIndex().?];
                    const val_rc = mfunc.vregs.items[val_vr.toIndex().?];
                    const val_ty = func.values.items[ops[1].value.toIndex().?].ty;
                    const sz_log2: u64 = switch (mod.types.get(val_ty).?) {
                        .i8 => 0,
                        .i16 => 1,
                        .i32 => 2,
                        .i64 => 3,
                        else => return error.UnsupportedInstruction,
                    };
                    const rmw_kind: u64 = switch (hir_op) {
                        .atomic_rmw_xchg => 0,
                        .atomic_rmw_add => 1,
                        .atomic_rmw_sub => 2,
                        .atomic_rmw_and => 3,
                        .atomic_rmw_or => 4,
                        .atomic_rmw_xor => 5,
                        .atomic_rmw_min_s => 6,
                        .atomic_rmw_min_u => 7,
                        .atomic_rmw_max_s => 8,
                        .atomic_rmw_max_u => 9,
                        else => unreachable,
                    };
                    const meta_imm: u64 = rmw_kind | (sz_log2 << 4) | (@as(u64, @backingInt(attrs.order)) << 8) | (@as(u64, @intFromBool(features.lse)) << 12);
                    var rmw_inst = targetInst(.atomic_rmw, true);
                    rmw_inst.clobbers_flags = true;
                    _ = try mfunc.appendInst(cur_mblk, rmw_inst, &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .early_clobber_def, .constraint = .{ .any_in_class = dst_rc } },
                        .{ .kind = .{ .reg = .{ .vreg = ptr_vr } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = val_vr } }, .role = .use, .constraint = .{ .any_in_class = val_rc } },
                        .{ .kind = .{ .imm_u64 = meta_imm }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = try mfunc.newVReg(.gpr64) } }, .role = .early_clobber_def, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = try mfunc.newVReg(.gpr64) } }, .role = .early_clobber_def, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                },

                .atomic_cmpxchg, .atomic_cmpxchg_weak => {
                    const attrs = extra.atomic_attrs;
                    const dst_obs = val_to_vreg[results[0].toIndex().?];
                    const dst_obs_rc = mfunc.vregs.items[dst_obs.toIndex().?];
                    const dst_ok = val_to_vreg[results[1].toIndex().?];
                    const ptr_vr = val_to_vreg[ops[0].value.toIndex().?];
                    const exp_vr = val_to_vreg[ops[1].value.toIndex().?];
                    const des_vr = val_to_vreg[ops[2].value.toIndex().?];
                    const val_ty = func.values.items[ops[1].value.toIndex().?].ty;
                    const sz_log2: u64 = switch (mod.types.get(val_ty).?) {
                        .i8 => 0,
                        .i16 => 1,
                        .i32 => 2,
                        .i64 => 3,
                        else => return error.UnsupportedInstruction,
                    };
                    const is_weak: u64 = if (hir_op == .atomic_cmpxchg_weak) 1 else 0;
                    const fail_ord = attrs.failure_order orelse .relaxed;
                    const meta_imm: u64 = is_weak | (sz_log2 << 1) | (@as(u64, @backingInt(attrs.order)) << 4) | (@as(u64, @backingInt(fail_ord)) << 8) | (@as(u64, @intFromBool(features.lse)) << 12);
                    var cas_inst = targetInst(.atomic_cmpxchg, true);
                    cas_inst.clobbers_flags = true;
                    _ = try mfunc.appendInst(cur_mblk, cas_inst, &.{
                        .{ .kind = .{ .reg = .{ .vreg = dst_obs } }, .role = .early_clobber_def, .constraint = .{ .any_in_class = dst_obs_rc } },
                        .{ .kind = .{ .reg = .{ .vreg = dst_ok } }, .role = .early_clobber_def, .constraint = .{ .any_in_class = .gpr32 } },
                        .{ .kind = .{ .reg = .{ .vreg = ptr_vr } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .reg = .{ .vreg = exp_vr } }, .role = .use, .constraint = .{ .any_in_class = dst_obs_rc } },
                        .{ .kind = .{ .reg = .{ .vreg = des_vr } }, .role = .use, .constraint = .{ .any_in_class = dst_obs_rc } },
                        .{ .kind = .{ .imm_u64 = meta_imm }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                },

                else => return error.UnsupportedInstruction,
            }
        }
    }

    mir.verifyMir(&mfunc, .{}) catch return error.MirVerifyFailed;
    mfunc.cur_loc = 0;
    try roots.finish(&mfunc);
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
        \\func @wide_mem(%out: ptr, %a_ptr: ptr, %b_ptr: ptr) -> i16 {
        \\entry:
        \\    %a = load.i128 %a_ptr [align(16)]
        \\    %b = load.i128 %b_ptr [align(16)]
        \\    %r = add %a, %b
        \\    store %out, %r [align(16)]
        \\    %f = const.f16 1.5
        \\    %s = fpext.f32 %f
        \\    %bf = fptrunc.bf16 %s
        \\    %bits = bitcast.i16 %bf
        \\    ret %bits
        \\}
        \\func @unsupported_f128(%p: ptr) -> void {
        \\entry:
        \\    %q = load.f128 %p [align(16)]
        \\    ret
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

    var mf_wide = try selectFunction(std.testing.allocator, t, f, &mod, &mod.functions.items[2]);
    defer mf_wide.deinit();
    try mir.verifyMir(&mf_wide, .{});

    // Unsupported f128 cleanly rejected.
    try std.testing.expectError(
        error.UnsupportedInstruction,
        selectFunction(std.testing.allocator, t, f, &mod, &mod.functions.items[3]),
    );
}

fn countAArch64Op(mf: *const mir.MFunction, aop: AArch64Op) usize {
    var count: usize = 0;
    const raw = @backingInt(aop);
    for (mf.insts.items) |inst| {
        if (inst.op == .target_op and inst.target_opcode == raw) count += 1;
    }
    return count;
}

fn expectAArch64OpFreshDef(mf: *const mir.MFunction, aop: AArch64Op) !void {
    const raw = @backingInt(aop);
    var found: usize = 0;
    for (mf.insts.items) |inst| {
        if (inst.op != .target_op or inst.target_opcode != raw) continue;
        const ops = inst.operands.slice(mir.MOperand, mf.operand_pool.items);
        try std.testing.expect(ops.len >= 2);
        try std.testing.expect(ops[0].kind == .reg and ops[0].kind.reg == .vreg);
        try std.testing.expect(ops[1].kind == .reg and ops[1].kind.reg == .vreg);
        try std.testing.expect(!mir.VReg.eql(ops[0].kind.reg.vreg, ops[1].kind.reg.vreg));
        found += 1;
    }
    try std.testing.expect(found > 0);
}

test "aarch64 narrow ABI signext/zeroext and bool not lowering" {
    const context = @import("../../core/context.zig");
    const diag = @import("../../core/diag.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @arm64_abi_ext_test
        \\extern func @ext_s(%a: i8 [signext], %b: i16 [signext]) -> i8 [signext] [cc(c)]
        \\extern func @ext_u(%a: i8 [zeroext], %b: i16 [zeroext]) -> i16 [zeroext] [cc(c)]
        \\func @ext_n(%a: i8, %b: i16) -> i8 [cc(c)] {
        \\entry:
        \\    ret %a
        \\}
        \\func @ret_s8(%x: i8 [signext]) -> i8 [signext] [cc(c), export] {
        \\entry:
        \\    ret %x
        \\}
        \\func @ret_s16(%x: i16 [signext]) -> i16 [signext] [cc(c), export] {
        \\entry:
        \\    ret %x
        \\}
        \\func @ret_u8(%x: i8 [zeroext]) -> i8 [zeroext] [cc(c), export] {
        \\entry:
        \\    ret %x
        \\}
        \\func @ret_none(%x: i8) -> i8 [cc(c)] {
        \\entry:
        \\    ret %x
        \\}
        \\func @call_s(%a: i8 [signext], %b: i16 [signext]) -> i8 [signext] [cc(c), export] {
        \\entry:
        \\    %r = call @ext_s(%a, %b)
        \\    ret %r
        \\}
        \\func @call_u(%a: i8 [zeroext], %b: i16 [zeroext]) -> i16 [zeroext] [cc(c), export] {
        \\entry:
        \\    %r = call @ext_u(%a, %b)
        \\    ret %r
        \\}
        \\func @call_n(%a: i8, %b: i16) -> i8 [cc(c)] {
        \\entry:
        \\    %r = call @ext_n(%a, %b)
        \\    ret %r
        \\}
        \\func @bnot_bool(%a: bool) -> bool [cc(c), export] {
        \\entry:
        \\    %r = not %a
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

    const mac_t = target_mod.Target.aarch64_macos;
    const mac_f = features_mod.AArch64Features.appleBaseline();
    const lin_t = target_mod.Target.aarch64_linux;
    const lin_f = features_mod.AArch64Features.linuxBaseline();

    // Functions 0..1 are extern decls; 2=ext_n, 3=ret_s8, 4=ret_s16, 5=ret_u8, 6=ret_none,
    // 7=call_s, 8=call_u, 9=call_n, 10=bnot_bool.
    {
        var mf = try selectFunction(std.testing.allocator, mac_t, mac_f, &mod, &mod.functions.items[3]);
        defer mf.deinit();
        try std.testing.expectEqual(@as(usize, 1), countAArch64Op(&mf, .sxtb32));
        try expectAArch64OpFreshDef(&mf, .sxtb32);
        // Entry param is re-zero-extended to preserve HIR's internal invariant even with [signext].
        try std.testing.expectEqual(@as(usize, 1), countAArch64Op(&mf, .uxtb32));
        var mf_lin = try selectFunction(std.testing.allocator, lin_t, lin_f, &mod, &mod.functions.items[3]);
        defer mf_lin.deinit();
        try std.testing.expectEqual(@as(usize, 0), countAArch64Op(&mf_lin, .sxtb32));
        try std.testing.expectEqual(@as(usize, 1), countAArch64Op(&mf_lin, .uxtb32));
    }
    {
        var mf = try selectFunction(std.testing.allocator, mac_t, mac_f, &mod, &mod.functions.items[4]);
        defer mf.deinit();
        try std.testing.expectEqual(@as(usize, 1), countAArch64Op(&mf, .sxth32));
        try expectAArch64OpFreshDef(&mf, .sxth32);
        var mf_lin = try selectFunction(std.testing.allocator, lin_t, lin_f, &mod, &mod.functions.items[4]);
        defer mf_lin.deinit();
        try std.testing.expectEqual(@as(usize, 0), countAArch64Op(&mf_lin, .sxth32));
    }
    {
        var mf = try selectFunction(std.testing.allocator, mac_t, mac_f, &mod, &mod.functions.items[5]);
        defer mf.deinit();
        // 1 for entry param zero-ext + 1 for explicit [zeroext] ret.
        try std.testing.expectEqual(@as(usize, 2), countAArch64Op(&mf, .uxtb32));
        var mf_lin = try selectFunction(std.testing.allocator, lin_t, lin_f, &mod, &mod.functions.items[5]);
        defer mf_lin.deinit();
        // Linux only has entry param zero-ext, no [zeroext] ret ext.
        try std.testing.expectEqual(@as(usize, 1), countAArch64Op(&mf_lin, .uxtb32));
    }
    {
        var mf = try selectFunction(std.testing.allocator, mac_t, mac_f, &mod, &mod.functions.items[6]);
        defer mf.deinit();
        try std.testing.expectEqual(@as(usize, 0), countAArch64Op(&mf, .sxtb32));
        try std.testing.expectEqual(@as(usize, 1), countAArch64Op(&mf, .uxtb32)); // entry only
    }
    {
        var mf = try selectFunction(std.testing.allocator, mac_t, mac_f, &mod, &mod.functions.items[7]);
        defer mf.deinit();
        // 1 for call arg %a + 1 for [signext] ret %r.
        try std.testing.expectEqual(@as(usize, 2), countAArch64Op(&mf, .sxtb32));
        try expectAArch64OpFreshDef(&mf, .sxtb32);
        try std.testing.expectEqual(@as(usize, 1), countAArch64Op(&mf, .sxth32));
        try expectAArch64OpFreshDef(&mf, .sxth32);
        // Incoming C narrow return zero-extended with uxtb32 (entry has 1 uxtb32 + call result has 1).
        try std.testing.expectEqual(@as(usize, 2), countAArch64Op(&mf, .uxtb32));
        var mf_lin = try selectFunction(std.testing.allocator, lin_t, lin_f, &mod, &mod.functions.items[7]);
        defer mf_lin.deinit();
        try std.testing.expectEqual(@as(usize, 0), countAArch64Op(&mf_lin, .sxtb32));
        try std.testing.expectEqual(@as(usize, 0), countAArch64Op(&mf_lin, .sxth32));
        try std.testing.expectEqual(@as(usize, 2), countAArch64Op(&mf_lin, .uxtb32));
    }
    {
        var mf = try selectFunction(std.testing.allocator, mac_t, mac_f, &mod, &mod.functions.items[8]);
        defer mf.deinit();
        // entry uxtb32 + call arg uxtb32 = 2; entry uxth32 + call arg uxth32 + call result uxth32 + ret uxth32 = 4.
        try std.testing.expectEqual(@as(usize, 2), countAArch64Op(&mf, .uxtb32));
        try std.testing.expectEqual(@as(usize, 4), countAArch64Op(&mf, .uxth32));
    }
    {
        var mf = try selectFunction(std.testing.allocator, mac_t, mac_f, &mod, &mod.functions.items[9]);
        defer mf.deinit();
        try std.testing.expectEqual(@as(usize, 0), countAArch64Op(&mf, .sxtb32));
        try std.testing.expectEqual(@as(usize, 0), countAArch64Op(&mf, .sxth32));
        // entry uxtb32 + call result uxtb32 (no extra arg ext for .none).
        try std.testing.expectEqual(@as(usize, 2), countAArch64Op(&mf, .uxtb32));
        try std.testing.expectEqual(@as(usize, 1), countAArch64Op(&mf, .uxth32));
    }
    {
        var mf = try selectFunction(std.testing.allocator, mac_t, mac_f, &mod, &mod.functions.items[10]);
        defer mf.deinit();
        try std.testing.expectEqual(@as(usize, 1), countAArch64Op(&mf, .eor32));
        try std.testing.expectEqual(@as(usize, 0), countAArch64Op(&mf, .mvn32));
    }
}

test "M05P/A64Q2 selector mul strength reduction, vselect zero, and subword icmp imm" {
    const context = @import("../../core/context.zig");
    const diag = @import("../../core/diag.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @a64q2_sel
        \\func @mul_pow2(%x: i64) -> i64 {
        \\entry:
        \\  %r = mul %x, 32
        \\  ret %r
        \\}
        \\func @mul_17(%x: i64) -> i64 {
        \\entry:
        \\  %r = mul %x, 17
        \\  ret %r
        \\}
        \\func @mul_7(%x: i64) -> i64 {
        \\entry:
        \\  %r = mul %x, 7
        \\  ret %r
        \\}
        \\func @vsel_zero(%a: vec<4, i32>, %b: vec<4, i32>) -> vec<4, i32> {
        \\entry:
        \\  %m = icmp.sgt %a, %b
        \\  %z = splat.vec<4, i32> 0
        \\  %r = vselect %m, %a, %z
        \\  ret %r
        \\}
        \\func @i8_eq_255(%x: i8) -> bool {
        \\entry:
        \\  %r = icmp.eq %x, 255
        \\  ret %r
        \\}
        \\func @i8_slt_neg(%x: i8) -> bool {
        \\entry:
        \\  %r = icmp.slt %x, 255
        \\  ret %r
        \\}
    ;
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    const mac_t = target_mod.Target.aarch64_macos;
    const mac_f = features_mod.AArch64Features.appleBaseline();

    // mul *32 -> shift_imm; mul *17 -> alu_shift64; mul *7 -> mul64.
    {
        var mf = try selectFunction(std.testing.allocator, mac_t, mac_f, &mod, &mod.functions.items[0]);
        defer mf.deinit();
        try std.testing.expectEqual(@as(usize, 1), countAArch64Op(&mf, .shift_imm));
        try std.testing.expectEqual(@as(usize, 0), countAArch64Op(&mf, .mul64));
    }
    {
        var mf = try selectFunction(std.testing.allocator, mac_t, mac_f, &mod, &mod.functions.items[1]);
        defer mf.deinit();
        try std.testing.expectEqual(@as(usize, 1), countAArch64Op(&mf, .alu_shift64));
        try std.testing.expectEqual(@as(usize, 0), countAArch64Op(&mf, .mul64));
    }
    {
        var mf = try selectFunction(std.testing.allocator, mac_t, mac_f, &mod, &mod.functions.items[2]);
        defer mf.deinit();
        try std.testing.expectEqual(@as(usize, 1), countAArch64Op(&mf, .mul64));
    }
    // vselect(m, a, splat 0) -> vand (no vbsl).
    {
        var mf = try selectFunction(std.testing.allocator, mac_t, mac_f, &mod, &mod.functions.items[3]);
        defer mf.deinit();
        try std.testing.expectEqual(@as(usize, 1), countAArch64Op(&mf, .vand));
        try std.testing.expectEqual(@as(usize, 0), countAArch64Op(&mf, .vbsl));
    }
    // i8 icmp_eq 255 -> cmp_set_imm32 with imm=255, cmn=0 (NOT -1).
    {
        var mf = try selectFunction(std.testing.allocator, mac_t, mac_f, &mod, &mod.functions.items[4]);
        defer mf.deinit();
        try std.testing.expectEqual(@as(usize, 1), countAArch64Op(&mf, .cmp_set_imm32));
        for (mf.insts.items, 0..) |inst, i| {
            if (inst.op == .target_op and inst.target_opcode == @backingInt(AArch64Op.cmp_set_imm32)) {
                const ops = mf.instOperands(@fromBackingInt(@intCast(i)));
                try std.testing.expectEqual(@as(u64, 255), ops[2].kind.imm_u64);
                try std.testing.expectEqual(@as(u64, 0), ops[4].kind.imm_u64);
            }
        }
    }
    // i8 icmp_slt stays cmp_set32 (signed subword comparison must not mis-fold).
    {
        var mf = try selectFunction(std.testing.allocator, mac_t, mac_f, &mod, &mod.functions.items[5]);
        defer mf.deinit();
        try std.testing.expectEqual(@as(usize, 0), countAArch64Op(&mf, .cmp_set_imm32));
        try std.testing.expectEqual(@as(usize, 1), countAArch64Op(&mf, .cmp_set32));
    }
}

test "P6.R11 selection: constant rotates, bit fields and extensions of already clear registers" {
    const context = @import("../../core/context.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");
    const diag = @import("../../core/diag.zig");
    const alloc = std.testing.allocator;
    // `clean` passes only loaded or computed 32-bit values to the parameter, `dirty` a truncation.
    for ([_]struct { arg: []const u8, extends: usize }{ .{ .arg = "%u", .extends = 0 }, .{ .arg = "%t", .extends = 1 } }) |c| {
        const src = try std.fmt.allocPrintSentinel(alloc,
            \\hir 0.1
            \\module @t
            \\func @f(%x: i64, %p: ptr) -> i64 {{
            \\entry:
            \\    %r = rotl %x, 7
            \\    %s = lshr %r, 8
            \\    %f = and %s, 127
            \\    %t = trunc.i32 %x
            \\    %u = load.i32 %p [align(4)]
            \\    jump loop({s}, %f)
            \\loop(%i: i32, %a: i64):
            \\    %w = zext.i64 %i
            \\    %b = add %a, %w
            \\    %j = lshr %i, 1
            \\    %g = icmp.ne %j, 0
            \\    branch %g, loop(%j, %b), done
            \\done:
            \\    ret %b
            \\}}
        , .{c.arg}, 0);
        defer alloc.free(src);
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 8);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        const tgt = target_mod.Target.aarch64_macos;
        var mf = try selectFunction(alloc, tgt, features_mod.TargetFeatures.baselineFor(tgt).aarch64, &mod, &mod.functions.items[0]);
        defer mf.deinit();
        try std.testing.expectEqual(c.extends, countAArch64Op(&mf, .uxtw64));
        try std.testing.expectEqual(@as(usize, 0), countAArch64Op(&mf, .ror64));
        try std.testing.expectEqual(@as(usize, 0), countAArch64Op(&mf, .and_imm64));
        try std.testing.expectEqual(@as(usize, 4), countAArch64Op(&mf, .shift_imm)); // ror, lsr, ubfx, lsr
    }
}
