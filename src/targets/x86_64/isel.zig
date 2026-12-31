//! x86-64 instruction selection: verified HIR -> shared register-allocatable MIR (H04).
//!
//! Every SSA value gets a virtual register; the shared allocator (`mir/regalloc.zig`, described by
//! `mir/reginfo.zig`) assigns GPR/XMM registers and inserts spills, and `mir_emit.zig` encodes the
//! result. Integer values keep the legacy invariant: 8/16-bit and bool values are zero-extended to
//! 32 bits; 32-bit values live in the low half of the register.
//!
//! A function using an operation this selector does not yet cover is rejected with
//! `error.MirUnsupported`; the AOT driver then uses the stack-slot backend in `codegen.zig`
//! for that function. Coverage grows until the stack-slot path is gone (ROADMAP H04).
const std = @import("std");
const ids = @import("../../core/ids.zig");
const types = @import("../../hir/types.zig");
const opcodes = @import("../../hir/opcodes.zig");
const module_mod = @import("../../hir/module.zig");
const target_mod = @import("../../target/target.zig");
const layout_mod = @import("../../target/layout.zig");
const fp_canon = @import("../../target/fp_canon.zig");
const div_facts_mod = @import("../../opt/div_facts.zig");
const addr_fold = @import("../../target/addr_fold.zig");
const vec_const = @import("../../target/vec_const.zig");
const wide_int = @import("../../target/wide_int.zig");
const mir_emit = @import("mir_emit.zig");
const wide_mask = @import("../../target/wide_mask.zig");
const pair_fold = @import("../../target/pair_fold.zig");
const carry_link = @import("../../mir/carry_link.zig");
const math_helpers = @import("../../target/math_helpers.zig");
const features_mod = @import("../../target/features.zig");
const mir = @import("../../mir/mir.zig");
const roots_mod = @import("../../mir/roots.zig");
const jump_thread = @import("../../mir/jump_thread.zig");
const switch_lower = @import("../../mir/switch_lower.zig");
const RegInfo = @import("../../mir/reginfo.zig").RegInfo;
const abi = @import("abi.zig");
const encoder = @import("encoder.zig");

pub const SelectError = error{
    ModuleNotVerified,
    UnsupportedTarget,
    FunctionIsDeclaration,
    /// The function needs an operation the MIR path does not cover yet (not a HIR error).
    MirUnsupported,
    /// The signature has no representation in the target calling convention.
    UnsupportedAbiSignature,
    UnsupportedTailCall,
    LayoutOverflow,
    IdOverflow,
    OutOfMemory,
};

/// x86-64 target opcodes carried in `MInst.target_opcode` (with `op = .target_op`).
pub const X86Op = enum(u16) {
    /// [def dst, use a, use b, imm AluKind, imm bits]
    alu,
    /// [early_clobber_def dst, use a, use count, imm ShiftKind, imm bits]; clobbers rcx.
    shift,
    /// P6.U1, BMI2: [def dst, use a, use count, imm ShiftKind (no rotate), imm bits (32|64)].
    shiftx,
    /// P6.U1: a constant vector (`vec_const.Packed`). [def dst, early_clobber_def gpr, imm bytes of the
    /// lanes, imm lane size | signed << 8 | pmovx << 9 | ymm << 10, early_clobber_def tmp];
    /// with 1 << 11 every 64 bits of the vector are the first immediate
    vconst,
    /// [def dst(gpr32), use a, use b, imm Cond, imm bits, imm signed]
    cmp_set,
    /// [def dst, use cond(gpr32), use t, use f, imm bits]
    select,
    /// [def dst, use src, imm ExtKind]
    ext,
    /// [early_clobber_def dst, use a, use b, imm DivKind, imm bits, imm div_facts.Fact]; clobbers rax, rdx.
    divrem,
    /// P6.R6: quotient and remainder of one divide. [def quotient fixed rax, early_clobber_def
    /// remainder, use a, use b, imm DivKind (sdiv|udiv), imm bits, imm div_facts.Fact]; clobbers rax, rdx.
    divrem_both,
    /// P6.X: [early_clobber_def quotient, use high, use low, use divisor] of 128 by 64 bits, high below
    /// divisor; clobbers rax, rdx.
    div_step,
    /// [def dst, use a, imm UnaryKind, imm bits]
    unary,
    /// P6.R11: high half of an i128 `add` (`sub`: early_clobber_def dst).
    /// [def dst, use a, use b | imm 0, use x, use y, imm sub]: a + b + (x <u y), or a - b - (x <u y).
    carry,
    /// P6.R14 link of a carry chain. [def sum (`sub` with a register b: early_clobber_def),
    /// early_clobber_def carry | imm 0, use a, use b | imm, use carry in | imm 0, imm carry_link.Mode]:
    /// a + b + carry in, or a - b - carry in.
    add_carry,
    /// [def dst(gpr32), use a_lo, use a_hi, use b_lo, use b_hi, imm Cond (b|ae|l|ge), early_clobber_def t]:
    /// i128 order compare.
    cmp128,
    /// [early_clobber_def dst, use a, early_clobber_def t1, imm BitKind, imm bits, imm feature bits]
    bitcount,
    /// [use cond]: trap unless cond.
    guard,
    /// [early_clobber_def dst, early_clobber_def flag, use a, use b, early_clobber_def t, imm OvfKind, imm bits,
    ///  imm signed, imm trap]; clobbers rax, rdx for unsigned 64-bit mul.
    ovf,
    /// [early_clobber_def lo, early_clobber_def hi, use a, use b]: unsigned 64x64 -> 128 multiply
    /// (`mul` into rdx:rax); clobbers rax, rdx.
    mul_wide,
    /// [def hi fixed rdx, use a, use b, imm signed]: high 64 bits of the 64x64 product; clobbers rax, rdx.
    mul_high,
    /// [def dst, use ptr, imm MemSize]
    load,
    /// [use ptr, use value, imm MemSize]
    store,
    /// P6.R8: `store` of a constant that fits a sign-extended imm32: [use ptr, imm v, imm MemSize].
    store_imm,
    /// [def dst, frame_slot]: address of a frame object.
    lea_frame,
    /// [def dst, symbol]: RIP-relative symbol address.
    lea_sym,
    /// [def dst, symbol, imm ELF | extern << 1]: address of a thread-local variable without a call.
    addr_tls,
    /// [def dst, imm caller offset, imm MemSize]: incoming stack argument at [rbp + 16 + offset].
    load_in_stack,
    /// [use value, imm offset, imm MemSize]: outgoing stack argument at [rsp + offset].
    store_out_stack,
    /// Same for the arguments of our own caller, which a `tailcall` replaces: at [rbp + 16 + offset].
    store_in_stack,
    /// [def dst(fp), early_clobber_def t(gpr64), imm bits, imm is64]
    fconst,
    /// [def|early_clobber_def dst, use a, use b, imm FBinKind, imm is64] (sub/div: early-clobber)
    fbin,
    /// [early_clobber_def dst, use a, early_clobber_def t(gpr64), early_clobber_def tx(fp), imm FUnaryKind, imm is64]
    funary,
    /// P6.W3: [def dst, use a, use mask, imm flip, imm is64]: the sign bit flipped, or `a & mask`; the
    /// mask is an `fconst`, which can leave a loop.
    fsign,
    /// [def dst, use a, use b, early_clobber_def g, imm FMinMaxKind, imm is64]
    fminmax,
    /// [def dst, use a, imm SSE4.1 rounding immediate, imm is64]
    fround,
    /// [def dst, use a, use b, use c, imm is64]: dst = a * b + c (single rounding)
    fma,
    /// [def dst(gpr32), use a, use b, early_clobber_def t(gpr32), imm FCmpKind, imm is64]
    fcmp,
    /// [early_clobber_def dst(fp), use cond(gpr32), use t, use f]
    fselect,
    /// [def dst, use raw, early_clobber_def t(gpr64), imm is64]: HIR §5.2 NaN canonicalization
    fcanon,
    /// [def dst(fp), use src(gpr), early_clobber_def t(gpr64), imm src bits, imm is64]
    sitofp,
    /// [def dst(fp), use src(gpr), early_clobber_def t(gpr64), early_clobber_def t2(gpr64), imm src bits, imm is64]
    uitofp,
    /// [early_clobber_def dst(gpr), use src(fp), early_clobber_def tx, early_clobber_def tx2, early_clobber_def tg(gpr64),
    ///  imm bits, imm signed, imm saturating, imm src is64]
    fptoint,
    /// [def dst, use src, imm 1 = f32->f64 | 0 = f64->f32]
    fcvt,
    /// [def dst(fp), use src(gpr), imm is64] / [def dst(gpr), use src(fp), imm is64]: raw bit moves
    int_to_fp_bits,
    fp_to_int_bits,
    /// [def|early_clobber_def dst, use a, use b, imm 0x66 prefix?, imm 0x38 map?, imm opcode, imm commutative]
    vbin,
    /// [early_clobber_def dst, use a, use b, early_clobber_def g1, g2 (gpr64), early_clobber_def tx]: i64 lanes
    vmul64,
    /// [early_clobber_def dst, use a, use b, early_clobber_def t1, t2, early_clobber_def g(gpr64)]: i8 lanes
    vmul8,
    /// [early_clobber_def dst, use a, use b, early_clobber_def t1, t2]: i32 lanes without SSE4.1; without
    /// `t2`, all lanes of `b` are equal
    vmul32,
    /// [early_clobber_def dst, use a, use b, early_clobber_def t1, early_clobber_def t2,
    ///  early_clobber_def t3, imm signed, imm sub, imm lane bytes (4 or 8)]: saturating add/subtract
    vsat,
    /// The signed form with a constant second operand of known sign, so that it can only overflow in
    /// one direction: [early_clobber_def dst, use a, use b, early_clobber_def t, imm sub,
    /// imm 1 = towards MAX | 0 = towards MIN, imm lane bytes (4 or 8)]
    vsat_imm,
    /// [early_clobber_def dst, use a, imm psub opcode]: dst = 0 - a
    vneg,
    /// M05P/P4.4: [def dst, use a, imm X64Buffer.PackedShift, imm amount]: `movdqa dst, a` + SSE2
    /// `psll/psrl/psra{w,d,q} dst, imm8` — vector shift by a splat constant below the lane width.
    vshift_imm,
    /// P6.R15: [def dst(vec128 or vec256), use a, use amounts, imm opcode, imm is64, imm is256]: AVX2
    /// `vpsllv/vpsrlv{d,q}` and `vpsravd`, every lane by its own amount.
    vshift_var,
    /// [early_clobber_def dst, use a, imm VMaskKind, imm is64]
    vmask,
    /// [def dst, use a, imm is64]
    vsqrt,
    /// [early_clobber_def dst, use a, use b, early_clobber_def t1, (max: early_clobber_def t2), imm is_max, imm is64]:
    /// NaN lanes hold any NaN
    vfminmax,
    /// [early_clobber_def dst, use a, use b, early_clobber_def t1, t2, t3, early_clobber_def g, imm ICmpKind,
    ///  imm lane bytes, imm sse4.1, imm sse4.2]: lane mask (all ones / zero)
    vicmp,
    /// [early_clobber_def dst, use a, use b, early_clobber_def t, imm FCmpKind, imm is64]
    vfcmp,
    /// [def dst, use mask, use a, use b, early_clobber_def t]
    vselect,
    /// [def dst(gpr32), use mask, imm 1 = any | 0 = all]
    vmask_reduce,
    /// [def dst, use src (gpr or fp), imm lane bytes, imm is_fp]
    vsplat,
    /// [def dst, use src, early_clobber_def tx, imm lane, imm lane bytes, imm is_fp]
    vextract,
    /// [early_clobber_def dst, use vec, use val, early_clobber_def g, g2, imm lane, imm lane bytes, imm is_fp]
    vinsert,
    /// [def dst, use src, use idx, early_clobber_def g, t, frame_slot, imm lane bytes, imm is_fp, imm lanes, imm idx bits]
    vextract_dyn,
    /// [early_clobber_def dst, use vec, use val, use idx, early_clobber_def g, t, frame_slot, imm lane bytes, imm is_fp,
    ///  imm lanes, imm idx bits]
    vinsert_dyn,
    /// [early_clobber_def dst, use a, use b, early_clobber_def tx, g, g2, imm lanes 0-7, imm lanes 8-15, imm lane bytes,
    ///  imm lanes]: one source lane index per byte
    vshuffle,
    /// [early_clobber_def dst(gpr), use src, early_clobber_def g, tx, imm VRedKind, imm lane bytes, imm lanes,
    /// (use high half, early_clobber_def t)]
    vreduce,
    /// [early_clobber_def dst(fp), use src, early_clobber_def tx, g1, g2, imm VFRedKind, imm is64]
    vfreduce,
    /// [def dst, use raw, early_clobber_def t1, t2, early_clobber_def g | use canon_vec, imm is64]:
    /// lane-wise §5.2 canonical NaN (hoisted `vcanon_const` passed in `ops[4]` when available)
    vcanon,
    /// M05P/P3.5: [def dst(vec128), early_clobber_def g(gpr64), imm is64]: hoisted canonical-NaN vector constant
    vcanon_const,
    /// P6.R2, P6.R16d: [tied_def_use v..., early_clobber_def g(gpr64), (early_clobber_def t(vec)),
    /// imm values, imm tested(1|2), imm CanonForm]: §5.2 canonical NaN in place with one test of the
    /// first values, which are NaN whenever one of the others is. The common path only tests; NaNs
    /// are fixed in a block after the function body.
    canon_cold,
    /// [def dst, use src]: v4i32 -> v4f32
    vcvtdq2ps,
    /// [def dst, use prev, use src, early_clobber_def tx, g, g2, imm dst lane, imm src lane, imm lane bytes]:
    /// dst = prev with lane `dst lane` replaced by lane `src lane` of src (256-bit shuffles)
    vlanecopy,
    /// [def dst(fp), use src(gpr32 bf16 bits), early_clobber_def t1, t2 (gpr64), imm is64]: bf16 -> f32/f64
    bf16_ext,
    /// [def dst(gpr32), use src(fp32), early_clobber_def t(gpr64)]: f32 -> bf16 (RNE, NaN -> 0x7fc0)
    bf16_trunc,
    /// [def dst(vec256), use a, use b, imm YBinKind]: VEX.256 lane-wise binary operation
    ybin,
    /// [def dst, imm is_ymm]: every 16-bit lane 1
    vones16,
    /// [def dst(vec256), use a, imm PackedShift, imm amount]: AVX2 `vpsll/vpsrl/vpsra ymm, ymm, imm8`
    yshift_imm,
    /// [def dst(f64x2), use a(f32x4), imm high]: CVTPS2PD of the low or high two lanes
    vfwide,
    /// [early_clobber_def dst(f32x4), use a(f64x2), use b(f64x2), early_clobber_def t]: CVTPD2PS of both, joined
    vfnarrow,
    /// [def dst, use src, imm wide]: VCVTPS2PD ymm, xmm / VCVTPD2PS xmm, ymm
    yfcvt,
    /// [def dst(vec256), use src, imm is64]: VEX.256 VSQRTPS/PD
    ysqrt,
    /// [def dst(vec256), use a, use b, use c, imm is64]: VEX.256 FMA (dst = a * b + c)
    yfma,
    /// [def dst(vec128 or vec256), imm 0]: all bits zero
    vzero,
    /// [def dst(vec256), use src(gpr or xmm), imm lane bytes, imm is_fp]: broadcast (AVX2)
    ysplat,
    /// P6.R5: [def dst(vec256), use a, use b, imm8 of `vperm2i128`]
    yperm,
    /// Both columns shuffled alike: [ec_def dst(vec256), use a, use b, ec_def tx(vec256), imm idx0-7,
    /// imm idx8-15 (as `vshuffle`), imm eb]
    yshuffle,
    /// P6.R5, 256-bit masks (`target/wide_mask.zig`): [def dst(vec256), use a, use b, imm is64, imm predicate]
    yfcmp,
    /// P6.U1: [def dst, use a, imm `ROUNDPS` mode, imm is64, imm ymm]: every lane to a whole number
    vround,
    /// P6.U1: [def dst, use a, imm ymm]: `cvttps2dq`, `f32` lanes to `i32`; 0x80000000 when out of range
    vcvtt,
    /// P6.U1: [def dst(gpr32), use mask(vec256), imm ones, imm not]: whether the bits of the register are
    /// all ones (`ones`) or all zero, or with `not` whether they are not
    ymask_reduce,
    /// P6.U1: [early_clobber_def dst, use a, use b, imm predicate]: `cmpps`
    vcmpps,
    /// [def dst(vec256), use mask, use t, use f]
    yblend,
    /// P6.Z2: [use mask, use value, use base, imm is64]: writes the 256-bit lanes the mask selects
    ymaskmov,
    /// [def lo(vec128), def hi(vec128), use src(vec256)]: split a ymm value into its halves
    ysplit,
    /// [def dst(vec256), use lo(vec128), use hi(vec128)]: VINSERTF128 join
    yjoin,
    /// [early_clobber_def dst, use a, use b, early_clobber_def t1, t2, imm SatKind, imm signed, imm bits]
    /// (u64 mul clobbers rax/rdx)
    sat,
    /// [early_clobber_def dst, use a, early_clobber_def t(gpr64), imm sub, imm bits (32 or 64), imm c]:
    /// signed saturating add/subtract of a constant that fits 32 bits
    sat_imm,
    /// [early_clobber_def dst, use magnitude, use sign, early_clobber_def g, t1, t2, imm is64, imm is_vec]
    fcopysign,
    /// [def dst(gpr32), use a, early_clobber_def t(gpr64), imm FClassKind, imm is64]
    fclass,
    /// []: mfence (seq_cst fence)
    mfence,
    /// [use ptr, use value, early_clobber_def t, imm MemSize]: seq_cst store via xchg
    xchg_store,
    /// [early_clobber_def dst, use ptr, use value, imm RmwKind, imm MemSize, imm bits]: xchg / lock xadd
    rmw_simple,
    /// [early_clobber_def dst, use ptr, use value, early_clobber_def tnew, tp, tv, t1, imm RmwKind, imm MemSize, imm bits];
    /// lock cmpxchg loop, clobbers rax.
    rmw_cas,
    /// [def old, def ok, use ptr, use expected, use new, early_clobber_def tp, tn,
    ///  imm MemSize, imm bits]; clobbers rax.
    cmpxchg,
    // M05P/P3.2 immediate and addressing forms. `load`/`store` additionally accept
    // `imm disp, use index, imm scale_log2` after their MemSize operand.
    /// [def dst, use a, imm AluKind (add/sub/and/or/xor), imm bits, imm i32 value]
    alu_imm,
    /// [def dst, use a, imm bits, imm v]: product by a constant that fits a sign-extended imm32.
    mul_imm,
    /// [def dst, use a, imm ShiftKind (shl/lshr/ashr/rotl/rotr), imm bits, imm amount]; the selector
    /// guarantees 0 < amount < bits, rotates only at 32/64 bits. No trap check, rcx is untouched.
    shift_imm,
    /// [def dst(gpr32), use a, imm Cond, imm bits (32/64), imm i32 value]
    cmp_set_imm,
    /// [def dst, use base, use index, imm scale_log2, imm i32 disp]: `lea dst, [base + index*s + disp]`.
    lea_mem,
    /// M05P/P3.1 (produced by `mir/branch_fuse`): `select` with its compare folded in:
    /// [def dst, use t, use f, imm bits, imm compare op (cmp_set/cmp_set_imm), <compare operands>].
    select_cmp,
    /// [def dst(gpr32), use a, use b, imm FCmpKind, imm is64]: FP compare that one flag decides.
    fcmp_set,
    /// As `fcmp_set` for `oeq` and `une`, which need ZF and PF.
    fcmp_eq,
    /// (Produced by `mir/branch_fuse`): `fselect` with its compare folded in:
    /// [ecdef dst, use t, use f, imm compare op (cmp_set/cmp_set_imm/fcmp_set), <compare operands>].
    fselect_cmp,
    /// [def dst(gpr64), use index(gpr64), early_clobber_def t(gpr64)]: the address that the `jump_table`
    /// ending this block goes to.
    switch_target,
};

pub const VMaskKind = enum(u8) { not, fneg, fabs };
pub const ICmpKind = enum(u8) { eq, ne, slt, sle, sgt, sge, ult, ule, ugt, uge };
pub const VRedKind = enum(u8) { add, mul, @"and", @"or", xor, min_s, min_u, max_s, max_u };
pub const VFRedKind = enum(u8) { fadd, fmul, fmin, fmax };
pub const SatKind = enum(u8) { add, sub, mul };
pub const FClassKind = enum(u8) { nan, inf, finite, signbit };
pub const RmwKind = enum(u8) { xchg, add, sub, @"and", @"or", xor, min_s, min_u, max_s, max_u };

pub const FBinKind = enum(u8) { add, sub, mul, div };
pub const FUnaryKind = enum(u8) { sqrt, neg, abs };
pub const FMinMaxKind = enum(u8) { min, max, minnum, maxnum };
pub const FCmpKind = enum(u8) { oeq, one, olt, ole, ogt, oge, ord, ueq, une, ult, ule, ugt, uge, uno };

pub const DivKind = enum(u8) { sdiv, udiv, srem, urem };
pub const UnaryKind = enum(u8) { neg, not, bswap };
pub const BitKind = enum(u8) { clz, ctz, popcnt, bitrev };
pub const OvfKind = enum(u8) { add, sub, mul };
/// Feature bits carried by `bitcount`.
pub const feat_lzcnt: u64 = 1;
pub const feat_bmi1: u64 = 2;
pub const feat_popcnt: u64 = 4;

/// `MInst.target_opcode` values on `.call` instructions.
/// The low byte is the kind; above it lies the number of vector registers (`al`, variadic callees).
/// The `_ymm` kinds have 256-bit arguments: no `vzeroupper` before the call.
pub const CallKind = enum(u8) {
    plain,
    varargs,
    memcpy,
    memmove,
    memset,
    plain_ymm,
    varargs_ymm,
    /// `__tls_get_addr` for the variable `ops[0]`, in a shared library.
    tls,

    pub fn of(target_opcode: u16) CallKind {
        return @fromBackingInt(@truncate(target_opcode));
    }
};
/// `MInst.target_opcode` of a `.ret` whose result is in a `ymm`: no `vzeroupper` either.
pub const ret_ymm: u16 = 1;

/// Byte size of an integer memory access (`encoder.MemSize` numbering: b8, b16, b32, b64).
pub fn memSizeForBits(bits: u8) u64 {
    return switch (bits) {
        1, 8 => 0,
        16 => 1,
        32 => 2,
        else => 3,
    };
}

pub const AluKind = enum(u8) { add, sub, mul, @"and", @"or", xor };
pub const ShiftKind = enum(u8) {
    shl,
    lshr,
    ashr,
    rotl,
    rotr,
    /// Count proven < width by the selector (i128 expansion): no trap check, hardware masking.
    shl_inrange,
    lshr_inrange,
    ashr_inrange,
};
pub const ExtKind = enum(u8) {
    /// movzx r32, r8 / r16
    zx8,
    zx16,
    /// mov r32, r32 (zero-extends) / mov r64, r64
    mov32,
    mov64,
    /// P6.R11: `mov32` of a register whose upper half is already zero: nothing in place.
    clear32,
    /// movsx into 32 bits (then re-zero-extended to 16 bits for sx8_16)
    sx8_16,
    sx8_32,
    sx8_64,
    sx16_32,
    sx16_64,
    sx32_64,
    /// test src, src; setne; movzx — width 32 or 64 source
    to_bool32,
    to_bool64,
};

/// Signed/unsigned x86 condition codes for icmp (`encoder.Cond` numbering).
pub const Cond = enum(u8) { b = 0x2, ae = 0x3, e = 0x4, ne = 0x5, be = 0x6, a = 0x7, l = 0xc, ge = 0xd, le = 0xe, g = 0xf };

fn gprPreg(r: abi.Gpr) mir.Reg {
    return .{ .preg = .{ .bank = .gpr, .index = @backingInt(r) } };
}

pub fn intBits(pool: *const types.TypePool, ty: ids.TypeId, target: target_mod.Target) ?u8 {
    return switch (pool.get(ty) orelse return null) {
        .bool => 1,
        .i8 => 8,
        .i16 => 16,
        .i32 => 32,
        .i64 => 64,
        .isize, .ptr, .fnptr => @intCast(target.pointer_bits),
        else => null,
    };
}

fn classForBits(bits: u8) mir.RegClass {
    return if (bits == 64) .gpr64 else .gpr32;
}

/// A 128-bit vector held in one xmm register. `vec<N, bool>` masks use 128/N-bit lanes of all ones or
/// zero (the layout SSE compares produce); they have no memory or ABI form here.
pub const VecInfo = struct { eb: u8, lanes: u8, fp: bool, mask: bool };

pub fn vecInfo(pool: *const types.TypePool, ty: ids.TypeId) ?VecInfo {
    const d = pool.get(ty) orelse return null;
    if (d != .vec) return null;
    const e = pool.get(d.vec.elem) orelse return null;
    if (e == .bool) return switch (d.vec.lanes) {
        2, 4, 8, 16 => .{ .eb = @intCast(16 / d.vec.lanes), .lanes = @intCast(d.vec.lanes), .fp = false, .mask = true },
        else => null,
    };
    const eb: u8 = switch (e) {
        .i8 => 1,
        .i16 => 2,
        .i32, .f32 => 4,
        .i64, .f64 => 8,
        else => return null,
    };
    if (@as(u32, eb) * d.vec.lanes != 16) return null;
    return .{ .eb = eb, .lanes = @intCast(d.vec.lanes), .fp = e == .f32 or e == .f64, .mask = false };
}

/// MIR register class of a HIR value type (integers, pointers, bool, f32, f64, 128-bit vectors).
fn classForType(pool: *const types.TypePool, ty: ids.TypeId, target: target_mod.Target) ?mir.RegClass {
    if (intBits(pool, ty, target)) |bits| return classForBits(bits);
    if (vecInfo(pool, ty) != null) return .vec128;
    return switch (pool.get(ty) orelse return null) {
        .f32 => .fp32,
        .f64 => .fp64,
        .f16, .bf16 => .gpr32, // raw 16-bit pattern, zero-extended like i16
        else => null,
    };
}

fn isHalf(pool: *const types.TypePool, ty: ids.TypeId) bool {
    const d = pool.get(ty) orelse return false;
    return d == .f16 or d == .bf16;
}

fn halfLiteralBits(pool: *const types.TypePool, lit: module_mod.Literal, ty: ids.TypeId) SelectError!u64 {
    return switch (lit) {
        .float_f64 => |f| if (pool.get(ty).? == .f16) math_helpers.f64BitsToF16(@bitCast(f)) else math_helpers.f64BitsToBf16(@bitCast(f)),
        .float_bits => |fb| fb.bits & 0xffff,
        .int => |v| @as(u64, @truncate(@as(u128, @bitCast(v)))) & 0xffff,
        else => error.MirUnsupported,
    };
}

pub const YBinKind = enum(u8) { addps, subps, mulps, divps, addpd, subpd, mulpd, divpd, paddd, psubd, pmulld, paddq, psubq, pand, pandn, por, pxor, paddb, psubb, paddw, psubw, pmullw, pmaddwd, pcmpeqb, pcmpeqw, pcmpeqd, pcmpeqq, pcmpgtb, pcmpgtw, pcmpgtd, pcmpgtq, pminsb, pminsw, pminsd, pminub, pminuw, pminud, pmaxsb, pmaxsw, pmaxsd, pmaxub, pmaxuw, pmaxud, pmuludq, psubusb, psubusw, packssdw, packsswb, packuswb, psadbw };

/// Values held in two vregs: `i128` as a GPR pair, 256-bit vectors as two xmm halves.
pub const WideKind = enum { none, int128, vec256 };

fn wideKind(pool: *const types.TypePool, ty: ids.TypeId) WideKind {
    const d = pool.get(ty) orelse return .none;
    if (d == .i128) return .int128;
    if (vecInfoHalf(pool, ty) != null) return .vec256;
    return .none;
}

/// The 128-bit half view of a 256-bit non-mask vector.
/// M05P/P4.4: SSE2/AVX2 immediate form of a vector `shl/lshr/ashr` whose amount is a splat of a
/// constant below the lane width (HIR: an amount >= W traps per lane, so any other amount stays
/// unsupported). There are no byte shifts and no 64-bit arithmetic right shift before AVX-512.
/// `x * splat(c)` with c = 2^k, 2^k + 1 or 2^k - 1 (modulo the lane width) and 16-bit or wider
/// lanes: the shift, and whether `x` is then added (1), subtracted (-1) or neither (0).
fn vecMulConst(func: *const module_mod.Function, vi: VecInfo, ops: []const module_mod.Operand) ?struct { x: ids.ValueId, kind: encoder.X64Buffer.PackedShift, amount: u8, adjust: i2 } {
    if (vi.fp or vi.eb < 2 or ops.len != 2) return null;
    for (0..2) |i| {
        const cv = addr_fold.splatIntConstOf(func, ops[i]) orelse continue;
        if (ops[1 - i] != .value) return null;
        const shape = addr_fold.shiftAddConst(cv, @as(u32, vi.eb) * 8) orelse return null;
        return .{ .x = ops[1 - i].value, .kind = switch (vi.eb) {
            2 => .sllw,
            4 => .slld,
            else => .sllq,
        }, .amount = shape.amount, .adjust = shape.adjust };
    }
    return null;
}

/// AVX2 opcode of a shift by amounts that are masked below the lane width, or null.
fn vecShiftVar(func: *const module_mod.Function, avx2: bool, hop: opcodes.Opcode, eb: u8, amount: module_mod.Operand) ?u8 {
    const bits: u16 = @as(u16, eb) * 8;
    if (!addr_fold.laneShiftNative(true, avx2, hop, bits) or !addr_fold.lanesBelow(func, amount, bits)) return null;
    return switch (hop) {
        .shl => 0x47,
        .lshr => 0x45,
        else => 0x46,
    };
}

fn vecShiftImm(func: *const module_mod.Function, hop: opcodes.Opcode, eb: u8, amount: module_mod.Operand) ?struct { kind: encoder.X64Buffer.PackedShift, amount: u8 } {
    const lane_bits: u32 = @as(u32, eb) * 8;
    const cv = addr_fold.splatIntConstOf(func, amount) orelse return null;
    const amt: u128 = @as(u128, @bitCast(cv)) & ((@as(u128, 1) << @intCast(lane_bits)) - 1);
    if (amt >= lane_bits) return null;
    const PS = encoder.X64Buffer.PackedShift;
    const kind: PS = switch (eb) {
        2 => switch (hop) {
            .shl => PS.sllw,
            .lshr => PS.srlw,
            else => PS.sraw,
        },
        4 => switch (hop) {
            .shl => PS.slld,
            .lshr => PS.srld,
            else => PS.srad,
        },
        8 => switch (hop) {
            .shl => PS.sllq,
            .lshr => PS.srlq,
            else => return null,
        },
        else => return null,
    };
    return .{ .kind = kind, .amount = @intCast(amt) };
}

fn vecInfoHalf(pool: *const types.TypePool, ty: ids.TypeId) ?VecInfo {
    const d = pool.get(ty) orelse return null;
    if (d != .vec) return null;
    const e = pool.get(d.vec.elem) orelse return null;
    const eb: u8 = switch (e) {
        .i8 => 1,
        .i16 => 2,
        .i32, .f32 => 4,
        .i64, .f64 => 8,
        else => return null,
    };
    if (@as(u32, eb) * d.vec.lanes != 32) return null;
    return .{ .eb = eb, .lanes = @intCast(d.vec.lanes / 2), .fp = e == .f32 or e == .f64, .mask = false };
}

fn isFpClass(rc: mir.RegClass) bool {
    return rc == .fp32 or rc == .fp64;
}

fn isXmmClass(rc: mir.RegClass) bool {
    return rc == .fp32 or rc == .fp64 or rc == .vec128;
}

/// Memory-size immediate of an xmm-class value: 2 = 32-bit, 3 = 64-bit, 4 = 128-bit.
fn xmmMemSize(rc: mir.RegClass) u64 {
    return switch (rc) {
        .fp32 => 2,
        .fp64 => 3,
        else => 4,
    };
}

fn fpLiteralBits(lit: module_mod.Literal, is64: bool) SelectError!u64 {
    return switch (lit) {
        .float_f64 => |f| if (is64) @bitCast(f) else @as(u32, @bitCast(@as(f32, @floatCast(f)))),
        .float_bits => |fb| fb.bits,
        else => error.MirUnsupported,
    };
}

fn fpPreg(x: abi.Xmm) mir.Reg {
    return .{ .preg = .{ .bank = .fp, .index = @backingInt(x) } };
}

fn literalBits(lit: module_mod.Literal, bits: u8) SelectError!u64 {
    const raw: u64 = switch (lit) {
        .boolean => |b| @intFromBool(b),
        .null_ptr => 0,
        .int => |v| @truncate(@as(u128, @bitCast(v))),
        else => return error.MirUnsupported,
    };
    return switch (bits) {
        1 => raw & 1,
        8 => raw & 0xff,
        16 => raw & 0xffff,
        32 => raw & 0xffff_ffff,
        else => raw,
    };
}

fn imm(v: u64) mir.MOperand {
    return .{ .kind = .{ .imm_u64 = v }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
}

fn def(v: mir.VReg, rc: mir.RegClass) mir.MOperand {
    return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .def, .constraint = .{ .any_in_class = rc } };
}

fn use(v: mir.VReg, rc: mir.RegClass) mir.MOperand {
    return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .use, .constraint = .{ .any_in_class = rc } };
}

/// The low `bits` (<= 64) of an integer constant, as HIR reads an unsigned operand.
fn maskedConst(c: i128, bits: u32) u64 {
    return @intCast(@as(u128, @bitCast(c)) & ((@as(u128, 1) << @intCast(bits)) - 1));
}

fn targetInst(op: X86Op) mir.MInst {
    return .{ .op = .target_op, .target_opcode = @backingInt(op) };
}

fn ecDef(v: mir.VReg, rc: mir.RegClass) mir.MOperand {
    return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .early_clobber_def, .constraint = .{ .any_in_class = rc } };
}

/// HIR §5.2 pending NaN canonicalization: `raw` (and `raw_hi`) hold the hardware result, `dst`
/// (and `dst_hi`) receive the canonical value.
const PendingCanon = struct { value: usize, raw: mir.VReg, dst: mir.VReg, is64: bool, vec: bool, raw_hi: mir.VReg = .invalid, dst_hi: mir.VReg = .invalid };
/// Register form of `canon_cold` operands.
pub const CanonForm = enum(u8) { f32_scalar, f64_scalar, f32_x128, f64_x128, f32_x256, f64_x256 };

const CanonUnit = struct { v: mir.VReg, value: usize, form: CanonForm, hi: bool, implied: bool = false };

/// Values waiting for canonicalization: the test is delayed to the first use that observes NaN
/// bits (or the end of the block), so that values computed close together share it.
const CanonQueue = struct {
    items: [8]PendingCanon = undefined,
    len: usize = 0,
    /// Os/Oz, and 256-bit values without AVX2: one self-contained sequence per value.
    inline_only: bool,
    /// Fix values up without a test of their own where a tested one shows their NaN: one
    /// instruction then holds more than two values, too many for a function short of spill scratches.
    implied: bool = true,
    consts: CanonVecConsts = .{},

    fn holds(q: *const CanonQueue, v: ids.ValueId) bool {
        for (q.items[0..q.len]) |pc| if (v.toIndex() == pc.value) return true;
        return false;
    }

    /// Whether the instruction must see canonical bits of a waiting value. Successor blocks do too.
    fn mustFlushBefore(q: *const CanonQueue, func: *const module_mod.Function, iid: ids.InstId, op: opcodes.Opcode) bool {
        if (q.len == 0) return false;
        if (q.inline_only or q.len == q.items.len or opcodes.info(op).is_terminator) return true;
        // A compare moves next to the branch or select that reads its flags, but not over the test,
        // which clobbers them and may change its operand: the test comes first.
        const compare = wide_mask.isCompare(op);
        if (fp_canon.nanInsensitiveUse(op) and !compare) return false;
        if (func.instRichOperands(iid)) |rich| {
            for (rich) |o| if (o == .value and q.holds(o.value)) return true;
        } else if (func.instOperands(iid)) |vals| {
            for (vals) |v| if (q.holds(v)) return true;
        }
        return false;
    }

    fn flush(q: *CanonQueue, func: *const module_mod.Function, mf: *mir.MFunction, blk: mir.MBlockId, val_to_vreg: []mir.VReg, val_hi: []mir.VReg) !void {
        const items = q.items[0..q.len];
        q.len = 0;
        if (q.inline_only) {
            for (items) |pc| {
                if (pc.dst_hi.isValid()) val_hi[pc.value] = pc.dst_hi;
                val_to_vreg[pc.value] = pc.dst;
                try emitCanon(mf, blk, pc, q.consts);
            }
            return;
        }
        var units: [16]CanonUnit = undefined;
        var n: usize = 0;
        for (items, 0..) |pc, i| {
            const form: CanonForm = switch (mf.vregs.items[pc.dst.toIndex().?]) {
                .vec256 => if (pc.is64) .f64_x256 else .f32_x256,
                .vec128 => if (pc.is64) .f64_x128 else .f32_x128,
                else => if (pc.is64) .f64_scalar else .f32_scalar,
            };
            // A later value computed from this one is a NaN too: only that one is tested.
            const implied = q.implied and for (items[i + 1 ..]) |later| {
                if (mf.vregs.items[later.dst.toIndex().?] == mf.vregs.items[pc.dst.toIndex().?] and later.is64 == pc.is64 and
                    fp_canon.followsNan(func, @fromBackingInt(@intCast(later.value)), @fromBackingInt(@intCast(pc.value)), 5)) break true;
            } else false;
            for ([_]mir.VReg{ pc.dst, pc.dst_hi }, [_]bool{ false, true }) |v, hi| {
                if (!v.isValid()) continue;
                units[n] = .{ .v = v, .value = pc.value, .form = form, .hi = hi, .implied = implied };
                n += 1;
            }
        }
        var done: [16]bool = @splat(false);
        for (units[0..n], 0..) |a, i| {
            if (a.implied) continue;
            if (done[i]) continue;
            var group: [16]mir.VReg = undefined;
            group[0] = a.v;
            var tested: usize = 1;
            var last = a;
            for (i + 1..n) |j| if (!done[j] and !units[j].implied and units[j].form == a.form) {
                done[j] = true;
                last = units[j];
                group[1] = last.v;
                tested = 2;
                break;
            };
            var len = tested;
            for (units[0..n], 0..) |u, j| {
                if (!u.implied or done[j] or u.form != a.form) continue;
                for ([_]CanonUnit{ a, last }) |t| {
                    if (done[j] or t.hi != u.hi or !fp_canon.followsNan(func, @fromBackingInt(@intCast(t.value)), @fromBackingInt(@intCast(u.value)), 5)) continue;
                    done[j] = true;
                    group[len] = u.v;
                    len += 1;
                }
            }
            try emitCanonCold(mf, blk, group[0..len], tested, a.form);
        }
        // Covered only through a chain longer than `followsNan` looks: a test of its own.
        for (units[0..n], 0..) |u, j| if (u.implied and !done[j]) try emitCanonCold(mf, blk, &.{u.v}, 1, u.form);
    }
};

fn emitCanonCold(mf: *mir.MFunction, blk: mir.MBlockId, vals: []const mir.VReg, tested: usize, form: CanonForm) !void {
    const rc = mf.vregs.items[vals[0].toIndex().?];
    var ops: [21]mir.MOperand = undefined;
    for (vals, 0..) |v, i| ops[i] = .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .tied_def_use, .constraint = .{ .any_in_class = rc } };
    var n = vals.len;
    ops[n] = ecDef(try mf.newVReg(.gpr64), .gpr64);
    n += 1;
    if (!isFpClass(rc)) {
        ops[n] = ecDef(try mf.newVReg(rc), rc);
        n += 1;
    }
    ops[n] = imm(vals.len);
    ops[n + 1] = imm(tested);
    ops[n + 2] = imm(@backingInt(form));
    _ = try mf.appendInst(blk, targetInst(.canon_cold), ops[0 .. n + 3]);
}

const CanonVecConsts = struct { vf32: mir.VReg = .invalid, vf64: mir.VReg = .invalid };

fn emitCanon(mf: *mir.MFunction, blk: mir.MBlockId, pc: PendingCanon, cv: CanonVecConsts) !void {
    if (pc.vec) {
        const canon_vec = if (pc.is64) cv.vf64 else cv.vf32;
        if (mf.vregs.items[pc.dst.toIndex().?] == .vec256) {
            // Canonicalize both halves and join them again.
            var halves: [2]mir.VReg = undefined;
            const lo = try mf.newVReg(.vec128);
            const hi = try mf.newVReg(.vec128);
            _ = try mf.appendInst(blk, targetInst(.ysplit), &.{ def(lo, .vec128), def(hi, .vec128), use(pc.raw, .vec256) });
            for ([_]mir.VReg{ lo, hi }, &halves) |r, *d| {
                d.* = try mf.newVReg(.vec128);
                const t1 = try mf.newVReg(.vec128);
                const t2 = try mf.newVReg(.vec128);
                if (canon_vec.isValid()) {
                    _ = try mf.appendInst(blk, targetInst(.vcanon), &.{ def(d.*, .vec128), use(r, .vec128), ecDef(t1, .vec128), ecDef(t2, .vec128), use(canon_vec, .vec128), imm(@intFromBool(pc.is64)) });
                } else {
                    const g = try mf.newVReg(.gpr64);
                    _ = try mf.appendInst(blk, targetInst(.vcanon), &.{ def(d.*, .vec128), use(r, .vec128), ecDef(t1, .vec128), ecDef(t2, .vec128), ecDef(g, .gpr64), imm(@intFromBool(pc.is64)) });
                }
            }
            _ = try mf.appendInst(blk, targetInst(.yjoin), &.{ def(pc.dst, .vec256), use(halves[0], .vec128), use(halves[1], .vec128) });
        } else for ([_]mir.VReg{ pc.dst, pc.dst_hi }, [_]mir.VReg{ pc.raw, pc.raw_hi }) |d, r| {
            if (!d.isValid()) continue;
            const t1 = try mf.newVReg(.vec128);
            const t2 = try mf.newVReg(.vec128);
            if (canon_vec.isValid()) {
                _ = try mf.appendInst(blk, targetInst(.vcanon), &.{ def(d, .vec128), use(r, .vec128), ecDef(t1, .vec128), ecDef(t2, .vec128), use(canon_vec, .vec128), imm(@intFromBool(pc.is64)) });
            } else {
                const g = try mf.newVReg(.gpr64);
                _ = try mf.appendInst(blk, targetInst(.vcanon), &.{ def(d, .vec128), use(r, .vec128), ecDef(t1, .vec128), ecDef(t2, .vec128), ecDef(g, .gpr64), imm(@intFromBool(pc.is64)) });
            }
        }
    } else {
        const rc: mir.RegClass = if (pc.is64) .fp64 else .fp32;
        const t = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(blk, targetInst(.fcanon), &.{ def(pc.dst, rc), use(pc.raw, rc), ecDef(t, .gpr64), imm(@intFromBool(pc.is64)) });
    }
}

// --- M05P/P3.2: immediates and `[base + index*scale + disp]` addressing ---

/// Folded x86-64 address: `[base + idx * (1 << scale) + disp]`.
const X86Addr = struct { base: ids.ValueId, idx: ?ids.ValueId = null, scale: u2 = 0, disp: i32 = 0 };

/// Address expressible as one memory operand for the `ptrindex`/`ptradd`/`fieldaddr` defining
/// `ptr`, or null (stride not 1/2/4/8, displacement outside i32, or not an address computation).
fn x86AddrFor(target: target_mod.Target, mod: *const module_mod.Module, func: *const module_mod.Function, ptr: ids.ValueId) ?X86Addr {
    var buf: [2]module_mod.Operand = undefined;
    const d = addr_fold.addrDef(func, ptr, &buf) orelse return null;
    const inst = func.insts.items[d.inst.toIndex().?];
    const base = d.ops[0].value;
    switch (d.op) {
        .ptrindex, .ptradd => {
            if (d.ops.len != 2) return null;
            const stride: u64 = if (d.op == .ptradd) 1 else (layout_mod.layoutOf(target, &mod.types, inst.ty) catch return null).size;
            if (addr_fold.intConstOf(func, d.ops[1])) |k| {
                const off = std.math.mul(i128, k, @intCast(stride)) catch return null;
                return .{ .base = base, .disp = std.math.cast(i32, off) orelse return null };
            }
            if (d.ops[1] != .value) return null;
            const scale: u2 = switch (stride) {
                1 => 0,
                2 => 1,
                4 => 2,
                8 => 3,
                else => return null,
            };
            return .{ .base = base, .idx = d.ops[1].value, .scale = scale };
        },
        .fieldaddr => {
            if (d.ops.len != 1) return null;
            const extra = func.instExtra(d.inst) orelse return null;
            if (extra != .field_index) return null;
            const off = layout_mod.fieldOffset(target, &mod.types, inst.ty, extra.field_index) catch return null;
            return .{ .base = base, .disp = std.math.cast(i32, off) orelse return null };
        },
        else => return null,
    }
}

/// `addr_fold.storeTruncs`: the truncated value is its source, and no instruction.
pub const StoredTruncs = struct {
    vregs: []mir.VReg,

    pub fn drop(self: *StoredTruncs, t: ids.ValueId, src: ids.ValueId) void {
        self.vregs[t.toIndex().?] = self.vregs[src.toIndex().?];
    }
};

/// `idx + c` as the index of a memory operand: `idx` and `c`.
fn offsetIndex(func: *const module_mod.Function, v: ids.ValueId) ?struct { idx: ids.ValueId, c: i64 } {
    const d = func.values.items[v.toIndex().?].def;
    if (d != .inst_result) return null;
    const iid = d.inst_result.inst;
    const inst = func.insts.items[iid.toIndex().?];
    if (!inst.alive or opcodes.fromId(inst.opcode) != .add) return null;
    var buf: [2]module_mod.Operand = undefined;
    const ops = addr_fold.instOps(func, iid, &buf) orelse return null;
    if (ops.len != 2 or ops[0] != .value) return null;
    const c = std.math.cast(i32, addr_fold.intConstOf(func, ops[1]) orelse return null) orelse return null;
    return .{ .idx = ops[0].value, .c = c };
}

/// P6.R11: index additions `i + c` whose every use is the index of an absorbed address. They become
/// part of the displacement and are not selected. An addition with another use stays: `i` would
/// have to live next to it.
fn offsetFolds(allocator: std.mem.Allocator, target: target_mod.Target, mod: *const module_mod.Module, func: *const module_mod.Function, fold_addr: []const bool) ![]bool {
    const out = try allocator.alloc(bool, fold_addr.len);
    errdefer allocator.free(out);
    @memset(out, false);
    const total = try addr_fold.countUses(allocator, func);
    defer allocator.free(total);
    const seen = try allocator.alloc(u32, fold_addr.len);
    defer allocator.free(seen);
    @memset(seen, 0);
    for (fold_addr, 0..) |f, vi| {
        if (!f) continue;
        const a = x86AddrFor(target, mod, func, @fromBackingInt(@intCast(vi))) orelse continue;
        const idx = a.idx orelse continue;
        const o = offsetIndex(func, idx) orelse continue;
        if (@abs(@as(i64, a.disp) + (o.c << a.scale)) > std.math.maxInt(i32) - max_step) continue;
        seen[idx.toIndex().?] += 1;
        out[idx.toIndex().?] = seen[idx.toIndex().?] == total[idx.toIndex().?];
    }
    return out;
}

/// Largest constant that joins an indexed address (`X86AddrFolder.chainBase`); `offsetFolds` leaves room for it.
const max_step = 1 << 16;

/// The memory operand of an absorbed address.
fn foldedAddr(target: target_mod.Target, mod: *const module_mod.Module, func: *const module_mod.Function, ptr: ids.ValueId, fold_addr: []const bool, fold_idx: []const bool) X86Addr {
    var a = x86AddrFor(target, mod, func, ptr).?;
    if (a.idx == null and fold_addr[a.base.toIndex().?]) {
        const step = a.disp;
        a = x86AddrFor(target, mod, func, a.base).?;
        a.disp += step;
    }
    if (a.idx) |i| if (fold_idx[i.toIndex().?]) {
        const o = offsetIndex(func, i).?;
        a.idx = o.idx;
        a.disp += @intCast(o.c << a.scale);
    };
    return a;
}

/// `addr_fold.computeFolds` policy: accesses selected by the plain `load`/`store` lowering
/// (scalars, f32/f64 and non-mask 128-bit vectors) or held in one ymm register.
const X86AddrFolder = struct {
    target: target_mod.Target,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    ymm: bool,
    chains: bool,

    /// The address `q` adds a constant to, where one operand holds both: `[base + idx * s + c]`.
    pub fn chainBase(self: X86AddrFolder, q: ids.ValueId) ?ids.ValueId {
        if (!self.chains) return null;
        const a = x86AddrFor(self.target, self.mod, self.func, q) orelse return null;
        if (a.idx != null or @abs(a.disp) > max_step) return null;
        const p = x86AddrFor(self.target, self.mod, self.func, a.base) orelse return null;
        return if (p.idx != null) a.base else null;
    }

    pub fn foldable(self: X86AddrFolder, ptr: ids.ValueId, access_ty: ids.TypeId) bool {
        const pool = &self.mod.types;
        if (self.ymm and wideKind(pool, access_ty) == .vec256) return x86AddrFor(self.target, self.mod, self.func, ptr) != null;
        if (wideKind(pool, access_ty) != .none or isHalf(pool, access_ty)) return false;
        const rc = classForType(pool, access_ty, self.target) orelse return false;
        if (rc == .vec128) {
            const vi = vecInfo(pool, access_ty) orelse return false;
            if (vi.mask) return false;
        } else if (rc == .vec256) return false;
        return x86AddrFor(self.target, self.mod, self.func, ptr) != null;
    }
};

/// `load`/`store` trailing operands (`imm disp, use index, imm scale`) for a folded address.
fn x86AddrOperands(a: X86Addr, val_to_vreg: []const mir.VReg, buf: *[3]mir.MOperand) []const mir.MOperand {
    buf[0] = imm(@bitCast(@as(i64, a.disp)));
    const ix = a.idx orelse return buf[0..1];
    buf[1] = use(val_to_vreg[ix.toIndex().?], .gpr64);
    buf[2] = imm(a.scale);
    return buf[0..3];
}

const rax_rdx_mask: u32 = (@as(u32, 1) << @backingInt(abi.Gpr.rax)) | (@as(u32, 1) << @backingInt(abi.Gpr.rdx));

const Ctx = struct {
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    mf: *mir.MFunction,
    val_to_vreg: []mir.VReg,
    /// High half of wide values (`WideKind`); invalid for everything else.
    val_hi: []mir.VReg,
    /// While set, 256-bit vector types read as their 128-bit half (lane-wise split selection).
    half_view: bool = false,
    /// AVX2 targets hold 256-bit vectors in one ymm (`vec256`) register instead of two xmm halves.
    ymm: bool = false,
    /// `Options.speed`.
    speed: bool = false,
    /// Absorbed addresses (`addr_fold.computeFolds`) and index additions (`offsetFolds`).
    fold_addr: []const bool = &.{},
    fold_idx: []const bool = &.{},
    /// P6.R11: frame slot of every `stackalloc` selected so far; accesses address it directly.
    slots: std.AutoHashMapUnmanaged(ids.ValueId, u32) = .empty,
    roots: roots_mod.Roots = .{},
    clear: addr_fold.ClearUpper = .{},
    /// P6.R5: 256-bit masks selected so far.
    wide_masks: std.AutoHashMapUnmanaged(ids.ValueId, WideMask) = .empty,

    /// `inverted`: the register holds the opposite of the HIR mask, so its selects exchange their
    /// arms. `insts` compute it and disappear when each of its `uses` became a minimum or maximum.
    const WideMask = struct { inverted: bool, insts: [4]mir.MInstId, n: u8, uses: u32 };

    /// Base (a register or a frame slot) and trailing operands of a `load` or `store` through `o`.
    fn memOperand(self: *Ctx, blk: mir.MBlockId, o: module_mod.Operand, buf: *[3]mir.MOperand) SelectError!struct { mir.MOperand, []const mir.MOperand } {
        if (o == .value and self.fold_addr[o.value.toIndex().?]) {
            const a = foldedAddr(self.target, self.mod, self.func, o.value, self.fold_addr, self.fold_idx);
            return .{ self.base(a.base, a.disp), x86AddrOperands(a, self.val_to_vreg, buf) };
        }
        return .{ if (o == .value) self.base(o.value, 0) else use(try self.operand(blk, o, 64), .gpr64), buf[0..0] };
    }

    /// A slot lies below the frame pointer, so adding a displacement of zero or more cannot overflow.
    fn base(self: *const Ctx, v: ids.ValueId, disp: i32) mir.MOperand {
        if (disp >= 0) if (self.slots.get(v)) |s| return .{ .kind = .{ .frame_slot = s }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
        return use(self.val_to_vreg[v.toIndex().?], .gpr64);
    }

    /// Whether values of `ty` are held as two vregs (`val_hi` valid).
    fn isSplitTy(self: *const Ctx, ty: ids.TypeId) bool {
        return switch (wideKind(&self.mod.types, ty)) {
            .none => false,
            .int128 => true,
            .vec256 => !self.ymm,
        };
    }

    fn valBits(self: *const Ctx, v: ids.ValueId) SelectError!u8 {
        return self.tyBits(self.func.values.items[v.toIndex().?].ty);
    }

    /// Bit width of a value held in one GPR (integers, bool, pointers; f16/bf16 as 16).
    fn tyBits(self: *const Ctx, ty: ids.TypeId) SelectError!u8 {
        if (intBits(&self.mod.types, ty, self.target)) |b| return b;
        if (isHalf(&self.mod.types, ty)) return 16;
        return error.MirUnsupported;
    }

    fn vinfo(self: *const Ctx, ty: ids.TypeId) ?VecInfo {
        if (vecInfo(&self.mod.types, ty)) |vi| return vi;
        return if (self.half_view) vecInfoHalf(&self.mod.types, ty) else null;
    }

    fn constInt(self: *Ctx, blk: mir.MBlockId, rc: mir.RegClass, v: u64) SelectError!mir.VReg {
        const vr = try self.mf.newVReg(rc);
        _ = try self.mf.appendInst(blk, .{ .op = .const_int }, &.{
            def(vr, rc),
            .{ .kind = .{ .imm_i64 = @bitCast(v) }, .role = .use, .constraint = .{ .any_in_class = rc } },
        });
        return vr;
    }

    /// Both halves of a wide operand (an `i128` literal is materialized).
    fn wideOperand(self: *Ctx, blk: mir.MBlockId, op: module_mod.Operand) SelectError![2]mir.VReg {
        return switch (op) {
            .value => |v| .{ self.val_to_vreg[v.toIndex().?], self.val_hi[v.toIndex().?] },
            .literal => |lit| blk2: {
                if (lit != .int) return error.MirUnsupported;
                const u: u128 = @bitCast(lit.int);
                break :blk2 .{ try self.constInt(blk, .gpr64, @truncate(u)), try self.constInt(blk, .gpr64, @truncate(u >> 64)) };
            },
        };
    }

    /// Returns a vreg holding `op` (a value or a canonical literal of `bits`).
    fn operand(self: *Ctx, blk: mir.MBlockId, op: module_mod.Operand, bits: u8) SelectError!mir.VReg {
        switch (op) {
            .value => |v| return self.val_to_vreg[v.toIndex().?],
            .literal => |lit| {
                const rc = classForBits(bits);
                const vr = try self.mf.newVReg(rc);
                const raw = try literalBits(lit, bits);
                _ = try self.mf.appendInst(blk, .{ .op = .const_int }, &.{
                    def(vr, rc),
                    .{ .kind = .{ .imm_i64 = @bitCast(raw) }, .role = .use, .constraint = .{ .any_in_class = rc } },
                });
                return vr;
            },
        }
    }

    /// Returns a vreg holding an f32/f64 operand.
    fn fpOperand(self: *Ctx, blk: mir.MBlockId, op: module_mod.Operand, is64: bool) SelectError!mir.VReg {
        switch (op) {
            .value => |v| return self.val_to_vreg[v.toIndex().?],
            .literal => |lit| {
                const rc: mir.RegClass = if (is64) .fp64 else .fp32;
                const vr = try self.mf.newVReg(rc);
                const t = try self.mf.newVReg(.gpr64);
                _ = try self.mf.appendInst(blk, targetInst(.fconst), &.{ def(vr, rc), ecDef(t, .gpr64), imm(try fpLiteralBits(lit, is64)), imm(@intFromBool(is64)) });
                return vr;
            },
        }
    }

    /// Returns a vreg for an operand of any supported scalar type.
    fn anyOperand(self: *Ctx, blk: mir.MBlockId, op: module_mod.Operand, ty: ids.TypeId) SelectError!mir.VReg {
        if (intBits(&self.mod.types, ty, self.target)) |bits| return self.operand(blk, op, bits);
        if (isHalf(&self.mod.types, ty)) return switch (op) {
            .value => |v| self.val_to_vreg[v.toIndex().?],
            .literal => |lit| self.constInt(blk, .gpr32, try halfLiteralBits(&self.mod.types, lit, ty)),
        };
        return switch (self.mod.types.get(ty) orelse return error.MirUnsupported) {
            .f32 => self.fpOperand(blk, op, false),
            .f64 => self.fpOperand(blk, op, true),
            .vec => if (op == .value and (vecInfo(&self.mod.types, ty) != null or (self.ymm and wideKind(&self.mod.types, ty) == .vec256))) self.val_to_vreg[op.value.toIndex().?] else error.MirUnsupported,
            else => error.MirUnsupported,
        };
    }

    fn vecOf(self: *const Ctx, op: module_mod.Operand) ?VecInfo {
        return switch (op) {
            .value => |v| self.vinfo(self.valTy(v)),
            .literal => null,
        };
    }

    fn vreg(self: *const Ctx, op: module_mod.Operand) SelectError!mir.VReg {
        return switch (op) {
            .value => |v| self.val_to_vreg[v.toIndex().?],
            .literal => error.MirUnsupported,
        };
    }

    fn valTy(self: *const Ctx, v: ids.ValueId) ids.TypeId {
        return self.func.values.items[v.toIndex().?].ty;
    }

    fn edgeArgs(self: *Ctx, blk: mir.MBlockId, edge: module_mod.Edge, out: *std.ArrayList(mir.VReg)) SelectError!void {
        out.clearRetainingCapacity();
        const dst_params = self.func.blocks.items[edge.target.toIndex().?].params.items;
        const args = edge.args.slice(module_mod.Operand, self.func.edge_arg_pool.items);
        for (args, dst_params) |a, p| {
            if (self.isSplitTy(self.valTy(p))) {
                const halves = try self.wideOperand(blk, a);
                try out.append(self.allocator, halves[0]);
                try out.append(self.allocator, halves[1]);
            } else {
                try out.append(self.allocator, try self.anyOperand(blk, a, self.valTy(p)));
            }
        }
    }
};

/// The x86-64 side of `switch_lower.lower`. The scrutinee is zero-extended to 32 bits, or has 64.
const SwitchCtx = struct {
    ctx: *Ctx,
    block_map: []const mir.MBlockId,
    cases: []const module_mod.SwitchCase,
    default: module_mod.Edge,
    scr: mir.VReg,
    bits: u8,

    fn edgeOf(s: *SwitchCtx, e: u32) module_mod.Edge {
        return if (e == switch_lower.default_edge) s.default else s.cases[e].edge;
    }
    pub fn target(s: *SwitchCtx, e: u32) mir.MBlockId {
        return s.block_map[s.edgeOf(e).target.toIndex().?];
    }
    pub fn args(s: *SwitchCtx, b: mir.MBlockId, e: u32, out: *std.ArrayList(mir.VReg)) SelectError!void {
        return s.ctx.edgeArgs(b, s.edgeOf(e), out);
    }
    pub fn hasLiteralArgs(s: *SwitchCtx, e: u32) bool {
        for (s.edgeOf(e).args.slice(module_mod.Operand, s.ctx.func.edge_arg_pool.items)) |a| if (a == .literal) return true;
        return false;
    }
    /// `v` as the sign-extended immediate of a compare or subtraction of the scrutinee.
    fn imm32(s: *SwitchCtx, v: u64) ?i32 {
        return if (s.bits == 64) std.math.cast(i32, @as(i64, @bitCast(v))) else @bitCast(@as(u32, @truncate(v)));
    }
    fn compare(s: *SwitchCtx, b: mir.MBlockId, a: mir.VReg, cond: Cond, bits: u8, v: u64) SelectError!mir.VReg {
        const mf = s.ctx.mf;
        const d = try mf.newVReg(.gpr32);
        const rc = classForBits(bits);
        const small = if (bits == 64) std.math.cast(i32, @as(i64, @bitCast(v))) else s.imm32(v);
        if (small) |c| {
            _ = try mf.appendInst(b, targetInst(.cmp_set_imm), &.{ def(d, .gpr32), use(a, rc), imm(@backingInt(cond)), imm(bits), imm(@bitCast(@as(i64, c))) });
        } else {
            const t = try mf.newVReg(rc);
            _ = try mf.appendInst(b, .{ .op = .const_int }, &.{ def(t, rc), .{ .kind = .{ .imm_i64 = @bitCast(v) }, .role = .use, .constraint = .{ .any_in_class = rc } } });
            _ = try mf.appendInst(b, targetInst(.cmp_set), &.{ def(d, .gpr32), use(a, rc), use(t, rc), imm(@backingInt(cond)), imm(bits), imm(0) });
        }
        return d;
    }
    pub fn test_(s: *SwitchCtx, b: mir.MBlockId, below: bool, v: u64) SelectError!mir.VReg {
        return s.compare(b, s.scr, if (below) .b else .e, if (s.bits == 64) 64 else 32, v);
    }
    pub fn index(s: *SwitchCtx, b: mir.MBlockId, min: u64) SelectError!?mir.VReg {
        if (s.bits == 64 and min == 0) return s.scr;
        const mf = s.ctx.mf;
        const c = s.imm32(min) orelse return null;
        const d = try mf.newVReg(.gpr64);
        if (min == 0) {
            _ = try mf.appendInst(b, targetInst(.ext), &.{ def(d, .gpr64), use(s.scr, .gpr32), imm(@backingInt(ExtKind.mov32)) });
        } else {
            // The 32-bit form clears the upper half.
            var mi = targetInst(.alu_imm);
            mi.clobbers_flags = true;
            _ = try mf.appendInst(b, mi, &.{ def(d, .gpr64), use(s.scr, classForBits(s.bits)), imm(@backingInt(AluKind.sub)), imm(if (s.bits == 64) 64 else 32), imm(@bitCast(@as(i64, c))) });
        }
        return d;
    }
    pub fn above(s: *SwitchCtx, b: mir.MBlockId, idx: mir.VReg, max: u64) SelectError!mir.VReg {
        return s.compare(b, idx, .a, 64, max);
    }
    pub fn tableTarget(s: *SwitchCtx, b: mir.MBlockId, idx: mir.VReg) SelectError!mir.VReg {
        const mf = s.ctx.mf;
        const d = try mf.newVReg(.gpr64);
        const t = try mf.newVReg(.gpr64);
        var mi = targetInst(.switch_target);
        mi.clobbers_flags = true;
        _ = try mf.appendInst(b, mi, &.{ def(d, .gpr64), use(idx, .gpr64), ecDef(t, .gpr64) });
        return d;
    }
};

fn icmpCond(op: opcodes.Opcode) ?struct { cond: Cond, signed: bool } {
    return switch (op) {
        .icmp_eq, .ptrcmp_eq => .{ .cond = .e, .signed = false },
        .icmp_ne, .ptrcmp_ne => .{ .cond = .ne, .signed = false },
        .icmp_ult, .ptrcmp_lt => .{ .cond = .b, .signed = false },
        .icmp_ule, .ptrcmp_le => .{ .cond = .be, .signed = false },
        .icmp_ugt, .ptrcmp_gt => .{ .cond = .a, .signed = false },
        .icmp_uge, .ptrcmp_ge => .{ .cond = .ae, .signed = false },
        .icmp_slt => .{ .cond = .l, .signed = true },
        .icmp_sle => .{ .cond = .le, .signed = true },
        .icmp_sgt => .{ .cond = .g, .signed = true },
        .icmp_sge => .{ .cond = .ge, .signed = true },
        else => null,
    };
}

fn selectCall(
    ctx: *Ctx,
    blk: mir.MBlockId,
    is_indirect: bool,
    inst_ty: ids.TypeId,
    ops: []const module_mod.Operand,
    results: []const ids.ValueId,
    extra: module_mod.InstExtra,
    /// For a `tailcall`: where our own arguments came in.
    own: ?[]const abi.ArgLocation,
) SelectError!void {
    const mod = ctx.mod;
    const func = ctx.func;
    const mf = ctx.mf;
    const allocator = ctx.allocator;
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
        const callee = for (mod.functions.items) |*f| {
            if (ids.SymbolId.eql(f.name, extra.symbol)) break f;
        } else return error.MirUnsupported;
        cc = callee.cc;
        variadic = callee.variadic;
        for (callee.params.items, 0..) |pv, i| {
            try p_tys.append(allocator, callee.values.items[pv.toIndex().?].ty);
            try p_exts.append(allocator, callee.paramExt(i));
        }
        try r_tys.appendSlice(allocator, callee.result_types.items);
        try r_exts.appendSlice(allocator, callee.result_exts.items);
    }
    const fixed = p_tys.items.len;
    if (variadic) try mod.types.appendVarargs(allocator, inst_ty, &p_tys, &p_exts);
    var csig = abi.classifyCall(allocator, ctx.target, &mod.types, p_tys.items, r_tys.items, cc, p_exts.items, r_exts.items, if (variadic) fixed else null) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.UnsupportedAbiSignature,
    };
    defer csig.deinit();
    for (csig.results) |loc| if (loc == .stack) return error.MirUnsupported;
    if (own) |mine| if (stackEnd(csig.params) > stackEnd(mine)) return error.UnsupportedTailCall;

    var mops: std.ArrayList(mir.MOperand) = .empty;
    defer mops.deinit(allocator);
    if (is_indirect) {
        try mops.append(allocator, use(ctx.val_to_vreg[ops[0].value.toIndex().?], .gpr64));
    } else {
        try mops.append(allocator, .{ .kind = .{ .symbol = extra.symbol }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } });
    }
    const n_roots = mod.types.rootCount(inst_ty);
    const arg_ops = ops[@intFromBool(is_indirect) .. ops.len - n_roots];
    for (ops[ops.len - n_roots ..], 0..) |r, k| {
        if (ctx.roots.has(blk, k, if (r == .value) r.value else null)) continue;
        try ctx.roots.store(mf, blk, k, try ctx.anyOperand(blk, r, types.TypePool.ptr_host_id));
    }
    var ymm_args = false;
    for (r_tys.items) |t| if (!ctx.ymm and abi.isVec256(ctx.target, &mod.types, t)) return error.UnsupportedAbiSignature;
    for (arg_ops, p_tys.items, p_exts.items, csig.params, 0..) |ao, p_ty, p_ext, loc, k| {
        const wide = abi.isVec256(ctx.target, &mod.types, p_ty);
        if (wide and !ctx.ymm) return error.UnsupportedAbiSignature;
        ymm_args = ymm_args or wide;
        const rc = if (wide) .vec256 else classForType(&mod.types, p_ty, ctx.target) orelse return error.MirUnsupported;
        var vr = try ctx.anyOperand(blk, ao, p_ty);
        if (ctx.target.abi == .sysv and cc == .c and !isXmmClass(rc) and p_ext != .none) {
            const p_bits = intBits(&mod.types, p_ty, ctx.target);
            if (p_bits == 8 or p_bits == 16) {
                const kind: ExtKind = switch (p_ext) {
                    .signext => if (p_bits == 8) .sx8_32 else .sx16_32,
                    .zeroext => if (p_bits == 8) .zx8 else .zx16,
                    else => unreachable,
                };
                const ext_vr = try mf.newVReg(.gpr32);
                _ = try mf.appendInst(blk, targetInst(.ext), &.{ def(ext_vr, .gpr32), use(vr, .gpr32), imm(@backingInt(kind)) });
                vr = ext_vr;
            }
        }
        switch (loc) {
            .gpr => |g| try mops.append(allocator, .{ .kind = .{ .reg = .{ .vreg = vr } }, .role = .use, .constraint = .{ .fixed = gprPreg(g).preg } }),
            .xmm => |x| {
                try mops.append(allocator, .{ .kind = .{ .reg = .{ .vreg = vr } }, .role = .use, .constraint = .{ .fixed = fpPreg(x).preg } });
                if (csig.variadic and ctx.target.abi == .win64) {
                    const int_rc: mir.RegClass = if (rc == .fp64) .gpr64 else .gpr32;
                    const twin = try mf.newVReg(int_rc);
                    _ = try mf.appendInst(blk, targetInst(.fp_to_int_bits), &.{ def(twin, int_rc), use(vr, rc), imm(@intFromBool(rc == .fp64)) });
                    try mops.append(allocator, .{ .kind = .{ .reg = .{ .vreg = twin } }, .role = .use, .constraint = .{ .fixed = gprPreg(abi.win64_gpr_arg_regs[k]).preg } });
                }
            },
            .stack => |st| {
                var mi = targetInst(if (own != null) .store_in_stack else .store_out_stack);
                mi.has_side_effects = true;
                _ = try mf.appendInst(blk, mi, &.{ use(vr, rc), imm(st.offset), imm(if (isXmmClass(rc)) xmmMemSize(rc) else 3) });
            },
        }
    }
    // Callee-defined narrow results only have their low 8/16 bits specified: re-zero-extend.
    var fixups: [4]struct { tmp: mir.VReg, dst: mir.VReg, kind: ExtKind } = undefined;
    var n_fix: usize = 0;
    // The results of a tail call are for our caller.
    if (own == null) for (results[0 .. results.len - n_roots], csig.results) |rv, loc| {
        const dst = ctx.val_to_vreg[rv.toIndex().?];
        if (loc == .xmm) {
            try mops.append(allocator, .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .fixed = fpPreg(loc.xmm).preg } });
            continue;
        }
        const bits = try ctx.valBits(rv);
        var target_vr = dst;
        if (bits < 32) {
            if (n_fix == fixups.len) return error.MirUnsupported;
            target_vr = try mf.newVReg(.gpr64);
            fixups[n_fix] = .{ .tmp = target_vr, .dst = dst, .kind = if (bits == 16) .zx16 else .zx8 };
            n_fix += 1;
        }
        try mops.append(allocator, .{ .kind = .{ .reg = .{ .vreg = target_vr } }, .role = .def, .constraint = .{ .fixed = gprPreg(loc.gpr).preg } });
    };
    for (0..n_roots) |k| try mops.append(allocator, ctx.roots.operand(k));
    const ri = RegInfo.forTarget(ctx.target);
    mf.has_calls = true;
    if (own == null) mf.outgoing_arg_bytes = @max(mf.outgoing_arg_bytes, csig.stack_bytes) else mf.has_tail_calls = true;
    if (ctx.target.abi == .win64) mf.outgoing_arg_bytes = @max(mf.outgoing_arg_bytes, 32); // home space
    const kind: CallKind = if (csig.needs_varargs_al) (if (ymm_args) .varargs_ymm else .varargs) else if (ymm_args) .plain_ymm else .plain;
    _ = try mf.appendInst(blk, .{
        .op = .call,
        .target_opcode = @as(u16, @backingInt(kind)) | @as(u16, csig.vector_args) << 8,
        .clobber_gpr_mask = ri.caller_saved_gpr,
        .clobber_fp_mask = ri.caller_saved_fp,
        .clobbers_flags = true,
        .is_call = true,
        .may_tail = n_roots == 0 and !ymm_args and mayTail(csig.params),
        .must_tail = own != null,
        .safepoint = mod.types.safepointRoots(inst_ty) != null,
        .has_side_effects = true,
    }, mops.items);
    for (results[results.len - n_roots ..], 0..) |r, k| try ctx.roots.load(mf, blk, k, ctx.val_to_vreg[r.toIndex().?], r);
    for (fixups[0..n_fix]) |fx| {
        _ = try mf.appendInst(blk, targetInst(.ext), &.{ def(fx.dst, .gpr32), use(fx.tmp, .gpr64), imm(@backingInt(fx.kind)) });
    }
}

/// End of the last stack argument.
fn stackEnd(params: []const abi.ArgLocation) u32 {
    var end: u32 = 0;
    for (params) |loc| if (loc == .stack) {
        end = @max(end, loc.stack.offset + std.mem.alignForward(u32, loc.stack.size, 8));
    };
    return end;
}

fn mayTail(params: []const abi.ArgLocation) bool {
    for (params) |loc| if (loc == .stack) return false;
    return true;
}

pub fn selectFunction(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    features: features_mod.X86_64Features,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    optimize_size: bool,
) SelectError!mir.MFunction {
    return selectFunctionWith(allocator, target, features, mod, func, .{ .size = optimize_size });
}

pub const Options = struct {
    /// Os/Oz: prefer fewer code bytes.
    size: bool = false,
    /// Code for an ELF shared library.
    shared: bool = false,
    /// Instructions that may hold more FP values than there are spill scratches.
    wide_forms: bool = true,
    /// O2 and O3: a vector whose lanes are taken out is not tested for NaN there (`fp_canon.Uses`),
    /// and conversions to integers look at the result first, at the operand only if that is odd.
    speed: bool = false,
};

pub fn selectFunctionWith(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    features: features_mod.X86_64Features,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    options: Options,
) SelectError!mir.MFunction {
    if (!mod.isVerified()) return error.ModuleNotVerified;
    if (target.arch != .x86_64 or (target.abi != .sysv and target.abi != .win64)) return error.UnsupportedTarget;
    if (func.is_declaration) return error.FunctionIsDeclaration;

    // Before anything of the MIR exists: its tables are the largest of the selector (peak heap).
    var div_facts = try div_facts_mod.compute(allocator, mod, func, target);
    defer div_facts.deinit(allocator);
    var mf = mir.MFunction.init(allocator, func.name);
    mf.has_locs = mod.locs.items.len > 0;
    mf.cur_loc = func.loc;
    mf.func_loc = func.loc;
    errdefer mf.deinit();
    // P6.S1: growing the largest list by copies held it twice.
    try mf.operand_pool.ensureTotalCapacity(allocator, func.insts.items.len * 6);

    const val_to_vreg = try allocator.alloc(mir.VReg, func.values.items.len);
    defer allocator.free(val_to_vreg);
    @memset(val_to_vreg, mir.VReg.invalid);
    const val_hi = try allocator.alloc(mir.VReg, func.values.items.len);
    defer allocator.free(val_hi);
    @memset(val_hi, mir.VReg.invalid);
    const block_map = try allocator.alloc(mir.MBlockId, func.blocks.items.len);
    defer allocator.free(block_map);
    @memset(block_map, mir.MBlockId.invalid);

    for (func.block_order.items) |bid| {
        const b_idx = bid.toIndex().?;
        if (!func.blocks.items[b_idx].alive) continue;
        const mblk = try mf.createBlock();
        block_map[b_idx] = mblk;
        for (func.blocks.items[b_idx].params.items) |bp| {
            const bty = func.values.items[bp.toIndex().?].ty;
            switch (wideKind(&mod.types, bty)) {
                .none => {
                    const rc = classForType(&mod.types, bty, target) orelse return error.MirUnsupported;
                    val_to_vreg[bp.toIndex().?] = try mf.addBlockParam(mblk, rc);
                },
                .vec256 => if (features.avx2) {
                    val_to_vreg[bp.toIndex().?] = try mf.addBlockParam(mblk, .vec256);
                } else {
                    val_to_vreg[bp.toIndex().?] = try mf.addBlockParam(mblk, .vec128);
                    val_hi[bp.toIndex().?] = try mf.addBlockParam(mblk, .vec128);
                },
                .int128 => {
                    val_to_vreg[bp.toIndex().?] = try mf.addBlockParam(mblk, .gpr64);
                    val_hi[bp.toIndex().?] = try mf.addBlockParam(mblk, .gpr64);
                },
            }
        }
    }
    // P6.R5: widening pairwise sums as `pmaddwd`; FP conversions in halves.
    var pairs = try pair_fold.compute(allocator, func, &mod.types, .x86_64);
    defer pairs.deinit(allocator);
    for (func.values.items, 0..) |val, v_idx| {
        if (val_to_vreg[v_idx].isValid()) continue;
        switch (wideKind(&mod.types, val.ty)) {
            .none => {
                if (features.avx2 and wide_mask.is(&mod.types, func, @fromBackingInt(@intCast(v_idx)))) {
                    val_to_vreg[v_idx] = try mf.newVReg(.vec256);
                    continue;
                }
                const rc = classForType(&mod.types, val.ty, target) orelse {
                    if (pairs.absorbs(val.def)) continue;
                    // A 32-lane mask whose compare was removed.
                    if (val.def == .inst_result and !func.insts.items[val.def.inst_result.inst.toIndex().?].alive) continue;
                    return error.MirUnsupported;
                };
                val_to_vreg[v_idx] = try mf.newVReg(rc);
            },
            .vec256 => if (features.avx2) {
                val_to_vreg[v_idx] = try mf.newVReg(.vec256);
            } else {
                val_to_vreg[v_idx] = try mf.newVReg(.vec128);
                val_hi[v_idx] = try mf.newVReg(.vec128);
            },
            .int128 => {
                val_to_vreg[v_idx] = try mf.newVReg(.gpr64);
                val_hi[v_idx] = try mf.newVReg(.gpr64);
            },
        }
    }

    var ctx: Ctx = .{
        .allocator = allocator,
        .target = target,
        .mod = mod,
        .func = func,
        .mf = &mf,
        .val_to_vreg = val_to_vreg,
        .val_hi = val_hi,
        .ymm = features.avx2,
        .speed = options.speed,
    };
    defer ctx.slots.deinit(allocator);
    defer ctx.roots.deinit(allocator);
    defer ctx.clear.deinit(allocator);
    defer ctx.wide_masks.deinit(allocator);

    // Entry: copy register parameters out of their ABI registers; narrow values are re-zero-extended
    // because callers only define the low 8/16 bits.
    var p_tys: std.ArrayList(ids.TypeId) = .empty;
    defer p_tys.deinit(allocator);
    for (func.params.items) |pv| try p_tys.append(allocator, func.values.items[pv.toIndex().?].ty);
    var sig = abi.classifySignature(allocator, target, &mod.types, p_tys.items, func.result_types.items, func.cc, func.param_exts.items, func.result_exts.items) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.UnsupportedAbiSignature,
    };
    defer sig.deinit();

    if (!features.avx2) for ([_][]const ids.TypeId{ p_tys.items, func.result_types.items }) |tys| for (tys) |t| {
        if (abi.isVec256(target, &mod.types, t)) return error.UnsupportedAbiSignature;
    };

    const entry = mf.block_order.items[0];
    for (func.params.items, sig.params) |pv, loc| {
        const dst = val_to_vreg[pv.toIndex().?];
        const rc = mf.vregs.items[dst.toIndex().?];
        if (isXmmClass(rc) or rc == .vec256) {
            switch (loc) {
                .xmm => |x| _ = try mf.appendInst(entry, .{ .op = .copy }, &.{
                    def(dst, rc),
                    .{ .kind = .{ .reg = fpPreg(x) }, .role = .use, .constraint = .{ .fixed = fpPreg(x).preg } },
                }),
                .stack => |st| _ = try mf.appendInst(entry, targetInst(.load_in_stack), &.{ def(dst, rc), imm(st.offset), imm(xmmMemSize(rc)) }),
                .gpr => return error.MirUnsupported,
            }
            continue;
        }
        const bits = try ctx.valBits(pv);
        const reg = switch (loc) {
            .gpr => |g| g,
            .stack => |st| {
                _ = try mf.appendInst(entry, targetInst(.load_in_stack), &.{ def(dst, classForBits(bits)), imm(st.offset), imm(memSizeForBits(bits)) });
                continue;
            },
            else => return error.MirUnsupported,
        };
        const narrow = bits < 32;
        const tmp = if (narrow) try mf.newVReg(.gpr64) else dst;
        _ = try mf.appendInst(entry, .{ .op = .copy }, &.{
            def(tmp, mf.vregs.items[tmp.toIndex().?]),
            .{ .kind = .{ .reg = gprPreg(reg) }, .role = .use, .constraint = .{ .fixed = gprPreg(reg).preg } },
        });
        if (narrow) {
            const kind: ExtKind = if (bits == 16) .zx16 else .zx8;
            _ = try mf.appendInst(entry, targetInst(.ext), &.{ def(dst, .gpr32), use(tmp, .gpr64), imm(@backingInt(kind)) });
        }
    }
    for (sig.results) |loc| if (loc == .stack) return error.MirUnsupported;

    // HIR §5.2: NaN-producing FP results with bit-observing uses are computed into a raw vreg and
    // canonicalized into the value's vreg before the next instruction of the block.
    const canon_plan = fp_canon.planUses(allocator, mod, func, .{ .lanes = options.speed }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.MirUnsupported,
    };
    allocator.free(canon_plan.observed);
    const nan_plan = canon_plan.need;
    defer allocator.free(nan_plan);
    var canon_queue: CanonQueue = .{ .inline_only = options.size, .implied = options.wide_forms };
    if (!features.avx2) {
        for (mf.vregs.items) |rc| if (rc == .vec256) {
            canon_queue.inline_only = true;
        };
    }
    // M05P/P3.5: the inline vector sequence takes its constant from the entry block; `canon_cold`
    // needs none.
    const hoist: fp_canon.HoistNeeds = if (canon_queue.inline_only) fp_canon.computeHoistNeeds(mod, func, nan_plan) else .{};
    var canon_consts: CanonVecConsts = .{};
    if (hoist.f32_vec) {
        canon_consts.vf32 = try mf.newVReg(.vec128);
        const g = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(entry, targetInst(.vcanon_const), &.{ def(canon_consts.vf32, .vec128), ecDef(g, .gpr64), imm(0) });
    }
    if (hoist.f64_vec) {
        canon_consts.vf64 = try mf.newVReg(.vec128);
        const g = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(entry, targetInst(.vcanon_const), &.{ def(canon_consts.vf64, .vec128), ecDef(g, .gpr64), imm(1) });
    }
    // M05P/P3.2: address computations absorbed into every load/store using them.
    const fold_addr = try addr_fold.computeFolds(allocator, func, X86AddrFolder{ .target = target, .mod = mod, .func = func, .ymm = features.avx2, .chains = options.speed });
    defer allocator.free(fold_addr);
    const fold_idx = try offsetFolds(allocator, target, mod, func, fold_addr);
    defer allocator.free(fold_idx);
    ctx.fold_addr = fold_addr;
    ctx.fold_idx = fold_idx;
    var vec_consts: vec_const.Plan = if (options.speed) try vec_const.plan(allocator, mod, func, features.sse4_1) else .{};
    defer vec_consts.deinit(allocator);
    var narrow: StoredTruncs = .{ .vregs = val_to_vreg };
    try addr_fold.storeTruncs(allocator, &mod.types, func, &narrow);
    canon_queue.consts = canon_consts;

    var scratch_ops: std.ArrayList(module_mod.Operand) = .empty;
    defer scratch_ops.deinit(allocator);
    var edge_a: std.ArrayList(mir.VReg) = .empty;
    defer edge_a.deinit(allocator);
    var edge_b: std.ArrayList(mir.VReg) = .empty;
    defer edge_b.deinit(allocator);

    for (func.block_order.items) |bid| {
        const b_idx = bid.toIndex().?;
        const hblk = &func.blocks.items[b_idx];
        if (!hblk.alive) continue;
        const blk = block_map[b_idx];

        // HIR §5.2 / P3.5: raw FP block parameters with bit-observing uses are canonicalized at
        // block entry; the incoming edges carried them unchanged.
        for (hblk.params.items) |bp| {
            const pi = bp.toIndex().?;
            if (!nan_plan[pi]) continue;
            const raw = val_to_vreg[pi];
            const rc = mf.vregs.items[raw.toIndex().?];
            var is64 = rc == .fp64;
            if (rc == .vec128 or rc == .vec256) {
                const vi = vecInfo(&mod.types, func.values.items[pi].ty) orelse vecInfoHalf(&mod.types, func.values.items[pi].ty) orelse return error.MirUnsupported;
                if (!vi.fp) return error.MirUnsupported;
                is64 = vi.eb == 8;
            } else if (!isFpClass(rc)) return error.MirUnsupported;
            var pc: PendingCanon = .{ .value = pi, .raw = raw, .dst = if (canon_queue.inline_only) try mf.newVReg(rc) else raw, .is64 = is64, .vec = rc == .vec128 or rc == .vec256 };
            if (val_hi[pi].isValid()) {
                pc.raw_hi = val_hi[pi];
                pc.dst_hi = if (canon_queue.inline_only) try mf.newVReg(rc) else val_hi[pi];
            }
            if (canon_queue.len == canon_queue.items.len) try canon_queue.flush(func, &mf, blk, val_to_vreg, val_hi);
            canon_queue.items[canon_queue.len] = pc;
            canon_queue.len += 1;
            if (canon_queue.inline_only) try canon_queue.flush(func, &mf, blk, val_to_vreg, val_hi);
        }

        var ones: WordOnes = .{};
        for (hblk.insts.items) |iid| {
            const inst = func.insts.items[iid.toIndex().?];
            if (!inst.alive) continue;
            mf.cur_loc = func.spanOf(iid).loc;
            const hop = opcodes.fromId(inst.opcode).?;
            const results = func.instResults(iid) orelse &.{};
            const extra = func.instExtra(iid) orelse .none;
            if (pairs.skip.contains(@intCast(iid.toIndex().?))) continue;
            if (hop == .add and fold_idx[results[0].toIndex().?]) continue;
            if (results.len == 1 and vec_const.Plan.has(&vec_consts.dead, results[0])) continue;
            if (results.len == 1 and vec_const.Plan.has(&vec_consts.made, results[0])) {
                try selectVecConst(&mf, blk, features, vec_const.valueOf(mod, func, results[0]).?, val_to_vreg[results[0].toIndex().?], val_hi[results[0].toIndex().?]);
                continue;
            }
            if (canon_queue.mustFlushBefore(func, iid, hop)) try canon_queue.flush(func, &mf, blk, val_to_vreg, val_hi);
            const fold = pairs.roots.get(@intCast(iid.toIndex().?));
            if (results.len == 1 and pairs.needsCanon(fold, nan_plan, results[0])) {
                const ri = results[0].toIndex().?;
                const dst = val_to_vreg[ri];
                const rc = mf.vregs.items[dst.toIndex().?];
                var is64 = rc == .fp64;
                if (rc == .vec128 or rc == .vec256) {
                    const vi = vecInfo(&mod.types, func.values.items[ri].ty) orelse vecInfoHalf(&mod.types, func.values.items[ri].ty) orelse return error.MirUnsupported;
                    if (!vi.fp) return error.MirUnsupported;
                    is64 = vi.eb == 8;
                } else if (!isFpClass(rc)) return error.MirUnsupported;
                const raw = if (canon_queue.inline_only) try mf.newVReg(rc) else dst;
                val_to_vreg[ri] = raw;
                var pc: PendingCanon = .{ .value = ri, .raw = raw, .dst = dst, .is64 = is64, .vec = rc == .vec128 or rc == .vec256 };
                if (val_hi[ri].isValid()) {
                    const raw_hi = if (canon_queue.inline_only) try mf.newVReg(rc) else val_hi[ri];
                    pc.dst_hi = val_hi[ri];
                    pc.raw_hi = raw_hi;
                    val_hi[ri] = raw_hi;
                }
                canon_queue.items[canon_queue.len] = pc;
                canon_queue.len += 1;
            }
            scratch_ops.clearRetainingCapacity();
            const ops: []const module_mod.Operand = if (func.instRichOperands(iid)) |rich| rich else blk2: {
                const v_ops = func.instOperands(iid) orelse &.{};
                try scratch_ops.ensureUnusedCapacity(allocator, v_ops.len);
                for (v_ops) |v| scratch_ops.appendAssumeCapacity(.{ .value = v });
                break :blk2 scratch_ops.items;
            };

            if (fold) |m| if (m.kind != .masked_shift) {
                const dst = val_to_vreg[results[0].toIndex().?];
                switch (m.kind) {
                    .carry => {
                        const small = std.math.cast(i32, @as(i64, @bitCast(m.b_const)));
                        const b = if (m.b.isValid()) use(val_to_vreg[m.b.toIndex().?], .gpr64) else if (small) |k| imm(@bitCast(@as(i64, k))) else c: {
                            const t = try mf.newVReg(.gpr64);
                            _ = try mf.appendInst(blk, .{ .op = .const_int }, &.{ def(t, .gpr64), .{ .kind = .{ .imm_i64 = @bitCast(m.b_const) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } } });
                            break :c use(t, .gpr64);
                        };
                        var mi = targetInst(.add_carry);
                        mi.clobbers_flags = true;
                        _ = try mf.appendInst(blk, mi, &.{
                            if (m.sub and b.kind == .reg) ecDef(dst, .gpr64) else def(dst, .gpr64),
                            if (m.out.isValid()) ecDef(val_to_vreg[m.out.toIndex().?], .gpr64) else imm(0),
                            use(val_to_vreg[m.a.toIndex().?], .gpr64),
                            b,
                            if (m.acc.isValid()) use(val_to_vreg[m.acc.toIndex().?], .gpr64) else imm(0),
                            imm(@bitCast(carry_link.Mode{ .sub = m.sub, .once = m.once })),
                        });
                        mf.has_carry_links = true;
                    },
                    .mulhi => {
                        const b = if (m.b.isValid()) val_to_vreg[m.b.toIndex().?] else c: {
                            const t = try mf.newVReg(.gpr64);
                            _ = try mf.appendInst(blk, .{ .op = .const_int }, &.{ def(t, .gpr64), .{ .kind = .{ .imm_i64 = @bitCast(m.b_const) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } } });
                            break :c t;
                        };
                        var mi = targetInst(.mul_high);
                        mi.clobber_gpr_mask = rax_rdx_mask;
                        mi.clobbers_flags = true;
                        _ = try mf.appendInst(blk, mi, &.{
                            .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .fixed = gprPreg(.rdx).preg } },
                            use(val_to_vreg[m.a.toIndex().?], .gpr64),
                            use(b, .gpr64),
                            imm(@intFromBool(m.signed)),
                        });
                    },
                    .fp_wide => _ = try mf.appendInst(blk, targetInst(.vfwide), &.{ def(dst, .vec128), use(val_to_vreg[m.a.toIndex().?], .vec128), imm(@intFromBool(m.high)) }),
                    .fp_narrow => _ = try mf.appendInst(blk, targetInst(.vfnarrow), &.{ ecDef(dst, .vec128), use(val_to_vreg[m.a.toIndex().?], .vec128), use(val_to_vreg[m.b.toIndex().?], .vec128), ecDef(try mf.newVReg(.vec128), .vec128) }),
                    else => try selectPair(&ctx, blk, m, results[0], &ones),
                }
                continue;
            };
            if (try selectWide(&ctx, blk, features, hop, inst.ty, ops, results, extra)) continue;
            if (try selectVectorOrGap(&ctx, blk, features, hop, inst.ty, ops, results, extra)) continue;

            switch (hop) {
                .const_op => {
                    const dst = val_to_vreg[results[0].toIndex().?];
                    const crc = mf.vregs.items[dst.toIndex().?];
                    if (isFpClass(crc)) {
                        const t = try mf.newVReg(.gpr64);
                        _ = try mf.appendInst(blk, targetInst(.fconst), &.{ def(dst, crc), ecDef(t, .gpr64), imm(try fpLiteralBits(ops[0].literal, crc == .fp64)), imm(@intFromBool(crc == .fp64)) });
                        continue;
                    }
                    if (isHalf(&mod.types, ctx.valTy(results[0]))) {
                        _ = try mf.appendInst(blk, .{ .op = .const_int }, &.{
                            def(dst, .gpr32),
                            .{ .kind = .{ .imm_i64 = @bitCast(try halfLiteralBits(&mod.types, ops[0].literal, ctx.valTy(results[0]))) }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                        });
                        continue;
                    }
                    const bits = try ctx.valBits(results[0]);
                    const rc = classForBits(bits);
                    _ = try mf.appendInst(blk, .{ .op = .const_int }, &.{
                        def(dst, rc),
                        .{ .kind = .{ .imm_i64 = @bitCast(try literalBits(ops[0].literal, bits)) }, .role = .use, .constraint = .{ .any_in_class = rc } },
                    });
                },
                .add, .sub, .mul, .bit_and, .bit_or, .bit_xor => {
                    const bits = try ctx.valBits(results[0]);
                    const kind: AluKind = switch (hop) {
                        .add => .add,
                        .sub => .sub,
                        .mul => .mul,
                        .bit_and => .@"and",
                        .bit_or => .@"or",
                        .bit_xor => .xor,
                        else => unreachable,
                    };
                    if (bits == 1 and (kind == .add or kind == .sub or kind == .mul)) return error.MirUnsupported;
                    const rc = classForBits(bits);
                    // P3.2: a constant operand that fits a sign-extended imm32 stays an immediate.
                    if (kind != .mul) imm_blk: {
                        var x_op = ops[0];
                        var cv = addr_fold.intConstOf(func, ops[1]);
                        if (cv == null and kind != .sub) {
                            cv = addr_fold.intConstOf(func, ops[0]);
                            x_op = ops[1];
                        }
                        const c = cv orelse break :imm_blk;
                        if (x_op != .value) break :imm_blk;
                        // P6.R8: narrow bitwise operations keep the upper bits clear with an unsigned constant.
                        const v = if (bits < 32 and kind != .add and kind != .sub) @as(i32, @intCast(maskedConst(c, bits))) else std.math.cast(i32, addr_fold.signedAt(c, bits)) orelse break :imm_blk;
                        _ = try mf.appendInst(blk, targetInst(.alu_imm), &.{
                            def(val_to_vreg[results[0].toIndex().?], rc), use(val_to_vreg[x_op.value.toIndex().?], rc), imm(@backingInt(kind)), imm(bits), imm(@bitCast(@as(i64, v))),
                        });
                        continue;
                    }
                    // P6.R11: small constants stay immediates, powers of two too (`shl` measured no faster: P6.R1).
                    if (kind == .mul) imm_blk: {
                        const right = addr_fold.intConstOf(func, ops[1]);
                        const c = right orelse addr_fold.intConstOf(func, ops[0]) orelse break :imm_blk;
                        const x_op = if (right != null) ops[0] else ops[1];
                        if (x_op != .value) break :imm_blk;
                        const dst = def(val_to_vreg[results[0].toIndex().?], rc);
                        const x = use(val_to_vreg[x_op.value.toIndex().?], rc);
                        const v = std.math.cast(i32, addr_fold.signedAt(c, bits)) orelse break :imm_blk;
                        _ = try mf.appendInst(blk, targetInst(.mul_imm), &.{ dst, x, imm(bits), imm(@bitCast(@as(i64, v))) });
                        continue;
                    }
                    const a = try ctx.operand(blk, ops[0], bits);
                    const b = try ctx.operand(blk, ops[1], bits);
                    _ = try mf.appendInst(blk, targetInst(.alu), &.{
                        def(val_to_vreg[results[0].toIndex().?], rc), use(a, rc), use(b, rc), imm(@backingInt(kind)), imm(bits),
                    });
                },
                .shl, .lshr, .ashr, .rotl, .rotr => {
                    const bits = try ctx.valBits(results[0]);
                    if (bits == 1) return error.MirUnsupported;
                    const in_range = fold != null and fold.?.kind == .masked_shift;
                    const kind: ShiftKind = switch (hop) {
                        .shl => if (in_range) .shl_inrange else .shl,
                        .lshr => if (in_range) .lshr_inrange else .lshr,
                        .ashr => if (in_range) .ashr_inrange else .ashr,
                        .rotl => .rotl,
                        .rotr => .rotr,
                        else => unreachable,
                    };
                    const rc = classForBits(bits);
                    const rot = kind == .rotl or kind == .rotr;
                    // M05P/P6.R1: a constant amount below the width cannot trap (HIR: amounts are
                    // unsigned, `shl`/`lshr`/`ashr` by >= width trap, rotates take the amount modulo
                    // the width). Out-of-range constants keep the checked register form, which traps;
                    // 8/16-bit rotates keep the `cl` form.
                    if (!in_range and (!rot or bits >= 32)) imm_blk: {
                        var amt = maskedConst(addr_fold.intConstOf(func, ops[1]) orelse break :imm_blk, bits);
                        if (rot) amt %= bits;
                        if (amt >= bits) break :imm_blk;
                        const dst = val_to_vreg[results[0].toIndex().?];
                        const x = try ctx.operand(blk, ops[0], bits);
                        if (amt == 0) {
                            _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ def(dst, rc), use(x, rc) });
                        } else {
                            _ = try mf.appendInst(blk, targetInst(.shift_imm), &.{ def(dst, rc), use(x, rc), imm(@backingInt(kind)), imm(bits), imm(amt) });
                        }
                        continue;
                    }
                    const a = try ctx.operand(blk, ops[0], bits);
                    const c = if (in_range) val_to_vreg[fold.?.a.toIndex().?] else try ctx.operand(blk, ops[1], bits);
                    if (options.speed and features.bmi2 and !rot and bits >= 32) {
                        var mi = targetInst(.shiftx);
                        mi.clobbers_flags = !in_range;
                        mi.has_side_effects = !in_range; // out-of-range shift traps
                        _ = try mf.appendInst(blk, mi, &.{ def(val_to_vreg[results[0].toIndex().?], rc), use(a, rc), use(c, rc), imm(@backingInt(kind)), imm(bits) });
                        continue;
                    }
                    var mi = targetInst(.shift);
                    mi.clobber_gpr_mask = @as(u32, 1) << @backingInt(abi.Gpr.rcx);
                    mi.clobbers_flags = true;
                    mi.has_side_effects = !rot and !in_range; // out-of-range shift traps
                    _ = try mf.appendInst(blk, mi, &.{
                        .{ .kind = .{ .reg = .{ .vreg = val_to_vreg[results[0].toIndex().?] } }, .role = .early_clobber_def, .constraint = .{ .any_in_class = rc } },
                        use(a, rc),
                        use(c, rc),
                        imm(@backingInt(kind)),
                        imm(bits),
                    });
                },
                .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge, .ptrcmp_eq, .ptrcmp_ne, .ptrcmp_lt, .ptrcmp_le, .ptrcmp_gt, .ptrcmp_ge => {
                    const cc = icmpCond(hop).?;
                    const cmp_val = if (ops[0] == .value) ops[0].value else if (ops[1] == .value) ops[1].value else return error.MirUnsupported;
                    const bits = try ctx.valBits(cmp_val);
                    if (bits == 1 and cc.signed) return error.MirUnsupported;
                    const rc = classForBits(bits);
                    if (ops[0] == .value) imm_blk: {
                        const c = addr_fold.intConstOf(func, ops[1]) orelse break :imm_blk;
                        // P6.R8: narrow values are zero-extended, so only signed orders need a narrow
                        // compare, whose constant is one byte (a 16-bit one stalls the decoder).
                        const v = if (bits < 32 and !cc.signed) @as(i32, @intCast(maskedConst(c, bits))) else std.math.cast(i32, addr_fold.signedAt(c, bits)) orelse break :imm_blk;
                        if (bits == 16 and cc.signed and std.math.cast(i8, v) == null) break :imm_blk;
                        const cmp_bits: u8 = if (bits < 32 and !cc.signed) 32 else bits;
                        _ = try mf.appendInst(blk, targetInst(.cmp_set_imm), &.{
                            def(val_to_vreg[results[0].toIndex().?], .gpr32), use(val_to_vreg[ops[0].value.toIndex().?], rc), imm(@backingInt(cc.cond)), imm(cmp_bits), imm(@bitCast(@as(i64, v))),
                        });
                        continue;
                    }
                    const a = try ctx.operand(blk, ops[0], bits);
                    const b = try ctx.operand(blk, ops[1], bits);
                    _ = try mf.appendInst(blk, targetInst(.cmp_set), &.{
                        def(val_to_vreg[results[0].toIndex().?], .gpr32), use(a, rc), use(b, rc), imm(@backingInt(cc.cond)), imm(bits), imm(@intFromBool(cc.signed)),
                    });
                },
                .select => {
                    const src = mf.vregs.items[val_to_vreg[results[0].toIndex().?].toIndex().?];
                    if (isXmmClass(src)) {
                        const is64 = src == .fp64;
                        const c = try ctx.operand(blk, ops[0], 1);
                        const t = if (src == .vec128) ctx.val_to_vreg[ops[1].value.toIndex().?] else try ctx.fpOperand(blk, ops[1], is64);
                        const f = if (src == .vec128) ctx.val_to_vreg[ops[2].value.toIndex().?] else try ctx.fpOperand(blk, ops[2], is64);
                        _ = try mf.appendInst(blk, targetInst(.fselect), &.{ ecDef(val_to_vreg[results[0].toIndex().?], src), use(c, .gpr32), use(t, src), use(f, src) });
                        continue;
                    }
                    const bits = try ctx.valBits(results[0]);
                    const rc = classForBits(bits);
                    const c = try ctx.operand(blk, ops[0], 1);
                    const t = try ctx.anyOperand(blk, ops[1], ctx.valTy(results[0]));
                    const f = try ctx.anyOperand(blk, ops[2], ctx.valTy(results[0]));
                    _ = try mf.appendInst(blk, targetInst(.select), &.{
                        def(val_to_vreg[results[0].toIndex().?], rc), use(c, .gpr32), use(t, rc), use(f, rc), imm(bits),
                    });
                },
                .fadd, .fsub, .fmul, .fdiv => {
                    const rc = mf.vregs.items[val_to_vreg[results[0].toIndex().?].toIndex().?];
                    if (!isFpClass(rc)) return error.MirUnsupported;
                    const is64 = rc == .fp64;
                    const kind: FBinKind = switch (hop) {
                        .fadd => .add,
                        .fsub => .sub,
                        .fmul => .mul,
                        else => .div,
                    };
                    const a = try ctx.fpOperand(blk, ops[0], is64);
                    const b = try ctx.fpOperand(blk, ops[1], is64);
                    const d = val_to_vreg[results[0].toIndex().?];
                    const dop = if (kind == .sub or kind == .div) ecDef(d, rc) else def(d, rc);
                    _ = try mf.appendInst(blk, targetInst(.fbin), &.{ dop, use(a, rc), use(b, rc), imm(@backingInt(kind)), imm(@intFromBool(is64)) });
                },
                .fsqrt, .fneg, .fabs => {
                    const rc = mf.vregs.items[val_to_vreg[results[0].toIndex().?].toIndex().?];
                    if (!isFpClass(rc)) return error.MirUnsupported;
                    const is64 = rc == .fp64;
                    const kind: FUnaryKind = switch (hop) {
                        .fsqrt => .sqrt,
                        .fneg => .neg,
                        else => .abs,
                    };
                    const a = try ctx.fpOperand(blk, ops[0], is64);
                    const t = try mf.newVReg(.gpr64);
                    const tx = try mf.newVReg(rc);
                    if (options.speed and kind != .sqrt) {
                        const sign: u64 = if (is64) 1 << 63 else 1 << 31;
                        _ = try mf.appendInst(blk, targetInst(.fconst), &.{ def(tx, rc), ecDef(t, .gpr64), imm(if (kind == .neg) sign else sign - 1), imm(@intFromBool(is64)) });
                        _ = try mf.appendInst(blk, targetInst(.fsign), &.{ def(val_to_vreg[results[0].toIndex().?], rc), use(a, rc), use(tx, rc), imm(@intFromBool(kind == .neg)), imm(@intFromBool(is64)) });
                        continue;
                    }
                    _ = try mf.appendInst(blk, targetInst(.funary), &.{ ecDef(val_to_vreg[results[0].toIndex().?], rc), use(a, rc), ecDef(t, .gpr64), ecDef(tx, rc), imm(@backingInt(kind)), imm(@intFromBool(is64)) });
                },
                .fmin, .fmax, .fminnum, .fmaxnum => {
                    const rc = mf.vregs.items[val_to_vreg[results[0].toIndex().?].toIndex().?];
                    if (!isFpClass(rc)) return error.MirUnsupported;
                    const is64 = rc == .fp64;
                    const kind: FMinMaxKind = switch (hop) {
                        .fmin => .min,
                        .fmax => .max,
                        .fminnum => .minnum,
                        else => .maxnum,
                    };
                    const a = try ctx.fpOperand(blk, ops[0], is64);
                    const b = try ctx.fpOperand(blk, ops[1], is64);
                    const g1 = try mf.newVReg(.gpr64);
                    var mi = targetInst(.fminmax);
                    mi.clobbers_flags = true;
                    _ = try mf.appendInst(blk, mi, &.{ def(val_to_vreg[results[0].toIndex().?], rc), use(a, rc), use(b, rc), ecDef(g1, .gpr64), imm(@backingInt(kind)), imm(@intFromBool(is64)) });
                },
                .ffloor, .fceil, .ftrunc, .froundeven => {
                    const rc = mf.vregs.items[val_to_vreg[results[0].toIndex().?].toIndex().?];
                    // Exact integral rounding needs SSE4.1 ROUNDSS/SD; baseline falls back (and is rejected there).
                    if (!isFpClass(rc) or !features.sse4_1) return error.MirUnsupported;
                    const mode = roundMode(hop);
                    const a = try ctx.fpOperand(blk, ops[0], rc == .fp64);
                    _ = try mf.appendInst(blk, targetInst(.fround), &.{ def(val_to_vreg[results[0].toIndex().?], rc), use(a, rc), imm(mode), imm(@intFromBool(rc == .fp64)) });
                },
                .fma => {
                    const rc = mf.vregs.items[val_to_vreg[results[0].toIndex().?].toIndex().?];
                    if (!isFpClass(rc) or !features.fma) return error.MirUnsupported;
                    const is64 = rc == .fp64;
                    const a = try ctx.fpOperand(blk, ops[0], is64);
                    const b = try ctx.fpOperand(blk, ops[1], is64);
                    const c = try ctx.fpOperand(blk, ops[2], is64);
                    _ = try mf.appendInst(blk, targetInst(.fma), &.{ def(val_to_vreg[results[0].toIndex().?], rc), use(a, rc), use(b, rc), use(c, rc), imm(@intFromBool(is64)) });
                },
                .fcmp_oeq, .fcmp_one, .fcmp_olt, .fcmp_ole, .fcmp_ogt, .fcmp_oge, .fcmp_ord, .fcmp_ueq, .fcmp_une, .fcmp_ult, .fcmp_ule, .fcmp_ugt, .fcmp_uge, .fcmp_uno => {
                    const cmp_ty = if (ops[0] == .value) ctx.valTy(ops[0].value) else if (ops[1] == .value) ctx.valTy(ops[1].value) else return error.MirUnsupported;
                    const rc = classForType(&mod.types, cmp_ty, target) orelse return error.MirUnsupported;
                    if (!isFpClass(rc)) return error.MirUnsupported;
                    const is64 = rc == .fp64;
                    const kind: FCmpKind = switch (hop) {
                        .fcmp_oeq => .oeq,
                        .fcmp_one => .one,
                        .fcmp_olt => .olt,
                        .fcmp_ole => .ole,
                        .fcmp_ogt => .ogt,
                        .fcmp_oge => .oge,
                        .fcmp_ord => .ord,
                        .fcmp_ueq => .ueq,
                        .fcmp_une => .une,
                        .fcmp_ult => .ult,
                        .fcmp_ule => .ule,
                        .fcmp_ugt => .ugt,
                        .fcmp_uge => .uge,
                        else => .uno,
                    };
                    const a = try ctx.fpOperand(blk, ops[0], is64);
                    const b = try ctx.fpOperand(blk, ops[1], is64);
                    if (kind != .one) {
                        var mi = targetInst(if (kind == .oeq or kind == .une) .fcmp_eq else .fcmp_set);
                        mi.clobbers_flags = true;
                        _ = try mf.appendInst(blk, mi, &.{ def(val_to_vreg[results[0].toIndex().?], .gpr32), use(a, rc), use(b, rc), imm(@backingInt(kind)), imm(@intFromBool(is64)) });
                        continue;
                    }
                    const t = try mf.newVReg(.gpr32);
                    var mi = targetInst(.fcmp);
                    mi.clobbers_flags = true;
                    _ = try mf.appendInst(blk, mi, &.{ def(val_to_vreg[results[0].toIndex().?], .gpr32), use(a, rc), use(b, rc), ecDef(t, .gpr32), imm(@backingInt(kind)), imm(@intFromBool(is64)) });
                },
                .sitofp, .uitofp, .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating, .fpext, .fptrunc, .bitcast => {
                    if (ops[0] != .value) return error.MirUnsupported;
                    const d = val_to_vreg[results[0].toIndex().?];
                    const s_v = val_to_vreg[ops[0].value.toIndex().?];
                    const drc = mf.vregs.items[d.toIndex().?];
                    const src = mf.vregs.items[s_v.toIndex().?];
                    switch (hop) {
                        .sitofp, .uitofp => {
                            if (!isFpClass(drc) or isFpClass(src)) return error.MirUnsupported;
                            const sb = try ctx.valBits(ops[0].value);
                            if (sb == 1) return error.MirUnsupported;
                            const t = try mf.newVReg(.gpr64);
                            if (hop == .sitofp) {
                                _ = try mf.appendInst(blk, targetInst(.sitofp), &.{ def(d, drc), use(s_v, src), ecDef(t, .gpr64), imm(sb), imm(@intFromBool(drc == .fp64)) });
                            } else {
                                const t2 = try mf.newVReg(.gpr64);
                                _ = try mf.appendInst(blk, targetInst(.uitofp), &.{ def(d, drc), use(s_v, src), ecDef(t, .gpr64), ecDef(t2, .gpr64), imm(sb), imm(@intFromBool(drc == .fp64)) });
                            }
                        },
                        .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating => {
                            if (isFpClass(drc) or !isFpClass(src)) return error.MirUnsupported;
                            const db = try ctx.valBits(results[0]);
                            if (db == 1) return error.MirUnsupported;
                            const tx = try mf.newVReg(.fp64);
                            const tx2 = try mf.newVReg(.fp64);
                            const tg = try mf.newVReg(.gpr64);
                            var mi = targetInst(.fptoint);
                            mi.clobbers_flags = true;
                            mi.has_side_effects = hop == .fptosi or hop == .fptoui; // NaN/out-of-range traps
                            _ = try mf.appendInst(blk, mi, &.{
                                ecDef(d, drc),                                                  use(s_v, src),                                                             ecDef(tx, .fp64),                ecDef(tx2, .fp64),                             ecDef(tg, .gpr64), imm(db),
                                imm(@intFromBool(hop == .fptosi or hop == .fptosi_saturating)), imm(@intFromBool(hop == .fptosi_saturating or hop == .fptoui_saturating)), imm(@intFromBool(src == .fp64)), imm(@intFromBool(options.speed and db >= 32)),
                            });
                        },
                        .fpext, .fptrunc => {
                            if (!isFpClass(drc) or !isFpClass(src) or drc == src) return error.MirUnsupported;
                            _ = try mf.appendInst(blk, targetInst(.fcvt), &.{ def(d, drc), use(s_v, src), imm(@intFromBool(drc == .fp64)) });
                        },
                        .bitcast => {
                            if (drc == .vec128 or src == .vec128) {
                                if (drc != src or vecInfo(&mod.types, inst.ty).?.mask or vecInfo(&mod.types, ctx.valTy(ops[0].value)).?.mask) return error.MirUnsupported;
                                _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ def(d, drc), use(s_v, src) });
                            } else if (isFpClass(drc) and isFpClass(src)) {
                                if (drc != src) return error.MirUnsupported;
                                _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ def(d, drc), use(s_v, src) });
                            } else if (isFpClass(drc)) {
                                if ((drc == .fp64) != (src == .gpr64)) return error.MirUnsupported;
                                _ = try mf.appendInst(blk, targetInst(.int_to_fp_bits), &.{ def(d, drc), use(s_v, src), imm(@intFromBool(drc == .fp64)) });
                            } else if (isFpClass(src)) {
                                if ((src == .fp64) != (drc == .gpr64)) return error.MirUnsupported;
                                _ = try mf.appendInst(blk, targetInst(.fp_to_int_bits), &.{ def(d, drc), use(s_v, src), imm(@intFromBool(src == .fp64)) });
                            } else {
                                const db = try ctx.valBits(results[0]);
                                const sb = try ctx.valBits(ops[0].value);
                                if (db != sb) return error.MirUnsupported;
                                _ = try mf.appendInst(blk, targetInst(.ext), &.{ def(d, drc), use(s_v, src), imm(@backingInt(if (db == 64) ExtKind.mov64 else ExtKind.mov32)) });
                            }
                        },
                        else => unreachable,
                    }
                },
                .trunc, .zext, .sext, .booltoint, .inttobool, .ptrtoint, .inttoptr => {
                    if (ops[0] != .value) return error.MirUnsupported;
                    const db = try ctx.valBits(results[0]);
                    const sb = try ctx.valBits(ops[0].value);
                    const kind: ExtKind = switch (hop) {
                        .inttobool => if (sb == 64) .to_bool64 else .to_bool32,
                        .sext => switch (sb) {
                            8 => if (db == 16) .sx8_16 else if (db == 64) .sx8_64 else if (db == 32) .sx8_32 else if (db == 8) .mov32 else return error.MirUnsupported,
                            16 => if (db == 64) .sx16_64 else if (db == 32) .sx16_32 else if (db == 16) .mov32 else return error.MirUnsupported,
                            32 => if (db == 64) .sx32_64 else if (db == 32) .mov32 else return error.MirUnsupported,
                            64 => if (db == 64) .mov64 else return error.MirUnsupported,
                            else => return error.MirUnsupported,
                        },
                        else => if (db == 1)
                            (if (sb == 1) ExtKind.mov32 else return error.MirUnsupported)
                        else if (db < sb and db == 8)
                            .zx8
                        else if (db < sb and db == 16)
                            .zx16
                        else if (db == 64 and sb == 64)
                            .mov64
                        else
                            .mov32,
                    };
                    if (hop == .trunc and val_to_vreg[results[0].toIndex().?].toIndex() == val_to_vreg[ops[0].value.toIndex().?].toIndex()) continue; // `StoredTruncs`
                    if (kind == .mov32 and db == 32) {
                        // Narrow values are zero-extended; the upper half of an i32 register means nothing.
                        _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ def(val_to_vreg[results[0].toIndex().?], .gpr32), use(val_to_vreg[ops[0].value.toIndex().?], .gpr32) });
                        continue;
                    }
                    const k = if (kind == .mov32 and db == 64 and (sb < 32 or try ctx.clear.has(allocator, ctx.func, ops[0].value))) ExtKind.clear32 else kind;
                    _ = try mf.appendInst(blk, targetInst(.ext), &.{
                        def(val_to_vreg[results[0].toIndex().?], classForBits(db)), use(val_to_vreg[ops[0].value.toIndex().?], classForBits(sb)), imm(@backingInt(k)),
                    });
                },
                .sdiv, .udiv, .srem, .urem => {
                    const bits = try ctx.valBits(results[0]);
                    if (bits == 1) return error.MirUnsupported;
                    const rc = classForBits(bits);
                    const kind: DivKind = switch (hop) {
                        .sdiv => .sdiv,
                        .udiv => .udiv,
                        .srem => .srem,
                        .urem => .urem,
                        else => unreachable,
                    };
                    const facts = div_facts.get(iid);
                    if (facts.second) continue; // computed with the first division of the pair
                    const a = try ctx.operand(blk, ops[0], bits);
                    const b = try ctx.operand(blk, ops[1], bits);
                    var mi = targetInst(if (facts.partner.isValid()) .divrem_both else .divrem);
                    mi.clobber_gpr_mask = rax_rdx_mask;
                    mi.clobbers_flags = true;
                    mi.has_side_effects = true; // division by zero / MIN / -1 trap
                    const mine = val_to_vreg[results[0].toIndex().?];
                    const fact = imm(@as(u8, @bitCast(facts.fact)));
                    if (facts.partner.isValid()) {
                        const other = val_to_vreg[func.instResults(facts.partner).?[0].toIndex().?];
                        const rem_first = kind == .srem or kind == .urem;
                        _ = try mf.appendInst(blk, mi, &.{
                            .{ .kind = .{ .reg = .{ .vreg = if (rem_first) other else mine } }, .role = .def, .constraint = .{ .fixed = gprPreg(.rax).preg } },
                            ecDef(if (rem_first) mine else other, rc),
                            use(a, rc),
                            use(b, rc),
                            imm(@backingInt(@as(DivKind, if (kind == .sdiv or kind == .srem) .sdiv else .udiv))),
                            imm(bits),
                            fact,
                        });
                    } else _ = try mf.appendInst(blk, mi, &.{ ecDef(mine, rc), use(a, rc), use(b, rc), imm(@backingInt(kind)), imm(bits), fact });
                },
                .neg, .bit_not, .bswap => {
                    const bits = try ctx.valBits(results[0]);
                    if (bits == 1 and hop != .bit_not) return error.MirUnsupported;
                    if (hop == .bswap and bits == 8) return error.MirUnsupported;
                    const rc = classForBits(bits);
                    const kind: UnaryKind = switch (hop) {
                        .neg => .neg,
                        .bit_not => .not,
                        .bswap => .bswap,
                        else => unreachable,
                    };
                    const a = try ctx.operand(blk, ops[0], bits);
                    _ = try mf.appendInst(blk, targetInst(.unary), &.{ def(val_to_vreg[results[0].toIndex().?], rc), use(a, rc), imm(@backingInt(kind)), imm(bits) });
                },
                .clz, .ctz, .popcnt, .bitrev => {
                    const bits = try ctx.valBits(results[0]);
                    if (bits == 1) return error.MirUnsupported;
                    const rc = classForBits(bits);
                    const kind: BitKind = switch (hop) {
                        .clz => .clz,
                        .ctz => .ctz,
                        .popcnt => .popcnt,
                        .bitrev => .bitrev,
                        else => unreachable,
                    };
                    var feats: u64 = 0;
                    if (features.lzcnt) feats |= feat_lzcnt;
                    if (features.bmi1) feats |= feat_bmi1;
                    if (features.popcnt) feats |= feat_popcnt;
                    const a = try ctx.operand(blk, ops[0], bits);
                    if (bits == 64 and (kind == .bitrev or (kind == .popcnt and !features.popcnt))) {
                        try selectMasked64(&ctx, blk, kind, val_to_vreg[results[0].toIndex().?], a);
                        continue;
                    }
                    const t1 = try mf.newVReg(.gpr64);
                    var mi = targetInst(.bitcount);
                    mi.clobbers_flags = true;
                    _ = try mf.appendInst(blk, mi, &.{
                        ecDef(val_to_vreg[results[0].toIndex().?], rc), use(a, rc), ecDef(t1, .gpr64), imm(@backingInt(kind)), imm(bits), imm(feats),
                    });
                },
                .guard => {
                    const c = try ctx.operand(blk, ops[0], 1);
                    var mi = targetInst(.guard);
                    mi.has_side_effects = true;
                    mi.clobbers_flags = true;
                    _ = try mf.appendInst(blk, mi, &.{use(c, .gpr32)});
                },
                .add_checked_s, .add_checked_u, .sub_checked_s, .sub_checked_u, .mul_checked_s, .mul_checked_u, .add_trap_s, .add_trap_u, .sub_trap_s, .sub_trap_u, .mul_trap_s, .mul_trap_u => {
                    const bits = try ctx.valBits(results[0]);
                    if (bits == 1) return error.MirUnsupported;
                    const rc = classForBits(bits);
                    const kind: OvfKind = switch (hop) {
                        .add_checked_s, .add_checked_u, .add_trap_s, .add_trap_u => .add,
                        .sub_checked_s, .sub_checked_u, .sub_trap_s, .sub_trap_u => .sub,
                        else => .mul,
                    };
                    const signed = switch (hop) {
                        .add_checked_s, .sub_checked_s, .mul_checked_s, .add_trap_s, .sub_trap_s, .mul_trap_s => true,
                        else => false,
                    };
                    const trap = switch (hop) {
                        .add_trap_s, .add_trap_u, .sub_trap_s, .sub_trap_u, .mul_trap_s, .mul_trap_u => true,
                        else => false,
                    };
                    const a = try ctx.operand(blk, ops[0], bits);
                    const b = try ctx.operand(blk, ops[1], bits);
                    const flag = if (trap) try mf.newVReg(.gpr32) else val_to_vreg[results[1].toIndex().?];
                    const t = try mf.newVReg(.gpr64);
                    var mi = targetInst(.ovf);
                    mi.clobbers_flags = true;
                    mi.has_side_effects = trap;
                    if (kind == .mul and !signed and bits == 64) mi.clobber_gpr_mask = rax_rdx_mask;
                    _ = try mf.appendInst(blk, mi, &.{
                        ecDef(val_to_vreg[results[0].toIndex().?], rc), ecDef(flag, .gpr32), use(a, rc),                use(b, rc),              ecDef(t, .gpr64),
                        imm(@backingInt(kind)),                         imm(bits),           imm(@intFromBool(signed)), imm(@intFromBool(trap)),
                    });
                },
                .load => {
                    const lrc = classForType(&mod.types, inst.ty, target) orelse return error.MirUnsupported;
                    var ab: [3]mir.MOperand = undefined;
                    const p, const aext = try ctx.memOperand(blk, ops[0], &ab);
                    var lo: [6]mir.MOperand = undefined;
                    if (isXmmClass(lrc)) {
                        if (lrc == .vec128 and vecInfo(&mod.types, inst.ty).?.mask) return error.MirUnsupported;
                        lo[0..3].* = .{ def(val_to_vreg[results[0].toIndex().?], lrc), p, imm(xmmMemSize(lrc)) };
                    } else {
                        const bits = try ctx.tyBits(inst.ty);
                        lo[0..3].* = .{ def(val_to_vreg[results[0].toIndex().?], classForBits(bits)), p, imm(memSizeForBits(bits)) };
                    }
                    @memcpy(lo[3 .. 3 + aext.len], aext);
                    _ = try mf.appendInst(blk, targetInst(.load), lo[0 .. 3 + aext.len]);
                },
                .store => {
                    const v_ty = if (ops[1] == .value) func.values.items[ops[1].value.toIndex().?].ty else inst.ty;
                    const src = classForType(&mod.types, v_ty, target) orelse return error.MirUnsupported;
                    var ab: [3]mir.MOperand = undefined;
                    const p, const aext = try ctx.memOperand(blk, ops[0], &ab);
                    var so: [6]mir.MOperand = undefined;
                    if (isXmmClass(src)) {
                        if (src == .vec128 and vecInfo(&mod.types, v_ty).?.mask) return error.MirUnsupported;
                        const v = if (src == .vec128) ctx.val_to_vreg[ops[1].value.toIndex().?] else try ctx.fpOperand(blk, ops[1], src == .fp64);
                        so[0..3].* = .{ p, use(v, src), imm(xmmMemSize(src)) };
                    } else {
                        const bits = try ctx.tyBits(v_ty);
                        if (addr_fold.intConstOf(func, ops[1])) |c| if (std.math.cast(i32, addr_fold.signedAt(c, bits))) |v| {
                            so[0..3].* = .{ p, imm(@bitCast(@as(i64, v))), imm(memSizeForBits(bits)) };
                            @memcpy(so[3 .. 3 + aext.len], aext);
                            var mi = targetInst(.store_imm);
                            mi.has_side_effects = true;
                            _ = try mf.appendInst(blk, mi, so[0 .. 3 + aext.len]);
                            continue;
                        };
                        const v = try ctx.anyOperand(blk, ops[1], v_ty);
                        so[0..3].* = .{ p, use(v, mf.vregs.items[v.toIndex().?]), imm(memSizeForBits(bits)) };
                    }
                    @memcpy(so[3 .. 3 + aext.len], aext);
                    var mi = targetInst(.store);
                    mi.has_side_effects = true;
                    _ = try mf.appendInst(blk, mi, so[0 .. 3 + aext.len]);
                },
                .stackalloc => {
                    mf.frame_exposed = true;
                    if (ops[0] != .literal) return error.MirUnsupported;
                    const count: u64 = std.math.cast(u64, ops[0].literal.int) orelse return error.MirUnsupported;
                    const tl = layout_mod.layoutOf(target, &mod.types, inst.ty) catch return error.LayoutOverflow;
                    const total = std.math.mul(u64, tl.size, count) catch return error.LayoutOverflow;
                    const sz = std.math.cast(u32, @max(@as(u64, 1), total)) orelse return error.LayoutOverflow;
                    const algn: u32 = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null) extra.mem_attrs.align_bytes.? else tl.@"align";
                    if (algn > 16) return error.MirUnsupported;
                    const slot = try mf.addFrameSlot(std.mem.alignForward(u32, sz, 8), @max(@as(u32, 8), algn));
                    try ctx.slots.put(allocator, results[0], slot);
                    _ = try mf.appendInst(blk, targetInst(.lea_frame), &.{
                        def(val_to_vreg[results[0].toIndex().?], .gpr64),
                        .{ .kind = .{ .frame_slot = slot }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                },
                .addr => {
                    if (mod.tlsGlobal(extra.symbol)) |g| {
                        const dst = val_to_vreg[results[0].toIndex().?];
                        const sym: mir.MOperand = .{ .kind = .{ .symbol = extra.symbol }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
                        const elf = target.object_format == .elf;
                        if (elf and options.shared) {
                            const ri = RegInfo.forTarget(target);
                            mf.has_calls = true;
                            _ = try mf.appendInst(blk, .{
                                .op = .call,
                                .target_opcode = @backingInt(CallKind.tls),
                                .clobber_gpr_mask = ri.caller_saved_gpr,
                                .clobber_fp_mask = ri.caller_saved_fp,
                                .clobbers_flags = true,
                                .is_call = true,
                                .has_side_effects = true,
                            }, &.{ sym, .{ .kind = .{ .reg = .{ .vreg = dst } }, .role = .def, .constraint = .{ .fixed = gprPreg(.rax).preg } } });
                            continue;
                        }
                        var mi = targetInst(.addr_tls);
                        mi.clobbers_flags = true;
                        _ = try mf.appendInst(blk, mi, &.{ def(dst, .gpr64), sym, imm(@as(u64, @intFromBool(elf)) | @as(u64, @intFromBool(g.is_extern)) << 1) });
                        continue;
                    }
                    _ = try mf.appendInst(blk, targetInst(.lea_sym), &.{
                        def(val_to_vreg[results[0].toIndex().?], .gpr64),
                        .{ .kind = .{ .symbol = extra.symbol }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                },
                .ptradd, .ptrindex, .fieldaddr => {
                    if (fold_addr[results[0].toIndex().?]) continue;
                    if (x86AddrFor(target, mod, func, results[0])) |fa| {
                        // One `lea` (or `add imm` for a pure displacement) instead of mul + add.
                        const dst = val_to_vreg[results[0].toIndex().?];
                        const b = val_to_vreg[fa.base.toIndex().?];
                        if (fa.idx) |ix| {
                            _ = try mf.appendInst(blk, targetInst(.lea_mem), &.{ def(dst, .gpr64), use(b, .gpr64), use(val_to_vreg[ix.toIndex().?], .gpr64), imm(fa.scale), imm(@bitCast(@as(i64, fa.disp))) });
                        } else {
                            _ = try mf.appendInst(blk, targetInst(.alu_imm), &.{ def(dst, .gpr64), use(b, .gpr64), imm(@backingInt(AluKind.add)), imm(64), imm(@bitCast(@as(i64, fa.disp))) });
                        }
                        continue;
                    }
                    const base = try ctx.operand(blk, ops[0], 64);
                    const offset: mir.VReg = switch (hop) {
                        .ptradd => try ctx.operand(blk, ops[1], 64),
                        .fieldaddr => blk_f: {
                            const f_off = layout_mod.fieldOffset(target, &mod.types, inst.ty, extra.field_index) catch return error.LayoutOverflow;
                            break :blk_f try ctx.operand(blk, .{ .literal = .{ .int = f_off } }, 64);
                        },
                        .ptrindex => blk_i: {
                            const tl = layout_mod.layoutOf(target, &mod.types, inst.ty) catch return error.LayoutOverflow;
                            const idx = try ctx.operand(blk, ops[1], 64);
                            const scaled = try mf.newVReg(.gpr64);
                            if (std.math.cast(i32, tl.size)) |sz| {
                                _ = try mf.appendInst(blk, targetInst(.mul_imm), &.{ def(scaled, .gpr64), use(idx, .gpr64), imm(64), imm(@intCast(sz)) });
                                break :blk_i scaled;
                            }
                            const size_v = try ctx.operand(blk, .{ .literal = .{ .int = tl.size } }, 64);
                            _ = try mf.appendInst(blk, targetInst(.alu), &.{ def(scaled, .gpr64), use(idx, .gpr64), use(size_v, .gpr64), imm(@backingInt(AluKind.mul)), imm(64) });
                            break :blk_i scaled;
                        },
                        else => unreachable,
                    };
                    _ = try mf.appendInst(blk, targetInst(.alu), &.{ def(val_to_vreg[results[0].toIndex().?], .gpr64), use(base, .gpr64), use(offset, .gpr64), imm(@backingInt(AluKind.add)), imm(64) });
                },
                .memcpy, .memmove, .memset => {
                    const ri = RegInfo.forTarget(target);
                    const regs: [3]abi.Gpr = if (target.abi == .win64) .{ .rcx, .rdx, .r8 } else .{ .rdi, .rsi, .rdx };
                    const a0 = try ctx.operand(blk, ops[0], 64);
                    const a1 = try ctx.operand(blk, ops[1], if (hop == .memset) 8 else 64);
                    const a2 = try ctx.operand(blk, ops[2], 64);
                    const kind: CallKind = switch (hop) {
                        .memcpy => .memcpy,
                        .memmove => .memmove,
                        .memset => .memset,
                        else => unreachable,
                    };
                    mf.has_calls = true;
                    if (target.abi == .win64) mf.outgoing_arg_bytes = @max(mf.outgoing_arg_bytes, 32);
                    _ = try mf.appendInst(blk, .{
                        .op = .call,
                        .target_opcode = @backingInt(kind),
                        .clobber_gpr_mask = ri.caller_saved_gpr,
                        .clobber_fp_mask = ri.caller_saved_fp,
                        .clobbers_flags = true,
                        .is_call = true,
                        .has_side_effects = true,
                    }, &.{
                        imm(0),
                        .{ .kind = .{ .reg = .{ .vreg = a0 } }, .role = .use, .constraint = .{ .fixed = gprPreg(regs[0]).preg } },
                        .{ .kind = .{ .reg = .{ .vreg = a1 } }, .role = .use, .constraint = .{ .fixed = gprPreg(regs[1]).preg } },
                        .{ .kind = .{ .reg = .{ .vreg = a2 } }, .role = .use, .constraint = .{ .fixed = gprPreg(regs[2]).preg } },
                    });
                },
                .call, .call_indirect => if (hop == .call and mod.div_step.isValid() and ids.SymbolId.eql(extra.symbol, mod.div_step)) {
                    var mi = targetInst(.div_step);
                    mi.clobber_gpr_mask = rax_rdx_mask;
                    mi.clobbers_flags = true;
                    var u: [3]mir.MOperand = undefined;
                    for (&u, ops[0..3]) |*x, o| x.* = use(try ctx.operand(blk, o, 64), .gpr64);
                    _ = try mf.appendInst(blk, mi, &.{ ecDef(val_to_vreg[results[0].toIndex().?], .gpr64), u[0], u[1], u[2] });
                } else {
                    const tail = mod.types.isTailCall(inst.ty);
                    if (tail and !func.tailReturns(iid)) return error.UnsupportedTailCall;
                    try selectCall(&ctx, blk, hop == .call_indirect, inst.ty, ops, results, extra, if (tail) sig.params else null);
                    if (tail) {
                        _ = try mf.appendInst(blk, .{ .op = .ret, .is_terminator = true }, &.{});
                        break;
                    }
                },
                .switch_term => {
                    const cases = extra.switch_data.cases.slice(module_mod.SwitchCase, func.switch_cases.items);
                    const bits = try ctx.valBits(ops[0].value);
                    var sw: SwitchCtx = .{
                        .ctx = &ctx,
                        .block_map = block_map,
                        .cases = cases,
                        .default = extra.switch_data.default_edge,
                        .scr = val_to_vreg[ops[0].value.toIndex().?],
                        .bits = bits,
                    };
                    const list = try allocator.alloc(switch_lower.Case, cases.len);
                    defer allocator.free(list);
                    for (cases, list, 0..) |c, *l, k| l.* = .{ .value = switch_lower.pattern(c.value, bits) orelse return error.MirUnsupported, .edge = @intCast(k) };
                    try switch_lower.lower(&sw, allocator, &mf, blk, list, switch_lower.table_min_cases);
                },
                .fence => {
                    if (extra != .atomic_attrs) return error.MirUnsupported;
                    if (features_mod.legalizeAtomicOp(target, hop, .void, extra.atomic_attrs.scope).action == .unsupported) return error.MirUnsupported;
                    if (extra.atomic_attrs.order == .seq_cst) {
                        var mi = targetInst(.mfence);
                        mi.has_side_effects = true;
                        _ = try mf.appendInst(blk, mi, &.{});
                    }
                },
                .atomic_load => {
                    if (extra != .atomic_attrs) return error.MirUnsupported;
                    if (features_mod.legalizeAtomicOp(target, hop, mod.types.get(inst.ty) orelse .void, extra.atomic_attrs.scope).action == .unsupported) return error.MirUnsupported;
                    const bits = intBits(&mod.types, inst.ty, target) orelse return error.MirUnsupported;
                    const p = try ctx.operand(blk, ops[0], 64);
                    var mi = targetInst(.load); // x86-64 TSO: aligned loads are acquire
                    mi.has_side_effects = true;
                    _ = try mf.appendInst(blk, mi, &.{ def(val_to_vreg[results[0].toIndex().?], classForBits(bits)), use(p, .gpr64), imm(memSizeForBits(bits)) });
                },
                .atomic_store => {
                    if (extra != .atomic_attrs or ops[1] != .value) return error.MirUnsupported;
                    const v_ty = ctx.valTy(ops[1].value);
                    if (features_mod.legalizeAtomicOp(target, hop, mod.types.get(v_ty) orelse .void, extra.atomic_attrs.scope).action == .unsupported) return error.MirUnsupported;
                    const bits = intBits(&mod.types, v_ty, target) orelse return error.MirUnsupported;
                    const rc = classForBits(bits);
                    const p = try ctx.operand(blk, ops[0], 64);
                    const v = val_to_vreg[ops[1].value.toIndex().?];
                    if (extra.atomic_attrs.order == .seq_cst) {
                        const t = try mf.newVReg(.gpr64);
                        var mi = targetInst(.xchg_store);
                        mi.has_side_effects = true;
                        _ = try mf.appendInst(blk, mi, &.{ use(p, .gpr64), use(v, rc), ecDef(t, .gpr64), imm(memSizeForBits(bits)) });
                    } else {
                        var mi = targetInst(.store); // release on TSO
                        mi.has_side_effects = true;
                        _ = try mf.appendInst(blk, mi, &.{ use(p, .gpr64), use(v, rc), imm(memSizeForBits(bits)) });
                    }
                },
                .atomic_rmw_xchg, .atomic_rmw_add, .atomic_rmw_sub, .atomic_rmw_and, .atomic_rmw_or, .atomic_rmw_xor, .atomic_rmw_min_s, .atomic_rmw_min_u, .atomic_rmw_max_s, .atomic_rmw_max_u => {
                    if (extra != .atomic_attrs or ops[1] != .value) return error.MirUnsupported;
                    const v_ty = ctx.valTy(ops[1].value);
                    if (features_mod.legalizeAtomicOp(target, hop, mod.types.get(v_ty) orelse .void, extra.atomic_attrs.scope).action == .unsupported) return error.MirUnsupported;
                    const bits = intBits(&mod.types, v_ty, target) orelse return error.MirUnsupported;
                    if (bits == 1) return error.MirUnsupported;
                    const rc = classForBits(bits);
                    const kind: RmwKind = switch (hop) {
                        .atomic_rmw_xchg => .xchg,
                        .atomic_rmw_add => .add,
                        .atomic_rmw_sub => .sub,
                        .atomic_rmw_and => .@"and",
                        .atomic_rmw_or => .@"or",
                        .atomic_rmw_xor => .xor,
                        .atomic_rmw_min_s => .min_s,
                        .atomic_rmw_min_u => .min_u,
                        .atomic_rmw_max_s => .max_s,
                        else => .max_u,
                    };
                    const p = try ctx.operand(blk, ops[0], 64);
                    const v = val_to_vreg[ops[1].value.toIndex().?];
                    const d = val_to_vreg[results[0].toIndex().?];
                    if (kind == .xchg or kind == .add or kind == .sub) {
                        var mi = targetInst(.rmw_simple);
                        mi.has_side_effects = true;
                        mi.clobbers_flags = true;
                        _ = try mf.appendInst(blk, mi, &.{ ecDef(d, rc), use(p, .gpr64), use(v, rc), imm(@backingInt(kind)), imm(memSizeForBits(bits)), imm(bits) });
                    } else {
                        var temps: [4]mir.VReg = undefined;
                        for (&temps) |*t| t.* = try mf.newVReg(.gpr64);
                        var mi = targetInst(.rmw_cas);
                        mi.has_side_effects = true;
                        mi.clobbers_flags = true;
                        mi.clobber_gpr_mask = @as(u32, 1) << @backingInt(abi.Gpr.rax);
                        _ = try mf.appendInst(blk, mi, &.{
                            ecDef(d, rc),           use(p, .gpr64),            use(v, rc), ecDef(temps[0], .gpr64), ecDef(temps[1], .gpr64), ecDef(temps[2], .gpr64), ecDef(temps[3], .gpr64),
                            imm(@backingInt(kind)), imm(memSizeForBits(bits)), imm(bits),
                        });
                    }
                },
                .atomic_cmpxchg, .atomic_cmpxchg_weak => {
                    if (extra != .atomic_attrs) return error.MirUnsupported;
                    const v_ty = if (ops[1] == .value) ctx.valTy(ops[1].value) else if (ops[2] == .value) ctx.valTy(ops[2].value) else return error.MirUnsupported;
                    if (features_mod.legalizeAtomicOp(target, hop, mod.types.get(v_ty) orelse .void, extra.atomic_attrs.scope).action == .unsupported) return error.MirUnsupported;
                    const bits = intBits(&mod.types, v_ty, target) orelse return error.MirUnsupported;
                    if (bits == 1) return error.MirUnsupported;
                    const rc = classForBits(bits);
                    const p = try ctx.operand(blk, ops[0], 64);
                    const e = try ctx.operand(blk, ops[1], bits);
                    const n = try ctx.operand(blk, ops[2], bits);
                    const tp = try mf.newVReg(.gpr64);
                    const tn = try mf.newVReg(.gpr64);
                    var mi = targetInst(.cmpxchg);
                    mi.has_side_effects = true;
                    mi.clobbers_flags = true;
                    mi.clobber_gpr_mask = @as(u32, 1) << @backingInt(abi.Gpr.rax);
                    _ = try mf.appendInst(blk, mi, &.{
                        def(val_to_vreg[results[0].toIndex().?], rc), def(val_to_vreg[results[1].toIndex().?], .gpr32), use(p, .gpr64),            use(e, rc), use(n, rc),
                        ecDef(tp, .gpr64),                            ecDef(tn, .gpr64),                                imm(memSizeForBits(bits)), imm(bits),
                    });
                },
                .jump => {
                    try ctx.edgeArgs(blk, extra.jump, &edge_a);
                    const dst = block_map[extra.jump.target.toIndex().?];
                    if (jump_thread.isCounted(func, extra.jump)) mf.blocks.items[dst.toIndex().?].counted_loop = true;
                    _ = try mf.appendInst(blk, .{ .op = .jump, .is_terminator = true }, &.{
                        .{ .kind = .{ .block = dst }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                    try mf.addEdge(blk, dst, edge_a.items);
                },
                .branch => {
                    const c = try ctx.operand(blk, ops[0], 1);
                    const te = extra.branch.then_edge;
                    const ee = extra.branch.else_edge;
                    try ctx.edgeArgs(blk, te, &edge_a);
                    try ctx.edgeArgs(blk, ee, &edge_b);
                    const tb = block_map[te.target.toIndex().?];
                    const eb = block_map[ee.target.toIndex().?];
                    _ = try mf.appendInst(blk, .{ .op = .branch_cond, .is_terminator = true }, &.{
                        use(c, .gpr32),
                        .{ .kind = .{ .block = tb }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                        .{ .kind = .{ .block = eb }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                    });
                    try mf.addEdge(blk, tb, edge_a.items);
                    try mf.addEdge(blk, eb, edge_b.items);
                },
                .ret => {
                    var rops: std.ArrayList(mir.MOperand) = .empty;
                    defer rops.deinit(allocator);
                    for (ops, func.result_types.items, sig.results) |rv, r_ty, loc| {
                        const vr = try ctx.anyOperand(blk, rv, r_ty);
                        const preg = switch (loc) {
                            .gpr => |g| gprPreg(g).preg,
                            .xmm => |x| fpPreg(x).preg,
                            .stack => return error.MirUnsupported,
                        };
                        try rops.append(allocator, .{ .kind = .{ .reg = .{ .vreg = vr } }, .role = .use, .constraint = .{ .fixed = preg } });
                    }
                    const wide = for (func.result_types.items) |t| {
                        if (abi.isVec256(target, &mod.types, t)) break true;
                    } else false;
                    _ = try mf.appendInst(blk, .{ .op = .ret, .is_terminator = true, .target_opcode = if (wide) ret_ymm else 0 }, rops.items);
                },
                .trap => {
                    _ = try mf.appendInst(blk, .{ .op = .trap, .is_terminator = true, .has_side_effects = true }, &.{});
                },
                else => return error.MirUnsupported,
            }
        }
    }
    annotateTwoAddress(&mf);
    mf.cur_loc = 0;
    try ctx.roots.finish(&mf);
    return mf;
}

fn immOf0(o: mir.MOperand) bool {
    return o.kind == .imm_u64 and o.kind.imm_u64 == 0;
}

/// M05P/P2.3: x86-64 ALU, SSE and cmov forms overwrite their first source; mark which use the
/// result should share a register with so the emitter's `mov dst, a` disappears. Only partners the
/// emitter accepts in place (see `mir_emit`) are marked commutative.
pub fn annotateTwoAddress(mf: *mir.MFunction) void {
    for (mf.insts.items) |*inst| {
        if (inst.op != .target_op) continue;
        const ops = inst.operands.slice(mir.MOperand, mf.operand_pool.items);
        const xop: X86Op = @fromBackingInt(@intCast(inst.target_opcode));
        const tie: struct { u8, bool } = switch (xop) {
            .alu => .{ 1, ops.len > 3 and ops[3].kind == .imm_u64 and ops[3].kind.imm_u64 != @backingInt(AluKind.sub) },
            .alu_imm, .shift_imm, .mul_imm, .unary => .{ 1, false },
            .carry => .{ 1, ops.len > 5 and ops[2].kind == .reg and immOf0(ops[5]) },
            .add_carry => .{ 2, ops.len > 5 and ops[3].kind == .reg and !carry_link.Mode.of(ops).sub },
            .ext => .{ 1, false },
            .fbin => .{ 1, ops.len > 3 and ops[3].kind == .imm_u64 and (ops[3].kind.imm_u64 == @backingInt(FBinKind.add) or ops[3].kind.imm_u64 == @backingInt(FBinKind.mul)) },
            .vbin => .{ 1, ops.len > 6 and ops[6].kind == .imm_u64 and ops[6].kind.imm_u64 != 0 },
            .select => .{ 2, true },
            .select_cmp => .{ 1, true },
            else => continue,
        };
        if (ops.len <= tie[0] + @intFromBool(tie[1])) continue;
        inst.tie_src = tie[0];
        inst.tie_commutes = tie[1];
        // `dst = a; dst -= b`: the result may take the register of `a`, not that of `b`.
        if ((xop == .fbin or xop == .vbin) and ops[0].role == .early_clobber_def) {
            mf.operand_pool.items[inst.operands.start].role = .def;
            inst.late_src = 2;
        }
    }
}

fn vbinEnc(hop: opcodes.Opcode, vi: VecInfo, features: features_mod.X86_64Features) ?struct { p66: bool, map38: bool, opc: u8, comm: bool } {
    if (vi.fp) {
        const p66 = vi.eb == 8;
        return switch (hop) {
            .fadd => .{ .p66 = p66, .map38 = false, .opc = 0x58, .comm = true },
            .fmul => .{ .p66 = p66, .map38 = false, .opc = 0x59, .comm = true },
            .fsub => .{ .p66 = p66, .map38 = false, .opc = 0x5c, .comm = false },
            .fdiv => .{ .p66 = p66, .map38 = false, .opc = 0x5e, .comm = false },
            else => null,
        };
    }
    const lane: usize = switch (vi.eb) {
        1 => 0,
        2 => 1,
        4 => 2,
        else => 3,
    };
    return switch (hop) {
        .add => .{ .p66 = true, .map38 = false, .opc = ([_]u8{ 0xfc, 0xfd, 0xfe, 0xd4 })[lane], .comm = true },
        .sub => .{ .p66 = true, .map38 = false, .opc = ([_]u8{ 0xf8, 0xf9, 0xfa, 0xfb })[lane], .comm = false },
        // Bytes and words have an instruction; wider lanes use `.vsat`.
        .add_saturating_s => if (lane < 2) .{ .p66 = true, .map38 = false, .opc = ([_]u8{ 0xec, 0xed })[lane], .comm = true } else null,
        .add_saturating_u => if (lane < 2) .{ .p66 = true, .map38 = false, .opc = ([_]u8{ 0xdc, 0xdd })[lane], .comm = true } else null,
        .sub_saturating_s => if (lane < 2) .{ .p66 = true, .map38 = false, .opc = ([_]u8{ 0xe8, 0xe9 })[lane], .comm = false } else null,
        .sub_saturating_u => if (lane < 2) .{ .p66 = true, .map38 = false, .opc = ([_]u8{ 0xd8, 0xd9 })[lane], .comm = false } else null,
        .bit_and => .{ .p66 = true, .map38 = false, .opc = 0xdb, .comm = true },
        .bit_or => .{ .p66 = true, .map38 = false, .opc = 0xeb, .comm = true },
        .bit_xor => .{ .p66 = true, .map38 = false, .opc = 0xef, .comm = true },
        .mul => if (vi.eb == 2)
            .{ .p66 = true, .map38 = false, .opc = 0xd5, .comm = true }
        else if (vi.eb == 4 and features.sse4_1)
            .{ .p66 = true, .map38 = true, .opc = 0x40, .comm = true }
        else
            null,
        else => null,
    };
}

fn fcmpKind(hop: opcodes.Opcode) ?FCmpKind {
    return switch (hop) {
        .fcmp_oeq => .oeq,
        .fcmp_one => .one,
        .fcmp_olt => .olt,
        .fcmp_ole => .ole,
        .fcmp_ogt => .ogt,
        .fcmp_oge => .oge,
        .fcmp_ord => .ord,
        .fcmp_ueq => .ueq,
        .fcmp_une => .une,
        .fcmp_ult => .ult,
        .fcmp_ule => .ule,
        .fcmp_ugt => .ugt,
        .fcmp_uge => .uge,
        .fcmp_uno => .uno,
        else => null,
    };
}

fn icmpKind(hop: opcodes.Opcode) ?ICmpKind {
    return switch (hop) {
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
        else => null,
    };
}

/// Selects 128-bit vector operations and the scalar operations only the MIR path implements
/// (saturating arithmetic, fcopysign, FP classification). Returns false for everything else.
fn selectVectorOrGap(
    ctx: *Ctx,
    blk: mir.MBlockId,
    features: features_mod.X86_64Features,
    hop: opcodes.Opcode,
    inst_ty: ids.TypeId,
    ops: []const module_mod.Operand,
    results: []const ids.ValueId,
    extra: module_mod.InstExtra,
) SelectError!bool {
    const mf = ctx.mf;
    const pool = &ctx.mod.types;
    switch (hop) {
        // Generic paths in the main switch handle xmm-class values (masks are checked there).
        .load, .store, .select, .bitcast, .call, .call_indirect, .ret, .jump, .branch, .switch_term, .trap, .guard => return false,
        else => {},
    }
    const res_vi: ?VecInfo = if (results.len == 1) ctx.vinfo(ctx.valTy(results[0])) else null;
    const op_vi: ?VecInfo = if (ops.len > 0) ctx.vecOf(ops[0]) else null;

    if (res_vi == null and op_vi == null) {
        // f16/bf16 live as raw 16-bit patterns: sign operations are bit operations; only bf16 <-> f32/f64
        // conversions have a lowering (f16 arithmetic and conversions are not supported on x86-64 yet).
        const res_half = results.len == 1 and isHalf(pool, ctx.valTy(results[0]));
        const op_half = ops.len > 0 and ops[0] == .value and isHalf(pool, ctx.valTy(ops[0].value));
        if (res_half or op_half) switch (hop) {
            .fneg, .fabs => {
                if (!res_half or ops[0] != .value) return error.MirUnsupported;
                const m = try ctx.constInt(blk, .gpr32, if (hop == .fneg) 0x8000 else 0x7fff);
                _ = try mf.appendInst(blk, targetInst(.alu), &.{ def(ctx.val_to_vreg[results[0].toIndex().?], .gpr32), use(ctx.val_to_vreg[ops[0].value.toIndex().?], .gpr32), use(m, .gpr32), imm(@backingInt(if (hop == .fneg) AluKind.xor else AluKind.@"and")), imm(16) });
                return true;
            },
            .fpext, .fptrunc, .fpconvert => {
                if (ops[0] != .value) return error.MirUnsupported;
                const src_d = pool.get(ctx.valTy(ops[0].value)).?;
                const dst_d = pool.get(ctx.valTy(results[0])).?;
                const d = ctx.val_to_vreg[results[0].toIndex().?];
                const sv = ctx.val_to_vreg[ops[0].value.toIndex().?];
                if (src_d == .bf16 and (dst_d == .f32 or dst_d == .f64)) {
                    const t1 = try mf.newVReg(.gpr64);
                    const t2 = try mf.newVReg(.gpr64);
                    var mi = targetInst(.bf16_ext);
                    mi.clobbers_flags = true;
                    _ = try mf.appendInst(blk, mi, &.{ def(d, if (dst_d == .f64) .fp64 else .fp32), use(sv, .gpr32), ecDef(t1, .gpr64), ecDef(t2, .gpr64), imm(@intFromBool(dst_d == .f64)) });
                    return true;
                }
                if (src_d == .f32 and dst_d == .bf16) {
                    const t = try mf.newVReg(.gpr64);
                    var mi = targetInst(.bf16_trunc);
                    mi.clobbers_flags = true;
                    _ = try mf.appendInst(blk, mi, &.{ def(d, .gpr32), use(sv, .fp32), ecDef(t, .gpr64) });
                    return true;
                }
                return error.MirUnsupported;
            },
            // Moves of the raw pattern go through the generic paths.
            .const_op, .bitcast => return false,
            else => return error.MirUnsupported,
        };
        // Scalar operations without a stack-slot implementation.
        switch (hop) {
            .add_saturating_s, .add_saturating_u, .sub_saturating_s, .sub_saturating_u, .mul_saturating_s, .mul_saturating_u => {
                const bits = try ctx.valBits(results[0]);
                if (bits == 1) return error.MirUnsupported;
                const rc = classForBits(bits);
                if (bits >= 32 and (hop == .add_saturating_s or hop == .sub_saturating_s)) if (addr_fold.intConstOf(ctx.func, ops[1])) |c| {
                    const v: i64 = if (bits == 32) @as(i32, @truncate(@as(i64, @truncate(c)))) else @truncate(c);
                    if (std.math.cast(i32, v)) |imm32| {
                        const a = try ctx.operand(blk, ops[0], bits);
                        const t = try mf.newVReg(.gpr64);
                        var mi = targetInst(.sat_imm);
                        mi.clobbers_flags = true;
                        _ = try mf.appendInst(blk, mi, &.{ ecDef(ctx.val_to_vreg[results[0].toIndex().?], rc), use(a, rc), ecDef(t, .gpr64), imm(@intFromBool(hop == .sub_saturating_s)), imm(bits), .{ .kind = .{ .imm_i64 = imm32 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } } });
                        return true;
                    }
                };
                const a = try ctx.operand(blk, ops[0], bits);
                const b = try ctx.operand(blk, ops[1], bits);
                const t1 = try mf.newVReg(.gpr64);
                const t2 = try mf.newVReg(.gpr64);
                const kind: SatKind = switch (hop) {
                    .add_saturating_s, .add_saturating_u => .add,
                    .sub_saturating_s, .sub_saturating_u => .sub,
                    else => .mul,
                };
                const signed = hop == .add_saturating_s or hop == .sub_saturating_s or hop == .mul_saturating_s;
                var mi = targetInst(.sat);
                mi.clobbers_flags = true;
                if (kind == .mul and !signed and bits == 64) mi.clobber_gpr_mask = rax_rdx_mask;
                _ = try mf.appendInst(blk, mi, &.{ ecDef(ctx.val_to_vreg[results[0].toIndex().?], rc), use(a, rc), use(b, rc), ecDef(t1, .gpr64), ecDef(t2, .gpr64), imm(@backingInt(kind)), imm(@intFromBool(signed)), imm(bits) });
                return true;
            },
            .fcopysign => {
                const rc = mf.vregs.items[ctx.val_to_vreg[results[0].toIndex().?].toIndex().?];
                if (!isFpClass(rc)) return error.MirUnsupported;
                const is64 = rc == .fp64;
                const a = try ctx.fpOperand(blk, ops[0], is64);
                const b = try ctx.fpOperand(blk, ops[1], is64);
                const g = try mf.newVReg(.gpr64);
                const t1 = try mf.newVReg(rc);
                const t2 = try mf.newVReg(rc);
                _ = try mf.appendInst(blk, targetInst(.fcopysign), &.{ ecDef(ctx.val_to_vreg[results[0].toIndex().?], rc), use(a, rc), use(b, rc), ecDef(g, .gpr64), ecDef(t1, rc), ecDef(t2, rc), imm(@intFromBool(is64)), imm(0) });
                return true;
            },
            .fisnan, .fisinf, .fisfinite, .fsignbit => {
                const src_ty = if (ops[0] == .value) ctx.valTy(ops[0].value) else return error.MirUnsupported;
                const rc = classForType(pool, src_ty, ctx.target) orelse return error.MirUnsupported;
                if (!isFpClass(rc)) return error.MirUnsupported;
                const kind: FClassKind = switch (hop) {
                    .fisnan => .nan,
                    .fisinf => .inf,
                    .fisfinite => .finite,
                    else => .signbit,
                };
                const t = try mf.newVReg(.gpr64);
                var mi = targetInst(.fclass);
                mi.clobbers_flags = true;
                _ = try mf.appendInst(blk, mi, &.{ def(ctx.val_to_vreg[results[0].toIndex().?], .gpr32), use(ctx.val_to_vreg[ops[0].value.toIndex().?], rc), ecDef(t, .gpr64), imm(@backingInt(kind)), imm(@intFromBool(rc == .fp64)) });
                return true;
            },
            else => return false,
        }
    }

    // Mask values only flow between compares and vselect / reduce.any / reduce.all (and edges).
    var mask_operand = false;
    for (ops) |o| {
        if (ctx.vecOf(o)) |vi| mask_operand = mask_operand or vi.mask;
    }
    const is_cmp = icmpKind(hop) != null or fcmpKind(hop) != null;
    if (res_vi != null and res_vi.?.mask and !is_cmp) return error.MirUnsupported;
    if (mask_operand and hop != .vselect and hop != .reduce_any and hop != .reduce_all) return error.MirUnsupported;

    const dst: mir.VReg = if (results.len == 1) ctx.val_to_vreg[results[0].toIndex().?] else return error.MirUnsupported;
    switch (hop) {
        .add, .sub, .mul, .bit_and, .bit_or, .bit_xor, .fadd, .fsub, .fmul, .fdiv, .add_saturating_s, .add_saturating_u, .sub_saturating_s, .sub_saturating_u => {
            const vi = res_vi orelse return error.MirUnsupported;
            if (ops.len != 2) return error.MirUnsupported;
            if (hop == .mul) if (vecMulConst(ctx.func, vi, ops)) |mc| {
                // x * 2^k, x * (2^k + 1), x * (2^k - 1): shifts and one add or subtract.
                const x = ctx.val_to_vreg[mc.x.toIndex().?];
                const shifted = if (mc.adjust == 0) dst else try mf.newVReg(.vec128);
                _ = try mf.appendInst(blk, targetInst(.vshift_imm), &.{ def(shifted, .vec128), use(x, .vec128), imm(@backingInt(mc.kind)), imm(mc.amount) });
                if (mc.adjust != 0) {
                    const e = vbinEnc(if (mc.adjust > 0) .add else .sub, vi, features).?;
                    const dop = if (e.comm) def(dst, .vec128) else ecDef(dst, .vec128);
                    _ = try mf.appendInst(blk, targetInst(.vbin), &.{ dop, use(shifted, .vec128), use(x, .vec128), imm(@intFromBool(e.p66)), imm(@intFromBool(e.map38)), imm(e.opc), imm(@intFromBool(e.comm)) });
                }
                return true;
            };
            const a = try ctx.vreg(ops[0]);
            const b = try ctx.vreg(ops[1]);
            if (vbinEnc(hop, vi, features)) |e| {
                const dop = if (e.comm) def(dst, .vec128) else ecDef(dst, .vec128);
                _ = try mf.appendInst(blk, targetInst(.vbin), &.{ dop, use(a, .vec128), use(b, .vec128), imm(@intFromBool(e.p66)), imm(@intFromBool(e.map38)), imm(e.opc), imm(@intFromBool(e.comm)) });
                return true;
            }
            if (hop == .add_saturating_s or hop == .add_saturating_u or hop == .sub_saturating_s or hop == .sub_saturating_u) {
                if (vi.fp) return error.MirUnsupported;
                const signed = hop == .add_saturating_s or hop == .sub_saturating_s;
                const sub = hop == .sub_saturating_s or hop == .sub_saturating_u;
                const t1 = try mf.newVReg(.vec128);
                if (signed) if (addr_fold.splatIntConstOf(ctx.func, ops[1])) |c| {
                    const negative = (if (vi.eb == 4) @as(i64, @as(i32, @truncate(@as(i64, @truncate(c))))) else @as(i64, @truncate(c))) < 0;
                    _ = try mf.appendInst(blk, targetInst(.vsat_imm), &.{ ecDef(dst, .vec128), use(a, .vec128), use(b, .vec128), ecDef(t1, .vec128), imm(@intFromBool(sub)), imm(@intFromBool(sub == negative)), imm(vi.eb) });
                    return true;
                };
                const t2 = try mf.newVReg(.vec128);
                const t3 = try mf.newVReg(.vec128);
                _ = try mf.appendInst(blk, targetInst(.vsat), &.{ ecDef(dst, .vec128), use(a, .vec128), use(b, .vec128), ecDef(t1, .vec128), ecDef(t2, .vec128), ecDef(t3, .vec128), imm(@intFromBool(signed)), imm(@intFromBool(sub)), imm(vi.eb) });
                return true;
            }
            if (hop != .mul) return error.MirUnsupported;
            switch (vi.eb) {
                8 => {
                    const g1 = try mf.newVReg(.gpr64);
                    const g2 = try mf.newVReg(.gpr64);
                    const tx = try mf.newVReg(.vec128);
                    _ = try mf.appendInst(blk, targetInst(.vmul64), &.{ ecDef(dst, .vec128), use(a, .vec128), use(b, .vec128), ecDef(g1, .gpr64), ecDef(g2, .gpr64), ecDef(tx, .vec128) });
                },
                1 => {
                    const t1 = try mf.newVReg(.vec128);
                    const t2 = try mf.newVReg(.vec128);
                    const g = try mf.newVReg(.gpr64);
                    _ = try mf.appendInst(blk, targetInst(.vmul8), &.{ ecDef(dst, .vec128), use(a, .vec128), use(b, .vec128), ecDef(t1, .vec128), ecDef(t2, .vec128), ecDef(g, .gpr64) });
                },
                4 => {
                    const t1 = try mf.newVReg(.vec128);
                    const splat_a = addr_fold.isSplat(ctx.func, ops[0]);
                    if (splat_a or addr_fold.isSplat(ctx.func, ops[1])) {
                        _ = try mf.appendInst(blk, targetInst(.vmul32), &.{ ecDef(dst, .vec128), use(if (splat_a) b else a, .vec128), use(if (splat_a) a else b, .vec128), ecDef(t1, .vec128) });
                        return true;
                    }
                    const t2 = try mf.newVReg(.vec128);
                    _ = try mf.appendInst(blk, targetInst(.vmul32), &.{ ecDef(dst, .vec128), use(a, .vec128), use(b, .vec128), ecDef(t1, .vec128), ecDef(t2, .vec128) });
                },
                else => return error.MirUnsupported,
            }
        },
        .shl, .lshr, .ashr => {
            const vi = res_vi orelse return error.MirUnsupported;
            if (vi.fp or ops.len != 2) return error.MirUnsupported;
            if (vecShiftVar(ctx.func, features.avx2, hop, vi.eb, ops[1])) |opc| {
                _ = try mf.appendInst(blk, targetInst(.vshift_var), &.{ def(dst, .vec128), use(try ctx.vreg(ops[0]), .vec128), use(try ctx.vreg(ops[1]), .vec128), imm(opc), imm(@intFromBool(vi.eb == 8)), imm(0) });
                return true;
            }
            const sh = vecShiftImm(ctx.func, hop, vi.eb, ops[1]) orelse return error.MirUnsupported;
            _ = try mf.appendInst(blk, targetInst(.vshift_imm), &.{ def(dst, .vec128), use(try ctx.vreg(ops[0]), .vec128), imm(@backingInt(sh.kind)), imm(sh.amount) });
        },
        .neg => {
            const vi = res_vi orelse return error.MirUnsupported;
            if (vi.fp) return error.MirUnsupported;
            const psub = ([_]u8{ 0xf8, 0xf9, 0, 0xfa, 0, 0, 0, 0xfb })[vi.eb - 1];
            _ = try mf.appendInst(blk, targetInst(.vneg), &.{ ecDef(dst, .vec128), use(try ctx.vreg(ops[0]), .vec128), imm(psub) });
        },
        .bit_not, .fneg, .fabs => {
            const vi = res_vi orelse return error.MirUnsupported;
            if (vi.fp == (hop == .bit_not)) return error.MirUnsupported;
            const kind: VMaskKind = switch (hop) {
                .bit_not => .not,
                .fneg => .fneg,
                else => .fabs,
            };
            if (ctx.speed and kind != .not) {
                const m = try signMask(mf, blk, .vec128, vi.eb);
                const neg = kind == .fneg;
                const d = if (neg) def(dst, .vec128) else ecDef(dst, .vec128);
                _ = try mf.appendInst(blk, targetInst(.vbin), &.{ d, use(m, .vec128), use(try ctx.vreg(ops[0]), .vec128), imm(1), imm(0), imm(if (neg) 0xef else 0xdf), imm(@intFromBool(neg)) });
                return true;
            }
            _ = try mf.appendInst(blk, targetInst(.vmask), &.{ ecDef(dst, .vec128), use(try ctx.vreg(ops[0]), .vec128), imm(@backingInt(kind)), imm(@intFromBool(vi.eb == 8)) });
        },
        .fsqrt => {
            const vi = res_vi orelse return error.MirUnsupported;
            if (!vi.fp) return error.MirUnsupported;
            _ = try mf.appendInst(blk, targetInst(.vsqrt), &.{ def(dst, .vec128), use(try ctx.vreg(ops[0]), .vec128), imm(@intFromBool(vi.eb == 8)) });
        },
        .fma => {
            const vi = res_vi orelse return error.MirUnsupported;
            if (!vi.fp or !features.fma) return error.MirUnsupported;
            _ = try mf.appendInst(blk, targetInst(.fma), &.{ def(dst, .vec128), use(try ctx.vreg(ops[0]), .vec128), use(try ctx.vreg(ops[1]), .vec128), use(try ctx.vreg(ops[2]), .vec128), imm(@intFromBool(vi.eb == 8)) });
        },
        .fmin, .fmax => {
            const vi = res_vi orelse return error.MirUnsupported;
            if (!vi.fp) return error.MirUnsupported;
            const t1 = try mf.newVReg(.vec128);
            const x = try ctx.vreg(ops[0]);
            const y = try ctx.vreg(ops[1]);
            const is64 = imm(@intFromBool(vi.eb == 8));
            if (hop == .fmax) {
                const t2 = try mf.newVReg(.vec128);
                _ = try mf.appendInst(blk, targetInst(.vfminmax), &.{ ecDef(dst, .vec128), use(x, .vec128), use(y, .vec128), ecDef(t1, .vec128), ecDef(t2, .vec128), imm(1), is64 });
            } else _ = try mf.appendInst(blk, targetInst(.vfminmax), &.{ ecDef(dst, .vec128), use(x, .vec128), use(y, .vec128), ecDef(t1, .vec128), imm(0), is64 });
        },
        .fcopysign => {
            const vi = res_vi orelse return error.MirUnsupported;
            if (!vi.fp) return error.MirUnsupported;
            const g = try mf.newVReg(.gpr64);
            const t1 = try mf.newVReg(.vec128);
            const t2 = try mf.newVReg(.vec128);
            _ = try mf.appendInst(blk, targetInst(.fcopysign), &.{ ecDef(dst, .vec128), use(try ctx.vreg(ops[0]), .vec128), use(try ctx.vreg(ops[1]), .vec128), ecDef(g, .gpr64), ecDef(t1, .vec128), ecDef(t2, .vec128), imm(@intFromBool(vi.eb == 8)), imm(1) });
        },
        .sitofp => {
            const vi = res_vi orelse return error.MirUnsupported;
            const si = op_vi orelse return error.MirUnsupported;
            if (!vi.fp or vi.eb != 4 or si.fp or si.mask or si.eb != 4) return error.MirUnsupported;
            _ = try mf.appendInst(blk, targetInst(.vcvtdq2ps), &.{ def(dst, .vec128), use(try ctx.vreg(ops[0]), .vec128) });
        },
        .fptosi_saturating => {
            const vi = op_vi orelse return error.MirUnsupported;
            const ri = res_vi orelse return error.MirUnsupported;
            if (!vi.fp or vi.eb != 4 or ri.fp or ri.mask or ri.eb != 4) return error.MirUnsupported;
            try selectClampToInt(mf, blk, dst, try ctx.vreg(ops[0]), .vec128);
        },
        .ffloor, .fceil, .ftrunc, .froundeven => {
            const vi = res_vi orelse return error.MirUnsupported;
            if (!vi.fp or !features.sse4_1) return error.MirUnsupported;
            _ = try mf.appendInst(blk, targetInst(.vround), &.{ def(dst, .vec128), use(try ctx.vreg(ops[0]), .vec128), imm(roundMode(hop)), imm(@intFromBool(vi.eb == 8)), imm(0) });
        },
        .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => {
            const vi = op_vi orelse return error.MirUnsupported;
            if (vi.fp or vi.mask) return error.MirUnsupported;
            var temps: [3]mir.VReg = undefined;
            for (&temps) |*t| t.* = try mf.newVReg(.vec128);
            const g = try mf.newVReg(.gpr64);
            _ = try mf.appendInst(blk, targetInst(.vicmp), &.{
                ecDef(dst, .vec128),               use(try ctx.vreg(ops[0]), .vec128), use(try ctx.vreg(ops[1]), .vec128), ecDef(temps[0], .vec128), ecDef(temps[1], .vec128), ecDef(temps[2], .vec128), ecDef(g, .gpr64),
                imm(@backingInt(icmpKind(hop).?)), imm(vi.eb),                         imm(@intFromBool(features.sse4_1)), imm(0),
            });
        },
        .fcmp_oeq, .fcmp_one, .fcmp_olt, .fcmp_ole, .fcmp_ogt, .fcmp_oge, .fcmp_ord, .fcmp_ueq, .fcmp_une, .fcmp_ult, .fcmp_ule, .fcmp_ugt, .fcmp_uge, .fcmp_uno => {
            const vi = op_vi orelse return error.MirUnsupported;
            if (!vi.fp) return error.MirUnsupported;
            const t = try mf.newVReg(.vec128);
            _ = try mf.appendInst(blk, targetInst(.vfcmp), &.{ ecDef(dst, .vec128), use(try ctx.vreg(ops[0]), .vec128), use(try ctx.vreg(ops[1]), .vec128), ecDef(t, .vec128), imm(@backingInt(fcmpKind(hop).?)), imm(@intFromBool(vi.eb == 8)) });
        },
        .vselect => {
            const mi = op_vi orelse return error.MirUnsupported;
            if (!mi.mask or res_vi == null or res_vi.?.mask) return error.MirUnsupported;
            // An arm of zeros needs one operation: `m & x` or `~m & x`.
            for ([_]usize{ 2, 1 }) |zero| if (addr_fold.splatIntConstOf(ctx.func, ops[zero]) == 0) {
                const and_not = zero == 1;
                const dop = if (and_not) ecDef(dst, .vec128) else def(dst, .vec128);
                _ = try mf.appendInst(blk, targetInst(.vbin), &.{ dop, use(try ctx.vreg(ops[0]), .vec128), use(try ctx.vreg(ops[3 - zero]), .vec128), imm(1), imm(0), imm(if (and_not) 0xdf else 0xdb), imm(@intFromBool(!and_not)) });
                return true;
            };
            const t = try mf.newVReg(.vec128);
            _ = try mf.appendInst(blk, targetInst(.vselect), &.{ def(dst, .vec128), use(try ctx.vreg(ops[0]), .vec128), use(try ctx.vreg(ops[1]), .vec128), use(try ctx.vreg(ops[2]), .vec128), ecDef(t, .vec128) });
        },
        .reduce_any, .reduce_all => {
            const vi = op_vi orelse return error.MirUnsupported;
            if (!vi.mask) return error.MirUnsupported;
            if (ctx.ymm and wide_mask.is(pool, ctx.func, ops[0].value)) {
                const w = ctx.wide_masks.get(ops[0].value) orelse return error.MirUnsupported;
                const any = hop == .reduce_any;
                var mi = targetInst(.ymask_reduce);
                mi.clobbers_flags = true;
                // Some lane of an inverted mask is set unless the register is all ones.
                _ = try mf.appendInst(blk, mi, &.{ def(dst, .gpr32), use(try ctx.vreg(ops[0]), .vec256), imm(@intFromBool(any == w.inverted)), imm(@intFromBool(any)) });
                return true;
            }
            var mi = targetInst(.vmask_reduce);
            mi.clobbers_flags = true;
            _ = try mf.appendInst(blk, mi, &.{ def(dst, .gpr32), use(try ctx.vreg(ops[0]), .vec128), imm(@intFromBool(hop == .reduce_any)) });
        },
        .splat => {
            const vi = res_vi orelse return error.MirUnsupported;
            if (!vi.fp and addr_fold.intConstOf(ctx.func, ops[0]) == 0) {
                _ = try mf.appendInst(blk, targetInst(.vzero), &.{ def(dst, .vec128), imm(0) });
                return true;
            }
            const elem_ty = pool.get(ctx.valTy(results[0])).?.vec.elem;
            const src = try ctx.anyOperand(blk, ops[0], elem_ty);
            const src_rc = mf.vregs.items[src.toIndex().?];
            _ = try mf.appendInst(blk, targetInst(.vsplat), &.{ def(dst, .vec128), use(src, src_rc), imm(vi.eb), imm(@intFromBool(vi.fp)) });
        },
        .extractlane => {
            const vi = op_vi orelse return error.MirUnsupported;
            const drc = mf.vregs.items[dst.toIndex().?];
            const src = try ctx.vreg(ops[0]);
            switch (ops[1]) {
                .literal => |lit| {
                    if (lit != .int) return error.MirUnsupported;
                    if (lit.int < 0 or lit.int >= vi.lanes) {
                        // Out-of-range constant lane: the extract traps (HIR shuffle/lane bounds).
                        _ = try mf.appendInst(blk, .{ .op = .trap, .has_side_effects = true }, &.{});
                        _ = try mf.appendInst(blk, targetInst(.vsplat), &.{ def(dst, drc), use(src, .vec128), imm(0), imm(2) });
                        return true;
                    }
                    const tx = try mf.newVReg(.vec128);
                    _ = try mf.appendInst(blk, targetInst(.vextract), &.{ def(dst, drc), use(src, .vec128), ecDef(tx, .vec128), imm(@intCast(lit.int)), imm(vi.eb), imm(@intFromBool(vi.fp)) });
                },
                .value => |iv| {
                    const ib = try ctx.valBits(iv);
                    const idx = ctx.val_to_vreg[iv.toIndex().?];
                    const g = try mf.newVReg(.gpr64);
                    const t = try mf.newVReg(.gpr64);
                    const slot = try mf.addFrameSlot(16, 16);
                    var mi = targetInst(.vextract_dyn);
                    mi.clobbers_flags = true;
                    mi.has_side_effects = true; // bounds trap
                    _ = try mf.appendInst(blk, mi, &.{
                        def(dst, drc),                                                                                 use(src, .vec128), use(idx, classForBits(ib)), ecDef(g, .gpr64), ecDef(t, .gpr64),
                        .{ .kind = .{ .frame_slot = slot }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } }, imm(vi.eb),        imm(@intFromBool(vi.fp)),   imm(vi.lanes),    imm(ib),
                    });
                },
            }
        },
        .insertlane => {
            const vi = res_vi orelse return error.MirUnsupported;
            const elem_ty = pool.get(ctx.valTy(results[0])).?.vec.elem;
            const vec = try ctx.vreg(ops[0]);
            const val = try ctx.anyOperand(blk, ops[1], elem_ty);
            const val_rc = mf.vregs.items[val.toIndex().?];
            const g = try mf.newVReg(.gpr64);
            const g2 = try mf.newVReg(.gpr64);
            switch (ops[2]) {
                .literal => |lit| {
                    if (lit != .int) return error.MirUnsupported;
                    if (lit.int < 0 or lit.int >= vi.lanes) {
                        _ = try mf.appendInst(blk, .{ .op = .trap, .has_side_effects = true }, &.{});
                        _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ def(dst, .vec128), use(vec, .vec128) });
                        return true;
                    }
                    _ = try mf.appendInst(blk, targetInst(.vinsert), &.{ ecDef(dst, .vec128), use(vec, .vec128), use(val, val_rc), ecDef(g, .gpr64), ecDef(g2, .gpr64), imm(@intCast(lit.int)), imm(vi.eb), imm(@intFromBool(vi.fp)) });
                },
                .value => |iv| {
                    const ib = try ctx.valBits(iv);
                    const slot = try mf.addFrameSlot(16, 16);
                    var mi = targetInst(.vinsert_dyn);
                    mi.clobbers_flags = true;
                    mi.has_side_effects = true;
                    _ = try mf.appendInst(blk, mi, &.{
                        ecDef(dst, .vec128),                                                                           use(vec, .vec128), use(val, val_rc),         use(ctx.val_to_vreg[iv.toIndex().?], classForBits(ib)), ecDef(g, .gpr64), ecDef(g2, .gpr64),
                        .{ .kind = .{ .frame_slot = slot }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } }, imm(vi.eb),        imm(@intFromBool(vi.fp)), imm(vi.lanes),                                          imm(ib),
                    });
                },
            }
        },
        .shuffle => {
            const vi = res_vi orelse return error.MirUnsupported;
            const si = op_vi orelse return error.MirUnsupported;
            if (si.eb != vi.eb or si.lanes != vi.lanes or extra != .shuffle_mask) return error.MirUnsupported;
            const mask = extra.shuffle_mask.slice(u32, ctx.func.shuffle_indices.items);
            if (mask.len != vi.lanes) return error.MirUnsupported;
            var packed_idx = [2]u64{ 0, 0 };
            for (mask, 0..) |m, i| {
                if (m >= 2 * @as(u32, vi.lanes)) return error.MirUnsupported;
                packed_idx[i / 8] |= @as(u64, m) << @intCast(8 * (i % 8));
            }
            const tx = try mf.newVReg(.vec128);
            const g = try mf.newVReg(.gpr64);
            const g2 = try mf.newVReg(.gpr64);
            _ = try mf.appendInst(blk, targetInst(.vshuffle), &.{ ecDef(dst, .vec128), use(try ctx.vreg(ops[0]), .vec128), use(try ctx.vreg(ops[1]), .vec128), ecDef(tx, .vec128), ecDef(g, .gpr64), ecDef(g2, .gpr64), imm(packed_idx[0]), imm(packed_idx[1]), imm(vi.eb), imm(vi.lanes), imm(@intFromBool(features.sse4_1)) });
        },
        .reduce_add, .reduce_mul, .reduce_and, .reduce_or, .reduce_xor, .reduce_min_s, .reduce_min_u, .reduce_max_s, .reduce_max_u => {
            const vi = op_vi orelse return error.MirUnsupported;
            if (vi.fp or vi.mask) return error.MirUnsupported;
            const kind: VRedKind = switch (hop) {
                .reduce_add => .add,
                .reduce_mul => .mul,
                .reduce_and => .@"and",
                .reduce_or => .@"or",
                .reduce_xor => .xor,
                .reduce_min_s => .min_s,
                .reduce_min_u => .min_u,
                .reduce_max_s => .max_s,
                else => .max_u,
            };
            const g = try mf.newVReg(.gpr64);
            const tx = try mf.newVReg(.vec128);
            var mi = targetInst(.vreduce);
            mi.clobbers_flags = true;
            _ = try mf.appendInst(blk, mi, &.{ ecDef(dst, mf.vregs.items[dst.toIndex().?]), use(try ctx.vreg(ops[0]), .vec128), ecDef(g, .gpr64), ecDef(tx, .vec128), imm(@backingInt(kind)), imm(vi.eb), imm(vi.lanes) });
        },
        .reduce_fadd, .reduce_fmul, .reduce_fmin, .reduce_fmax => {
            const vi = op_vi orelse return error.MirUnsupported;
            if (!vi.fp) return error.MirUnsupported;
            const kind: VFRedKind = switch (hop) {
                .reduce_fadd => .fadd,
                .reduce_fmul => .fmul,
                .reduce_fmin => .fmin,
                else => .fmax,
            };
            const rc: mir.RegClass = if (vi.eb == 8) .fp64 else .fp32;
            const tx = try mf.newVReg(.vec128);
            const g1 = try mf.newVReg(.gpr64);
            const g2 = try mf.newVReg(.gpr64);
            var mi = targetInst(.vfreduce);
            mi.clobbers_flags = true;
            _ = try mf.appendInst(blk, mi, &.{ ecDef(dst, rc), use(try ctx.vreg(ops[0]), .vec128), ecDef(tx, .vec128), ecDef(g1, .gpr64), ecDef(g2, .gpr64), imm(@backingInt(kind)), imm(@intFromBool(vi.eb == 8)) });
        },
        else => return error.MirUnsupported,
    }
    _ = inst_ty;
    return true;
}

/// Selects operations on wide values (`i128` GPR pairs, 256-bit vectors as two xmm halves).
/// Returns false when no operand or result is wide.
fn selectWide(
    ctx: *Ctx,
    blk: mir.MBlockId,
    features: features_mod.X86_64Features,
    hop: opcodes.Opcode,
    inst_ty: ids.TypeId,
    ops: []const module_mod.Operand,
    results: []const ids.ValueId,
    extra: module_mod.InstExtra,
) SelectError!bool {
    const mf = ctx.mf;
    const pool = &ctx.mod.types;
    var kind: WideKind = .none;
    for (results) |r| {
        const k = wideKind(pool, ctx.valTy(r));
        if (k != .none) kind = k;
    }
    for (ops) |o| if (o == .value) {
        const k = wideKind(pool, ctx.valTy(o.value));
        if (k != .none) kind = k;
    };
    if (kind == .none) return false;
    // Calls and returns place values by the signature, not by an operation on them.
    if (kind == .vec256 and ctx.ymm and (hop == .call or hop == .call_indirect or hop == .ret)) return false;
    if (kind == .vec256 and ctx.ymm) return selectYmm(ctx, blk, features, hop, inst_ty, ops, results, extra);
    switch (hop) {
        .call, .call_indirect, .ret => return error.MirUnsupported, // no ABI form (classification rejects them)
        .jump, .branch, .switch_term => return false, // edges carry both halves
        else => {},
    }
    const dst_lo: mir.VReg = if (results.len == 1) ctx.val_to_vreg[results[0].toIndex().?] else mir.VReg.invalid;
    const dst_hi: mir.VReg = if (results.len == 1) ctx.val_hi[results[0].toIndex().?] else mir.VReg.invalid;
    const rc: mir.RegClass = if (kind == .int128) .gpr64 else .vec128;

    // Memory and moves are the same for both kinds.
    switch (hop) {
        .load => {
            if (!dst_hi.isValid()) return error.MirUnsupported;
            const p = try ctx.operand(blk, ops[0], 64);
            const half: u64 = if (kind == .int128) 8 else 16;
            const ms: u64 = if (kind == .int128) 3 else 4;
            _ = try mf.appendInst(blk, targetInst(.load), &.{ def(dst_lo, rc), use(p, .gpr64), imm(ms), imm(0) });
            _ = try mf.appendInst(blk, targetInst(.load), &.{ def(dst_hi, rc), use(p, .gpr64), imm(ms), imm(half) });
            return true;
        },
        .store => {
            const p = try ctx.operand(blk, ops[0], 64);
            const v = try ctx.wideOperand(blk, ops[1]);
            const half: u64 = if (kind == .int128) 8 else 16;
            const ms: u64 = if (kind == .int128) 3 else 4;
            for (v, [_]u64{ 0, half }) |vr, off| {
                var mi = targetInst(.store);
                mi.has_side_effects = true;
                _ = try mf.appendInst(blk, mi, &.{ use(p, .gpr64), use(vr, rc), imm(ms), imm(off) });
            }
            return true;
        },
        .select => {
            if (!dst_hi.isValid()) return error.MirUnsupported;
            const c = try ctx.operand(blk, ops[0], 1);
            const t = try ctx.wideOperand(blk, ops[1]);
            const f = try ctx.wideOperand(blk, ops[2]);
            for ([_]mir.VReg{ dst_lo, dst_hi }, t, f) |d, tv, fv| {
                if (kind == .int128) {
                    _ = try mf.appendInst(blk, targetInst(.select), &.{ def(d, .gpr64), use(c, .gpr32), use(tv, .gpr64), use(fv, .gpr64), imm(64) });
                } else {
                    _ = try mf.appendInst(blk, targetInst(.fselect), &.{ ecDef(d, .vec128), use(c, .gpr32), use(tv, .vec128), use(fv, .vec128) });
                }
            }
            return true;
        },
        .const_op => {
            if (kind != .int128 or ops[0] != .literal or ops[0].literal != .int) return error.MirUnsupported;
            const u: u128 = @bitCast(ops[0].literal.int);
            for ([_]mir.VReg{ dst_lo, dst_hi }, [_]u64{ @truncate(u), @truncate(u >> 64) }) |d, v| {
                _ = try mf.appendInst(blk, .{ .op = .const_int }, &.{ def(d, .gpr64), .{ .kind = .{ .imm_i64 = @bitCast(v) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } } });
            }
            return true;
        },
        .bitcast => {
            if (ops[0] != .value or !dst_hi.isValid()) return error.MirUnsupported;
            if (wideKind(pool, ctx.valTy(ops[0].value)) != kind or wideKind(pool, ctx.valTy(results[0])) != kind) return error.MirUnsupported;
            const s = try ctx.wideOperand(blk, ops[0]);
            _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ def(dst_lo, rc), use(s[0], rc) });
            _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ def(dst_hi, rc), use(s[1], rc) });
            return true;
        },
        else => {},
    }
    if (kind == .int128) return selectInt128(ctx, blk, hop, ops, results, dst_lo, dst_hi);

    // 256-bit vectors.
    switch (hop) {
        .add, .sub, .mul, .add_saturating_s, .add_saturating_u, .sub_saturating_s, .sub_saturating_u, .bit_and, .bit_or, .bit_xor, .shl, .lshr, .ashr, .neg, .bit_not, .fadd, .fsub, .fmul, .fdiv, .fsqrt, .fneg, .fabs, .fma, .fmin, .fmax, .fcopysign, .sitofp => {
            // Lane-wise: select the 128-bit operation once per half (shift amounts are read from the
            // HIR splat, so both halves get the same immediate).
            if (results.len != 1 or !dst_hi.isValid()) return error.MirUnsupported;
            for (ops) |o| if (o != .value or !ctx.val_hi[o.value.toIndex().?].isValid()) return error.MirUnsupported;
            const r = results[0].toIndex().?;
            if (ops.len > 3) return error.MirUnsupported;
            var saved_lo: [3]mir.VReg = undefined;
            for (ops, saved_lo[0..ops.len]) |o, *lo| lo.* = ctx.val_to_vreg[o.value.toIndex().?];
            ctx.half_view = true;
            defer ctx.half_view = false;
            for (0..2) |h| {
                if (h == 1) {
                    for (ops) |o| ctx.val_to_vreg[o.value.toIndex().?] = ctx.val_hi[o.value.toIndex().?];
                    ctx.val_to_vreg[r] = dst_hi;
                }
                defer if (h == 1) {
                    ctx.val_to_vreg[r] = dst_lo;
                };
                const ok = selectVectorOrGap(ctx, blk, features, hop, inst_ty, ops, results, extra);
                if (h == 1) {
                    // Restore the low halves of the operands (the result was restored above).
                    for (ops, saved_lo[0..ops.len]) |o, lo| ctx.val_to_vreg[o.value.toIndex().?] = lo;
                }
                if (!(try ok)) return error.MirUnsupported;
            }
            return true;
        },
        else => {},
    }
    const vi = vecInfoHalf(pool, ctx.valTy(if (results.len == 1 and wideKind(pool, ctx.valTy(results[0])) == .vec256) results[0] else ops[0].value)) orelse return error.MirUnsupported;
    const half_lanes: u32 = vi.lanes;
    switch (hop) {
        .splat => {
            ctx.half_view = true;
            defer ctx.half_view = false;
            if (!(try selectVectorOrGap(ctx, blk, features, hop, inst_ty, ops, results, extra))) return error.MirUnsupported;
            _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ def(dst_hi, .vec128), use(dst_lo, .vec128) });
        },
        .extractlane => {
            const s = try ctx.wideOperand(blk, ops[0]);
            const drc = mf.vregs.items[dst_lo.toIndex().?];
            switch (ops[1]) {
                .literal => |lit| {
                    if (lit != .int) return error.MirUnsupported;
                    if (lit.int < 0 or lit.int >= 2 * half_lanes) {
                        _ = try mf.appendInst(blk, .{ .op = .trap, .has_side_effects = true }, &.{});
                        _ = try mf.appendInst(blk, targetInst(.vsplat), &.{ def(dst_lo, drc), use(s[0], .vec128), imm(0), imm(2) });
                        return true;
                    }
                    const idx: u32 = @intCast(lit.int);
                    const tx = try mf.newVReg(.vec128);
                    _ = try mf.appendInst(blk, targetInst(.vextract), &.{ def(dst_lo, drc), use(s[idx / half_lanes], .vec128), ecDef(tx, .vec128), imm(idx % half_lanes), imm(vi.eb), imm(@intFromBool(vi.fp)) });
                },
                .value => |iv| {
                    const ib = try ctx.valBits(iv);
                    const g = try mf.newVReg(.gpr64);
                    const t = try mf.newVReg(.gpr64);
                    const slot = try mf.addFrameSlot(32, 16);
                    var mi = targetInst(.vextract_dyn);
                    mi.clobbers_flags = true;
                    mi.has_side_effects = true;
                    _ = try mf.appendInst(blk, mi, &.{
                        def(dst_lo, drc),                                                                              use(s[0], .vec128), use(ctx.val_to_vreg[iv.toIndex().?], classForBits(ib)), ecDef(g, .gpr64),    ecDef(t, .gpr64),
                        .{ .kind = .{ .frame_slot = slot }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } }, imm(vi.eb),         imm(@intFromBool(vi.fp)),                               imm(2 * half_lanes), imm(ib),
                        use(s[1], .vec128),
                    });
                },
            }
        },
        .insertlane => {
            if (!dst_hi.isValid()) return error.MirUnsupported;
            const elem_ty = pool.get(ctx.valTy(results[0])).?.vec.elem;
            const s = try ctx.wideOperand(blk, ops[0]);
            const val = try ctx.anyOperand(blk, ops[1], elem_ty);
            const val_rc = mf.vregs.items[val.toIndex().?];
            const g = try mf.newVReg(.gpr64);
            const g2 = try mf.newVReg(.gpr64);
            switch (ops[2]) {
                .literal => |lit| {
                    if (lit != .int) return error.MirUnsupported;
                    if (lit.int < 0 or lit.int >= 2 * half_lanes) {
                        _ = try mf.appendInst(blk, .{ .op = .trap, .has_side_effects = true }, &.{});
                        _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ def(dst_lo, .vec128), use(s[0], .vec128) });
                        _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ def(dst_hi, .vec128), use(s[1], .vec128) });
                        return true;
                    }
                    const idx: u32 = @intCast(lit.int);
                    const h = idx / half_lanes;
                    const dsts = [2]mir.VReg{ dst_lo, dst_hi };
                    _ = try mf.appendInst(blk, targetInst(.vinsert), &.{ ecDef(dsts[h], .vec128), use(s[h], .vec128), use(val, val_rc), ecDef(g, .gpr64), ecDef(g2, .gpr64), imm(idx % half_lanes), imm(vi.eb), imm(@intFromBool(vi.fp)) });
                    _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ def(dsts[1 - h], .vec128), use(s[1 - h], .vec128) });
                },
                .value => |iv| {
                    const ib = try ctx.valBits(iv);
                    const slot = try mf.addFrameSlot(32, 16);
                    var mi = targetInst(.vinsert_dyn);
                    mi.clobbers_flags = true;
                    mi.has_side_effects = true;
                    _ = try mf.appendInst(blk, mi, &.{
                        def(dst_lo, .vec128),                                                                          use(s[0], .vec128), use(val, val_rc),         use(ctx.val_to_vreg[iv.toIndex().?], classForBits(ib)), ecDef(g, .gpr64), ecDef(g2, .gpr64),
                        .{ .kind = .{ .frame_slot = slot }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } }, imm(vi.eb),         imm(@intFromBool(vi.fp)), imm(2 * half_lanes),                                    imm(ib),          use(s[1], .vec128),
                        def(dst_hi, .vec128),
                    });
                },
            }
        },
        .shuffle => {
            if (!dst_hi.isValid() or extra != .shuffle_mask) return error.MirUnsupported;
            const mask = extra.shuffle_mask.slice(u32, ctx.func.shuffle_indices.items);
            if (mask.len != 2 * half_lanes or ops[0] != .value or ops[1] != .value) return error.MirUnsupported;
            const a = try ctx.wideOperand(blk, ops[0]);
            const b = try ctx.wideOperand(blk, ops[1]);
            const srcs = [4]mir.VReg{ a[0], a[1], b[0], b[1] };
            // Each output half is built lane by lane from a copy of the first source half.
            halves: for ([_]mir.VReg{ dst_lo, dst_hi }, 0..) |d, h| {
                // An output half that reads at most two source halves is one 128-bit shuffle.
                pair: {
                    var from = [2]?u32{ null, null };
                    var packed_idx = [2]u64{ 0, 0 };
                    for (0..half_lanes) |l| {
                        const m = mask[h * half_lanes + l];
                        if (m >= 4 * half_lanes) return error.MirUnsupported;
                        const src: u32 = @intCast(m / half_lanes);
                        const which: usize = if (from[0] == null or from[0].? == src) 0 else if (from[1] == null or from[1].? == src) 1 else break :pair;
                        from[which] = src;
                        packed_idx[l / 8] |= @as(u64, which * half_lanes + m % half_lanes) << @intCast(8 * (l % 8));
                    }
                    const tx = try mf.newVReg(.vec128);
                    const g = try mf.newVReg(.gpr64);
                    const g2 = try mf.newVReg(.gpr64);
                    _ = try mf.appendInst(blk, targetInst(.vshuffle), &.{ ecDef(d, .vec128), use(srcs[from[0].?], .vec128), use(srcs[from[1] orelse from[0].?], .vec128), ecDef(tx, .vec128), ecDef(g, .gpr64), ecDef(g2, .gpr64), imm(packed_idx[0]), imm(packed_idx[1]), imm(vi.eb), imm(half_lanes), imm(@intFromBool(features.sse4_1)) });
                    continue :halves;
                }
                var cur = try mf.newVReg(.vec128);
                _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ def(cur, .vec128), use(a[0], .vec128) });
                for (0..half_lanes) |l| {
                    const m = mask[h * half_lanes + l];
                    if (m >= 4 * half_lanes) return error.MirUnsupported;
                    const next = if (l + 1 == half_lanes) d else try mf.newVReg(.vec128);
                    const tx = try mf.newVReg(.vec128);
                    const g = try mf.newVReg(.gpr64);
                    const g2 = try mf.newVReg(.gpr64);
                    _ = try mf.appendInst(blk, targetInst(.vlanecopy), &.{ def(next, .vec128), use(cur, .vec128), use(srcs[m / half_lanes], .vec128), ecDef(tx, .vec128), ecDef(g, .gpr64), ecDef(g2, .gpr64), imm(l), imm(m % half_lanes), imm(vi.eb) });
                    cur = next;
                }
            }
        },
        .reduce_add, .reduce_mul, .reduce_and, .reduce_or, .reduce_xor, .reduce_min_s, .reduce_min_u, .reduce_max_s, .reduce_max_u => {
            if (vi.fp) return error.MirUnsupported;
            const rk: VRedKind = switch (hop) {
                .reduce_add => .add,
                .reduce_mul => .mul,
                .reduce_and => .@"and",
                .reduce_or => .@"or",
                .reduce_xor => .xor,
                .reduce_min_s => .min_s,
                .reduce_min_u => .min_u,
                .reduce_max_s => .max_s,
                else => .max_u,
            };
            const s = try ctx.wideOperand(blk, ops[0]);
            const g = try mf.newVReg(.gpr64);
            const tx = try mf.newVReg(.vec128);
            var mi = targetInst(.vreduce);
            mi.clobbers_flags = true;
            _ = try mf.appendInst(blk, mi, &.{ ecDef(dst_lo, mf.vregs.items[dst_lo.toIndex().?]), use(s[0], .vec128), ecDef(g, .gpr64), ecDef(tx, .vec128), imm(@backingInt(rk)), imm(vi.eb), imm(half_lanes), use(s[1], .vec128), ecDef(try mf.newVReg(.vec128), .vec128) });
        },
        .reduce_fadd, .reduce_fmul, .reduce_fmin, .reduce_fmax => {
            if (!vi.fp) return error.MirUnsupported;
            const fk: VFRedKind = switch (hop) {
                .reduce_fadd => .fadd,
                .reduce_fmul => .fmul,
                .reduce_fmin => .fmin,
                else => .fmax,
            };
            const s = try ctx.wideOperand(blk, ops[0]);
            const frc: mir.RegClass = if (vi.eb == 8) .fp64 else .fp32;
            const acc = try mf.newVReg(.vec128);
            const tx = try mf.newVReg(.vec128);
            const g1 = try mf.newVReg(.gpr64);
            const g2 = try mf.newVReg(.gpr64);
            var mi = targetInst(.vfreduce);
            mi.clobbers_flags = true;
            _ = try mf.appendInst(blk, mi, &.{ def(dst_lo, frc), use(s[0], .vec128), ecDef(tx, .vec128), ecDef(g1, .gpr64), ecDef(g2, .gpr64), imm(@backingInt(fk)), imm(@intFromBool(vi.eb == 8)), ecDef(acc, .vec128), use(s[1], .vec128) });
        },
        else => return error.MirUnsupported,
    }
    return true;
}

fn copy64(mf: *mir.MFunction, blk: mir.MBlockId, d: mir.VReg, s: mir.VReg) SelectError!void {
    _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ def(d, .gpr64), use(s, .gpr64) });
}

fn selectInt128(ctx: *Ctx, blk: mir.MBlockId, hop: opcodes.Opcode, ops: []const module_mod.Operand, results: []const ids.ValueId, dst_lo: mir.VReg, dst_hi: mir.VReg) SelectError!bool {
    const mf = ctx.mf;
    const pool = &ctx.mod.types;
    const alu = struct {
        fn f(m: *mir.MFunction, b: mir.MBlockId, k: AluKind, d: mir.VReg, x: mir.VReg, y: mir.VReg) SelectError!void {
            _ = try m.appendInst(b, targetInst(.alu), &.{ def(d, .gpr64), use(x, .gpr64), use(y, .gpr64), imm(@backingInt(k)), imm(64) });
        }
    }.f;
    const ultBit = struct {
        /// gpr64 0/1 = (x <u y) (or x != y when `ne`).
        fn f(c: *Ctx, b: mir.MBlockId, cond: Cond, x: mir.VReg, y: mir.VReg) SelectError!mir.VReg {
            const c32 = try c.mf.newVReg(.gpr32);
            _ = try c.mf.appendInst(b, targetInst(.cmp_set), &.{ def(c32, .gpr32), use(x, .gpr64), use(y, .gpr64), imm(@backingInt(cond)), imm(64), imm(0) });
            const c64 = try c.mf.newVReg(.gpr64);
            _ = try c.mf.appendInst(b, targetInst(.ext), &.{ def(c64, .gpr64), use(c32, .gpr32), imm(@backingInt(ExtKind.mov32)) });
            return c64;
        }
    }.f;
    switch (hop) {
        .add, .sub => {
            var o = [2]module_mod.Operand{ ops[0], ops[1] };
            var z = [2]wide_int.Zero{ wide_int.zeroHalves(ctx.func, ops[0]), wide_int.zeroHalves(ctx.func, ops[1]) };
            if (hop == .add and (z[0].lo or (z[0].hi and !z[1].lo and !z[1].hi))) {
                std.mem.swap(module_mod.Operand, &o[0], &o[1]);
                std.mem.swap(wide_int.Zero, &z[0], &z[1]);
            }
            const a = try ctx.wideOperand(blk, o[0]);
            const b = try ctx.wideOperand(blk, o[1]);
            const k: AluKind = if (hop == .add) .add else .sub;
            if (z[1].lo) { // no carry
                try copy64(mf, blk, dst_lo, a[0]);
                if (z[1].hi) try copy64(mf, blk, dst_hi, a[1]) else if (hop == .add and z[0].hi) try copy64(mf, blk, dst_hi, b[1]) else try alu(mf, blk, k, dst_hi, a[1], b[1]);
                return true;
            }
            // Carry / borrow out of the low half: (a_lo + b_lo) <u b_lo, or a_lo <u b_lo.
            const lo = try mf.newVReg(.gpr64);
            try alu(mf, blk, k, lo, a[0], b[0]);
            var mi = targetInst(.carry);
            mi.clobbers_flags = true;
            const x = if (hop == .add) lo else a[0];
            _ = try mf.appendInst(blk, mi, &.{ if (hop == .add) def(dst_hi, .gpr64) else ecDef(dst_hi, .gpr64), use(a[1], .gpr64), if (z[1].hi) imm(0) else use(b[1], .gpr64), use(x, .gpr64), use(b[0], .gpr64), imm(@intFromBool(hop == .sub)) });
            try copy64(mf, blk, dst_lo, lo);
        },
        .bit_and, .bit_or, .bit_xor => {
            const a = try ctx.wideOperand(blk, ops[0]);
            const b = try ctx.wideOperand(blk, ops[1]);
            const k: AluKind = switch (hop) {
                .bit_and => .@"and",
                .bit_or => .@"or",
                else => .xor,
            };
            const za = wide_int.zeroHalves(ctx.func, ops[0]);
            const zb = wide_int.zeroHalves(ctx.func, ops[1]);
            for ([_]mir.VReg{ dst_lo, dst_hi }, a, b, [_]bool{ za.lo, za.hi }, [_]bool{ zb.lo, zb.hi }) |d, x, y, zx, zy| {
                if (!zx and !zy) try alu(mf, blk, k, d, x, y) else if (hop == .bit_and) try copy64(mf, blk, d, if (zx) x else y) else try copy64(mf, blk, d, if (zx) y else x);
            }
        },
        .bit_not => {
            const a = try ctx.wideOperand(blk, ops[0]);
            for ([_]mir.VReg{ dst_lo, dst_hi }, a) |d, x| {
                _ = try mf.appendInst(blk, targetInst(.unary), &.{ def(d, .gpr64), use(x, .gpr64), imm(@backingInt(UnaryKind.not)), imm(64) });
            }
        },
        .neg => {
            // -(hi:lo) = (-hi - (lo != 0)) : -lo
            const a = try ctx.wideOperand(blk, ops[0]);
            const zero = try ctx.constInt(blk, .gpr64, 0);
            const borrow = try ultBit(ctx, blk, .ne, a[0], zero);
            _ = try mf.appendInst(blk, targetInst(.unary), &.{ def(dst_lo, .gpr64), use(a[0], .gpr64), imm(@backingInt(UnaryKind.neg)), imm(64) });
            const hi1 = try mf.newVReg(.gpr64);
            _ = try mf.appendInst(blk, targetInst(.unary), &.{ def(hi1, .gpr64), use(a[1], .gpr64), imm(@backingInt(UnaryKind.neg)), imm(64) });
            try alu(mf, blk, .sub, dst_hi, hi1, borrow);
        },
        .icmp_eq, .icmp_ne => {
            const a = try ctx.wideOperand(blk, ops[0]);
            const b = try ctx.wideOperand(blk, ops[1]);
            const x = try mf.newVReg(.gpr64);
            const y = try mf.newVReg(.gpr64);
            const z = try mf.newVReg(.gpr64);
            try alu(mf, blk, .xor, x, a[0], b[0]);
            try alu(mf, blk, .xor, y, a[1], b[1]);
            try alu(mf, blk, .@"or", z, x, y);
            const zero = try ctx.constInt(blk, .gpr64, 0);
            _ = try mf.appendInst(blk, targetInst(.cmp_set), &.{ def(ctx.val_to_vreg[results[0].toIndex().?], .gpr32), use(z, .gpr64), use(zero, .gpr64), imm(@backingInt(if (hop == .icmp_eq) Cond.e else Cond.ne)), imm(64), imm(0) });
        },
        .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => {
            const a = try ctx.wideOperand(blk, ops[0]);
            const b = try ctx.wideOperand(blk, ops[1]);
            const signed = hop == .icmp_slt or hop == .icmp_sle or hop == .icmp_sgt or hop == .icmp_sge;
            const dst = def(ctx.val_to_vreg[results[0].toIndex().?], .gpr32);
            if (!signed and wide_int.zeroHalves(ctx.func, ops[0]).hi and wide_int.zeroHalves(ctx.func, ops[1]).hi) {
                const c: Cond = switch (hop) {
                    .icmp_ult => .b,
                    .icmp_ule => .be,
                    .icmp_ugt => .a,
                    else => .ae,
                };
                _ = try mf.appendInst(blk, targetInst(.cmp_set), &.{ dst, use(a[0], .gpr64), use(b[0], .gpr64), imm(@backingInt(c)), imm(64), imm(0) });
                return true;
            }
            // a > b is b < a, and a <= b is not (b < a).
            const swap = hop == .icmp_sgt or hop == .icmp_ugt or hop == .icmp_sle or hop == .icmp_ule;
            const x = if (swap) b else a;
            const y = if (swap) a else b;
            const less = hop == .icmp_slt or hop == .icmp_ult or hop == .icmp_sgt or hop == .icmp_ugt;
            const c: Cond = if (signed) (if (less) .l else .ge) else (if (less) .b else .ae);
            var mi = targetInst(.cmp128);
            mi.clobbers_flags = true;
            _ = try mf.appendInst(blk, mi, &.{ dst, use(x[0], .gpr64), use(x[1], .gpr64), use(y[0], .gpr64), use(y[1], .gpr64), imm(@backingInt(c)), ecDef(try mf.newVReg(.gpr64), .gpr64) });
        },
        .trunc => {
            if (ops[0] != .value) return error.MirUnsupported;
            const db = try ctx.valBits(results[0]);
            const k: ExtKind = switch (db) {
                64 => .mov64,
                32 => .mov32,
                16 => .zx16,
                8 => .zx8,
                else => return error.MirUnsupported,
            };
            _ = try mf.appendInst(blk, targetInst(.ext), &.{ def(ctx.val_to_vreg[results[0].toIndex().?], classForBits(db)), use(ctx.val_to_vreg[ops[0].value.toIndex().?], .gpr64), imm(@backingInt(k)) });
        },
        .zext, .sext => {
            if (ops[0] != .value or !dst_hi.isValid()) return error.MirUnsupported;
            if (wideKind(pool, ctx.valTy(ops[0].value)) != .none) return error.MirUnsupported;
            const sb = try ctx.valBits(ops[0].value);
            const src = ctx.val_to_vreg[ops[0].value.toIndex().?];
            const k: ExtKind = if (hop == .zext)
                (if (sb == 64) .mov64 else .mov32)
            else switch (sb) {
                8 => .sx8_64,
                16 => .sx16_64,
                32 => .sx32_64,
                64 => .mov64,
                else => return error.MirUnsupported,
            };
            _ = try mf.appendInst(blk, targetInst(.ext), &.{ def(dst_lo, .gpr64), use(src, classForBits(sb)), imm(@backingInt(k)) });
            if (hop == .zext) {
                _ = try mf.appendInst(blk, .{ .op = .const_int }, &.{ def(dst_hi, .gpr64), .{ .kind = .{ .imm_i64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } } });
            } else {
                _ = try mf.appendInst(blk, targetInst(.shift_imm), &.{ def(dst_hi, .gpr64), use(dst_lo, .gpr64), imm(@backingInt(ShiftKind.ashr)), imm(64), imm(63) });
            }
        },
        .mul => {
            // (a_hi:a_lo) * (b_hi:b_lo) mod 2^128 = wide(a_lo * b_lo) + ((a_lo * b_hi + a_hi * b_lo) << 64)
            const a = try ctx.wideOperand(blk, ops[0]);
            const b = try ctx.wideOperand(blk, ops[1]);
            const p_lo = try mf.newVReg(.gpr64);
            const p_hi = try mf.newVReg(.gpr64);
            var mi = targetInst(.mul_wide);
            mi.clobber_gpr_mask = rax_rdx_mask;
            mi.clobbers_flags = true;
            _ = try mf.appendInst(blk, mi, &.{ ecDef(p_lo, .gpr64), ecDef(p_hi, .gpr64), use(a[0], .gpr64), use(b[0], .gpr64) });
            // The cross products with an empty high half are zero.
            var high = p_hi;
            for ([_]bool{ wide_int.zeroHalves(ctx.func, ops[1]).hi, wide_int.zeroHalves(ctx.func, ops[0]).hi }, [_][2]mir.VReg{ .{ a[0], b[1] }, .{ a[1], b[0] } }) |zero, f| {
                if (zero) continue;
                const c = try mf.newVReg(.gpr64);
                const t = try mf.newVReg(.gpr64);
                try alu(mf, blk, .mul, c, f[0], f[1]);
                try alu(mf, blk, .add, t, high, c);
                high = t;
            }
            try copy64(mf, blk, dst_hi, high);
            _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ def(dst_lo, .gpr64), use(p_lo, .gpr64) });
        },
        .shl, .lshr, .ashr => try selectShift128(ctx, blk, hop, ops, dst_lo, dst_hi),
        else => return error.MirUnsupported,
    }
    return true;
}

/// 64-bit `bitrev`, and `popcnt` without the instruction, from ordinary operations: their wide masks
/// are then constants like any other, which `const_hoist.zig` keeps out of loops.
fn selectMasked64(ctx: *Ctx, blk: mir.MBlockId, kind: BitKind, dst: mir.VReg, a: mir.VReg) SelectError!void {
    const H = struct {
        c: *Ctx,
        b: mir.MBlockId,
        fn shr(h: @This(), d: mir.VReg, x: mir.VReg, amount: u64) SelectError!void {
            _ = try h.c.mf.appendInst(h.b, targetInst(.shift_imm), &.{ def(d, .gpr64), use(x, .gpr64), imm(@backingInt(ShiftKind.lshr)), imm(64), imm(amount) });
        }
        fn alu(h: @This(), k: AluKind, x: mir.VReg, y: mir.VReg) SelectError!mir.VReg {
            const d = try h.c.mf.newVReg(.gpr64);
            _ = try h.c.mf.appendInst(h.b, targetInst(.alu), &.{ def(d, .gpr64), use(x, .gpr64), use(y, .gpr64), imm(@backingInt(k)), imm(64) });
            return d;
        }
        /// `(x >> k) & m` and `x & m`.
        fn halves(h: @This(), x: mir.VReg, k: u64, m: u64) SelectError![2]mir.VReg {
            const mask = try h.c.constInt(h.b, .gpr64, m);
            const t = try h.c.mf.newVReg(.gpr64);
            try h.shr(t, x, k);
            return .{ try h.alu(.@"and", t, mask), try h.alu(.@"and", x, mask) };
        }
        /// `base + (index << k)`.
        fn scaled(h: @This(), d: mir.VReg, base: mir.VReg, index: mir.VReg, k: u64) SelectError!void {
            _ = try h.c.mf.appendInst(h.b, targetInst(.lea_mem), &.{ def(d, .gpr64), use(base, .gpr64), use(index, .gpr64), imm(k), imm(0) });
        }
    };
    const h: H = .{ .c = ctx, .b = blk };
    switch (kind) {
        .bitrev => {
            // Reverse the bytes, then swap the nibbles, bit pairs and bits inside each.
            const x = try ctx.mf.newVReg(.gpr64);
            _ = try ctx.mf.appendInst(blk, targetInst(.unary), &.{ def(x, .gpr64), use(a, .gpr64), imm(@backingInt(UnaryKind.bswap)), imm(64) });
            const n = try h.halves(x, 4, 0x0f0f_0f0f_0f0f_0f0f);
            const up = try ctx.mf.newVReg(.gpr64);
            _ = try ctx.mf.appendInst(blk, targetInst(.shift_imm), &.{ def(up, .gpr64), use(n[1], .gpr64), imm(@backingInt(ShiftKind.shl)), imm(64), imm(4) });
            const p = try h.halves(try h.alu(.@"or", up, n[0]), 2, 0x3333_3333_3333_3333);
            const y = try ctx.mf.newVReg(.gpr64);
            try h.scaled(y, p[0], p[1], 2);
            const q = try h.halves(y, 1, 0x5555_5555_5555_5555);
            try h.scaled(dst, q[0], q[1], 1);
        },
        .popcnt => {
            // Counts per bit pair, nibble and byte, then the sum of the bytes in the top one.
            const t = try ctx.mf.newVReg(.gpr64);
            try h.shr(t, a, 1);
            const pairs = try h.alu(.sub, a, try h.alu(.@"and", t, try ctx.constInt(blk, .gpr64, 0x5555_5555_5555_5555)));
            const n = try h.halves(pairs, 2, 0x3333_3333_3333_3333);
            const nibbles = try h.alu(.add, n[1], n[0]);
            const u = try ctx.mf.newVReg(.gpr64);
            try h.shr(u, nibbles, 4);
            const bytes = try h.alu(.@"and", try h.alu(.add, u, nibbles), try ctx.constInt(blk, .gpr64, 0x0f0f_0f0f_0f0f_0f0f));
            try h.shr(dst, try h.alu(.mul, bytes, try ctx.constInt(blk, .gpr64, 0x0101_0101_0101_0101)), 56);
        },
        else => unreachable,
    }
}

/// Rounding mode of `ROUNDSS` and its relatives, without the inexact exception.
fn roundMode(hop: opcodes.Opcode) u64 {
    return switch (hop) {
        .froundeven => 0x8,
        .ffloor => 0x9,
        .fceil => 0xa,
        else => 0xb,
    };
}

/// P6.U1: `f32` lanes to `i32`, clamped, NaN to zero. The machine's 0x80000000 for every lane it cannot
/// convert is right below the range; the lanes above it turn into the largest integer.
fn selectClampToInt(mf: *mir.MFunction, blk: mir.MBlockId, dst: mir.VReg, src: mir.VReg, rc: mir.RegClass) SelectError!void {
    const y = rc == .vec256;
    const limit = try mf.newVReg(rc);
    const flags = @as(u64, @intFromBool(y)) << 10 | 1 << 11;
    _ = try mf.appendInst(blk, targetInst(.vconst), &.{ def(limit, rc), ecDef(try mf.newVReg(.gpr64), .gpr64), imm(0x4f00_0000_4f00_0000), imm(flags), ecDef(try mf.newVReg(.vec128), .vec128) });
    const raw = try mf.newVReg(rc);
    const above = try mf.newVReg(rc);
    const known = try mf.newVReg(rc);
    const flipped = try mf.newVReg(rc);
    _ = try mf.appendInst(blk, targetInst(.vcvtt), &.{ def(raw, rc), use(src, rc), imm(@intFromBool(y)) });
    if (y) {
        _ = try mf.appendInst(blk, targetInst(.yfcmp), &.{ def(above, rc), use(limit, rc), use(src, rc), imm(0), imm(2) });
        _ = try mf.appendInst(blk, targetInst(.yfcmp), &.{ def(known, rc), use(src, rc), use(src, rc), imm(0), imm(7) });
        _ = try mf.appendInst(blk, targetInst(.ybin), &.{ def(flipped, rc), use(raw, rc), use(above, rc), imm(@backingInt(YBinKind.pxor)) });
        _ = try mf.appendInst(blk, targetInst(.ybin), &.{ def(dst, rc), use(flipped, rc), use(known, rc), imm(@backingInt(YBinKind.pand)) });
        return;
    }
    // CMPPS LE and ORD: `vfcmp` with the operands as they are.
    _ = try mf.appendInst(blk, targetInst(.vcmpps), &.{ ecDef(above, rc), use(limit, rc), use(src, rc), imm(2) });
    _ = try mf.appendInst(blk, targetInst(.vcmpps), &.{ ecDef(known, rc), use(src, rc), use(src, rc), imm(7) });
    _ = try mf.appendInst(blk, targetInst(.vbin), &.{ def(flipped, rc), use(raw, rc), use(above, rc), imm(1), imm(0), imm(0xef), imm(1) });
    _ = try mf.appendInst(blk, targetInst(.vbin), &.{ def(dst, rc), use(flipped, rc), use(known, rc), imm(1), imm(0), imm(0xdb), imm(1) });
}

/// P6.U1: the sign bit of every lane, as a constant that can leave a loop.
fn signMask(mf: *mir.MFunction, blk: mir.MBlockId, rc: mir.RegClass, eb: u8) SelectError!mir.VReg {
    const m = try mf.newVReg(rc);
    const bits: u64 = if (eb == 8) 1 << 63 else 0x8000_0000_8000_0000;
    const flags = @as(u64, @intFromBool(rc == .vec256)) << 10 | 1 << 11;
    _ = try mf.appendInst(blk, targetInst(.vconst), &.{ def(m, rc), ecDef(try mf.newVReg(.gpr64), .gpr64), imm(bits), imm(flags), ecDef(try mf.newVReg(.vec128), .vec128) });
    return m;
}

/// P6.U1: a vector of known lanes, in one register or two halves.
fn selectVecConst(mf: *mir.MFunction, blk: mir.MBlockId, features: features_mod.X86_64Features, bytes: vec_const.Bytes, lo: mir.VReg, hi: mir.VReg) SelectError!void {
    const p = vec_const.pack(bytes.b[0..bytes.len], features.sse4_1) orelse return error.MirUnsupported;
    const flags = p.eb | @as(u64, @intFromBool(p.signed)) << 8 | @as(u64, @intFromBool(features.sse4_1)) << 9;
    const halves: usize = if (hi.isValid()) 2 else 1;
    const bits: u7 = @intCast(8 * @as(usize, p.n) / halves);
    for (([2]mir.VReg{ lo, hi })[0..halves], 0..) |dst, h| {
        const rc = mf.vregs.items[dst.toIndex().?];
        const lanes = if (bits == 64) p.lanes else p.lanes >> @intCast(h * bits) & (@as(u64, 1) << @intCast(bits)) - 1;
        const ymm = @as(u64, @intFromBool(rc == .vec256)) << 10;
        _ = try mf.appendInst(blk, targetInst(.vconst), &.{ def(dst, rc), ecDef(try mf.newVReg(.gpr64), .gpr64), imm(lanes), imm(flags | ymm), ecDef(try mf.newVReg(.vec128), .vec128) });
    }
}

/// i128 `shl` / `lshr` / `ashr` from 64-bit halves. HIR: the amount is an unsigned i128 and an
/// amount >= 128 traps (`invalid_shift`). A literal amount below 128 expands statically; otherwise
/// one guard checks the range and the result is selected branch-free from in-range 64-bit shifts.
fn selectShift128(ctx: *Ctx, blk: mir.MBlockId, hop: opcodes.Opcode, ops: []const module_mod.Operand, dst_lo: mir.VReg, dst_hi: mir.VReg) SelectError!void {
    const mf = ctx.mf;
    const H = struct {
        fn sh(c: *Ctx, b: mir.MBlockId, k: ShiftKind, d: mir.VReg, x: mir.VReg, cnt: mir.VReg) SelectError!void {
            var mi = targetInst(.shift);
            mi.clobber_gpr_mask = @as(u32, 1) << @backingInt(abi.Gpr.rcx);
            mi.clobbers_flags = true;
            _ = try c.mf.appendInst(b, mi, &.{ ecDef(d, .gpr64), use(x, .gpr64), use(cnt, .gpr64), imm(@backingInt(k)), imm(64) });
        }
        /// Shift by a constant in 1...63.
        fn shc(c: *Ctx, b: mir.MBlockId, k: ShiftKind, x: mir.VReg, amount: u64) SelectError!mir.VReg {
            const d = try c.mf.newVReg(.gpr64);
            _ = try c.mf.appendInst(b, targetInst(.shift_imm), &.{ def(d, .gpr64), use(x, .gpr64), imm(@backingInt(k)), imm(64), imm(amount) });
            return d;
        }
        fn alu(c: *Ctx, b: mir.MBlockId, k: AluKind, x: mir.VReg, y: mir.VReg) SelectError!mir.VReg {
            const d = try c.mf.newVReg(.gpr64);
            _ = try c.mf.appendInst(b, targetInst(.alu), &.{ def(d, .gpr64), use(x, .gpr64), use(y, .gpr64), imm(@backingInt(k)), imm(64) });
            return d;
        }
        fn copy(c: *Ctx, b: mir.MBlockId, d: mir.VReg, x: mir.VReg) SelectError!void {
            _ = try c.mf.appendInst(b, .{ .op = .copy }, &.{ def(d, .gpr64), use(x, .gpr64) });
        }
        fn cmp(c: *Ctx, b: mir.MBlockId, cond: Cond, x: mir.VReg, y: mir.VReg) SelectError!mir.VReg {
            const d = try c.mf.newVReg(.gpr32);
            _ = try c.mf.appendInst(b, targetInst(.cmp_set), &.{ def(d, .gpr32), use(x, .gpr64), use(y, .gpr64), imm(@backingInt(cond)), imm(64), imm(0) });
            return d;
        }
        fn sel(c: *Ctx, b: mir.MBlockId, d: mir.VReg, cond: mir.VReg, t: mir.VReg, f: mir.VReg) SelectError!void {
            _ = try c.mf.appendInst(b, targetInst(.select), &.{ def(d, .gpr64), use(cond, .gpr32), use(t, .gpr64), use(f, .gpr64), imm(64) });
        }
    };
    const a = try ctx.wideOperand(blk, ops[0]);
    const right: ShiftKind = if (hop == .ashr) .ashr_inrange else .lshr_inrange;
    const right_imm: ShiftKind = if (hop == .ashr) .ashr else .lshr;
    if (ops[1] == .literal) {
        const k: u128 = @bitCast(ops[1].literal.int);
        if (k < 128) {
            const kk: u64 = @intCast(k);
            if (kk == 0) {
                try H.copy(ctx, blk, dst_lo, a[0]);
                try H.copy(ctx, blk, dst_hi, a[1]);
            } else if (hop == .shl) {
                if (kk < 64) {
                    try H.copy(ctx, blk, dst_lo, try H.shc(ctx, blk, .shl, a[0], kk));
                    try H.copy(ctx, blk, dst_hi, try H.alu(ctx, blk, .@"or", try H.shc(ctx, blk, .shl, a[1], kk), try H.shc(ctx, blk, .lshr, a[0], 64 - kk)));
                } else {
                    try H.copy(ctx, blk, dst_hi, if (kk == 64) a[0] else try H.shc(ctx, blk, .shl, a[0], kk - 64));
                    try H.copy(ctx, blk, dst_lo, try ctx.constInt(blk, .gpr64, 0));
                }
            } else {
                if (kk < 64) {
                    try H.copy(ctx, blk, dst_lo, try H.alu(ctx, blk, .@"or", try H.shc(ctx, blk, .lshr, a[0], kk), try H.shc(ctx, blk, .shl, a[1], 64 - kk)));
                    try H.copy(ctx, blk, dst_hi, try H.shc(ctx, blk, right_imm, a[1], kk));
                } else {
                    try H.copy(ctx, blk, dst_lo, if (kk == 64) a[1] else try H.shc(ctx, blk, right_imm, a[1], kk - 64));
                    try H.copy(ctx, blk, dst_hi, if (hop == .ashr) try H.shc(ctx, blk, .ashr, a[1], 63) else try ctx.constInt(blk, .gpr64, 0));
                }
            }
            return;
        }
    }
    const n = try ctx.wideOperand(blk, ops[1]);
    const zero = try ctx.constInt(blk, .gpr64, 0);
    // Trap unless n_hi == 0 and n_lo <u 128.
    const hi_ok = try H.cmp(ctx, blk, .e, n[1], zero);
    const lo_ok = try H.cmp(ctx, blk, .b, n[0], try ctx.constInt(blk, .gpr64, 128));
    const ok = try mf.newVReg(.gpr32);
    _ = try mf.appendInst(blk, targetInst(.alu), &.{ def(ok, .gpr32), use(hi_ok, .gpr32), use(lo_ok, .gpr32), imm(@backingInt(AluKind.@"and")), imm(32) });
    var g = targetInst(.guard);
    g.has_side_effects = true;
    g.clobbers_flags = true;
    _ = try mf.appendInst(blk, g, &.{use(ok, .gpr32)});
    const c63 = try ctx.constInt(blk, .gpr64, 63);
    const s = try H.alu(ctx, blk, .@"and", n[0], c63);
    const inv = try H.alu(ctx, blk, .sub, c63, s); // 63 - s: (x >> 1) >> (63 - s) == x >> (64 - s), 0 for s == 0
    const big = try H.cmp(ctx, blk, .ae, n[0], try ctx.constInt(blk, .gpr64, 64));
    if (hop == .shl) {
        const t_lo = try mf.newVReg(.gpr64);
        try H.sh(ctx, blk, .shl_inrange, t_lo, a[0], s);
        const x1 = try mf.newVReg(.gpr64);
        try H.sh(ctx, blk, .shl_inrange, x1, a[1], s);
        const y1 = try H.shc(ctx, blk, .lshr, a[0], 1);
        const y2 = try mf.newVReg(.gpr64);
        try H.sh(ctx, blk, .lshr_inrange, y2, y1, inv);
        const t_hi = try H.alu(ctx, blk, .@"or", x1, y2);
        try H.sel(ctx, blk, dst_lo, big, zero, t_lo);
        try H.sel(ctx, blk, dst_hi, big, t_lo, t_hi);
    } else {
        const t_hi = try mf.newVReg(.gpr64);
        try H.sh(ctx, blk, right, t_hi, a[1], s);
        const x1 = try mf.newVReg(.gpr64);
        try H.sh(ctx, blk, .lshr_inrange, x1, a[0], s);
        const y1 = try H.shc(ctx, blk, .shl, a[1], 1);
        const y2 = try mf.newVReg(.gpr64);
        try H.sh(ctx, blk, .shl_inrange, y2, y1, inv);
        const t_lo = try H.alu(ctx, blk, .@"or", x1, y2);
        const fill = if (hop == .ashr) try H.shc(ctx, blk, .ashr, a[1], 63) else zero;
        try H.sel(ctx, blk, dst_lo, big, t_hi, t_lo);
        try H.sel(ctx, blk, dst_hi, big, fill, t_hi);
    }
}

fn isYmmValue(ctx: *const Ctx, v: ids.ValueId) bool {
    return ctx.ymm and wideKind(&ctx.mod.types, ctx.valTy(v)) == .vec256;
}

/// Vectors of words with value 1 of the current block, per register width.
const WordOnes = struct { x: mir.VReg = .invalid, y: mir.VReg = .invalid };

/// `pmaddwd` for a widening pairwise sum, `psadbw` and the `pack` instructions (`pair_fold.zig`); each half of a split 256-bit value is
/// independent.
fn selectPair(ctx: *Ctx, blk: mir.MBlockId, m: pair_fold.Match, result: ids.ValueId, ones: *WordOnes) SelectError!void {
    const mf = ctx.mf;
    const ri = result.toIndex().?;
    const ai = m.a.toIndex().?;
    const y = isYmmValue(ctx, result);
    const rc: mir.RegClass = if (y) .vec256 else .vec128;
    const Op = struct { wide: YBinKind, opc: u8, comm: bool };
    const op: Op = switch (m.kind) {
        .sad => .{ .wide = .psadbw, .opc = 0xf6, .comm = true },
        .narrow => if (m.bits == 16)
            .{ .wide = .packssdw, .opc = 0x6b, .comm = false }
        else if (m.sat == .signed)
            .{ .wide = .packsswb, .opc = 0x63, .comm = false }
        else
            .{ .wide = .packuswb, .opc = 0x67, .comm = false },
        else => .{ .wide = .pmaddwd, .opc = 0xf5, .comm = true },
    };
    var zero: mir.VReg = .invalid;
    if (m.kind == .sad and !m.b.isValid()) {
        zero = try mf.newVReg(rc);
        _ = try mf.appendInst(blk, targetInst(.vzero), &.{ def(zero, rc), imm(0) });
    } else if (!m.b.isValid()) {
        const slot = if (y) &ones.y else &ones.x;
        if (!slot.isValid()) {
            slot.* = try mf.newVReg(rc);
            _ = try mf.appendInst(blk, targetInst(.vones16), &.{ def(slot.*, rc), imm(@intFromBool(y)) });
        }
    }
    for ([_][]const mir.VReg{ ctx.val_to_vreg, ctx.val_hi }) |regs| {
        const dst = regs[ri];
        if (!dst.isValid()) break;
        const b = if (m.b.isValid()) regs[m.b.toIndex().?] else if (zero.isValid()) zero else if (y) ones.y else ones.x;
        if (y) {
            _ = try mf.appendInst(blk, targetInst(.ybin), &.{ def(dst, .vec256), use(regs[ai], .vec256), use(b, .vec256), imm(@backingInt(op.wide)) });
        } else {
            const d = if (op.comm) def(dst, .vec128) else ecDef(dst, .vec128);
            _ = try mf.appendInst(blk, targetInst(.vbin), &.{ d, use(regs[ai], .vec128), use(b, .vec128), imm(1), imm(0), imm(op.opc), imm(@intFromBool(op.comm)) });
        }
    }
}

/// 256-bit vectors on AVX2 targets: native VEX.256 forms for loads, stores, moves and the common
/// lane-wise arithmetic; every other operation splits its ymm operands into xmm halves, reuses the
/// 128-bit selection and joins a 256-bit result again.
/// A 256-bit compare. AVX2 has equal and signed greater-than; the others swap the operands, invert
/// the mask or compare a value with the unsigned maximum of both.
fn selectWideCompare(ctx: *Ctx, blk: mir.MBlockId, hop: opcodes.Opcode, ops: []const module_mod.Operand, result: ids.ValueId) SelectError!void {
    const mf = ctx.mf;
    const vi = vecInfoHalf(&ctx.mod.types, ctx.valTy(ops[0].value)).?;
    const dst = ctx.val_to_vreg[result.toIndex().?];
    var a = ctx.val_to_vreg[ops[0].value.toIndex().?];
    var b = ctx.val_to_vreg[ops[1].value.toIndex().?];
    var w: Ctx.WideMask = .{ .inverted = false, .insts = undefined, .n = 0, .uses = 0 };
    if (fcmpKind(hop)) |k| {
        const pred: u64 = switch (k) {
            .oeq => 0x00,
            .one => 0x0c,
            .olt => 0x11,
            .ole => 0x12,
            .ogt => 0x1e,
            .oge => 0x1d,
            .ord => 0x07,
            .ueq => 0x08,
            .une => 0x04,
            .ult => 0x19,
            .ule => 0x1a,
            .ugt => 0x16,
            .uge => 0x15,
            .uno => 0x03,
        };
        w.insts[0] = try mf.appendInst(blk, targetInst(.yfcmp), &.{ def(dst, .vec256), use(a, .vec256), use(b, .vec256), imm(@intFromBool(vi.eb == 8)), imm(pred) });
        w.n = 1;
        return ctx.wide_masks.put(ctx.allocator, result, w);
    }
    const lg = std.math.log2_int(u8, vi.eb);
    const eq = ([_]YBinKind{ .pcmpeqb, .pcmpeqw, .pcmpeqd, .pcmpeqq })[lg];
    const gt = ([_]YBinKind{ .pcmpgtb, .pcmpgtw, .pcmpgtd, .pcmpgtq })[lg];
    const k = icmpKind(hop).?;
    var kind = eq;
    switch (k) {
        .eq => {},
        .ne => w.inverted = true,
        .sgt, .sle => {
            kind = gt;
            w.inverted = k == .sle;
        },
        .slt, .sge => {
            kind = gt;
            std.mem.swap(mir.VReg, &a, &b);
            w.inverted = k == .sge;
        },
        .ult, .ule, .ugt, .uge => if (vi.eb == 8) {
            // Signed order after flipping the sign bits.
            kind = gt;
            if (k == .ult or k == .uge) std.mem.swap(mir.VReg, &a, &b);
            w.inverted = k == .ule or k == .uge;
            const g = try mf.newVReg(.gpr64);
            const x = try mf.newVReg(.vec128);
            const sign = try mf.newVReg(.vec256);
            _ = try mf.appendInst(blk, .{ .op = .const_int }, &.{ def(g, .gpr64), imm(@as(u64, 1) << 63) });
            _ = try mf.appendInst(blk, targetInst(.vsplat), &.{ def(x, .vec128), use(g, .gpr64), imm(8), imm(0) });
            _ = try mf.appendInst(blk, targetInst(.yjoin), &.{ def(sign, .vec256), use(x, .vec128), use(x, .vec128) });
            for ([_]*mir.VReg{ &a, &b }) |p| {
                const f = try mf.newVReg(.vec256);
                w.insts[w.n] = try mf.appendInst(blk, targetInst(.ybin), &.{ def(f, .vec256), use(p.*, .vec256), use(sign, .vec256), imm(@backingInt(YBinKind.pxor)) });
                w.n += 1;
                p.* = f;
            }
        } else {
            // a >= b exactly when max(a, b) == a.
            if (k == .ule or k == .ugt) std.mem.swap(mir.VReg, &a, &b);
            w.inverted = k == .ult or k == .ugt;
            const m = try mf.newVReg(.vec256);
            const max = ([_]YBinKind{ .pmaxub, .pmaxuw, .pmaxud })[lg];
            w.insts[w.n] = try mf.appendInst(blk, targetInst(.ybin), &.{ def(m, .vec256), use(a, .vec256), use(b, .vec256), imm(@backingInt(max)) });
            w.n += 1;
            b = m;
        },
    }
    w.insts[w.n] = try mf.appendInst(blk, targetInst(.ybin), &.{ def(dst, .vec256), use(a, .vec256), use(b, .vec256), imm(@backingInt(kind)) });
    w.n += 1;
    // Only integer orders can turn into minima and maxima.
    if (k != .eq and k != .ne and vi.eb < 8) w.uses = maskUses(ctx.func, result);
    try ctx.wide_masks.put(ctx.allocator, result, w);
}

/// Uses of a mask in its own block, or 0 when it is used elsewhere too.
fn maskUses(func: *const module_mod.Function, m: ids.ValueId) u32 {
    const home = func.insts.items[func.values.items[m.toIndex().?].def.inst_result.inst.toIndex().?].block;
    var n: u32 = 0;
    for (func.insts.items, 0..) |inst, i| {
        if (!inst.alive) continue;
        const iid: ids.InstId = @fromBackingInt(@intCast(i));
        var buf: [2]module_mod.Operand = undefined;
        for (addr_fold.instOps(func, iid, &buf) orelse continue) |o| if (o == .value and ids.ValueId.eql(o.value, m)) {
            if (!ids.BlockId.eql(inst.block, home)) return 0;
            n += 1;
        };
    }
    return n;
}

/// `vselect` on a 256-bit mask: `vpmin`/`vpmax` when it selects between the compared values.
fn selectWideSelect(ctx: *Ctx, blk: mir.MBlockId, ops: []const module_mod.Operand, dst: mir.VReg) SelectError!void {
    const mf = ctx.mf;
    const func = ctx.func;
    const w = ctx.wide_masks.getPtr(ops[0].value) orelse return error.MirUnsupported;
    const t = ctx.val_to_vreg[ops[1].value.toIndex().?];
    const f = ctx.val_to_vreg[ops[2].value.toIndex().?];
    const cmp = func.values.items[ops[0].value.toIndex().?].def.inst_result.inst;
    if (icmpKind(opcodes.fromId(func.insts.items[cmp.toIndex().?].opcode).?)) |k| minmax: {
        const vi = vecInfoHalf(&ctx.mod.types, ctx.valTy(ops[1].value)).?;
        const less = switch (k) {
            .slt, .sle, .ult, .ule => true,
            .sgt, .sge, .ugt, .uge => false,
            .eq, .ne => break :minmax,
        };
        var buf: [2]module_mod.Operand = undefined;
        const c = addr_fold.instOps(func, cmp, &buf).?;
        const ci = vecInfoHalf(&ctx.mod.types, ctx.valTy(c[0].value)).?;
        if (vi.eb == 8 or vi.fp or ci.eb != vi.eb) break :minmax;
        const same = ids.ValueId.eql(c[0].value, ops[1].value) and ids.ValueId.eql(c[1].value, ops[2].value);
        if (!same and !(ids.ValueId.eql(c[0].value, ops[2].value) and ids.ValueId.eql(c[1].value, ops[1].value))) break :minmax;
        const unsigned = switch (k) {
            .ult, .ule, .ugt, .uge => true,
            else => false,
        };
        const lg = std.math.log2_int(u8, vi.eb);
        const kind = if (less == same)
            (if (unsigned) [_]YBinKind{ .pminub, .pminuw, .pminud } else [_]YBinKind{ .pminsb, .pminsw, .pminsd })[lg]
        else
            (if (unsigned) [_]YBinKind{ .pmaxub, .pmaxuw, .pmaxud } else [_]YBinKind{ .pmaxsb, .pmaxsw, .pmaxsd })[lg];
        _ = try mf.appendInst(blk, targetInst(.ybin), &.{ def(dst, .vec256), use(t, .vec256), use(f, .vec256), imm(@backingInt(kind)) });
        if (w.uses > 0) {
            w.uses -= 1;
            if (w.uses == 0) for (w.insts[0..w.n]) |iid| {
                mf.insts.items[iid.toIndex().?] = .{ .op = .nop };
            };
        }
        return;
    }
    for ([_]usize{ 1, 2 }) |zero| if (addr_fold.splatIntConstOf(func, ops[zero]) == 0) {
        const kind: YBinKind = if ((zero == 1) != w.inverted) .pandn else .pand;
        _ = try mf.appendInst(blk, targetInst(.ybin), &.{ def(dst, .vec256), use(ctx.val_to_vreg[ops[0].value.toIndex().?], .vec256), use(if (zero == 1) f else t, .vec256), imm(@backingInt(kind)) });
        return;
    };
    const arms: [2]mir.VReg = if (w.inverted) .{ f, t } else .{ t, f };
    _ = try mf.appendInst(blk, targetInst(.yblend), &.{ def(dst, .vec256), use(ctx.val_to_vreg[ops[0].value.toIndex().?], .vec256), use(arms[0], .vec256), use(arms[1], .vec256) });
}

fn selectYmm(
    ctx: *Ctx,
    blk: mir.MBlockId,
    features: features_mod.X86_64Features,
    hop: opcodes.Opcode,
    inst_ty: ids.TypeId,
    ops: []const module_mod.Operand,
    results: []const ids.ValueId,
    extra: module_mod.InstExtra,
) SelectError!bool {
    const mf = ctx.mf;
    const pool = &ctx.mod.types;
    switch (hop) {
        .call, .call_indirect, .ret => return error.MirUnsupported,
        .jump, .branch, .switch_term => return false,
        else => {},
    }
    const res_y = results.len == 1 and isYmmValue(ctx, results[0]);
    const dst: mir.VReg = if (res_y) ctx.val_to_vreg[results[0].toIndex().?] else mir.VReg.invalid;
    var all_values = true;
    for (ops) |o| if (o != .value) {
        all_values = false;
    };
    const yv = struct {
        fn f(c: *const Ctx, o: module_mod.Operand) mir.VReg {
            return c.val_to_vreg[o.value.toIndex().?];
        }
    }.f;
    native: {
        switch (hop) {
            .load => {
                if (!res_y) break :native;
                var ab: [3]mir.MOperand = undefined;
                const p, const aext = try ctx.memOperand(blk, ops[0], &ab);
                var lo: [6]mir.MOperand = undefined;
                lo[0..3].* = .{ def(dst, .vec256), p, imm(5) };
                @memcpy(lo[3 .. 3 + aext.len], aext);
                _ = try mf.appendInst(blk, targetInst(.load), lo[0 .. 3 + aext.len]);
                return true;
            },
            .store => {
                if (ops[1] != .value) break :native;
                var ab: [3]mir.MOperand = undefined;
                const p, const aext = try ctx.memOperand(blk, ops[0], &ab);
                var so: [6]mir.MOperand = undefined;
                so[0..3].* = .{ p, use(yv(ctx, ops[1]), .vec256), imm(5) };
                @memcpy(so[3 .. 3 + aext.len], aext);
                var mi = targetInst(.store);
                mi.has_side_effects = true;
                _ = try mf.appendInst(blk, mi, so[0 .. 3 + aext.len]);
                return true;
            },
            .bitcast => {
                if (!res_y or ops[0] != .value or !isYmmValue(ctx, ops[0].value)) break :native;
                _ = try mf.appendInst(blk, .{ .op = .copy }, &.{ def(dst, .vec256), use(yv(ctx, ops[0]), .vec256) });
                return true;
            },
            .fadd, .fsub, .fmul, .fdiv, .add, .sub, .mul, .bit_and, .bit_or, .bit_xor, .sub_saturating_u => {
                if (!res_y or !all_values) break :native;
                const vi = vecInfoHalf(pool, ctx.valTy(results[0])).?;
                if (hop == .mul and features.avx2) if (vecMulConst(ctx.func, vi, ops)) |mc| if (vi.eb >= 4) {
                    const x = ctx.val_to_vreg[mc.x.toIndex().?];
                    const shifted = if (mc.adjust == 0) dst else try mf.newVReg(.vec256);
                    _ = try mf.appendInst(blk, targetInst(.yshift_imm), &.{ def(shifted, .vec256), use(x, .vec256), imm(@backingInt(mc.kind)), imm(mc.amount) });
                    const kind: YBinKind = if (vi.eb == 4) (if (mc.adjust > 0) .paddd else .psubd) else (if (mc.adjust > 0) .paddq else .psubq);
                    if (mc.adjust != 0) _ = try mf.appendInst(blk, targetInst(.ybin), &.{ def(dst, .vec256), use(shifted, .vec256), use(x, .vec256), imm(@backingInt(kind)) });
                    return true;
                };
                if (hop == .mul and !vi.fp and vi.eb == 8) {
                    // lo(a)*lo(b) + ((hi(a)*lo(b) + lo(a)*hi(b)) << 32), modulo 2^64 in every lane.
                    const a = yv(ctx, ops[0]);
                    const b = yv(ctx, ops[1]);
                    var t: [7]mir.VReg = undefined;
                    for (&t) |*r| r.* = try mf.newVReg(.vec256);
                    const Bin = struct {
                        fn add(m: *mir.MFunction, at: mir.MBlockId, k: YBinKind, d: mir.VReg, x: mir.VReg, y: mir.VReg) !void {
                            _ = try m.appendInst(at, targetInst(.ybin), &.{ def(d, .vec256), use(x, .vec256), use(y, .vec256), imm(@backingInt(k)) });
                        }
                    };
                    const P = encoder.X64Buffer.PackedShift;
                    _ = try mf.appendInst(blk, targetInst(.yshift_imm), &.{ def(t[0], .vec256), use(a, .vec256), imm(@backingInt(P.srlq)), imm(32) });
                    try Bin.add(mf, blk, .pmuludq, t[1], t[0], b);
                    _ = try mf.appendInst(blk, targetInst(.yshift_imm), &.{ def(t[2], .vec256), use(b, .vec256), imm(@backingInt(P.srlq)), imm(32) });
                    try Bin.add(mf, blk, .pmuludq, t[3], a, t[2]);
                    try Bin.add(mf, blk, .paddq, t[4], t[1], t[3]);
                    _ = try mf.appendInst(blk, targetInst(.yshift_imm), &.{ def(t[5], .vec256), use(t[4], .vec256), imm(@backingInt(P.sllq)), imm(32) });
                    try Bin.add(mf, blk, .pmuludq, t[6], a, b);
                    try Bin.add(mf, blk, .paddq, dst, t[6], t[5]);
                    return true;
                }
                const k: YBinKind = if (vi.fp) switch (hop) {
                    .fadd => if (vi.eb == 8) .addpd else .addps,
                    .fsub => if (vi.eb == 8) .subpd else .subps,
                    .fmul => if (vi.eb == 8) .mulpd else .mulps,
                    .fdiv => if (vi.eb == 8) .divpd else .divps,
                    else => break :native,
                } else switch (hop) {
                    .add => ([_]YBinKind{ .paddb, .paddw, .paddd, .paddq })[std.math.log2_int(u8, vi.eb)],
                    .sub => ([_]YBinKind{ .psubb, .psubw, .psubd, .psubq })[std.math.log2_int(u8, vi.eb)],
                    .mul => if (vi.eb == 4) .pmulld else if (vi.eb == 2) .pmullw else break :native,
                    .bit_and => .pand,
                    .bit_or => .por,
                    .bit_xor => .pxor,
                    .sub_saturating_u => if (vi.eb == 1) .psubusb else if (vi.eb == 2) .psubusw else break :native,
                    else => break :native,
                };
                _ = try mf.appendInst(blk, targetInst(.ybin), &.{ def(dst, .vec256), use(yv(ctx, ops[0]), .vec256), use(yv(ctx, ops[1]), .vec256), imm(@backingInt(k)) });
                return true;
            },
            .shl, .lshr, .ashr => {
                if (!res_y or !all_values or !features.avx2) break :native;
                const vi = vecInfoHalf(pool, ctx.valTy(results[0])).?;
                if (vi.fp) break :native;
                if (vecShiftVar(ctx.func, true, hop, vi.eb, ops[1])) |opc| {
                    _ = try mf.appendInst(blk, targetInst(.vshift_var), &.{ def(dst, .vec256), use(yv(ctx, ops[0]), .vec256), use(yv(ctx, ops[1]), .vec256), imm(opc), imm(@intFromBool(vi.eb == 8)), imm(1) });
                    return true;
                }
                const sh = vecShiftImm(ctx.func, hop, vi.eb, ops[1]) orelse break :native;
                _ = try mf.appendInst(blk, targetInst(.yshift_imm), &.{ def(dst, .vec256), use(yv(ctx, ops[0]), .vec256), imm(@backingInt(sh.kind)), imm(sh.amount) });
                return true;
            },
            .fneg, .fabs => {
                // The lowest bit of every lane is one in `vones16`: shifted to the top it is the sign.
                if (!res_y or !all_values or !features.avx2) break :native;
                const vi = vecInfoHalf(pool, ctx.valTy(results[0])).?;
                if (!vi.fp) break :native;
                const P = encoder.X64Buffer.PackedShift;
                const neg = hop == .fneg;
                if (ctx.speed) {
                    const m = try signMask(mf, blk, .vec256, vi.eb);
                    _ = try mf.appendInst(blk, targetInst(.ybin), &.{ def(dst, .vec256), use(m, .vec256), use(yv(ctx, ops[0]), .vec256), imm(@backingInt(if (neg) YBinKind.pxor else .pandn)) });
                    return true;
                }
                const sh: P = if (vi.eb == 8) .sllq else .slld;
                const ones = try mf.newVReg(.vec256);
                const mask = try mf.newVReg(.vec256);
                _ = try mf.appendInst(blk, targetInst(.vones16), &.{ def(ones, .vec256), imm(1) });
                _ = try mf.appendInst(blk, targetInst(.yshift_imm), &.{ def(mask, .vec256), use(ones, .vec256), imm(@backingInt(sh)), imm(8 * @as(u64, vi.eb) - 1) });
                _ = try mf.appendInst(blk, targetInst(.ybin), &.{ def(dst, .vec256), use(mask, .vec256), use(yv(ctx, ops[0]), .vec256), imm(@backingInt(if (neg) YBinKind.pxor else .pandn)) });
                return true;
            },
            .fsqrt => {
                if (!res_y or !all_values) break :native;
                const vi = vecInfoHalf(pool, ctx.valTy(results[0])).?;
                _ = try mf.appendInst(blk, targetInst(.ysqrt), &.{ def(dst, .vec256), use(yv(ctx, ops[0]), .vec256), imm(@intFromBool(vi.eb == 8)) });
                return true;
            },
            .ffloor, .fceil, .ftrunc, .froundeven => {
                if (!res_y or !all_values) break :native;
                const vi = vecInfoHalf(pool, ctx.valTy(results[0])).?;
                _ = try mf.appendInst(blk, targetInst(.vround), &.{ def(dst, .vec256), use(yv(ctx, ops[0]), .vec256), imm(roundMode(hop)), imm(@intFromBool(vi.eb == 8)), imm(1) });
                return true;
            },
            .fptosi_saturating => {
                if (!res_y or !all_values or !features.avx2) break :native;
                const vi = vecInfoHalf(pool, ctx.valTy(ops[0].value)) orelse break :native;
                const ri = vecInfoHalf(pool, ctx.valTy(results[0])).?;
                if (!vi.fp or vi.eb != 4 or ri.eb != 4) break :native;
                try selectClampToInt(mf, blk, dst, yv(ctx, ops[0]), .vec256);
                return true;
            },
            .fpext, .fptrunc => {
                // `vec<4, f32>` <-> `vec<4, f64>`: one side is an xmm register.
                if (!all_values or results.len != 1) break :native;
                const narrow = if (hop == .fpext) ops[0].value else results[0];
                const vi = vecInfo(pool, ctx.valTy(narrow)) orelse break :native;
                if (!vi.fp or vi.eb != 4 or res_y != (hop == .fpext)) break :native;
                const rcs: [2]mir.RegClass = if (res_y) .{ .vec256, .vec128 } else .{ .vec128, .vec256 };
                _ = try mf.appendInst(blk, targetInst(.yfcvt), &.{ def(ctx.val_to_vreg[results[0].toIndex().?], rcs[0]), use(yv(ctx, ops[0]), rcs[1]), imm(@intFromBool(res_y)) });
                return true;
            },
            .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge, .fcmp_oeq, .fcmp_one, .fcmp_olt, .fcmp_ole, .fcmp_ogt, .fcmp_oge, .fcmp_ord, .fcmp_ueq, .fcmp_une, .fcmp_ult, .fcmp_ule, .fcmp_ugt, .fcmp_uge, .fcmp_uno => {
                if (!all_values) return error.MirUnsupported;
                try selectWideCompare(ctx, blk, hop, ops, results[0]);
                return true;
            },
            .splat => {
                if (!res_y or !features.avx2) break :native;
                const vi = vecInfoHalf(pool, ctx.valTy(results[0])).?;
                if (!vi.fp and addr_fold.intConstOf(ctx.func, ops[0]) == 0) {
                    _ = try mf.appendInst(blk, targetInst(.vzero), &.{ def(dst, .vec256), imm(0) });
                    return true;
                }
                const src = try ctx.anyOperand(blk, ops[0], pool.get(ctx.valTy(results[0])).?.vec.elem);
                _ = try mf.appendInst(blk, targetInst(.ysplat), &.{ def(dst, .vec256), use(src, mf.vregs.items[src.toIndex().?]), imm(vi.eb), imm(@intFromBool(vi.fp)) });
                return true;
            },
            .shuffle => {
                if (!res_y or !all_values or extra != .shuffle_mask) break :native;
                const vi = vecInfoHalf(pool, ctx.valTy(results[0])).?;
                const l: u32 = vi.lanes;
                const mask = extra.shuffle_mask.slice(u32, ctx.func.shuffle_indices.items);
                if (mask.len != 2 * l) break :native;
                const a = yv(ctx, ops[0]);
                const b = yv(ctx, ops[1]);
                // Whole halves.
                halves: {
                    var sel: u64 = 0;
                    for (0..2) |h| {
                        const from = mask[h * l] / l;
                        for (mask[h * l ..][0..l], 0..) |m, i| if (m != from * l + i) break :halves;
                        sel |= @as(u64, from) << @intCast(4 * h);
                    }
                    _ = try mf.appendInst(blk, targetInst(.yperm), &.{ def(dst, .vec256), use(a, .vec256), use(b, .vec256), imm(sel) });
                    return true;
                }
                // The same 128-bit shuffle in both columns.
                var idx = [2]u64{ 0, 0 };
                for (mask[0..l], mask[l..], 0..) |m, up, i| {
                    if (m / l % 2 != 0 or up != m + l) break :native;
                    idx[i / 8] |= @as(u64, if (m < l) m else m - l) << @intCast(8 * (i % 8));
                }
                if (!mir_emit.columnsShuffle(idx, vi.eb, a.toIndex() == b.toIndex())) break :native;
                const tx = try mf.newVReg(.vec256);
                _ = try mf.appendInst(blk, targetInst(.yshuffle), &.{ ecDef(dst, .vec256), use(a, .vec256), use(b, .vec256), ecDef(tx, .vec256), imm(idx[0]), imm(idx[1]), imm(vi.eb) });
                return true;
            },
            .vstore_masked => {
                if (!all_values or !features.avx2) return error.MirUnsupported;
                const w = ctx.wide_masks.get(ops[2].value) orelse return error.MirUnsupported;
                var m = ctx.val_to_vreg[ops[2].value.toIndex().?];
                if (w.inverted) {
                    const ones = try mf.newVReg(.vec256);
                    const n = try mf.newVReg(.vec256);
                    _ = try mf.appendInst(blk, targetInst(.ybin), &.{ def(ones, .vec256), use(m, .vec256), use(m, .vec256), imm(@backingInt(YBinKind.pcmpeqd)) });
                    _ = try mf.appendInst(blk, targetInst(.ybin), &.{ def(n, .vec256), use(m, .vec256), use(ones, .vec256), imm(@backingInt(YBinKind.pandn)) });
                    m = n;
                }
                const vi = vecInfoHalf(pool, ctx.valTy(ops[1].value)).?;
                var mi = targetInst(.ymaskmov);
                mi.has_side_effects = true;
                _ = try mf.appendInst(blk, mi, &.{ use(m, .vec256), use(yv(ctx, ops[1]), .vec256), use(try ctx.operand(blk, ops[0], 64), .gpr64), imm(@intFromBool(vi.eb == 8)) });
                return true;
            },
            .vselect => {
                if (!res_y or !all_values) return error.MirUnsupported;
                try selectWideSelect(ctx, blk, ops, dst);
                return true;
            },
            .fma => {
                if (!res_y or !all_values or !features.fma) break :native;
                const vi = vecInfoHalf(pool, ctx.valTy(results[0])).?;
                _ = try mf.appendInst(blk, targetInst(.yfma), &.{ def(dst, .vec256), use(yv(ctx, ops[0]), .vec256), use(yv(ctx, ops[1]), .vec256), use(yv(ctx, ops[2]), .vec256), imm(@intFromBool(vi.eb == 8)) });
                return true;
            },
            else => {},
        }
    }

    // Split fallback.
    var saved: [4]struct { v: usize, y: mir.VReg } = undefined;
    var n: usize = 0;
    for (ops) |o| {
        if (o != .value or !isYmmValue(ctx, o.value)) continue;
        const vi = o.value.toIndex().?;
        if (ctx.val_hi[vi].isValid()) continue; // repeated operand, already split
        if (n == saved.len) return error.MirUnsupported;
        const lo = try mf.newVReg(.vec128);
        const hi = try mf.newVReg(.vec128);
        _ = try mf.appendInst(blk, targetInst(.ysplit), &.{ def(lo, .vec128), def(hi, .vec128), use(ctx.val_to_vreg[vi], .vec256) });
        saved[n] = .{ .v = vi, .y = ctx.val_to_vreg[vi] };
        n += 1;
        ctx.val_to_vreg[vi] = lo;
        ctx.val_hi[vi] = hi;
    }
    var res_lo: mir.VReg = .invalid;
    var res_hi: mir.VReg = .invalid;
    if (res_y) {
        res_lo = try mf.newVReg(.vec128);
        res_hi = try mf.newVReg(.vec128);
        const r = results[0].toIndex().?;
        ctx.val_to_vreg[r] = res_lo;
        ctx.val_hi[r] = res_hi;
    }
    ctx.ymm = false;
    const ok = selectWide(ctx, blk, features, hop, inst_ty, ops, results, extra);
    ctx.ymm = true;
    for (saved[0..n]) |sv| {
        ctx.val_to_vreg[sv.v] = sv.y;
        ctx.val_hi[sv.v] = .invalid;
    }
    if (res_y) {
        const r = results[0].toIndex().?;
        ctx.val_to_vreg[r] = dst;
        ctx.val_hi[r] = .invalid;
    }
    if (!(try ok)) return error.MirUnsupported;
    if (res_y) _ = try mf.appendInst(blk, targetInst(.yjoin), &.{ def(dst, .vec256), use(res_lo, .vec128), use(res_hi, .vec128) });
    return true;
}

fn countX86ExtKind(mf: *const mir.MFunction, kind: ExtKind) usize {
    var count: usize = 0;
    const ext_op = @backingInt(X86Op.ext);
    const kind_raw: u64 = @backingInt(kind);
    for (mf.insts.items) |inst| {
        if (inst.op != .target_op or inst.target_opcode != ext_op) continue;
        const ops = inst.operands.slice(mir.MOperand, mf.operand_pool.items);
        if (ops.len >= 3 and ops[2].kind == .imm_u64 and ops[2].kind.imm_u64 == kind_raw) count += 1;
    }
    return count;
}

fn expectX86ExtFreshDef(mf: *const mir.MFunction, kind: ExtKind) !void {
    const ext_op = @backingInt(X86Op.ext);
    const kind_raw: u64 = @backingInt(kind);
    var found: usize = 0;
    for (mf.insts.items) |inst| {
        if (inst.op != .target_op or inst.target_opcode != ext_op) continue;
        const ops = inst.operands.slice(mir.MOperand, mf.operand_pool.items);
        if (ops.len < 3 or ops[2].kind != .imm_u64 or ops[2].kind.imm_u64 != kind_raw) continue;
        try std.testing.expect(ops[0].kind == .reg and ops[0].kind.reg == .vreg);
        try std.testing.expect(ops[1].kind == .reg and ops[1].kind.reg == .vreg);
        try std.testing.expect(!mir.VReg.eql(ops[0].kind.reg.vreg, ops[1].kind.reg.vreg));
        found += 1;
    }
    try std.testing.expect(found > 0);
}

test "x86_64 narrow ABI signext/zeroext emitted only on SysV C calls" {
    const context = @import("../../core/context.zig");
    const diag = @import("../../core/diag.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @x86_abi_ext_test
        \\extern func @ext_s(%a: i8 [signext], %b: i16 [signext]) -> i32 [cc(c)]
        \\extern func @ext_u(%a: i8 [zeroext], %b: i16 [zeroext]) -> i32 [cc(c)]
        \\func @ext_n(%a: i8, %b: i16) -> i32 [cc(c)] {
        \\entry:
        \\    %z = zext.i32 %a
        \\    ret %z
        \\}
        \\func @call_s(%a: i8 [signext], %b: i16 [signext]) -> i32 [cc(c), export] {
        \\entry:
        \\    %r = call @ext_s(%a, %b)
        \\    ret %r
        \\}
        \\func @call_u(%a: i8 [zeroext], %b: i16 [zeroext]) -> i32 [cc(c), export] {
        \\entry:
        \\    %r = call @ext_u(%a, %b)
        \\    ret %r
        \\}
        \\func @call_n(%a: i8, %b: i16) -> i32 [cc(c)] {
        \\entry:
        \\    %r = call @ext_n(%a, %b)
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

    const lin_t = target_mod.Target.x86_64_linux;
    const win_t = target_mod.Target.x86_64_windows;
    const feats = features_mod.X86_64Features.baseline();

    // 3=call_s, 4=call_u, 5=call_n
    {
        var mf_lin = try selectFunction(std.testing.allocator, lin_t, feats, &mod, &mod.functions.items[3], false);
        defer mf_lin.deinit();
        try std.testing.expectEqual(@as(usize, 1), countX86ExtKind(&mf_lin, .sx8_32));
        try std.testing.expectEqual(@as(usize, 1), countX86ExtKind(&mf_lin, .sx16_32));
        try expectX86ExtFreshDef(&mf_lin, .sx8_32);
        try expectX86ExtFreshDef(&mf_lin, .sx16_32);
        // Entry params are re-zero-extended even when marked [signext].
        try std.testing.expectEqual(@as(usize, 1), countX86ExtKind(&mf_lin, .zx8));
        try std.testing.expectEqual(@as(usize, 1), countX86ExtKind(&mf_lin, .zx16));
        var mf_win = try selectFunction(std.testing.allocator, win_t, feats, &mod, &mod.functions.items[3], false);
        defer mf_win.deinit();
        try std.testing.expectEqual(@as(usize, 0), countX86ExtKind(&mf_win, .sx8_32));
        try std.testing.expectEqual(@as(usize, 0), countX86ExtKind(&mf_win, .sx16_32));
        try std.testing.expectEqual(@as(usize, 1), countX86ExtKind(&mf_win, .zx8));
        try std.testing.expectEqual(@as(usize, 1), countX86ExtKind(&mf_win, .zx16));
    }
    {
        var mf_lin = try selectFunction(std.testing.allocator, lin_t, feats, &mod, &mod.functions.items[4], false);
        defer mf_lin.deinit();
        // entry zx8/zx16 + call arg zx8/zx16
        try std.testing.expectEqual(@as(usize, 2), countX86ExtKind(&mf_lin, .zx8));
        try std.testing.expectEqual(@as(usize, 2), countX86ExtKind(&mf_lin, .zx16));
        var mf_win = try selectFunction(std.testing.allocator, win_t, feats, &mod, &mod.functions.items[4], false);
        defer mf_win.deinit();
        try std.testing.expectEqual(@as(usize, 1), countX86ExtKind(&mf_win, .zx8));
        try std.testing.expectEqual(@as(usize, 1), countX86ExtKind(&mf_win, .zx16));
    }
    {
        var mf_lin = try selectFunction(std.testing.allocator, lin_t, feats, &mod, &mod.functions.items[5], false);
        defer mf_lin.deinit();
        try std.testing.expectEqual(@as(usize, 0), countX86ExtKind(&mf_lin, .sx8_32));
        try std.testing.expectEqual(@as(usize, 0), countX86ExtKind(&mf_lin, .sx16_32));
        try std.testing.expectEqual(@as(usize, 1), countX86ExtKind(&mf_lin, .zx8));
        try std.testing.expectEqual(@as(usize, 1), countX86ExtKind(&mf_lin, .zx16));
    }
}

test "P6.R2 NaN tests: two values share one test, an odd one gets its own, Os/Oz keep the inline form" {
    const context = @import("../../core/context.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");
    const diag = @import("../../core/diag.zig");
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%a: f32, %b: f32, %o: ptr) -> void {
        \\entry:
        \\    %x = fadd %a, %b
        \\    %y = fsub %a, %b
        \\    %z = fmul %x, %y
        \\    store %o, %x [align(4)]
        \\    store %o, %y [align(4)]
        \\    store %o, %z [align(4)]
        \\    %w = fdiv %a, %b
        \\    store %o, %w [align(4)]
        \\    ret
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 8);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    const feats = features_mod.TargetFeatures.baselineFor(target_mod.Target.x86_64_linux).x86_64;
    for ([_]bool{ false, true }) |size| {
        var mf = try selectFunction(alloc, target_mod.Target.x86_64_linux, feats, &mod, &mod.functions.items[0], size);
        defer mf.deinit();
        var shared: u32 = 0;
        var single: u32 = 0;
        var values: u32 = 0;
        var inline_form: u32 = 0;
        for (mf.blocks.items) |blk| for (blk.insts.items) |iid| {
            const inst = mf.insts.items[iid.toIndex().?];
            if (inst.op != .target_op) continue;
            const ops = mf.instOperands(iid);
            switch (@as(X86Op, @fromBackingInt(@intCast(inst.target_opcode)))) {
                .canon_cold => {
                    if (ops[ops.len - 2].kind.imm_u64 == 2) shared += 1 else single += 1;
                    values += @intCast(ops[ops.len - 3].kind.imm_u64);
                },
                .fcanon => inline_form += 1,
                else => {},
            }
        };
        // P6.R16d: %z is a NaN whenever %x or %y is, so its test covers them; %w alone.
        try std.testing.expectEqual(@as([4]u32, if (size) .{ 0, 0, 0, 4 } else .{ 0, 2, 4, 0 }), .{ shared, single, values, inline_form });
    }
}

test "P6.R11 selection: indexed frame slots, index offsets, needless extensions, empty halves of i128" {
    const context = @import("../../core/context.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");
    const diag = @import("../../core/diag.zig");
    const alloc = std.testing.allocator;
    // One i32 load from the slot at [slot + k*4 + 8], its extension, and (a:b) + (x*y) - x.
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%a: i64, %b: i64, %x: i64, %y: i64, %k: isize) -> i64 {
        \\entry:
        \\    %m = stackalloc.i32 8 [align(16)]
        \\    %seven = const.i32 7
        \\    store %m, %seven [align(4)]
        \\    %k2 = add %k, 2
        \\    %p = ptrindex.i32 %m, %k2
        \\    %v = load.i32 %p [align(4)]
        \\    %w = zext.i64 %v
        \\    %za = zext.i128 %a
        \\    %h = shl %za, 64
        \\    %zb = zext.i128 %b
        \\    %j = or %h, %zb
        \\    %zx = zext.i128 %x
        \\    %zy = zext.i128 %y
        \\    %pr = mul %zx, %zy
        \\    %s = add %j, %pr
        \\    %d = sub %s, %zx
        \\    %c = icmp.ult %d, %pr
        \\    %e = select %c, %w, %x
        \\    ret %e
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 8);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    const feats = features_mod.TargetFeatures.baselineFor(target_mod.Target.x86_64_linux).x86_64;
    var mf = try selectFunction(alloc, target_mod.Target.x86_64_linux, feats, &mod, &mod.functions.items[0], false);
    defer mf.deinit();
    var n: std.EnumArray(enum { load, clear, wide, carry, cmp128, alu }, u32) = .initFill(0);
    for (mf.blocks.items) |blk| for (blk.insts.items) |iid| {
        const inst = mf.insts.items[iid.toIndex().?];
        if (inst.op != .target_op) continue;
        const ops = mf.instOperands(iid);
        switch (@as(X86Op, @fromBackingInt(@intCast(inst.target_opcode)))) {
            .load => {
                n.getPtr(.load).* += 1;
                try std.testing.expect(ops[1].kind == .frame_slot);
                try std.testing.expectEqual(@as(u64, 8), ops[3].kind.imm_u64);
                try std.testing.expectEqual(@as(u64, 2), ops[5].kind.imm_u64);
            },
            .ext => if (ops[2].kind.imm_u64 == @backingInt(ExtKind.clear32)) {
                n.getPtr(.clear).* += 1;
            },
            .mul_wide => n.getPtr(.wide).* += 1,
            .carry => n.getPtr(.carry).* += 1,
            .cmp128 => n.getPtr(.cmp128).* += 1,
            .alu => n.getPtr(.alu).* += 1, // the two low halves
            else => {},
        }
    };
    try std.testing.expectEqual([6]u32{ 1, 1, 1, 2, 1, 2 }, n.values);
}

test "P6.R16d selection: independent results share a NaN test, a compare comes after it" {
    const context = @import("../../core/context.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");
    const diag = @import("../../core/diag.zig");
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%a: f64, %b: f64, %o: ptr) -> bool {
        \\entry:
        \\    %x = fadd %a, %b
        \\    %y = fmin %x, %b
        \\    %z = fsub %a, %b
        \\    %c = fcmp.olt %z, %a
        \\    store %o, %x [align(8)]
        \\    store %o, %z [align(8)]
        \\    ret %c
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 8);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    const feats = features_mod.TargetFeatures.baselineFor(target_mod.Target.x86_64_linux).x86_64;
    var mf = try selectFunction(alloc, target_mod.Target.x86_64_linux, feats, &mod, &mod.functions.items[0], false);
    defer mf.deinit();
    var tested: u64 = 0;
    var compared = false;
    for (mf.blocks.items) |blk| for (blk.insts.items) |iid| {
        const inst = mf.insts.items[iid.toIndex().?];
        if (inst.op != .target_op) continue;
        const ops = mf.instOperands(iid);
        switch (@as(X86Op, @fromBackingInt(@intCast(inst.target_opcode)))) {
            .canon_cold => {
                try std.testing.expect(!compared);
                tested += ops[ops.len - 2].kind.imm_u64;
                // In place: the result is the register of the operand.
                try std.testing.expectEqual(mir.OperandRole.tied_def_use, ops[0].role);
            },
            .fcmp_set => compared = true,
            else => {},
        }
    };
    try std.testing.expect(compared);
    try std.testing.expectEqual(@as(u64, 2), tested);
}

test "P6.Z2 selection: with AVX2 the signs of 256 bits change in one register" {
    const context = @import("../../core/context.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");
    const diag = @import("../../core/diag.zig");
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%p: ptr) -> void {
        \\entry:
        \\    %x = load.vec<4, f64> %p [align(8)]
        \\    %n = fneg %x
        \\    %a = fabs %x
        \\    %s = fmul %n, %a
        \\    store %p, %s [align(8)]
        \\    ret
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 8);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    const target = target_mod.Target.x86_64_linux;
    var feats = features_mod.TargetFeatures.baselineFor(target).x86_64;
    feats.avx = true;
    feats.avx2 = true;
    var mf = try selectFunction(alloc, target, feats, &mod, &mod.functions.items[0], false);
    defer mf.deinit();
    var shifts: u32 = 0;
    var masks: u32 = 0;
    for (mf.blocks.items) |blk| for (blk.insts.items) |iid| {
        const inst = mf.insts.items[iid.toIndex().?];
        if (inst.op != .target_op) continue;
        switch (@as(X86Op, @fromBackingInt(@intCast(inst.target_opcode)))) {
            .yshift_imm => {
                shifts += 1;
                // Both masks are the sign bits: 1 in every 16 bits, shifted left by 63.
                const ops = mf.instOperands(iid);
                try std.testing.expectEqual(@as(u64, @backingInt(encoder.X64Buffer.PackedShift.sllq)), ops[2].kind.imm_u64);
                try std.testing.expectEqual(@as(u64, 63), ops[3].kind.imm_u64);
            },
            .vmask => masks += 1,
            else => {},
        }
    };
    try std.testing.expectEqual([2]u32{ 2, 0 }, [2]u32{ shifts, masks });
}

test "P6.W3 selection: steps behind an indexed address join it, sign masks are constants of their own" {
    const context = @import("../../core/context.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");
    const diag = @import("../../core/diag.zig");
    const alloc = std.testing.allocator;
    const Case = struct { step: i32 = 1, tail: []const u8 = "", speed: bool = true, indexed: u32, leas: u32 };
    for ([_]Case{
        .{ .indexed = 2, .leas = 0 },
        .{ .step = -3, .indexed = 2, .leas = 0 },
        .{ .step = 1 << 20, .indexed = 0, .leas = 1 }, // too far
        .{ .tail = "    store %h, %p [align(8)]\n", .indexed = 0, .leas = 1 }, // the address is a value too
        .{ .speed = false, .indexed = 0, .leas = 1 },
    }, 0..) |c, k| {
        errdefer std.debug.print("case {d}\n", .{k});
        const text = try std.fmt.allocPrint(alloc, "hir 0.1\nmodule @t\nfunc @f(%h: ptr, %x: isize) -> f64 {{\nentry:\n    %p = ptrindex.f64 %h, %x\n    %a = load.f64 %p [align(8)]\n    %q = ptrindex.f64 %p, {d}\n    %b = load.f64 %q [align(8)]\n{s}    %u = fabs %a\n    %v = fneg %b\n    %s = fadd %u, %v\n    ret %s\n}}\n", .{ c.step, c.tail });
        defer alloc.free(text);
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 8);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, text, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        const feats = features_mod.TargetFeatures.baselineFor(target_mod.Target.x86_64_linux).x86_64;
        var mf = try selectFunctionWith(alloc, target_mod.Target.x86_64_linux, feats, &mod, &mod.functions.items[0], .{ .speed = c.speed });
        defer mf.deinit();
        var indexed: u32 = 0;
        var leas: u32 = 0;
        var masks: u32 = 0;
        for (mf.blocks.items) |blk| for (blk.insts.items) |iid| {
            const inst = mf.insts.items[iid.toIndex().?];
            if (inst.op != .target_op) continue;
            const ops = mf.instOperands(iid);
            switch (@as(X86Op, @fromBackingInt(@intCast(inst.target_opcode)))) {
                .load => if (ops.len == 6) {
                    const want: i64 = if (indexed == 0) 0 else c.step * 8;
                    try std.testing.expectEqual(want, @as(i64, @bitCast(ops[3].kind.imm_u64)));
                    indexed += 1;
                },
                .lea_mem => leas += 1,
                .fconst => masks += 1,
                else => {},
            }
        };
        try std.testing.expectEqual([3]u32{ c.indexed, c.leas, if (c.speed) 2 else 0 }, [3]u32{ indexed, leas, masks });
    }
}
