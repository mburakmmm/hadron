//! Loop vectorizer (M05/V05).
//!
//! Scope (ARCHITECTURE §6 "Vectorization", HIR §§5.2, 6, 8): simple counted, reducible innermost
//! loops of the canonical shape produced by frontends and by the O1 pipeline:
//!
//! ```
//! P:       ...                         jump H(init_iv, init_acc...)
//! H(%i, %acc...):  %c = icmp.ult|slt %i, %n    branch %c, B, X(...)
//! B:       <affine loads/stores, lane-wise ops, reductions>   %i1 = add %i, 1   jump H(%i1, %acc1...)
//! ```
//!
//! The scalar loop is kept unchanged as the epilogue (tail) and as the fallback path of runtime
//! alias guards. The vector loop `vh/vb` only executes iterations `i` with `i < n` and
//! `n - i >= VF`, so it never touches memory the scalar loop would not touch (no overread).
//!
//! Legality is decided before any mutation:
//! - every body instruction must be a non-volatile affine (`ptrindex.T base, i + c`) load/store,
//!   a non-trapping lane-wise op (§8 lifts §5 exactly) or an integer reduction;
//! - loop-carried memory dependences are checked exactly on a shared base (distance test against
//!   the vector factor) or proven absent by provenance alias analysis; otherwise a runtime range
//!   guard (defined integer arithmetic on `ptrtoint` addresses) selects the scalar loop;
//! - integer `add/mul/and/or/xor` reductions and min/max reductions are regrouped (M05P/P4.2):
//!   integer min/max is the scalar `%c = icmp.<lt|le|gt|ge>.<s|u> %a, %b` + `select %c, ...` idiom,
//!   FP min/max is HIR `fmin`/`fmax`, whose result (canonical NaN if any operand is NaN, -0 below
//!   +0) does not depend on the grouping;
//! - P6.R5: `acc + ext(x)` and `acc + ext(x) * ext(y)` over 8/16/32-bit elements keep the vector
//!   factor of the narrow type (`Wide`): sums modulo 2^W do not depend on the grouping, and every
//!   intermediate lane holds its value exactly;
//! - P6.R5: a body with `fpext.f64` of f32 or `fptrunc.f32` of f64 values (`Plan.mixed`) runs four
//!   iterations per vector: 32-bit values are one 128-bit vector, 64-bit values one 256-bit vector or
//!   two 128-bit ones. Reductions, lane masks and the induction variable as data are not combined
//!   with it;
//! - P6.R11: integer bodies with values of different widths are classified and emitted by
//!   `loop_vec_int.zig`;
//! - P6.R15: loads and stores of 2 to 4 interleaved channels (`vec_groups.zig`);
//! - other floating-point reductions (`fadd`, `fmul`, ...) are never reassociated (HIR §8 strict
//!   left fold) and are rejected; `fminnum`/`fmaxnum` have no vector lowering and are rejected;
//! - P6.V3: conversions between integers and floats of one width. `fptosi` may trap: a trip tests all its
//!   lanes before it stores anything, and leaves to the scalar loop when one of them could
//!   (`emitConversionCheck`), which then traps in the right iteration, or goes on;
//! - other trapping operations, calls, atomics, volatile accesses and IV-as-data uses are rejected.
const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const cost_mod = @import("../target/cost.zig");
const cfg_mod = @import("cfg.zig");
const addr_fold = @import("../target/addr_fold.zig");
const use_def_mod = @import("use_def.zig");
const alias_mod = @import("alias.zig");
const loops_mod = @import("loops.zig");
const budget_mod = @import("budget.zig");
const va = @import("vec_analysis.zig");
const int_mod = @import("loop_vec_int.zig");
const groups = @import("vec_groups.zig");
const if_convert_mod = @import("if_convert.zig");
const effects_mod = @import("effects.zig");
const fp_canon = @import("../target/fp_canon.zig");

const Operand = module_mod.Operand;
pub const pass_id = "O2-LOOPVEC";
const unroll_mod = @import("loop_unroll.zig");

pub const Options = struct {
    allow_runtime_alias_guards: bool = true,
    max_guard_pairs: u32 = 8,
    max_body_insts: u32 = 256,
    /// Vector iterations per vector-loop trip (O3: the CPU model's, at most 4). Each interleaved
    /// copy keeps its own reduction accumulators, combined lane-wise at loop exit; only
    /// grouping-independent reductions are vectorized, so the regrouping cannot change any result.
    interleave: u32 = 1,
    /// M05P/P4.3: more than 2 interleaved copies only for bodies of at most this many vector
    /// operations (loads, stores, lane ops); larger bodies already expose enough independent work
    /// in one copy. 0 = no limit.
    wide_interleave_max_ops: u32 = 0,
    /// M05P/P4.3: more than 2 interleaved copies only while (distinct access base pointers) *
    /// copies stays within this many address registers. 0 = no limit.
    wide_interleave_addr_regs: u32 = 0,
    /// When set, receives the header of every vectorized loop (now its scalar epilogue), keyed by
    /// `loop_unroll.skipKey`, so later loop passes leave those short loops alone.
    vectorized_headers: ?*unroll_mod.SkipSet = null,
    /// P6.V2: out-set of the loops replaced by a single vector trip, which is no loop.
    one_trip_headers: ?*unroll_mod.SkipSet = null,
    /// M05P/P4.4: if-convert multi-block bodies of canonical counted loops (`if_convert.zig`)
    /// before analysis.
    if_convert: bool = true,
    /// P6.R15: the iterations behind the last vector trip run as one more trip that ends with the
    /// last iteration and repeats some of the previous one (`Plan.repeatable`).
    overlap_tail: bool = true,
    /// P6.S4: at the size levels a loop that only fills memory is left alone: the vector loop is
    /// several times as long as the loop and most fills are short (open sets, i5-12450H: 8 of 8
    /// such programs no faster, the loops that read gain 1.4 to 6 times).
    reading_loops_only: bool = false,
    /// P6.Z2: loops that count down by one (`countUp`).
    count_down: bool = true,
    /// P6.V3: `sitofp`, `uitofp` and `fptosi` between elements of one width.
    conversions: bool = false,
    /// P6.Z1: smallest gain of a vector loop at the size levels; null takes every gain.
    min_gain: ?MinGain = null,
};

/// Smallest ratio of scalar to vector cost, in percent. It grows with the length of the vector loop,
/// so that a long one has to bring more than a short one.
pub const MinGain = struct { base: u32, per_op: u32, guarded: u32 };

pub const Error = module_mod.ModuleError || error{OutOfMemory};

/// Reasons are stable remark strings (optimizer `explain` codes).
pub const Reject = enum {
    no_simd,
    shape,
    no_preheader,
    multi_block_body,
    header_not_simple,
    unsupported_compare,
    bound_not_invariant,
    no_induction,
    unsupported_carried_value,
    strict_fp_reduction,
    iv_used_as_data,
    unsupported_inst,
    variable_shift_amount,
    trapping_or_effectful_inst,
    volatile_access,
    non_affine_address,
    mixed_element_width,
    no_native_vector_op,
    trip_count_too_small,
    dependence_distance,
    mixed_size_same_base,
    alias_unproven,
    too_many_guards,
    unprofitable,
    too_large,

    pub fn text(self: Reject) []const u8 {
        return switch (self) {
            .no_simd => "missed: target has no native SIMD lowering",
            .shape => "missed: loop is not a canonical counted single-latch loop",
            .no_preheader => "missed: loop has no dedicated preheader",
            .multi_block_body => "missed: loop body has more than one block",
            .header_not_simple => "missed: loop header has extra instructions",
            .unsupported_compare => "missed: exit compare is not icmp.ult/slt on the induction variable",
            .bound_not_invariant => "missed: trip bound is not loop invariant",
            .no_induction => "missed: no unit-stride induction variable",
            .unsupported_carried_value => "missed: unsupported loop-carried value",
            .strict_fp_reduction => "missed: strict FP reduction cannot be reassociated without HIR permission",
            .iv_used_as_data => "missed: induction variable used as data",
            .unsupported_inst => "missed: unsupported instruction in loop body",
            .variable_shift_amount => "missed: shift amount is not a constant below the element width",
            .trapping_or_effectful_inst => "missed: trapping/effectful instruction order cannot be preserved",
            .volatile_access => "missed: volatile access",
            .non_affine_address => "missed: non-affine or non-contiguous address",
            .mixed_element_width => "missed: mixed element widths",
            .no_native_vector_op => "missed: operation has no native vector lowering",
            .trip_count_too_small => "missed: constant trip count below vector factor",
            .dependence_distance => "missed: loop-carried dependence distance below vector factor",
            .mixed_size_same_base => "missed: mixed access sizes on one base",
            .alias_unproven => "missed: alias unproven and runtime guards disabled",
            .too_many_guards => "missed: too many runtime alias guards",
            .unprofitable => "missed: vector cost not below scalar cost",
            .too_large => "missed: loop body exceeds size budget",
        };
    }
};

const Induction = struct {
    param_idx: usize,
    param: ids.ValueId,
    ty: ids.TypeId,
    inc_inst: ids.InstId,
    cmp_inst: ids.InstId,
    signed: bool,
    bound: Operand,
};

/// Reduction operators whose result is independent of the grouping (exact regrouping).
pub const RedOp = enum {
    add,
    mul,
    bit_and,
    bit_or,
    bit_xor,
    min_s,
    min_u,
    max_s,
    max_u,
    fmin,
    fmax,
    /// `fadd`, `fsub` or `fmul` in the order of the program: one scalar accumulator takes the lanes one
    /// after the other, only the operations that make them run as vectors.
    chain,

    fn fromLane(op: va.LaneOp) ?RedOp {
        return switch (op) {
            .add => .add,
            .mul => .mul,
            .bit_and => .bit_and,
            .bit_or => .bit_or,
            .bit_xor => .bit_xor,
            else => null,
        };
    }

    fn isMinMax(self: RedOp) bool {
        return switch (self) {
            .min_s, .min_u, .max_s, .max_u, .fmin, .fmax => true,
            else => false,
        };
    }

    pub fn isIntMinMax(self: RedOp) bool {
        return switch (self) {
            .min_s, .min_u, .max_s, .max_u => true,
            else => false,
        };
    }

    /// Lane-wise opcode (two-operand forms only; integer min/max is compare + select).
    fn opcode(self: RedOp) opcodes.Opcode {
        return switch (self) {
            .add => .add,
            .mul => .mul,
            .bit_and => .bit_and,
            .bit_or => .bit_or,
            .bit_xor => .bit_xor,
            .fmin => .fmin,
            .fmax => .fmax,
            .min_s, .min_u, .max_s, .max_u, .chain => unreachable,
        };
    }

    /// Compare of `select %c, %a, %b` that yields min/max(%a, %b).
    fn compare(self: RedOp) opcodes.Opcode {
        return switch (self) {
            .min_s => .icmp_slt,
            .min_u => .icmp_ult,
            .max_s => .icmp_sgt,
            .max_u => .icmp_ugt,
            else => unreachable,
        };
    }

    /// Horizontal fold opcode, or `null` for a lane-by-lane `extractlane` chain.
    fn reduceOpcode(self: RedOp) ?opcodes.Opcode {
        return switch (self) {
            .add => .reduce_add,
            .min_s => .reduce_min_s,
            .min_u => .reduce_min_u,
            .max_s => .reduce_max_s,
            .max_u => .reduce_max_u,
            .fmin => .reduce_fmin,
            .fmax => .reduce_fmax,
            else => null,
        };
    }

    pub fn costClass(self: RedOp) cost_mod.VecOpClass {
        return switch (self) {
            .add, .bit_and, .bit_or, .bit_xor => .int_alu,
            .mul => .int_mul,
            .min_s, .min_u, .max_s, .max_u => .int_minmax,
            .fmin, .fmax => .fp_minmax,
            .chain => .fp_alu,
        };
    }

    /// Identity element for `bits`-wide lanes: `op(identity, x) == x` for every lane value `x`
    /// (for `fmin`/`fmax` every value but NaN, which the combine propagates either way).
    pub fn identity(self: RedOp, bits: u16) module_mod.Literal {
        const smax: i128 = (@as(i128, 1) << @intCast(bits - 1)) - 1;
        return switch (self) {
            .add, .bit_or, .bit_xor, .max_u => .{ .int = 0 },
            .mul => .{ .int = 1 },
            .bit_and, .min_u => .{ .int = -1 },
            .min_s => .{ .int = smax },
            .max_s => .{ .int = -smax - 1 },
            .fmin => .{ .float_f64 = std.math.inf(f64) },
            .fmax => .{ .float_f64 = -std.math.inf(f64) },
            .chain => unreachable,
        };
    }

    /// `x op x == x`: every lane may start from the scalar start value, which then needs no merge
    /// behind the loop. Not `fmin`/`fmax`: a NaN there takes part only if a vector trip ran.
    fn startsFromValue(self: RedOp) bool {
        return switch (self) {
            .bit_and, .bit_or, .min_s, .min_u, .max_s, .max_u => true,
            else => false,
        };
    }

    fn fromCompare(cmp: opcodes.Opcode, picks_first: bool) ?RedOp {
        // `select (a <op> b), a, b`: lt/le give min, gt/ge give max; swapped arms invert.
        const LessKind = struct { less: bool, signed: bool };
        const k: LessKind = switch (cmp) {
            .icmp_slt, .icmp_sle => .{ .less = true, .signed = true },
            .icmp_sgt, .icmp_sge => .{ .less = false, .signed = true },
            .icmp_ult, .icmp_ule => .{ .less = true, .signed = false },
            .icmp_ugt, .icmp_uge => .{ .less = false, .signed = false },
            else => return null,
        };
        const is_min = k.less == picks_first;
        return if (is_min) (if (k.signed) .min_s else .min_u) else (if (k.signed) .max_s else .max_u);
    }
};

pub const Reduction = struct {
    param_idx: usize,
    param: ids.ValueId,
    op: RedOp,
    /// The reduction instruction (the `select` of an integer min/max).
    inst: ids.InstId,
    /// Integer min/max: the `icmp` feeding `inst` (emitted together with it).
    cmp: ?ids.InstId = null,
    /// The non-accumulator operand.
    other: Operand,
    elem: va.ElemInfo,
    /// M05P/P4.4 conditional reduction `acc' = select %m, op(acc, x), acc` (or the arms swapped):
    /// the `select`, its lane-mask condition and whether `op(acc, x)` is the true arm. Vectorized
    /// as `acc op vselect(m, x, identity)` (identity on the other side when swapped).
    cond_sel: ?ids.InstId = null,
    cond_mask: ids.ValueId = .invalid,
    cond_true: bool = true,
    wide: ?Wide = null,
    /// `Plan.int`: accumulator with lanes narrower than the type (min/max of values that fit them).
    acc: ?struct { bits: u16, signed: bool, ty: ids.TypeId, op: RedOp } = null,
};

/// P6.R5 widening `add` reduction: `other` is the extension of a narrow element, or of the full
/// product of two. The accumulator vector has fewer lanes than the vector factor; the elements are
/// summed pairwise, each step doubling the lane width (`target/pair_fold.zig` has the forms).
const Wide = struct {
    n: u2,
    /// Narrow values, or integer literals that fit the narrow type in the given signedness.
    src: [2]Operand,
    signed: [2]bool,
    elem: ids.TypeId,
    bits: u16,

    fn productSigned(self: Wide) bool {
        return self.signed[0] or (self.n == 2 and self.signed[1]);
    }
};

/// `op(a, b)` for reduction `op`; vectors when `vlanes` is set (lane masks for integer min/max).
pub fn emitCombine(bld: *va.Builder, op: RedOp, a: Operand, b: Operand, ty: ids.TypeId, vlanes: ?u32) Error!ids.ValueId {
    if (!op.isIntMinMax()) return bld.binop(op.opcode(), a, b, ty);
    const mask_ty = if (vlanes) |n| try bld.mod.types.internVec(n, types.TypePool.bool_id) else types.TypePool.bool_id;
    const c = try bld.binop(op.compare(), a, b, mask_ty);
    return bld.value(if (vlanes != null) .vselect else .select, types.TypePool.void_id, &.{ .{ .value = c }, a, b }, ty, .none);
}

const IndexOff = struct {
    offset: i64 = 0,
    base_off: ?ids.ValueId = null,
    reverse: bool = false,
    stride: u8 = 1,
    /// P6.Z2: the index is taken modulo this power of two (0 = it is not), see `periodOf`.
    period: u32 = 0,
};

const IvConv = struct {
    op: opcodes.Opcode,
    dst_ty: ids.TypeId,
};

fn intBitWidth(pool: *const types.TypePool, target: target_mod.Target, ty: ids.TypeId) ?u16 {
    const td = pool.get(ty) orelse return null;
    return switch (td) {
        .i8 => 8,
        .i16 => 16,
        .i32 => 32,
        .i64 => 64,
        .isize => @intCast(target.pointer_bits),
        else => null,
    };
}

/// Legality of treating a unit-stride induction variable as lane data (optionally converted via
/// `trunc`/`sext`/`zext`). The vector loop guard guarantees `[vi, vi + vf*ic)` does not wrap in the
/// comparison signedness, so `sext` is exact for signed loops, `zext` for unsigned loops, `trunc`
/// always, and same-width conversions (`isize` <-> `i64` on 64-bit) always.
fn ivConvLegal(
    pool: *const types.TypePool,
    target: target_mod.Target,
    iv_ty: ids.TypeId,
    iv_signed: bool,
    op: ?opcodes.Opcode,
    dst_ty: ids.TypeId,
) bool {
    const dst_ei = va.elemInfo(pool, target, dst_ty) orelse return false;
    if (dst_ei.is_float) return false;
    const conv_op = op orelse return ids.TypeId.eql(iv_ty, dst_ty);
    const iv_bits = intBitWidth(pool, target, iv_ty) orelse return false;
    return switch (conv_op) {
        .trunc => true,
        .sext => dst_ei.bits == iv_bits or iv_signed,
        .zext => dst_ei.bits == iv_bits or !iv_signed,
        else => false,
    };
}

fn noteDirectIvUse(
    pool: *const types.TypePool,
    target: target_mod.Target,
    plan: *Plan,
    elem_bits: *u16,
    classes: *std.ArrayList(OpCost),
    allocator: std.mem.Allocator,
) Error!?Reject {
    if (!ivConvLegal(pool, target, plan.iv.ty, plan.iv.signed, null, plan.iv.ty)) return .iv_used_as_data;
    const ei = va.elemInfo(pool, target, plan.iv.ty) orelse return .iv_used_as_data;
    if (elem_bits.* != 0 and elem_bits.* != ei.bits) return .mixed_element_width;
    elem_bits.* = ei.bits;
    if (plan.iv_direct_ty == null) {
        plan.iv_direct_ty = plan.iv.ty;
        try classes.append(allocator, .{ .class = .int_alu, .is_float = false });
    }
    return null;
}

/// `fixed`: a load of the same address in every iteration, which costs the scalar loop next to nothing.
const OpCost = struct { class: cost_mod.VecOpClass, is_float: bool, bits: u16 = 0, fixed: bool = false };

pub const Access = struct {
    inst: ids.InstId,
    is_store: bool,
    base: ids.ValueId,
    offset: i64,
    base_off: ?ids.ValueId = null,
    reverse: bool = false,
    /// Elements between two iterations; above 1 for channels (`vec_groups.zig`). 0 is a load of the
    /// same address in every iteration: a scalar load per vector trip, broadcast to the lanes.
    stride: u8 = 1,
    /// See `IndexOff.period`.
    period: u32 = 0,
    elem_ty: ids.TypeId,
    size: u64,
    pos: u32,
    mem: module_mod.MemAttrs,
    addr_res_ty: ids.TypeId,

    /// The loop touches the same bytes through both accesses.
    fn sameRange(a: Access, b: Access) bool {
        return a.sameRow(b) and a.offset == b.offset;
    }

    /// They differ by a constant number of elements.
    pub fn sameRow(a: Access, b: Access) bool {
        const same_off = if (a.base_off) |x| (if (b.base_off) |y| ids.ValueId.eql(x, y) else false) else b.base_off == null;
        return ids.ValueId.eql(a.base, b.base) and same_off and a.size == b.size and a.stride == b.stride and a.period == b.period and a.reverse == b.reverse;
    }
};

/// Accesses `a` and `b`, with the smallest and largest offset of all accesses of the same rows.
const GuardPair = struct {
    a: u32,
    b: u32,
    off_a: [2]i64,
    off_b: [2]i64,
    /// Both walk over one array in the same direction: they may overlap, unless `b` touches an element
    /// fewer than `vf` iterations before `a` does.
    near: bool = false,

    /// Adds an access at `off` when it differs from the noted range in its offset only.
    fn widen(r: *[2]i64, off: i64) void {
        r.* = .{ @min(r[0], off), @max(r[1], off) };
    }
};
const AddrInfo = struct { base: ids.ValueId, offset: i64, base_off: ?ids.ValueId = null, reverse: bool = false, stride: u8 = 1, period: u32 = 0, elem_ty: ids.TypeId };

pub const Plan = struct {
    /// Scalar over vector cost of the same work, in percent.
    gain: u64 = 0,
    header: ids.BlockId,
    body: ids.BlockId,
    pre: ids.BlockId,
    pre_term: ids.InstId,
    iv: Induction,
    reductions: std.ArrayList(Reduction) = .empty,
    accesses: std.ArrayList(Access) = .empty,
    guards: std.ArrayList(GuardPair) = .empty,
    /// Index offsets of `add/sub %iv, C` or `add %inv, %iv` index instructions.
    index_off: std.AutoHashMapUnmanaged(u32, IndexOff) = .empty,
    /// `ptrindex` address instructions -> access address info.
    /// Extensions and products that are part of a widening reduction.
    wide_insts: std.AutoHashMapUnmanaged(u32, void) = .empty,
    addr_info: std.AutoHashMapUnmanaged(u32, AddrInfo) = .empty,
    /// Set when `plan.iv.param` is used directly as fixed-width lane data.
    iv_direct_ty: ?ids.TypeId = null,
    /// `sext`/`zext`/`trunc` instructions converting `plan.iv.param` into lane data.
    iv_convs: std.AutoHashMapUnmanaged(u32, IvConv) = .empty,
    pre_args: []const Operand,
    /// Narrowest element of the body (its only one unless `mixed`).
    elem_bits: u16 = 0,
    vf: u32 = 0,
    /// 32-bit and 64-bit values in one body, connected by FP conversions.
    mixed: bool = false,
    /// `mixed`: vectors holding the lanes of one 64-bit value (1 or 2).
    parts64: u32 = 1,
    /// Integer values of different widths, or strided loads (`loop_vec_int.zig`).
    int: ?int_mod.IntPlan = null,
    /// Iterations after the last vector trip that the scalar loop must still run (`vec_groups.zig`).
    reserve: u32 = 0,
    /// Interleave count chosen for this loop (1 = no interleaving).
    ic: u32 = 1,
    /// Dependences allow every store of an interleaved trip to run after all its copies.
    sink_stores: bool = true,
    /// Every access runs from high to low addresses: lane 0 holds the last iteration of a vector, and
    /// no vector is reversed.
    down: bool = false,
    /// Conversions that could trap: stores run last in a trip, behind the test of their lanes.
    checks: u32 = 0,
    /// Running an iteration twice changes nothing: no reduction, and no load reads what a store wrote.
    repeatable: bool = false,

    fn deinit(self: *Plan, allocator: std.mem.Allocator) void {
        self.reductions.deinit(allocator);
        self.accesses.deinit(allocator);
        self.guards.deinit(allocator);
        self.index_off.deinit(allocator);
        self.addr_info.deinit(allocator);
        self.iv_convs.deinit(allocator);
        self.wide_insts.deinit(allocator);
        if (self.int) |*ip| ip.deinit(allocator);
    }

    /// Records an element width of the body; false when it does not go with the previous ones.
    fn noteBits(self: *const Plan, elem_bits: *u16, bits: u16) bool {
        if (self.mixed) {
            if (bits != 32 and bits != 64) return false;
            elem_bits.* = if (elem_bits.* == 0) bits else @min(elem_bits.*, bits);
            return true;
        }
        if (elem_bits.* != 0 and elem_bits.* != bits) return false;
        elem_bits.* = bits;
        return true;
    }

    /// Requires the byte ranges of accesses `a` and `b` to be disjoint at run time.
    fn addGuard(self: *Plan, ctx: *const Ctx, a: usize, b: usize) Error!?Reject {
        if (!ctx.opts.allow_runtime_alias_guards) return .alias_unproven;
        const x = self.accesses.items[a];
        const y = self.accesses.items[b];
        for (self.guards.items) |g| {
            if (g.near) continue;
            const p = self.accesses.items[g.a];
            const q = self.accesses.items[g.b];
            if ((p.sameRange(x) and q.sameRange(y)) or (p.sameRange(y) and q.sameRange(x))) return null;
        }
        for (self.guards.items) |*g| {
            if (g.near) continue;
            const p = self.accesses.items[g.a];
            const q = self.accesses.items[g.b];
            if (p.sameRow(x) and q.sameRow(y)) {
                GuardPair.widen(&g.off_a, x.offset);
                GuardPair.widen(&g.off_b, y.offset);
                return null;
            }
            if (p.sameRow(y) and q.sameRow(x)) {
                GuardPair.widen(&g.off_a, y.offset);
                GuardPair.widen(&g.off_b, x.offset);
                return null;
            }
        }
        if (self.guards.items.len >= ctx.opts.max_guard_pairs) return .too_many_guards;
        try self.guards.append(ctx.allocator, .{ .a = @intCast(a), .b = @intCast(b), .off_a = @splat(x.offset), .off_b = @splat(y.offset) });
        return null;
    }

    /// Requires that `b` (behind `a` in the body) keeps its distance, see `GuardPair.near`.
    fn addNear(self: *Plan, ctx: *const Ctx, a: usize, b: usize) Error!?Reject {
        if (!ctx.opts.allow_runtime_alias_guards) return .alias_unproven;
        const x = self.accesses.items[a];
        const y = self.accesses.items[b];
        for (self.guards.items) |g| {
            if (!g.near) continue;
            const p = self.accesses.items[g.a];
            const q = self.accesses.items[g.b];
            if (p.sameRow(x) and q.sameRow(y) and p.offset -% q.offset == x.offset -% y.offset) return null;
        }
        if (self.guards.items.len >= ctx.opts.max_guard_pairs) return .too_many_guards;
        try self.guards.append(ctx.allocator, .{ .a = @intCast(a), .b = @intCast(b), .off_a = @splat(x.offset), .off_b = @splat(y.offset), .near = true });
        return null;
    }

    /// Lanes of the accumulator vector of `r`.
    fn accLanes(self: *const Plan, r: Reduction) u32 {
        if (self.int) |i| return i.vec_bits / @as(u32, if (r.acc) |a| a.bits else r.elem.bits);
        return if (r.wide) |w| self.vf * w.bits / r.elem.bits else self.vf;
    }

    fn accVec(self: *const Plan, pool: *types.TypePool, r: Reduction) Error!ids.TypeId {
        if (r.op == .chain) return r.elem.ty;
        return pool.internVec(self.accLanes(r), if (r.acc) |a| a.ty else r.elem.ty);
    }
};

/// `ptrindex`, or `ptradd` (an index of bytes, accepted for one-byte elements only).
fn isAddrOp(op: ?opcodes.Opcode) bool {
    return op == .ptrindex or op == .ptradd;
}

fn edgeArgsTo(func: *const module_mod.Function, term: ids.InstId, target: ids.BlockId) ?[]const Operand {
    const extra = func.instExtra(term) orelse return null;
    switch (extra) {
        .jump => |e| if (ids.BlockId.eql(e.target, target)) return e.args.slice(Operand, func.edge_arg_pool.items),
        else => {},
    }
    return null;
}

fn terminator(func: *const module_mod.Function, bid: ids.BlockId) ?ids.InstId {
    const blk = &func.blocks.items[bid.toIndex().?];
    if (!blk.alive or blk.insts.items.len == 0) return null;
    return blk.insts.items[blk.insts.items.len - 1];
}

fn inBlock(func: *const module_mod.Function, v: ids.ValueId, bid: ids.BlockId) bool {
    const vd = func.values.items[v.toIndex().?];
    return switch (vd.def) {
        .func_param => false,
        .block_param => |bp| ids.BlockId.eql(bp.block, bid),
        .inst_result => |ir| ids.BlockId.eql(func.insts.items[ir.inst.toIndex().?].block, bid),
    };
}

pub fn definedInLoop(func: *const module_mod.Function, v: ids.ValueId, h: ids.BlockId, b: ids.BlockId) bool {
    return inBlock(func, v, h) or inBlock(func, v, b);
}

fn isUnitConst(func: *const module_mod.Function, op: Operand) bool {
    return (va.constIntOperand(func, op) orelse return false) == 1;
}

pub const Ctx = struct {
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func: *module_mod.Function,
    func_id: ids.FuncId,
    target: target_mod.Target,
    cm: cost_mod.VectorCostModel,
    /// Vector width tried by `analyze` (one of `cm.widths()`).
    vec_bits: u16 = 0,
    opts: Options,
    ud: *const use_def_mod.UseDefAnalysis,
    aa: *const alias_mod.AliasAnalysis,
    /// Splats of integer constants in the vector preheader of the loop being emitted.
    splats: std.AutoHashMapUnmanaged(SplatKey, ids.ValueId) = .empty,
};

const SplatKey = struct { ty: u32, val: i64 };

/// A read of a header parameter after the loop: on the exit edge, or directly in a block the header
/// dominates. The scalar loop stays the last one to run, so its parameters keep the final values.
fn leavesLoop(func: *const module_mod.Function, site: use_def_mod.UseSite, h_term: ids.InstId) bool {
    if (ids.InstId.eql(site.inst, h_term)) return site.kind == .branch_else_arg;
    const h = func.insts.items[h_term.toIndex().?].block;
    const body = func.instExtra(h_term).?.branch.then_edge.target;
    const at = func.insts.items[site.inst.toIndex().?].block;
    return !ids.BlockId.eql(at, h) and !ids.BlockId.eql(at, body);
}

/// Recognizes the integer min/max reduction idiom on header parameter `p` (index `k`) whose latch
/// value is `sel = select %c, x, y` (`def`, operands `dops`) with `%c = icmp.<pred> a, b`,
/// `{x, y} == {a, b}` and exactly one of `a`, `b` being `p`. `p` may only feed the compare, the
/// select and the exit edge; the compare only the select; the select only the latch.
fn minMaxReduction(ctx: *Ctx, p: ids.ValueId, k: usize, def: ids.InstId, dops: []const Operand, sel: ids.ValueId, h_term: ids.InstId) Error!?Reduction {
    const func = ctx.func;
    if (dops.len != 3 or dops[0] != .value or dops[1] != .value or dops[2] != .value) return null;
    const cmp = va.defInst(func, dops[0].value) orelse return null;
    if (!ids.BlockId.eql(func.insts.items[cmp.toIndex().?].block, func.insts.items[def.toIndex().?].block)) return null;
    const cmp_op = va.opcodeOf(func, cmp) orelse return null;
    var cs: [4]Operand = undefined;
    const cops = va.instOps(func, cmp, &cs) orelse return null;
    if (cops.len != 2 or cops[0] != .value or cops[1] != .value) return null;
    const a = cops[0].value;
    const b = cops[1].value;
    const x = dops[1].value;
    const y = dops[2].value;
    const picks_first = if (ids.ValueId.eql(x, a) and ids.ValueId.eql(y, b))
        true
    else if (ids.ValueId.eql(x, b) and ids.ValueId.eql(y, a))
        false
    else
        return null;
    if (ids.ValueId.eql(a, p) == ids.ValueId.eql(b, p)) return null;
    const op = RedOp.fromCompare(cmp_op, picks_first) orelse return null;
    const ei = va.elemInfo(&ctx.mod.types, ctx.target, va.valueType(func, p)) orelse return null;
    if (ei.is_float) return null;
    if (ctx.ud.useCount(dops[0].value) != 1 or ctx.ud.useCount(sel) != 1) return null;
    for (ctx.ud.usesOf(p)) |site| {
        if (ids.InstId.eql(site.inst, def) or ids.InstId.eql(site.inst, cmp)) continue;
        if (leavesLoop(func, site, h_term)) continue;
        return null;
    }
    return .{
        .param_idx = k,
        .param = p,
        .op = op,
        .inst = def,
        .cmp = cmp,
        .other = .{ .value = if (ids.ValueId.eql(a, p)) b else a },
        .elem = ei,
    };
}

/// M05P/P4.4: `sel = select %m, r, p` with `r = op(p, x)` (or `select %m, p, r`), `op` an integer
/// reduction with an identity (add, mul, and, or, xor). Equivalent to `p op (m ? x : identity)`
/// (resp. `!m`) on every lane, so the lanes regroup exactly like the plain reduction.
fn condReduction(ctx: *Ctx, p: ids.ValueId, k: usize, sel_inst: ids.InstId, dops: []const Operand, sel: ids.ValueId, h_term: ids.InstId, b: ids.BlockId) Error!?Reduction {
    const func = ctx.func;
    if (dops.len != 3 or dops[0] != .value or dops[1] != .value or dops[2] != .value) return null;
    const m = dops[0].value;
    const t_is_p = ids.ValueId.eql(dops[1].value, p);
    const f_is_p = ids.ValueId.eql(dops[2].value, p);
    if (t_is_p == f_is_p) return null;
    const r_val = if (t_is_p) dops[2].value else dops[1].value;
    const rd = va.defInst(func, r_val) orelse return null;
    if (!inBlock(func, r_val, b)) return null;
    const rop = va.opcodeOf(func, rd) orelse return null;
    const lane_op = va.LaneOp.fromOpcode(rop) orelse return null;
    const red_op = RedOp.fromLane(lane_op) orelse return null;
    _ = va.reductionIdentity(lane_op) orelse return null;
    var rs: [4]Operand = undefined;
    const rops = va.instOps(func, rd, &rs) orelse return null;
    if (rops.len != 2) return null;
    const lhs_is_p = rops[0] == .value and ids.ValueId.eql(rops[0].value, p);
    const rhs_is_p = rops[1] == .value and ids.ValueId.eql(rops[1].value, p);
    if (lhs_is_p == rhs_is_p) return null;
    const ei = va.elemInfo(&ctx.mod.types, ctx.target, va.valueType(func, p)) orelse return null;
    if (ei.is_float) return null;
    // The mask is a compare of this iteration's data, computed before the reduction op.
    const md = va.defInst(func, m) orelse return null;
    var leaves: u32 = 0;
    if (!maskTree(func, m, b, max_mask_depth, &leaves)) return null;
    if (instPosIn(func, b, md) > instPosIn(func, b, rd)) return null;
    if (ctx.ud.useCount(r_val) != 1 or ctx.ud.useCount(sel) != 1) return null;
    for (ctx.ud.usesOf(p)) |site| {
        if (ids.InstId.eql(site.inst, rd) or ids.InstId.eql(site.inst, sel_inst)) continue;
        if (leavesLoop(func, site, h_term)) continue;
        return null;
    }
    return .{
        .param_idx = k,
        .param = p,
        .op = red_op,
        .inst = rd,
        .other = if (lhs_is_p) rops[1] else rops[0],
        .elem = ei,
        .cond_sel = sel_inst,
        .cond_mask = m,
        .cond_true = !t_is_p,
    };
}

fn instPosIn(func: *const module_mod.Function, b: ids.BlockId, iid: ids.InstId) usize {
    for (func.blocks.items[b.toIndex().?].insts.items, 0..) |cur, k| {
        if (ids.InstId.eql(cur, iid)) return k;
    }
    return std.math.maxInt(usize);
}

/// `fpext.f64` of an f32 or `fptrunc.f32` of an f64 value.
fn isFpResize(func: *const module_mod.Function, iid: ids.InstId) bool {
    const op = va.opcodeOf(func, iid) orelse return false;
    if (op != .fpext and op != .fptrunc) return false;
    var os: [4]Operand = undefined;
    const ops = va.instOps(func, iid, &os) orelse return false;
    if (ops.len != 1 or ops[0] != .value) return false;
    const T = types.TypePool;
    const from = va.valueType(func, ops[0].value);
    const to = func.insts.items[iid.toIndex().?].ty;
    return if (op == .fpext) ids.TypeId.eql(from, T.f32_id) and ids.TypeId.eql(to, T.f64_id) else ids.TypeId.eql(from, T.f64_id) and ids.TypeId.eql(to, T.f32_id);
}

fn isUnary(op: opcodes.Opcode) bool {
    return op == .neg or op == .bit_not or op == .fneg or op == .fabs or op == .fsqrt;
}

/// Whether the target converts whole vectors for `iid`, a conversion between numbers of one width.
/// `fptosi` becomes the clamping form, so its lanes must be tested (`Plan.checks`).
fn vectorConversion(ctx: *const Ctx, iid: ids.InstId, op: opcodes.Opcode, from: ids.ValueId) bool {
    if (!ctx.opts.conversions) return false;
    const src = va.elemInfo(&ctx.mod.types, ctx.target, va.valueType(ctx.func, from)) orelse return false;
    const dst = va.elemInfo(&ctx.mod.types, ctx.target, ctx.func.insts.items[iid.toIndex().?].ty) orelse return false;
    if (src.bits != dst.bits or src.bits < 32) return false;
    return switch (op) {
        // P6.U1: before AVX-512 x86-64 has none for 64 bits. A number that came from a float is that
        // float without its fraction, and turns back into it.
        .sitofp => ctx.target.arch == .aarch64 or src.bits == 32 or fractionless(ctx, from),
        .fptosi => ctx.target.arch == .aarch64 or src.bits == 32 or ctx.vec_bits == 256,
        else => ctx.target.arch == .aarch64,
    };
}

/// Whether `v` is an `fptosi` that `vectorConversion` accepts, in the block that uses it.
fn fractionless(ctx: *const Ctx, v: ids.ValueId) bool {
    const d = va.defInst(ctx.func, v) orelse return false;
    if (va.opcodeOf(ctx.func, d) != .fptosi) return false;
    var os: [4]Operand = undefined;
    const ops = va.instOps(ctx.func, d, &os) orelse return false;
    return ops[0] == .value and vectorConversion(ctx, d, .fptosi, ops[0].value);
}

/// The largest magnitude a trip of vectors converts (`Plan.checks`). Below 2^51 the sum of a whole
/// number and 2^52 + 2^51 holds the integer in its low bits.
fn conversionLimit(ctx: *const Ctx, bits: u16) f64 {
    if (bits == 32) return 0x1p31;
    return if (ctx.target.arch == .x86_64) 0x1p51 else 0x1p63;
}

fn isConversion(op: opcodes.Opcode) bool {
    return switch (op) {
        .sitofp, .uitofp, .fptosi, .fptosi_saturating, .fptoui_saturating => true,
        else => false,
    };
}

/// P6.R5: `and`, `or` and `not` of conditions. No vector form of its own: `emitMaskSelect` turns a select
/// by such a condition into selects by its compares.
pub const MaskOp = enum { both, either, not };
pub const max_mask_depth = 4;

pub fn maskOp(func: *const module_mod.Function, iid: ids.InstId) ?MaskOp {
    const op = va.opcodeOf(func, iid) orelse return null;
    if (op != .bit_and and op != .bit_or and op != .bit_xor and op != .bit_not) return null;
    const res = func.instResults(iid) orelse return null;
    if (res.len != 1 or !ids.TypeId.eql(va.valueType(func, res[0]), types.TypePool.bool_id)) return null;
    var os: [4]Operand = undefined;
    const ops = va.instOps(func, iid, &os) orelse return null;
    if (ops[0] != .value) return null;
    switch (op) {
        .bit_and, .bit_or => return if (ops[1] != .value) null else if (op == .bit_and) .both else .either,
        .bit_not => return .not,
        else => {
            if (ops[1] == .literal) return if (ops[1].literal == .boolean and ops[1].literal.boolean) .not else null;
            const d = va.defInst(func, ops[1].value) orelse return null;
            var cs: [4]Operand = undefined;
            const c = va.instOps(func, d, &cs) orelse return null;
            return if (va.opcodeOf(func, d) == .const_op and c.len == 1 and c[0] == .literal and c[0].literal == .boolean and c[0].literal.boolean) .not else null;
        },
    }
}

/// Whether condition `m` is built in block `b` from compares, at most `depth` operations deep;
/// `n` counts the selects that `emitMaskSelect` needs.
pub fn maskTree(func: *const module_mod.Function, m: ids.ValueId, b: ids.BlockId, depth: u32, n: *u32) bool {
    const d = va.defInst(func, m) orelse return false;
    if (!inBlock(func, m, b)) return false;
    if (isCompare(va.opcodeOf(func, d) orelse return false)) {
        n.* += 1;
        return true;
    }
    const k = maskOp(func, d) orelse return false;
    if (depth == 0) return false;
    var os: [4]Operand = undefined;
    const ops = va.instOps(func, d, &os) orelse return false;
    return maskTree(func, ops[0].value, b, depth - 1, n) and (k == .not or maskTree(func, ops[1].value, b, depth - 1, n));
}

/// Whether every use of condition `v` is the condition of a select in `b` or an operand of a `maskOp` there.
pub fn feedsSelects(func: *const module_mod.Function, ud: *const use_def_mod.UseDefAnalysis, v: ids.ValueId, b: ids.BlockId) bool {
    for (ud.usesOf(v)) |site| {
        if (!ids.BlockId.eql(func.insts.items[site.inst.toIndex().?].block, b)) return false;
        if ((va.opcodeOf(func, site.inst) == .select or va.opcodeOf(func, site.inst) == .booltoint) and site.slot == 0) continue;
        if (maskOp(func, site.inst) == null) return false;
    }
    return true;
}

/// `select(m, x, y)` lane by lane, where `lookup` gives the vector mask of a compare.
pub fn emitMaskSelect(vb: *va.Builder, m: ids.ValueId, x: Operand, y: Operand, vt: ids.TypeId, ctx: anytype, lookup: fn (@TypeOf(ctx), ids.ValueId) ?ids.ValueId) Error!ids.ValueId {
    if (lookup(ctx, m)) |mask| return vb.value(.vselect, types.TypePool.void_id, &.{ .{ .value = mask }, x, y }, vt, .none);
    const d = va.defInst(vb.func, m).?;
    var os: [4]Operand = undefined;
    const ops = va.instOps(vb.func, d, &os).?;
    const l = ops[0].value;
    switch (maskOp(vb.func, d).?) {
        .not => return emitMaskSelect(vb, l, y, x, vt, ctx, lookup),
        .both => {
            const r = ops[1].value;
            const inner = try emitMaskSelect(vb, r, x, y, vt, ctx, lookup);
            return emitMaskSelect(vb, l, .{ .value = inner }, y, vt, ctx, lookup);
        },
        .either => {
            const r = ops[1].value;
            const inner = try emitMaskSelect(vb, r, x, y, vt, ctx, lookup);
            return emitMaskSelect(vb, l, x, .{ .value = inner }, vt, ctx, lookup);
        },
    }
}

fn laneMask(vmap: *const std.AutoHashMapUnmanaged(u32, ids.ValueId), m: ids.ValueId) ?ids.ValueId {
    return vmap.get(@intCast(m.toIndex().?));
}

fn isCompare(op: opcodes.Opcode) bool {
    return switch (op) {
        .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => true,
        .fcmp_oeq, .fcmp_one, .fcmp_olt, .fcmp_ole, .fcmp_ogt, .fcmp_oge, .fcmp_ord, .fcmp_ueq, .fcmp_une, .fcmp_ult, .fcmp_ule, .fcmp_ugt, .fcmp_uge, .fcmp_uno => true,
        else => false,
    };
}

/// Header of the canonical counted shape `analyze` accepts: `icmp.ult|slt` + `branch` only.
fn canonicalHeader(func: *const module_mod.Function, h: ids.BlockId) bool {
    var live: [2]ids.InstId = undefined;
    var n: usize = 0;
    for (func.blocks.items[h.toIndex().?].insts.items) |iid| {
        if (!func.insts.items[iid.toIndex().?].alive) continue;
        if (n == 2) return false;
        live[n] = iid;
        n += 1;
    }
    if (n != 2) return false;
    const op = va.opcodeOf(func, live[0]) orelse return false;
    return (op == .icmp_ult or op == .icmp_slt) and va.opcodeOf(func, live[1]) == .branch;
}

const Down = struct { slot: usize, iv: ids.ValueId, bound: Operand, equal: bool, cmp: ids.InstId, term: ids.InstId, body_is_then: bool };

/// The test of a header `iv > n` or `iv >= n` (or its opposite with the edges swapped).
fn downHeader(func: *const module_mod.Function, lp: loops_mod.NaturalLoop) ?Down {
    var live: [2]ids.InstId = undefined;
    var n: usize = 0;
    for (func.blocks.items[lp.header.toIndex().?].insts.items) |iid| {
        if (!func.insts.items[iid.toIndex().?].alive) continue;
        if (n == 2) return null;
        live[n] = iid;
        n += 1;
    }
    if (n != 2 or va.opcodeOf(func, live[1]) != .branch) return null;
    const op = va.opcodeOf(func, live[0]) orelse return null;
    const stays = switch (op) {
        .icmp_sgt, .icmp_sge => true,
        .icmp_slt, .icmp_sle => false,
        else => return null,
    };
    var ts: [4]Operand = undefined;
    const test_op = (va.instOps(func, live[1], &ts) orelse return null)[0];
    if (test_op != .value or !ids.ValueId.eql(test_op.value, func.instResults(live[0]).?[0])) return null;
    var os: [4]Operand = undefined;
    const ops = va.instOps(func, live[0], &os) orelse return null;
    if (ops[0] != .value) return null;
    const slot = for (func.blocks.items[lp.header.toIndex().?].params.items, 0..) |p, k| {
        if (ids.ValueId.eql(p, ops[0].value)) break k;
    } else return null;
    const br = func.instExtra(live[1]).?.branch;
    const body = if (stays) br.then_edge else br.else_edge;
    if (body.args.len != 0 or !inLoop(lp, body.target)) return null;
    return .{ .slot = slot, .iv = ops[0].value, .bound = ops[1], .equal = op == .icmp_sge or op == .icmp_slt, .cmp = live[0], .term = live[1], .body_is_then = stays };
}

fn inLoop(lp: loops_mod.NaturalLoop, b: ids.BlockId) bool {
    return for (lp.body_blocks) |x| {
        if (ids.BlockId.eql(x, b)) break true;
    } else false;
}

/// Whether `lp` counts an index down by one and `countUp` can turn it around: nothing behind the loop
/// reads the counter, and the loop loads or stores and calls nothing.
fn downward(func: *const module_mod.Function, ud: *const use_def_mod.UseDefAnalysis, lp: loops_mod.NaturalLoop) bool {
    const pre = lp.preheader orelse return false;
    if (lp.latches.len != 1 or lp.body_blocks.len > 12 or ids.BlockId.eql(lp.latches[0], lp.header)) return false;
    const d = downHeader(func, lp) orelse return false;
    if (!ids.TypeId.eql(va.valueType(func, d.iv), types.TypePool.isize_id)) return false;
    if (d.bound == .value) for (lp.body_blocks) |b| if (inBlock(func, d.bound.value, b)) return false;
    // `iv >= min` never ends.
    if (va.constIntOperand(func, d.bound) == std.math.minInt(i64)) return false;
    _ = edgeArgsTo(func, terminator(func, pre) orelse return false, lp.header) orelse return false;
    const latch = edgeArgsTo(func, terminator(func, lp.latches[0]) orelse return false, lp.header) orelse return false;
    if (latch[d.slot] != .value) return false;
    const dec = va.defInst(func, latch[d.slot].value) orelse return false;
    var os: [4]Operand = undefined;
    const ops = va.instOps(func, dec, &os) orelse return false;
    if (ops.len != 2 or ops[0] != .value or !ids.ValueId.eql(ops[0].value, d.iv)) return false;
    const step = va.constIntOperand(func, ops[1]) orelse return false;
    const op = va.opcodeOf(func, dec);
    if (!(op == .sub and step == 1) and !(op == .add and step == -1)) return false;
    var indexed = false;
    for (ud.usesOf(d.iv)) |u| {
        if (ids.InstId.eql(u.inst, d.cmp)) continue;
        if (ids.InstId.eql(u.inst, d.term) or !inLoop(lp, func.insts.items[u.inst.toIndex().?].block)) return false;
        indexed = indexed or isAddrOp(va.opcodeOf(func, u.inst));
    }
    if (!indexed) return false;
    var touches = false;
    for (lp.body_blocks) |b| for (func.blocks.items[b.toIndex().?].insts.items) |iid| {
        if (!func.insts.items[iid.toIndex().?].alive) continue;
        switch (va.opcodeOf(func, iid) orelse return false) {
            .load, .store => touches = true,
            .call, .call_indirect => return false,
            else => {},
        }
    };
    return touches;
}

/// `for (iv = s; iv >= n; iv--)` becomes `for (k = 0; k < t; k++)` over `iv = s - k`, with
/// `t = s >= n ? s - n + 1 : 0` as an unsigned number. Rows at `iv ± inv` start from their own `s`.
fn countUp(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, lp: loops_mod.NaturalLoop) Error!void {
    const T = types.TypePool;
    const isz = T.isize_id;
    const d = downHeader(func, lp).?;
    const pre = lp.preheader.?;
    func.workFor(d.term);
    defer func.work_loc = 0;
    const pre_term = terminator(func, pre).?;
    const latch_term = terminator(func, lp.latches[0]).?;
    const zero: Operand = .{ .literal = .{ .int = 0 } };
    const one: Operand = .{ .literal = .{ .int = 1 } };
    // `appendRichInst` reads its operands before it grows the pools they may point into.
    const start = edgeArgsTo(func, pre_term, lp.header).?[d.slot];
    var pb: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = pre, .cursor = func.blocks.items[pre.toIndex().?].insts.items.len - 1 };
    const s = try asIndex(&pb, start);
    const n = try asIndex(&pb, d.bound);
    const some = try pb.binop(if (d.equal) .icmp_sge else .icmp_sgt, .{ .value = s }, .{ .value = n }, T.bool_id);
    var dist = try pb.binop(.sub, .{ .value = s }, .{ .value = n }, isz);
    if (d.equal) dist = try pb.binop(.add, .{ .value = dist }, one, isz);
    const trips = try pb.value(.select, isz, &.{ .{ .value = some }, .{ .value = dist }, .{ .value = try pb.constant(isz, .{ .int = 0 }) } }, isz, .none);

    const br = func.instExtra(d.term).?.branch;
    const body = if (d.body_is_then) br.then_edge.target else br.else_edge.target;
    const exit = if (d.body_is_then) br.else_edge else br.then_edge;
    var bb: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = body, .cursor = 0 };
    // The body must read a value of its own: every use of the counter moves to it.
    const old = try bb.binop(.sub, if (va.constIntOperand(func, start)) |c| .{ .literal = .{ .int = c } } else .{ .value = s }, zero, isz);
    _ = use_def_mod.replaceAllUses(func, d.iv, old);
    const k = d.iv;
    const def = va.defInst(func, old).?;
    setOperand(func, def, 1, k);
    // Rows at a distance known at run time only.
    for (lp.body_blocks) |b| {
        for (func.blocks.items[b.toIndex().?].insts.items) |iid| {
            if (!func.insts.items[iid.toIndex().?].alive) continue;
            const op = va.opcodeOf(func, iid) orelse continue;
            if (op != .add and op != .sub) continue;
            var os: [4]Operand = undefined;
            const ops = va.instOps(func, iid, &os).?;
            if (ops[0] != .value or ops[1] != .value) continue;
            const slot: usize = if (ids.ValueId.eql(ops[0].value, old)) 0 else if (op == .add and ids.ValueId.eql(ops[1].value, old)) 1 else continue;
            const inv = ops[1 - slot].value;
            if (va.constIntOperand(func, .{ .value = inv }) != null) continue;
            const inside = for (lp.body_blocks) |x| {
                if (inBlock(func, inv, x)) break true;
            } else false;
            if (inside) continue;
            const row = try pb.binop(op, .{ .value = s }, .{ .value = inv }, isz);
            func.insts.items[iid.toIndex().?].opcode = opcodes.info(.sub).id;
            setOperand(func, iid, 0, row);
            setOperand(func, iid, 1, k);
        }
    }
    // k: 0, k + 1, k < t.
    func.edge_arg_pool.items[func.instExtra(pre_term).?.jump.args.start + d.slot] = zero;
    var lb: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = lp.latches[0], .cursor = func.blocks.items[lp.latches[0].toIndex().?].insts.items.len - 1 };
    const dec = edgeArgsTo(func, latch_term, lp.header).?[d.slot].value;
    const next = try lb.binop(.add, .{ .value = k }, one, isz);
    func.edge_arg_pool.items[func.instExtra(latch_term).?.jump.args.start + d.slot] = .{ .value = next };
    // An index may read `iv - 1` as well.
    if (!isRead(func, dec)) va.eraseInst(func, va.defInst(func, dec).?);
    func.insts.items[d.cmp.toIndex().?].alive = false;
    func.insts.items[d.term.toIndex().?].alive = false;
    var hb: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = lp.header };
    const go = try hb.binop(.icmp_ult, .{ .value = k }, .{ .value = trips }, T.bool_id);
    _ = try hb.emit(.branch, T.void_id, &.{.{ .value = go }}, null, .{ .branch = .{ .then_edge = .{ .target = body, .args = .{ .start = 0, .len = 0 } }, .else_edge = exit } });
}

fn setOperand(func: *module_mod.Function, iid: ids.InstId, k: usize, v: ids.ValueId) void {
    const inst = &func.insts.items[iid.toIndex().?];
    if (inst.uses_rich_operands) {
        func.rich_operand_pool.items[inst.operands.start + k] = .{ .value = v };
    } else func.operand_pool.items[inst.operands.start + k] = v;
}

fn isRead(func: *const module_mod.Function, v: ids.ValueId) bool {
    for (func.insts.items, 0..) |inst, i| {
        if (!inst.alive) continue;
        var os: [4]Operand = undefined;
        for (va.instOps(func, @fromBackingInt(@intCast(i)), &os) orelse return true) |o| if (o == .value and ids.ValueId.eql(o.value, v)) return true;
    }
    for (func.edge_arg_pool.items) |o| if (o == .value and ids.ValueId.eql(o.value, v)) return true;
    return false;
}

fn asIndex(b: *va.Builder, o: Operand) Error!ids.ValueId {
    return switch (o) {
        .value => |v| v,
        .literal => |l| try b.constant(types.TypePool.isize_id, l),
    };
}

fn analyze(ctx: *Ctx, lp: loops_mod.NaturalLoop, plan: *Plan) Error!?Reject {
    const func = ctx.func;
    const mod = ctx.mod;
    if (ctx.cm.max_vector_bits == 0 or ctx.vec_bits == 0) return .no_simd;
    const pre = lp.preheader orelse return .no_preheader;
    if (lp.latches.len != 1) return .shape;
    if (lp.body_blocks.len != 2) return .multi_block_body;
    const h = lp.header;
    const b = lp.latches[0];
    if (ids.BlockId.eql(b, h)) return .shape;

    const pre_term = terminator(func, pre) orelse return .shape;
    const pre_args = edgeArgsTo(func, pre_term, h) orelse return .shape;
    const b_term = terminator(func, b) orelse return .shape;
    const latch_args = edgeArgsTo(func, b_term, h) orelse return .shape;
    const h_blk = &func.blocks.items[h.toIndex().?];
    if (pre_args.len != h_blk.params.items.len or latch_args.len != h_blk.params.items.len) return .shape;
    if (func.blocks.items[b.toIndex().?].params.items.len != 0) return .shape;

    // Header: exactly `%c = icmp.ult|slt %iv, %n` + `branch %c, B, X(...)`.
    // DCE leaves dead instructions in block lists; they carry no semantics and are skipped.
    var h_live: [2]ids.InstId = undefined;
    var n_live: usize = 0;
    for (h_blk.insts.items) |hid| {
        if (!func.insts.items[hid.toIndex().?].alive) continue;
        if (n_live == 2) return .header_not_simple;
        h_live[n_live] = hid;
        n_live += 1;
    }
    if (n_live != 2) return .header_not_simple;
    const cmp_iid = h_live[0];
    const h_term = h_live[1];
    const h_extra = func.instExtra(h_term) orelse return .shape;
    if (h_extra != .branch) return .shape;
    const br = h_extra.branch;
    if (!ids.BlockId.eql(br.then_edge.target, b) or br.then_edge.args.len != 0) return .shape;
    if (ids.BlockId.eql(br.else_edge.target, b) or ids.BlockId.eql(br.else_edge.target, h)) return .shape;
    var scratch: [4]Operand = undefined;
    const br_ops = va.instOps(func, h_term, &scratch) orelse return .shape;
    const cmp_res = (func.instResults(cmp_iid) orelse return .shape)[0];
    if (br_ops.len != 1 or br_ops[0] != .value or !ids.ValueId.eql(br_ops[0].value, cmp_res)) return .header_not_simple;
    if (ctx.ud.useCount(cmp_res) != 1) return .header_not_simple;
    const cmp_op = va.opcodeOf(func, cmp_iid) orelse return .unsupported_compare;
    if (cmp_op != .icmp_ult and cmp_op != .icmp_slt) return .unsupported_compare;
    var cs: [4]Operand = undefined;
    const cmp_ops = (va.instOps(func, cmp_iid, &cs) orelse return .unsupported_compare);
    if (cmp_ops.len != 2 or cmp_ops[0] != .value) return .unsupported_compare;
    const iv_param = cmp_ops[0].value;
    if (cmp_ops[1] == .value and definedInLoop(func, cmp_ops[1].value, h, b)) return .bound_not_invariant;

    plan.header = h;
    plan.body = b;
    // Classify header parameters.
    var iv_found = false;
    for (h_blk.params.items, 0..) |p, k| {
        const la = latch_args[k];
        if (la != .value) return .unsupported_carried_value;
        const def = va.defInst(func, la.value) orelse return .unsupported_carried_value;
        if (!inBlock(func, la.value, b)) return .unsupported_carried_value;
        const op = va.opcodeOf(func, def) orelse return .unsupported_carried_value;
        var ds: [4]Operand = undefined;
        const dops = va.instOps(func, def, &ds) orelse return .unsupported_carried_value;
        if (op == .select and !ids.ValueId.eql(p, iv_param)) {
            const r = (try minMaxReduction(ctx, p, k, def, dops, la.value, h_term)) orelse
                (try condReduction(ctx, p, k, def, dops, la.value, h_term, b)) orelse return .unsupported_carried_value;
            try plan.reductions.append(ctx.allocator, r);
            continue;
        }
        if (dops.len != 2) return .unsupported_carried_value;
        const lhs_is_p = dops[0] == .value and ids.ValueId.eql(dops[0].value, p);
        const rhs_is_p = dops[1] == .value and ids.ValueId.eql(dops[1].value, p);
        if (ids.ValueId.eql(p, iv_param)) {
            if (op != .add) return .no_induction;
            if (!((lhs_is_p and isUnitConst(func, dops[1])) or (rhs_is_p and isUnitConst(func, dops[0])))) return .no_induction;
            const iv_ty = va.valueType(func, p);
            if (!va.isIntType(&mod.types, iv_ty)) return .no_induction;
            // The increment may also serve as the `i + 1` address index (common after GVN).
            var inc_as_index = false;
            for (ctx.ud.usesOf(la.value)) |site| {
                if (ids.InstId.eql(site.inst, b_term) and site.kind == .jump_edge_arg) continue;
                if (isAddrOp(va.opcodeOf(func, site.inst)) and site.slot == 1) {
                    inc_as_index = true;
                    continue;
                }
                const next = stepIndex(ctx, plan, .{ .offset = 1 }, site.inst, site.slot) orelse return .iv_used_as_data;
                if (!indexOnly(ctx, plan, next, site.inst, 4) or !try noteStride(ctx, plan, site.inst, next)) return .iv_used_as_data;
            }
            if (inc_as_index) try plan.index_off.put(ctx.allocator, @intCast(def.toIndex().?), .{ .offset = 1 });
            plan.iv = .{
                .param_idx = k,
                .param = p,
                .ty = iv_ty,
                .inc_inst = def,
                .cmp_inst = cmp_iid,
                .signed = cmp_op == .icmp_slt,
                .bound = cmp_ops[1],
            };
            iv_found = true;
            continue;
        }
        if (!(lhs_is_p != rhs_is_p)) return .unsupported_carried_value;
        const red_op: RedOp = switch (op) {
            .fmin => .fmin,
            .fmax => .fmax,
            // Exact in any grouping too, but neither backend lowers vector `fminnum`/`fmaxnum`.
            .fminnum, .fmaxnum => return .no_native_vector_op,
            else => blk: {
                const lane_op = va.LaneOp.fromOpcode(op) orelse return .unsupported_carried_value;
                if (lane_op.isFloat()) {
                    if (op == .fadd or op == .fmul or (op == .fsub and lhs_is_p)) break :blk .chain;
                    return .strict_fp_reduction;
                }
                break :blk RedOp.fromLane(lane_op) orelse return .unsupported_carried_value;
            },
        };
        const ei = va.elemInfo(&mod.types, ctx.target, va.valueType(func, p)) orelse return .unsupported_carried_value;
        if (ei.is_float != (red_op == .fmin or red_op == .fmax or red_op == .chain)) return .unsupported_carried_value;
        // `p` may only feed the reduction op and exit edges; the reduction result only the latch.
        for (ctx.ud.usesOf(p)) |site| {
            if (ids.InstId.eql(site.inst, def)) continue;
            if (leavesLoop(func, site, h_term)) continue;
            return .unsupported_carried_value;
        }
        if (ctx.ud.useCount(la.value) != 1) return .unsupported_carried_value;
        const other = if (lhs_is_p) dops[1] else dops[0];
        const wide = if (red_op == .add) try wideTerm(ctx, plan, other, ei, iv_param, b) else null;
        try plan.reductions.append(ctx.allocator, .{ .param_idx = k, .param = p, .op = red_op, .inst = def, .other = other, .elem = ei, .wide = wide });
    }
    if (!iv_found) return .no_induction;

    plan.pre = pre;
    plan.pre_term = pre_term;
    plan.pre_args = pre_args;

    const b_insts = func.blocks.items[b.toIndex().?].insts.items;
    if (b_insts.len > ctx.opts.max_body_insts) return .too_large;

    for (b_insts) |iid| {
        if (func.insts.items[iid.toIndex().?].alive and isFpResize(func, iid)) plan.mixed = true;
    }
    if (plan.mixed and plan.reductions.items.len != 0) return .mixed_element_width;

    // IV uses: compare, increment, exit edge args, affine address indices, and legal data uses.
    for (ctx.ud.usesOf(plan.iv.param)) |site| {
        if (ids.InstId.eql(site.inst, cmp_iid) or ids.InstId.eql(site.inst, plan.iv.inc_inst)) continue;
        if (leavesLoop(func, site, h_term)) continue;
        const op = va.opcodeOf(func, site.inst) orelse return .iv_used_as_data;
        if (isAddrOp(op) and site.slot == 1) continue;
        if (op == .add or op == .sub) {
            var is: [4]Operand = undefined;
            const iops = va.instOps(func, site.inst, &is) orelse return .iv_used_as_data;
            const other = if (site.slot == 0) iops[1] else iops[0];
            if (op == .sub and site.slot == 1) {
                const res = func.instResults(site.inst).?[0];
                // `inv - iv ± C`, `C - iv ± inv`.
                const from: ?IndexOff = if (va.constIntOperand(func, iops[0])) |c|
                    .{ .offset = c, .reverse = true }
                else if (iops[0] == .value and !definedInLoop(func, iops[0].value, h, b))
                    .{ .base_off = iops[0].value, .reverse = true }
                else
                    null;
                if (from) |x| if (ids.TypeId.eql(plan.iv.ty, types.TypePool.isize_id) and indexOnly(ctx, plan, x, site.inst, 4)) {
                    if (!try noteStride(ctx, plan, site.inst, x)) return .iv_used_as_data;
                    continue;
                };
                const c = va.constIntOperand(func, iops[0]) orelse return .iv_used_as_data;
                if (iops[0] == .value and definedInLoop(func, iops[0].value, h, b) and va.opcodeOf(func, va.defInst(func, iops[0].value).?) != .const_op) return .iv_used_as_data;
                var all_load_idx = ctx.ud.useCount(res) > 0;
                for (ctx.ud.usesOf(res)) |rs| {
                    if (!isAddrOp(va.opcodeOf(func, rs.inst)) or rs.slot != 1) {
                        all_load_idx = false;
                        break;
                    }
                    const pres = func.instResults(rs.inst).?[0];
                    for (ctx.ud.usesOf(pres)) |ps| {
                        if (va.opcodeOf(func, ps.inst) != .load or ps.slot != 0) {
                            all_load_idx = false;
                            break;
                        }
                    }
                    if (!all_load_idx) break;
                }
                if (all_load_idx) {
                    try plan.index_off.put(ctx.allocator, @intCast(site.inst.toIndex().?), .{ .offset = c, .reverse = true });
                    continue;
                }
                if (ids.BlockId.eql(func.insts.items[site.inst.toIndex().?].block, b) and
                    ivConvLegal(&mod.types, ctx.target, plan.iv.ty, plan.iv.signed, null, plan.iv.ty)) continue;
                return .iv_used_as_data;
            }
            const res = func.instResults(site.inst).?[0];
            var all_idx = true;
            for (ctx.ud.usesOf(res)) |rs| {
                if (!isAddrOp(va.opcodeOf(func, rs.inst)) or rs.slot != 1) {
                    all_idx = false;
                    break;
                }
            }
            if (all_idx and ctx.ud.useCount(res) > 0) {
                if (va.constIntOperand(func, other)) |c| {
                    if (other == .value and definedInLoop(func, other.value, h, b) and va.opcodeOf(func, va.defInst(func, other.value).?) != .const_op) return .iv_used_as_data;
                    const off = if (op == .add) c else std.math.negate(c) catch return .iv_used_as_data;
                    try plan.index_off.put(ctx.allocator, @intCast(site.inst.toIndex().?), .{ .offset = off });
                    continue;
                }
                if (op == .add and other == .value and !definedInLoop(func, other.value, h, b)) {
                    try plan.index_off.put(ctx.allocator, @intCast(site.inst.toIndex().?), .{ .offset = 0, .base_off = other.value });
                    continue;
                }
            }
            // Rows above and below: `iv ± C ± inv`.
            if (stepIndex(ctx, plan, .{}, site.inst, site.slot)) |next| {
                if (indexOnly(ctx, plan, next, site.inst, 4)) {
                    if (!try noteStride(ctx, plan, site.inst, next)) return .iv_used_as_data;
                    continue;
                }
            }
            // Otherwise, allow only as a fixed-width direct data operand inside the body.
            if (ids.BlockId.eql(func.insts.items[site.inst.toIndex().?].block, b) and
                ivConvLegal(&mod.types, ctx.target, plan.iv.ty, plan.iv.signed, null, plan.iv.ty)) continue;
            return .iv_used_as_data;
        }
        if ((op == .mul or op == .shl) and ids.TypeId.eql(plan.iv.ty, types.TypePool.isize_id)) {
            var ms: [4]Operand = undefined;
            const mops = va.instOps(func, site.inst, &ms) orelse return .iv_used_as_data;
            const c = va.constIntOperand(func, mops[1 - site.slot]) orelse return .iv_used_as_data;
            if (c < 1 or c > 4 or (op == .shl and (c > 2 or site.slot != 0))) return .iv_used_as_data;
            const stride: u8 = if (op == .shl) @as(u8, 1) << @intCast(c) else @intCast(c);
            if (stride == 1 or !try noteStride(ctx, plan, site.inst, .{ .stride = stride })) return .iv_used_as_data;
            continue;
        }
        if (op == .srem or op == .urem or op == .bit_and) {
            const n = periodOf(ctx, plan, op, site) orelse return .iv_used_as_data;
            if (!try noteStride(ctx, plan, site.inst, .{ .period = n })) return .iv_used_as_data;
            continue;
        }
        if (op == .sext or op == .zext or op == .trunc) {
            if (!ids.BlockId.eql(func.insts.items[site.inst.toIndex().?].block, b)) return .iv_used_as_data;
            const dst_ty = func.insts.items[site.inst.toIndex().?].ty;
            if (site.slot == 0 and ivConvLegal(&mod.types, ctx.target, plan.iv.ty, plan.iv.signed, op, dst_ty)) continue;
            return .iv_used_as_data;
        }
        if (ids.BlockId.eql(func.insts.items[site.inst.toIndex().?].block, b) and
            ivConvLegal(&mod.types, ctx.target, plan.iv.ty, plan.iv.signed, null, plan.iv.ty)) continue;
        return .iv_used_as_data;
    }

    // Integer channels go with the values of different widths, FP ones with the other bodies.
    const fp_data = for (b_insts) |iid| {
        const op = va.opcodeOf(func, iid) orelse continue;
        if (!func.insts.items[iid.toIndex().?].alive or (op != .load and op != .store)) continue;
        const ei = va.elemInfo(&mod.types, ctx.target, accessType(func, iid) orelse continue) orelse continue;
        if (ei.is_float) break true;
    } else false;
    var use_int = false;
    // `cond_store.zig` reads the choice right in front of the store.
    const cond_stores = for (b_insts) |iid| {
        if (func.insts.items[iid.toIndex().?].alive and va.memAlign(func, iid).kept != .none) break true;
    } else false;
    for (b_insts) |iid| {
        const ii: u32 = @intCast(iid.toIndex().?);
        if (!func.insts.items[ii].alive) continue;
        if (plan.index_off.get(ii)) |x| use_int = use_int or (x.stride != 1 and !fp_data);
        const op = va.opcodeOf(func, iid) orelse continue;
        if (op == .booltoint and !fp_data) use_int = true;
        if (plan.wide_insts.contains(ii) or (op != .zext and op != .sext and op != .trunc)) continue;
        var es: [4]Operand = undefined;
        const eops = va.instOps(func, iid, &es) orelse continue;
        if (eops[0] == .value and !ids.ValueId.eql(eops[0].value, plan.iv.param)) use_int = true;
    }
    // Vector operations per trip.
    var n_ops: u32 = 0;
    if (use_int and cond_stores) return .mixed_element_width;
    if (use_int) {
        if (try int_mod.analyze(ctx, plan, &n_ops)) |why| return why;
    } else if (try analyzeLanes(ctx, plan, &n_ops)) |why| {
        // A narrow compare that selects wide values or decides about a wide sum.
        if (why != .mixed_element_width or fp_data or plan.mixed or cond_stores) return why;
        plan.accesses.clearRetainingCapacity();
        n_ops = 0;
        if (try int_mod.analyze(ctx, plan, &n_ops)) |_| return why;
    }
    const vf = plan.vf;

    // Constant trip count shorter than one vector iteration.
    const init_op = pre_args[plan.iv.param_idx];
    if (va.constIntOperand(func, init_op)) |ic| {
        if (va.constIntOperand(func, plan.iv.bound)) |nc| {
            const trip: i128 = @as(i128, nc) - @as(i128, ic);
            if (trip < vf + plan.reserve) return .trip_count_too_small;
        }
    }
    plan.ic = @max(1, @min(ctx.opts.interleave, 4));
    if (plan.ic > 2 and ctx.opts.wide_interleave_max_ops != 0 and n_ops > ctx.opts.wide_interleave_max_ops) plan.ic = 2;
    if (plan.ic > 2 and ctx.opts.wide_interleave_addr_regs != 0) {
        var streams: u32 = 0;
        for (plan.accesses.items, 0..) |a, ai| {
            const first = for (plan.accesses.items[0..ai]) |p| {
                if (ids.ValueId.eql(p.base, a.base)) break false;
            } else true;
            if (first) streams += 1;
        }
        if (streams * plan.ic > ctx.opts.wide_interleave_addr_regs) plan.ic = 2;
    }
    if (va.constIntOperand(func, init_op)) |ic| {
        if (va.constIntOperand(func, plan.iv.bound)) |nc| {
            // A constant trip count shorter than one interleaved trip keeps a single copy.
            if (@as(i128, nc) - @as(i128, ic) < @as(i128, vf) * plan.ic + plan.reserve) plan.ic = 1;
        }
    }

    // Every vector load of an index taken modulo a power of two must end before the index wraps.
    var periodic = false;
    for (plan.accesses.items) |a| {
        if (a.period == 0) continue;
        periodic = true;
        const start = va.constIntOperand(func, init_op) orelse return .non_affine_address;
        if (@mod(start, vf) != 0 or a.period % vf != 0) return .non_affine_address;
        if (@mod(start, vf * plan.ic) != 0 or a.period % (vf * plan.ic) != 0) plan.ic = 1;
    }

    // Dependence analysis over every pair with at least one store.
    const accs = plan.accesses.items;
    // An overlapping last trip starts anywhere.
    plan.repeatable = plan.reductions.items.len == 0 and !periodic;
    if (!plan.down) for (accs) |a| if (a.reverse and a.is_store) return .non_affine_address;
    for (accs, 0..) |x, xi| {
        for (accs[xi + 1 ..], xi + 1..) |y, yi| {
            if (!x.is_store and !y.is_store) continue;
            // x precedes y in body order.
            var same_base = ids.ValueId.eql(x.base, y.base);
            const strided = x.stride != 1 or y.stride != 1 or x.period != 0 or y.period != 0;
            // `groups.check` accepts such a row only when every iteration keeps to its own elements.
            if (strided and x.sameRow(y)) {
                if (x.is_store != y.is_store) plan.repeatable = false;
                continue;
            }
            if (strided and same_base) return .dependence_distance;
            var ox = x.offset;
            var oy = y.offset;
            if (!same_base) {
                const lx = ctx.aa.resolveLocation(mod, func, x.base, null);
                const ly = ctx.aa.resolveLocation(mod, func, y.base, null);
                if (!strided and lx.base.isKnownDistinctObject() and lx.base.eql(ly.base) and lx.offset != null and ly.offset != null and x.size == y.size) {
                    const diff: i128 = @as(i128, ly.offset.?) - @as(i128, lx.offset.?);
                    if (@rem(diff, @as(i128, x.size)) == 0) {
                        const de = std.math.cast(i64, @divExact(diff, @as(i128, x.size))) orelse return .dependence_distance;
                        oy = std.math.add(i64, oy, de) catch return .dependence_distance;
                        same_base = true;
                    }
                }
                if (!same_base) {
                    switch (ctx.aa.alias(lx, ly)) {
                        .no_alias => continue,
                        else => {
                            if (try plan.addGuard(ctx, xi, yi)) |rej| return rej;
                            continue;
                        },
                    }
                }
            }
            if (x.is_store != y.is_store) plan.repeatable = false;
            if (x.reverse != y.reverse) return .dependence_distance;
            const same_bo = (x.base_off == null and y.base_off == null) or
                (x.base_off != null and y.base_off != null and ids.ValueId.eql(x.base_off.?, y.base_off.?));
            if (!same_bo) {
                // Two rows of one matrix: the distance is known at run time only.
                // Stores that go last (`Plan.sink_stores`) gain more than close rows do.
                const sinks = plan.ic > 1 and plan.sink_stores and ctx.target.arch == .x86_64 and storesArithFp(func, b);
                if (ids.ValueId.eql(x.base, y.base) and x.size == y.size and (!sinks or x.reverse)) {
                    if (x.is_store != y.is_store) plan.sink_stores = false;
                    if (try plan.addNear(ctx, xi, yi)) |rej| return rej;
                } else if (try plan.addGuard(ctx, xi, yi)) |rej| return rej;
                continue;
            }
            if (x.size != y.size) return .mixed_size_same_base;
            // Mirrored, the elements come in rising order again.
            if (x.reverse) {
                ox = std.math.negate(ox) catch return .dependence_distance;
                oy = std.math.negate(oy) catch return .dependence_distance;
            }
            // Element e is touched by x at iteration e-ox and by y at e-oy. Within one vector chunk
            // all lanes of x execute before y, so a dependence with y's iteration strictly earlier
            // (delta = ox - oy < 0) and closer than VF would be reordered.
            const delta: i128 = @as(i128, ox) - @as(i128, oy);
            if (delta < 0 and -delta < vf) return .dependence_distance;
            // Moving stores behind all interleaved copies: a load must not read an element that a
            // store of the same or an earlier copy writes before it.
            if (x.is_store != y.is_store) {
                const st = if (x.is_store) ox else oy;
                const ld = if (x.is_store) oy else ox;
                var d: i128 = if (x.is_store) 0 else 1;
                while (d < plan.ic) : (d += 1) {
                    if (@abs(d * vf + @as(i128, ld) - @as(i128, st)) < vf) plan.sink_stores = false;
                }
            }
        }
    }
    if (plan.guards.items.len > 0 and !ids.TypeId.eql(plan.iv.ty, types.TypePool.isize_id)) return .alias_unproven;
    if (plan.checks > 0) {
        if (!plan.sink_stores) return .trapping_or_effectful_inst;
        for (plan.accesses.items) |x| if (x.is_store and x.stride != 1) return .trapping_or_effectful_inst;
        plan.repeatable = false;
    }
    if (ctx.opts.min_gain) |m| {
        const guarded = if (plan.guards.items.len > 0) m.guarded else 0;
        // x86-64 needs a dozen instructions for the NaN rule of a lane minimum, and as many to fold it.
        var ops = n_ops;
        if (ctx.target.arch == .x86_64) for (plan.reductions.items) |r| {
            if (r.op == .fmin or r.op == .fmax) ops += 6;
        };
        if (plan.gain < m.base + m.per_op * ops + guarded) return .unprofitable;
    }
    return null;
}

/// Classifies a body whose lanes all have one width (or two, `Plan.mixed`) and weighs its cost.
fn analyzeLanes(ctx: *Ctx, plan: *Plan, n_ops: *u32) Error!?Reject {
    const func = ctx.func;
    const mod = ctx.mod;
    const h = plan.header;
    const b = plan.body;
    const b_insts = func.blocks.items[b.toIndex().?].insts.items;
    // Body classification.
    var varying: std.AutoHashMapUnmanaged(u32, void) = .empty;
    defer varying.deinit(ctx.allocator);
    var masks: std.AutoHashMapUnmanaged(u32, void) = .empty;
    defer masks.deinit(ctx.allocator);
    var elem_bits: u16 = 0;
    var classes: std.ArrayList(OpCost) = .empty;
    defer classes.deinit(ctx.allocator);
    var num_addr: u32 = 0;
    var num_reverse: u32 = 0;
    var num_ext: u32 = 0;
    var num_trunc: u32 = 0;
    // Reductions in program order.
    var num_chain: u32 = 0;
    // (vector cost, scalar cost) of the widening reductions.
    var wide_vec_cost: u64 = 0;
    var wide_scalar_cost: u64 = 0;

    body: for (b_insts[0 .. b_insts.len - 1], 0..) |iid, pos| {
        const ii: u32 = @intCast(iid.toIndex().?);
        if (!func.insts.items[ii].alive) continue;
        if (ids.InstId.eql(iid, plan.iv.inc_inst)) continue;
        if (plan.index_off.contains(ii)) continue;
        const op = va.opcodeOf(func, iid) orelse return .unsupported_inst;
        var os: [4]Operand = undefined;
        const ops = va.instOps(func, iid, &os) orelse return .unsupported_inst;
        const results = func.instResults(iid) orelse return .unsupported_inst;
        if (plan.wide_insts.contains(ii)) continue;
        for (plan.reductions.items) |r| {
            const w = r.wide orelse continue;
            if (!ids.InstId.eql(r.inst, iid)) continue;
            if (!plan.noteBits(&elem_bits, w.bits)) return .mixed_element_width;
            for (w.src[0..w.n]) |o| {
                if (o == .value and definedInLoop(func, o.value, h, b) and !varying.contains(@intCast(o.value.toIndex().?))) return .unsupported_carried_value;
            }
            wide_vec_cost += ctx.cm.wideSumCost(w.bits, r.elem.bits, w.n, w.signed, ctx.vec_bits) orelse return .no_native_vector_op;
            wide_scalar_cost += (@as(u64, w.n) + 1) * ctx.cm.scalarCost(.int_alu) + (w.n - 1) * ctx.cm.scalarCost(.int_mul);
            continue :body;
        }

        switch (op) {
            .const_op => continue,
            .ptrindex, .ptradd => {
                if (try noteAddress(ctx, plan, iid, ops)) |why| return why;
                num_addr += 1;
            },
            .load, .store => {
                if (op == .store and ops[1] == .value and ids.ValueId.eql(ops[1].value, plan.iv.param)) {
                    if (try noteDirectIvUse(&mod.types, ctx.target, plan, &elem_bits, &classes, ctx.allocator)) |rej| return rej;
                }
                var bits: u16 = 0;
                if (try noteAccess(ctx, plan, iid, ops, @intCast(pos), &bits)) |why| return why;
                if (!plan.noteBits(&elem_bits, bits)) return .mixed_element_width;
                const acc = plan.accesses.items[plan.accesses.items.len - 1];
                const is_float = va.elemInfo(&mod.types, ctx.target, acc.elem_ty).?.is_float;
                try classes.append(ctx.allocator, .{ .class = if (op == .load) .load else .store, .is_float = is_float, .bits = bits, .fixed = acc.stride == 0 });
                if (acc.reverse) num_reverse += 1;
                if (op == .load) try varying.put(ctx.allocator, @intCast(results[0].toIndex().?), {});
            },
            .sext, .zext, .trunc => {
                if (results.len != 1 or ops.len != 1 or ops[0] != .value) return .unsupported_inst;
                if (!ids.ValueId.eql(ops[0].value, plan.iv.param)) return .unsupported_inst;
                const dst_ty = va.valueType(func, results[0]);
                if (!ivConvLegal(&mod.types, ctx.target, plan.iv.ty, plan.iv.signed, op, dst_ty)) return .iv_used_as_data;
                const ei = va.elemInfo(&mod.types, ctx.target, dst_ty) orelse return .unsupported_inst;
                if (!plan.noteBits(&elem_bits, ei.bits)) return .mixed_element_width;
                try plan.iv_convs.put(ctx.allocator, ii, .{ .op = op, .dst_ty = dst_ty });
                try classes.append(ctx.allocator, .{ .class = .int_alu, .is_float = false });
                try varying.put(ctx.allocator, @intCast(results[0].toIndex().?), {});
            },
            else => {
                // Min/max reductions: the compare is emitted with its select; check the other
                // operand like any lane-wise operand.
                var mm: ?Reduction = null;
                var mm_cmp = false;
                for (plan.reductions.items) |r| {
                    if (!r.op.isMinMax()) continue;
                    if (ids.InstId.eql(r.inst, iid)) mm = r;
                    if (r.cmp) |c| if (ids.InstId.eql(c, iid)) {
                        mm = r;
                        mm_cmp = true;
                    };
                }
                if (mm) |r| {
                    if (mm_cmp) continue;
                    if (!plan.noteBits(&elem_bits, r.elem.bits)) return .mixed_element_width;
                    const o = r.other;
                    if (o == .value) {
                        if (ids.ValueId.eql(o.value, plan.iv.param)) {
                            if (try noteDirectIvUse(&mod.types, ctx.target, plan, &elem_bits, &classes, ctx.allocator)) |rej| return rej;
                        } else if (definedInLoop(func, o.value, h, b) and !varying.contains(@intCast(o.value.toIndex().?))) {
                            const d = va.defInst(func, o.value) orelse return .unsupported_carried_value;
                            if (va.opcodeOf(func, d) != .const_op) return .unsupported_carried_value;
                        }
                    }
                    try classes.append(ctx.allocator, .{ .class = r.op.costClass(), .is_float = r.elem.is_float });
                    continue;
                }
                // M05P/P4.4 lane masks: a compare whose result only feeds `select`s becomes a vector
                // compare; such a `select` becomes `vselect`. Conditional-reduction selects are
                // emitted with their reduction.
                var is_cond_sel = false;
                for (plan.reductions.items) |r| {
                    if (r.cond_sel) |csel| is_cond_sel = is_cond_sel or ids.InstId.eql(csel, iid);
                }
                if (is_cond_sel) continue;
                // M05P/P4.4 lane-wise unary ops (both backends select them on 128-bit vectors).
                if (isFpResize(func, iid)) {
                    const o = ops[0].value;
                    if (!varying.contains(@intCast(o.toIndex().?))) return .unsupported_carried_value;
                    try varying.put(ctx.allocator, @intCast(results[0].toIndex().?), {});
                    if (op == .fpext) num_ext += 1 else num_trunc += 1;
                    if (!plan.noteBits(&elem_bits, 32)) return .mixed_element_width;
                    continue;
                }
                if (isConversion(op) and ops[0] == .value and vectorConversion(ctx, iid, op, ops[0].value)) {
                    if (plan.mixed) return .mixed_element_width;
                    const ei = va.elemInfo(&mod.types, ctx.target, va.valueType(func, results[0])).?;
                    if (!plan.noteBits(&elem_bits, ei.bits)) return .mixed_element_width;
                    const o = ops[0].value;
                    if (ids.ValueId.eql(o, plan.iv.param)) return .iv_used_as_data;
                    if (definedInLoop(func, o, h, b) and !varying.contains(@intCast(o.toIndex().?))) return .unsupported_carried_value;
                    try classes.append(ctx.allocator, .{ .class = .fp_alu, .is_float = true, .bits = ei.bits });
                    if (op == .fptosi) {
                        plan.checks += 1;
                        // `fabs` and `fmax`, and with the first one their fold and the branch.
                        for (0..if (plan.checks == 1) 4 else 2) |_| try classes.append(ctx.allocator, .{ .class = .fp_alu, .is_float = true, .bits = ei.bits, .fixed = true });
                    }
                    try varying.put(ctx.allocator, @intCast(results[0].toIndex().?), {});
                    continue;
                }
                if (isUnary(op)) {
                    if (results.len != 1 or ops.len != 1 or ops[0] != .value) return .unsupported_inst;
                    const ei = va.elemInfo(&mod.types, ctx.target, va.valueType(func, results[0])) orelse return .unsupported_inst;
                    if (ei.is_float != (op == .fneg or op == .fabs or op == .fsqrt)) return .unsupported_inst;
                    if (!plan.noteBits(&elem_bits, ei.bits)) return .mixed_element_width;
                    const o = ops[0].value;
                    if (ids.ValueId.eql(o, plan.iv.param)) {
                        if (try noteDirectIvUse(&mod.types, ctx.target, plan, &elem_bits, &classes, ctx.allocator)) |rej| return rej;
                    } else if (definedInLoop(func, o, h, b) and !varying.contains(@intCast(o.toIndex().?))) return .unsupported_carried_value;
                    try classes.append(ctx.allocator, .{ .class = if (op == .fsqrt) .fp_div else if (ei.is_float) .fp_alu else .int_alu, .is_float = ei.is_float, .bits = ei.bits });
                    try varying.put(ctx.allocator, @intCast(results[0].toIndex().?), {});
                    continue;
                }
                if (maskOp(func, iid) != null) {
                    if (!feedsSelects(func, ctx.ud, results[0], b)) return .unsupported_inst;
                    var leaves: u32 = 0;
                    if (!maskTree(func, results[0], b, max_mask_depth, &leaves)) return .unsupported_inst;
                    // Every select by it, among them that of a conditional reduction, needs one per compare.
                    for (ctx.ud.usesOf(results[0])) |site| {
                        if (va.opcodeOf(func, site.inst) != .select) continue;
                        const ei = va.elemInfo(&mod.types, ctx.target, va.valueType(func, func.instResults(site.inst).?[0])) orelse return .unsupported_inst;
                        for (1..leaves) |_| try classes.append(ctx.allocator, .{ .class = .vselect, .is_float = ei.is_float });
                    }
                    try masks.put(ctx.allocator, @intCast(results[0].toIndex().?), {});
                    continue;
                }
                if (isCompare(op) or op == .select) {
                    if (plan.mixed) return .mixed_element_width;
                    if (results.len != 1) return .unsupported_inst;
                    const data = if (op == .select) ops[1..] else ops;
                    if (data.len != 2) return .unsupported_inst;
                    const data_ty = if (op == .select) va.valueType(func, results[0]) else switch (data[0]) {
                        .value => |v| va.valueType(func, v),
                        .literal => switch (data[1]) {
                            .value => |v| va.valueType(func, v),
                            .literal => return .unsupported_inst,
                        },
                    };
                    const ei = va.elemInfo(&mod.types, ctx.target, data_ty) orelse return .unsupported_inst;
                    if (!plan.noteBits(&elem_bits, ei.bits)) return .mixed_element_width;
                    if (op == .select) {
                        // Only a lane mask of this iteration; a loop-invariant condition is left to
                        // unswitching.
                        if (ops[0] != .value or !masks.contains(@intCast(ops[0].value.toIndex().?))) return .unsupported_inst;
                    } else {
                        if (!feedsSelects(func, ctx.ud, results[0], b)) return .unsupported_inst;
                    }
                    for (data) |o| {
                        if (o != .value) continue;
                        if (ids.ValueId.eql(o.value, plan.iv.param)) {
                            if (try noteDirectIvUse(&mod.types, ctx.target, plan, &elem_bits, &classes, ctx.allocator)) |rej| return rej;
                            continue;
                        }
                        if (!definedInLoop(func, o.value, h, b)) continue;
                        if (varying.contains(@intCast(o.value.toIndex().?))) continue;
                        const d = va.defInst(func, o.value) orelse return .unsupported_carried_value;
                        if (va.opcodeOf(func, d) == .const_op) continue;
                        return .unsupported_carried_value;
                    }
                    try classes.append(ctx.allocator, .{ .class = if (op == .select) .vselect else .vcmp, .is_float = ei.is_float });
                    try varying.put(ctx.allocator, @intCast(results[0].toIndex().?), {});
                    if (op != .select) try masks.put(ctx.allocator, @intCast(results[0].toIndex().?), {});
                    continue;
                }
                const lane_op = va.LaneOp.fromOpcode(op) orelse {
                    const eff = effects_mod.classifyInst(func, iid);
                    if (!eff.isPure()) return .trapping_or_effectful_inst;
                    return .unsupported_inst;
                };
                if (results.len != 1 or ops.len != 2) return .unsupported_inst;
                const ei = va.elemInfo(&mod.types, ctx.target, va.valueType(func, results[0])) orelse return .unsupported_inst;
                if (!plan.noteBits(&elem_bits, ei.bits)) return .mixed_element_width;
                var lane_amounts = false;
                if (lane_op.isShift()) {
                    // An amount below the width cannot trap: a constant (the backends select an
                    // immediate vector shift), or `and x, c`, which may differ per lane.
                    if (va.constIntOperand(func, ops[1])) |c| {
                        const amt = @as(u128, @bitCast(@as(i128, c))) & ((@as(u128, 1) << @intCast(ei.bits)) - 1);
                        if (amt >= ei.bits) return .variable_shift_amount;
                    } else {
                        if (addr_fold.maskedAmount(func, ops[1], ei.bits) == null) return .variable_shift_amount;
                        lane_amounts = true;
                    }
                }
                var is_red = false;
                var in_order = false;
                for (plan.reductions.items) |r| {
                    if (!ids.InstId.eql(r.inst, iid)) continue;
                    is_red = true;
                    in_order = r.op == .chain;
                }
                for (ops) |o| {
                    if (o != .value) continue;
                    if (ids.ValueId.eql(o.value, plan.iv.param)) {
                        if (try noteDirectIvUse(&mod.types, ctx.target, plan, &elem_bits, &classes, ctx.allocator)) |rej| return rej;
                        continue;
                    }
                    if (!definedInLoop(func, o.value, h, b)) continue;
                    if (varying.contains(@intCast(o.value.toIndex().?))) continue;
                    if (is_red) {
                        var is_param = false;
                        for (plan.reductions.items) |r| {
                            if (ids.InstId.eql(r.inst, iid) and ids.ValueId.eql(r.param, o.value)) is_param = true;
                        }
                        if (is_param) continue;
                    }
                    const d = va.defInst(func, o.value) orelse return .unsupported_carried_value;
                    if (va.opcodeOf(func, d) == .const_op) continue;
                    return .unsupported_carried_value;
                }
                // Both back ends turn a product by 2^k or 2^k ± 1 into a shift and an add.
                const by_const = if (lane_op == .mul and ei.bits >= 16) for (ops) |o| {
                    if (va.constIntOperand(func, o)) |c| break addr_fold.shiftAddConst(c, ei.bits);
                } else null else null;
                if (by_const) |shape| {
                    try classes.append(ctx.allocator, .{ .class = .shift_imm, .is_float = false, .bits = ei.bits });
                    if (shape.adjust != 0) try classes.append(ctx.allocator, .{ .class = .int_alu, .is_float = false, .bits = ei.bits });
                } else if (in_order) {
                    num_chain += 1;
                } else {
                    const class: cost_mod.VecOpClass = if (!lane_amounts) lane_op.costClass() else if (lane_op == .ashr) .ashr_var else .shift_var;
                    try classes.append(ctx.allocator, .{ .class = class, .is_float = ei.is_float, .bits = ei.bits });
                }
                if (!is_red) try varying.put(ctx.allocator, @intCast(results[0].toIndex().?), {});
            },
        }
    }
    // Stores must store varying values, body-local constants or invariants.
    for (plan.reductions.items) |r| {
        if (r.wide != null) continue;
        if (!plan.noteBits(&elem_bits, r.elem.bits)) return .mixed_element_width;
    }
    if (elem_bits == 0) return .unsupported_inst;
    if (plan.reductions.items.len == 0 and plan.accesses.items.len == 0) return .unsupported_inst;
    if (ctx.opts.reading_loops_only) {
        for (plan.accesses.items) |a| {
            if (!a.is_store and a.stride != 0) break;
        } else return .unprofitable;
    }

    if (plan.mixed) {
        if (elem_bits != 32 or num_reverse != 0 or plan.iv_direct_ty != null or plan.iv_convs.count() != 0) return .mixed_element_width;
        plan.parts64 = 256 / @as(u32, ctx.vec_bits);
    }
    const vf: u32 = if (plan.mixed) 4 else ctx.vec_bits / elem_bits;
    if (vf < 2) return .no_native_vector_op;
    plan.elem_bits = elem_bits;
    plan.vf = vf;

    // Target capability + cost.
    var vec_cost: u64 = wide_vec_cost;
    var scalar_cost: u64 = wide_scalar_cost;
    for (classes.items) |c| {
        const parts = if (plan.mixed and c.bits == 64) plan.parts64 else 1;
        vec_cost += @as(u64, parts) * (ctx.cm.vectorCost(c.class, if (plan.mixed) c.bits else elem_bits, c.is_float, vf / parts) orelse return .no_native_vector_op);
        if (!c.fixed) scalar_cost += ctx.cm.scalarCost(c.class);
    }
    if (plan.mixed) {
        vec_cost += num_ext * ctx.cm.fpResizeCost(true, ctx.vec_bits) + num_trunc * ctx.cm.fpResizeCost(false, ctx.vec_bits);
        scalar_cost += (num_ext + num_trunc) * ctx.cm.scalarCost(.fp_alu);
    }
    if (num_chain != 0) {
        // The additions stay a chain of the same length. Vectors only pay when much else is computed
        // per element; a plain sum of products gains nothing and loses on short loops.
        var work: u32 = 0;
        for (classes.items) |c| if (c.is_float) {
            work += switch (c.class) {
                .load, .store => 0,
                .fp_div => 4,
                else => 1,
            };
        };
        if (work < 3 * num_chain) return .strict_fp_reduction;
        const each = num_chain * ctx.cm.scalarCost(.fp_alu);
        scalar_cost += each;
        vec_cost += @as(u64, vf) * each + @as(u64, num_chain) * (vf - 1) * ctx.cm.scalar.alu_cost;
    }
    for (plan.reductions.items) |r| {
        if (r.op == .chain) continue;
        // Reductions run lane-wise inside the loop; the final horizontal fold is one-time.
        const lanes = plan.accLanes(r);
        _ = ctx.cm.vectorCost(r.op.costClass(), r.elem.bits, r.elem.is_float, lanes) orelse return .no_native_vector_op;
        if (r.op == .add) _ = ctx.cm.vectorCost(.reduce_add, r.elem.bits, false, lanes) orelse return .no_native_vector_op;
    }
    const s = ctx.cm.scalar;
    scalar_cost += num_addr * s.alu_cost + 2 * s.alu_cost + s.branch_cost;
    const rev_cost: u64 = switch (ctx.target.arch) {
        .aarch64 => 3 * s.alu_cost,
        // x86-64 MIR lowers general `shuffle` per-lane (extract/insert; i64 splits into 16-bit vpinsrw).
        .x86_64 => @as(u64, vf) * (if (elem_bits == 64) @as(u64, 10) else @as(u64, 4)) * s.alu_cost,
    };
    plan.down = num_reverse != 0 and plan.iv_direct_ty == null and plan.iv_convs.count() == 0;
    for (plan.accesses.items) |a| plan.down = plan.down and (a.reverse or a.stride == 0);
    for (plan.reductions.items) |r| plan.down = plan.down and r.op != .chain;
    vec_cost += num_addr * s.alu_cost + (if (plan.down) 0 else num_reverse * rev_cost) + 4 * s.alu_cost + s.branch_cost;
    if (groups.check(plan)) |why| return why;
    vec_cost += groups.cost(ctx, plan) * s.alu_cost;
    for (plan.accesses.items) |a| {
        if (a.mem.kept == .none) continue;
        if (a.stride != 1 or plan.mixed) return .mixed_element_width;
        // The test for any lane and, now and then, one test per lane.
        vec_cost += if (ctx.vec_bits == 256) s.alu_cost else (2 + vf) * s.alu_cost + s.branch_cost;
        scalar_cost += s.branch_cost;
    }
    if (vec_cost >= scalar_cost * vf) return .unprofitable;
    plan.gain = scalar_cost * vf * 100 / vec_cost;
    n_ops.* = @intCast(classes.items.len);
    return null;
}

/// The period of `iv % 2^k` or `iv & (2^k - 1)`. The remainder of a signed counter that starts at 0
/// or later is that of an unsigned one.
fn periodOf(ctx: *const Ctx, plan: *const Plan, op: opcodes.Opcode, site: use_def_mod.UseSite) ?u32 {
    const func = ctx.func;
    if (site.slot != 0) return null;
    if (op == .srem) {
        const start = va.constIntOperand(func, plan.pre_args[plan.iv.param_idx]) orelse return null;
        if (start < 0 or !plan.iv.signed) return null;
    }
    var os: [4]Operand = undefined;
    const ops = va.instOps(func, site.inst, &os) orelse return null;
    const c = va.constIntOperand(func, ops[1]) orelse return null;
    const n = if (op == .bit_and) std.math.add(i64, c, 1) catch return null else c;
    if (n < 2 or n > 1 << 30 or !std.math.isPowerOfTwo(n)) return null;
    return @intCast(n);
}

/// Records the index values computed from `%v` = `stride * iv + off.offset (+ off.base_off)`, which
/// must be used as indices only.
fn noteStride(ctx: *Ctx, plan: *Plan, def: ids.InstId, off: IndexOff) Error!bool {
    const func = ctx.func;
    if (!ids.BlockId.eql(func.insts.items[def.toIndex().?].block, plan.body)) return false;
    const res = func.instResults(def).?[0];
    if (ctx.ud.useCount(res) == 0) return false;
    try plan.index_off.put(ctx.allocator, @intCast(def.toIndex().?), off);
    for (ctx.ud.usesOf(res)) |site| {
        const op = va.opcodeOf(func, site.inst) orelse return false;
        if (isAddrOp(op) and site.slot == 1) continue;
        const next = stepIndex(ctx, plan, off, site.inst, site.slot) orelse return false;
        if (!try noteStride(ctx, plan, site.inst, next)) return false;
    }
    return true;
}

/// The index `def` makes of `off` in operand `slot`: plus or minus a constant, plus one invariant.
fn stepIndex(ctx: *const Ctx, plan: *const Plan, off: IndexOff, def: ids.InstId, slot: usize) ?IndexOff {
    const func = ctx.func;
    const op = va.opcodeOf(func, def) orelse return null;
    if (op != .add and !(op == .sub and slot == 0)) return null;
    var os: [4]Operand = undefined;
    const ops = va.instOps(func, def, &os) orelse return null;
    const other = ops[1 - slot];
    var next = off;
    if (va.constIntOperand(func, other)) |c| {
        const d = if (op == .add) c else std.math.negate(c) catch return null;
        next.offset = std.math.add(i64, off.offset, d) catch return null;
    } else {
        if (op == .sub or other != .value or off.base_off != null or definedInLoop(func, other.value, plan.header, plan.body)) return null;
        next.base_off = other.value;
    }
    return next;
}

/// Whether `noteStride` accepts `def`, without recording anything.
fn indexOnly(ctx: *const Ctx, plan: *const Plan, off: IndexOff, def: ids.InstId, depth: u32) bool {
    const func = ctx.func;
    if (depth == 0 or !ids.BlockId.eql(func.insts.items[def.toIndex().?].block, plan.body)) return false;
    const res = func.instResults(def).?[0];
    if (ctx.ud.useCount(res) == 0) return false;
    for (ctx.ud.usesOf(res)) |site| {
        if (isAddrOp(va.opcodeOf(func, site.inst)) and site.slot == 1) continue;
        const next = stepIndex(ctx, plan, off, site.inst, site.slot) orelse return false;
        if (!indexOnly(ctx, plan, next, site.inst, depth - 1)) return false;
    }
    return true;
}

/// `x - inv` as an index of the body becomes `x + (0 - inv)`, the only form the analysis knows for an
/// offset of a row. Returns whether anything changed.
fn addNegated(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, ud: *const use_def_mod.UseDefAnalysis, lp: loops_mod.NaturalLoop) Error!bool {
    const pre = lp.preheader orelse return false;
    if (lp.body_blocks.len != 2 or lp.latches.len != 1 or ids.BlockId.eql(lp.latches[0], lp.header)) return false;
    const b = lp.latches[0];
    var made: [4]struct { of: ids.ValueId, neg: ids.ValueId } = undefined;
    var n: usize = 0;
    var changed = false;
    var i: usize = 0;
    while (i < func.blocks.items[b.toIndex().?].insts.items.len) : (i += 1) {
        const iid = func.blocks.items[b.toIndex().?].insts.items[i];
        if (!func.insts.items[iid.toIndex().?].alive or va.opcodeOf(func, iid) != .sub) continue;
        const res = func.instResults(iid).?[0];
        if (!ids.TypeId.eql(va.valueType(func, res), types.TypePool.isize_id)) continue;
        var os: [4]Operand = undefined;
        const ops = va.instOps(func, iid, &os) orelse continue;
        if (ops[0] != .value or ops[1] != .value or va.constIntOperand(func, ops[1]) != null) continue;
        if (!definedInLoop(func, ops[0].value, lp.header, b) or definedInLoop(func, ops[1].value, lp.header, b)) continue;
        const uses = ud.usesOf(res);
        const index = for (uses) |u| {
            const op = va.opcodeOf(func, u.inst);
            if (!(isAddrOp(op) and u.slot == 1) and op != .add and op != .sub) break false;
        } else uses.len > 0;
        if (!index) continue;
        // `ops` points into a pool the builders append to.
        const lhs = ops[0];
        const inv = ops[1].value;
        const neg = for (made[0..n]) |m| {
            if (ids.ValueId.eql(m.of, inv)) break m.neg;
        } else blk: {
            if (n == made.len) continue;
            if (terminator(func, pre) == null) return changed;
            var pb: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = pre, .cursor = func.blocks.items[pre.toIndex().?].insts.items.len - 1 };
            const v = try pb.binop(.sub, .{ .literal = .{ .int = 0 } }, .{ .value = inv }, types.TypePool.isize_id);
            made[n] = .{ .of = inv, .neg = v };
            n += 1;
            break :blk v;
        };
        var bb: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = b, .cursor = i };
        const sum = try bb.binop(.add, lhs, .{ .value = neg }, types.TypePool.isize_id);
        i += 1;
        _ = use_def_mod.replaceAllUses(func, res, sum);
        func.insts.items[iid.toIndex().?].alive = false;
        changed = true;
    }
    return changed;
}

/// Records the address instruction `iid` of the body in `plan.addr_info`.
pub fn noteAddress(ctx: *Ctx, plan: *Plan, iid: ids.InstId, ops: []const Operand) Error!?Reject {
    const func = ctx.func;
    const ii: u32 = @intCast(iid.toIndex().?);
    const op = va.opcodeOf(func, iid).?;
    if (ops.len != 2 or ops[0] != .value) return .non_affine_address;
    var elem_ty = func.insts.items[ii].ty;
    var base = ops[0].value;
    var ioff: IndexOff = .{};
    if (definedInLoop(func, base, plan.header, plan.body)) {
        // An address relative to another one of this iteration.
        const from = plan.addr_info.get(@intCast((va.defInst(func, base) orelse return .non_affine_address).toIndex().?)) orelse return .non_affine_address;
        if (op != .ptrindex or from.reverse or !ids.TypeId.eql(from.elem_ty, elem_ty)) return .non_affine_address;
        ioff = .{ .offset = from.offset, .base_off = from.base_off, .stride = from.stride, .period = from.period };
        base = from.base;
        if (va.constIntOperand(func, ops[1])) |c| {
            ioff.offset = std.math.add(i64, ioff.offset, c) catch return .non_affine_address;
        } else {
            if (ops[1] != .value or ioff.base_off != null or definedInLoop(func, ops[1].value, plan.header, plan.body)) return .non_affine_address;
            ioff.base_off = ops[1].value;
        }
    } else {
        if (ops[1] != .value) return .non_affine_address;
        const idx = ops[1].value;
        if (!ids.ValueId.eql(idx, plan.iv.param)) {
            const di = va.defInst(func, idx) orelse return .non_affine_address;
            ioff = plan.index_off.get(@intCast(di.toIndex().?)) orelse return .non_affine_address;
        }
    }
    for (ctx.ud.usesOf(func.instResults(iid).?[0])) |site| {
        const uop = va.opcodeOf(func, site.inst) orelse return .non_affine_address;
        if (site.slot != 0) return .non_affine_address;
        if (op == .ptrindex and uop == .ptrindex) continue;
        if (uop != .load and uop != .store) return .non_affine_address;
        if (op == .ptradd) {
            elem_ty = accessType(func, site.inst) orelse return .non_affine_address;
            if ((va.elemSize(ctx.mod, ctx.target, elem_ty) orelse return .non_affine_address) != 1) return .non_affine_address;
        }
    }
    try plan.addr_info.put(ctx.allocator, ii, .{ .base = base, .offset = ioff.offset, .base_off = ioff.base_off, .reverse = ioff.reverse, .stride = ioff.stride, .period = ioff.period, .elem_ty = elem_ty });
    return null;
}

/// Appends the load or store `iid` to `plan.accesses`; `bits` receives the width of its element.
pub fn noteAccess(ctx: *Ctx, plan: *Plan, iid: ids.InstId, ops: []const Operand, pos: u32, bits: *u16) Error!?Reject {
    const func = ctx.func;
    const is_store = va.opcodeOf(func, iid).? == .store;
    const ma = va.memAlign(func, iid);
    if (ma.is_volatile) return .volatile_access;
    if (ops[0] != .value) return .non_affine_address;
    const val_ty = accessType(func, iid) orelse return .unsupported_inst;
    const info = if (!definedInLoop(func, ops[0].value, plan.header, plan.body))
        (if (is_store) return .non_affine_address else AddrInfo{ .base = ops[0].value, .offset = 0, .stride = 0, .elem_ty = val_ty })
    else
        plan.addr_info.get(@intCast((va.defInst(func, ops[0].value) orelse return .non_affine_address).toIndex().?)) orelse return .non_affine_address;
    if (info.period != 0 and is_store) return .non_affine_address;
    if (!ids.TypeId.eql(val_ty, info.elem_ty)) return .non_affine_address;
    const ei = va.elemInfo(&ctx.mod.types, ctx.target, val_ty) orelse return .unsupported_inst;
    bits.* = ei.bits;
    try plan.accesses.append(ctx.allocator, .{
        .inst = iid,
        .is_store = is_store,
        .base = info.base,
        .offset = info.offset,
        .base_off = info.base_off,
        .reverse = info.reverse,
        .stride = info.stride,
        .period = info.period,
        .elem_ty = val_ty,
        .size = va.elemSize(ctx.mod, ctx.target, val_ty) orelse return .unsupported_inst,
        .pos = pos,
        .mem = ma,
        .addr_res_ty = va.valueType(func, ops[0].value),
    });
    return null;
}

fn accessOf(plan: *const Plan, iid: ids.InstId) Access {
    return for (plan.accesses.items) |x| {
        if (ids.InstId.eql(x.inst, iid)) break x;
    } else unreachable;
}

/// Type of the value a `load` or `store` transfers.
pub fn accessType(func: *const module_mod.Function, iid: ids.InstId) ?ids.TypeId {
    if (va.opcodeOf(func, iid) == .load) return func.insts.items[iid.toIndex().?].ty;
    var os: [4]Operand = undefined;
    const ops = va.instOps(func, iid, &os) orelse return null;
    return if (ops.len == 2 and ops[1] == .value) va.valueType(func, ops[1].value) else null;
}

/// Recognizes the term `v` of a widening `add` reduction with element `acc` (see `Wide`) and
/// records its instructions in `plan.wide_insts`; null when it has another form.
fn wideTerm(ctx: *Ctx, plan: *Plan, v: Operand, acc: va.ElemInfo, iv: ids.ValueId, b: ids.BlockId) Error!?Wide {
    const func = ctx.func;
    const Ext = struct { inst: ids.InstId, signed: bool, src: ids.ValueId };
    const H = struct {
        fn bodyDef(f: *const module_mod.Function, o: Operand, body: ids.BlockId) ?ids.InstId {
            return if (o == .value and inBlock(f, o.value, body)) va.defInst(f, o.value) else null;
        }
        fn ext(f: *const module_mod.Function, o: Operand, body: ids.BlockId) ?Ext {
            const d = bodyDef(f, o, body) orelse return null;
            const op = va.opcodeOf(f, d) orelse return null;
            if (op != .sext and op != .zext) return null;
            var os: [4]Operand = undefined;
            const ops = va.instOps(f, d, &os) orelse return null;
            return if (ops.len == 1 and ops[0] == .value) .{ .inst = d, .signed = op == .sext, .src = ops[0].value } else null;
        }
        fn onlyUsedBy(c: *Ctx, o: Operand, user: ids.InstId) bool {
            for (c.ud.usesOf(o.value)) |site| if (!ids.InstId.eql(site.inst, user)) return false;
            return true;
        }
    };
    // The caller checks that the reduction is the only user of `v`'s sum; `v` itself must have no
    // other reader either.
    if (v != .value or ctx.ud.useCount(v.value) != 1) return null;
    const outer = H.ext(func, v, b);
    const mul_op: Operand = if (outer) |e| .{ .value = e.src } else v;
    var insts: [4]ids.InstId = undefined;
    var n_insts: usize = 0;
    if (outer) |e| {
        insts[0] = e.inst;
        n_insts = 1;
    }
    var w: Wide = .{ .n = 1, .src = undefined, .signed = .{ false, false }, .elem = .invalid, .bits = 0 };
    const mul = H.bodyDef(func, mul_op, b);
    if (mul != null and va.opcodeOf(func, mul.?) == .mul and ctx.ud.useCount(mul_op.value) == 1) {
        const x_bits = (va.elemInfo(&ctx.mod.types, ctx.target, va.valueType(func, mul_op.value)) orelse return null).bits;
        insts[n_insts] = mul.?;
        n_insts += 1;
        var ms: [4]Operand = undefined;
        const mops = va.instOps(func, mul.?, &ms) orelse return null;
        w.n = 2;
        var constant: ?usize = null;
        for (mops, 0..) |o, i| {
            if (H.ext(func, o, b)) |e| {
                if (!H.onlyUsedBy(ctx, o, mul.?)) return null;
                const ty = va.valueType(func, e.src);
                if (w.elem.isValid() and !ids.TypeId.eql(w.elem, ty)) return null;
                w.elem = ty;
                w.src[i] = .{ .value = e.src };
                w.signed[i] = e.signed;
                if (n_insts > 0 and ids.InstId.eql(insts[n_insts - 1], e.inst)) continue; // square
                insts[n_insts] = e.inst;
                n_insts += 1;
            } else if (va.constIntOperand(func, o) != null) {
                if (constant != null) return null;
                constant = i;
            } else return null;
        }
        if (!w.elem.isValid()) return null;
        w.bits = (va.elemInfo(&ctx.mod.types, ctx.target, w.elem) orelse return null).bits;
        if (constant) |i| {
            // The constant as the element type can hold it, preferably in the other factor's
            // signedness.
            if (x_bits > 64) return null;
            const u: u64 = @as(u64, @bitCast(va.constIntOperand(func, mops[i]).?)) & (@as(u64, std.math.maxInt(u64)) >> @intCast(64 - x_bits));
            const c = @as(i64, @bitCast(u << @intCast(64 - x_bits))) >> @intCast(64 - x_bits);
            const half = @as(i64, 1) << @intCast(w.bits - 1);
            if (c < -half or c >= 2 * half) return null;
            w.signed[i] = c < 0 or (c < half and w.signed[1 - i]);
            w.src[i] = .{ .literal = .{ .int = if (c < half) c else c - 2 * half } };
        }
        // The narrow product has 2N bits; the source type must hold it, and an outer extension must
        // read it back unchanged.
        if (x_bits < 2 * w.bits) return null;
        if (outer) |e| {
            if (e.signed and !w.productSigned() and x_bits == 2 * w.bits) return null;
            if (!e.signed and w.productSigned()) return null;
        }
    } else {
        const e = outer orelse return null;
        w.src[0] = .{ .value = e.src };
        w.signed[0] = e.signed;
        w.elem = va.valueType(func, e.src);
        w.bits = (va.elemInfo(&ctx.mod.types, ctx.target, w.elem) orelse return null).bits;
    }
    if (acc.is_float or (w.bits != 8 and w.bits != 16 and w.bits != 32) or acc.bits < 2 * w.bits) return null;
    for (w.src[0..w.n]) |o| if (o == .value and ids.ValueId.eql(o.value, iv)) return null;
    for (insts[0..n_insts]) |i| try plan.wide_insts.put(ctx.allocator, @intCast(i.toIndex().?), {});
    return w;
}

/// Splat of an integer constant, shared within the vector preheader.
pub fn constSplat(ctx: *Ctx, vpre: *va.Builder, vec_ty: ids.TypeId, elem_ty: ids.TypeId, val: i64) Error!ids.ValueId {
    const key: SplatKey = .{ .ty = vec_ty.raw(), .val = val };
    if (ctx.splats.get(key)) |v| return v;
    const v = try vpre.splat(vec_ty, try vpre.constant(elem_ty, .{ .int = val }));
    try ctx.splats.put(ctx.allocator, key, v);
    return v;
}

/// Adds the narrow elements `src` (their products when there are two) to the accumulator `acc0` of
/// the widening reduction `r`, with the operations `target/pair_fold.zig` recognizes. Without an
/// accumulator the result is the vector of sums.
pub fn emitWideSum(ctx: *Ctx, vpre: *va.Builder, vb: *va.Builder, r: Reduction, src: []const ids.ValueId, acc0: ?ids.ValueId) Error!ids.ValueId {
    const pool = &ctx.mod.types;
    const w = r.wide.?;
    const S = struct {
        ctx: *Ctx,
        vpre: *va.Builder,
        vb: *va.Builder,
        acc_ty: ids.TypeId,
        acc_bits: u16,

        /// The vector type with `bits`-bit integer lanes (the accumulator's own type at its width).
        fn laneTy(self: @This(), bits: u16) ids.TypeId {
            if (bits == self.acc_bits) return self.acc_ty;
            return switch (bits) {
                16 => types.TypePool.i16_id,
                32 => types.TypePool.i32_id,
                else => types.TypePool.i64_id,
            };
        }
        /// The even (`k` = 0) or odd elements of `x`, extended to `2 * bits`.
        fn half(self: @This(), x: ids.ValueId, bits: u16, signed: bool, k: usize) Error!ids.ValueId {
            const ety = self.laneTy(2 * bits);
            const ty = try self.ctx.mod.types.internVec(self.ctx.vec_bits / (2 * bits), ety);
            const v: Operand = .{ .value = if (ids.TypeId.eql(va.valueType(self.vb.func, x), ty)) x else try self.vb.value(.bitcast, ty, &.{.{ .value = x }}, ty, .none) };
            const amt: Operand = .{ .value = try constSplat(self.ctx, self.vpre, ty, ety, bits) };
            if (k == 1) return self.vb.binop(if (signed) .ashr else .lshr, v, amt, ty);
            if (signed) return self.vb.binop(.ashr, .{ .value = try self.vb.binop(.shl, v, amt, ty) }, amt, ty);
            return self.vb.binop(.bit_and, v, .{ .value = try constSplat(self.ctx, self.vpre, ty, ety, (@as(i64, 1) << @intCast(bits)) - 1) }, ty);
        }
        fn add(self: @This(), a: ids.ValueId, b: ids.ValueId) Error!ids.ValueId {
            return self.vb.binop(.add, .{ .value = a }, .{ .value = b }, va.valueType(self.vb.func, a));
        }
    };
    const s: S = .{ .ctx = ctx, .vpre = vpre, .vb = vb, .acc_ty = r.elem.ty, .acc_bits = r.elem.bits };

    var parts: [2]ids.ValueId = undefined;
    var n: usize = 1;
    var bits = w.bits;
    var signed = w.signed[0];
    parts[0] = src[0];
    if (w.n == 2) {
        for (0..2) |k| {
            const a = try s.half(src[0], bits, w.signed[0], k);
            const b = if (ids.ValueId.eql(src[0], src[1]) and w.signed[0] == w.signed[1]) a else try s.half(src[1], bits, w.signed[1], k);
            parts[k] = try vb.binop(.mul, .{ .value = a }, .{ .value = b }, va.valueType(vb.func, a));
        }
        n = 2;
        bits *= 2;
        signed = w.productSigned();
    }
    while (bits < r.elem.bits) : (bits *= 2) {
        for (parts[0..n]) |*p| {
            if (signed and bits == 32 and ctx.target.arch == .x86_64) {
                // No 64-bit arithmetic shift: sum x + 2^31 as unsigned and take 2 * 2^31 off again.
                const xt = va.valueType(vb.func, p.*);
                const biased = try vb.binop(.bit_xor, .{ .value = p.* }, .{ .value = try constSplat(ctx, vpre, xt, pool.get(xt).?.vec.elem, std.math.minInt(i32)) }, xt);
                const sum = try s.add(try s.half(biased, bits, false, 0), try s.half(biased, bits, false, 1));
                const ty = va.valueType(vb.func, sum);
                p.* = try vb.binop(.sub, .{ .value = sum }, .{ .value = try constSplat(ctx, vpre, ty, pool.get(ty).?.vec.elem, 1 << 32) }, ty);
            } else p.* = try s.add(try s.half(p.*, bits, signed, 0), try s.half(p.*, bits, signed, 1));
        }
    }
    const sum = if (n == 2) try s.add(parts[0], parts[1]) else parts[0];
    return s.add(acc0 orelse return sum, sum);
}

/// Body-local `const.T` values are not visible in the vector preheader; use their literal instead.
fn liftBodyConst(func: *const module_mod.Function, op: Operand, body: ids.BlockId) Operand {
    if (op != .value) return op;
    const d = va.defInst(func, op.value) orelse return op;
    if (va.opcodeOf(func, d) != .const_op or !inBlock(func, op.value, body)) return op;
    return func.instRichOperands(d).?[0];
}

fn invariantVector(
    ctx: *Ctx,
    vpre: *va.Builder,
    cache: *std.AutoHashMapUnmanaged(u32, ids.ValueId),
    op: Operand,
    elem_ty: ids.TypeId,
    vec_ty: ids.TypeId,
) Error!ids.ValueId {
    switch (op) {
        .literal => |l| {
            const c = try vpre.constant(elem_ty, l);
            return vpre.splat(vec_ty, c);
        },
        .value => |v| {
            const key: u32 = @intCast(v.toIndex().?);
            if (cache.get(key)) |hit| return hit;
            const vv = try vpre.splat(vec_ty, v);
            try cache.put(ctx.allocator, key, vv);
            return vv;
        },
    }
}

/// The value every lane of a vector trip reads at an address that does not change in the loop.
fn loadSplat(mod: *module_mod.Module, vb: *va.Builder, addr: ids.ValueId, ty: ids.TypeId, lanes: u32, ma: module_mod.MemAttrs) Error!ids.ValueId {
    const x = try vb.value(.load, ty, &.{.{ .value = addr }}, ty, .{ .mem_attrs = ma });
    return vb.splat(try mod.types.internVec(lanes, ty), x);
}

/// Builds `<lane_base, lane_base + 1, ..., lane_base + vf - 1>` in the vector preheader.
fn buildStepVec(vpre: *va.Builder, target: target_mod.Target, elem_ty: ids.TypeId, vec_ty: ids.TypeId, vf: u32, lane_base: i64) Error!ids.ValueId {
    // From 64-bit words instead of lane by lane.
    const words = (va.elemSize(vpre.mod, target, vec_ty) orelse 0) / 8;
    const per_word = if (words == 2 or words == 4) vf / words else 1;
    if (per_word > 1 and per_word * words == vf and target.endian == .little) {
        const i64_id = types.TypePool.i64_id;
        const word_ty = try vpre.mod.types.internVec(@intCast(words), i64_id);
        const bits: u6 = @intCast(64 / per_word);
        const mask = (@as(u64, 1) << bits) - 1;
        var v: [4]ids.ValueId = undefined;
        for (v[0..words], 0..) |*o, w| {
            var x: u64 = 0;
            for (0..per_word) |l| x |= (@as(u64, @bitCast(lane_base + @as(i64, @intCast(w * per_word + l)))) & mask) << @intCast(l * bits);
            o.* = try vpre.splat(word_ty, try vpre.constant(i64_id, .{ .int = @as(i64, @bitCast(x)) }));
        }
        // `shuffle` cannot trap, so LICM takes the constant out of an outer loop.
        const join = struct {
            fn f(b: *va.Builder, x: ids.ValueId, y: ids.ValueId, ty: ids.TypeId, lanes: []const u32) Error!ids.ValueId {
                const start = b.func.shuffle_indices.items.len;
                try b.func.shuffle_indices.appendSlice(b.allocator, lanes);
                return b.value(.shuffle, types.TypePool.void_id, &.{ .{ .value = x }, .{ .value = y } }, ty, .{ .shuffle_mask = .{ .start = @intCast(start), .len = @intCast(lanes.len) } });
            }
        }.f;
        const all = if (words == 2) try join(vpre, v[0], v[1], word_ty, &.{ 0, 3 }) else blk: {
            const lo = try join(vpre, v[0], v[1], word_ty, &.{ 0, 5, 2, 7 });
            const hi = try join(vpre, v[2], v[3], word_ty, &.{ 0, 5, 2, 7 });
            break :blk try join(vpre, lo, hi, word_ty, &.{ 0, 1, 6, 7 });
        };
        return vpre.value(.bitcast, vec_ty, &.{.{ .value = all }}, vec_ty, .none);
    }
    const c0 = try vpre.constant(elem_ty, .{ .int = lane_base });
    var v = try vpre.splat(vec_ty, c0);
    var lane: u32 = 1;
    while (lane < vf) : (lane += 1) {
        const cl = try vpre.constant(elem_ty, .{ .int = lane_base + @as(i64, lane) });
        v = try vpre.value(.insertlane, types.TypePool.void_id, &.{ .{ .value = v }, .{ .value = cl }, .{ .literal = .{ .int = lane } } }, vec_ty, .none);
    }
    return v;
}

const IvVecKey = struct {
    op: ?opcodes.Opcode,
    dst_ty: u32,
};

const IvVecInfo = struct {
    dst_ty: ids.TypeId,
    vec_ty: ids.TypeId,
    steps: [4]ids.ValueId,
};

/// Whether the block stores a result that a backend has to canonicalize (HIR §5.2) first.
fn storesArithFp(func: *const module_mod.Function, b: ids.BlockId) bool {
    for (func.blocks.items[b.toIndex().?].insts.items) |iid| {
        if (!func.insts.items[iid.toIndex().?].alive or va.opcodeOf(func, iid) != .store) continue;
        var os: [4]Operand = undefined;
        const ops = va.instOps(func, iid, &os) orelse continue;
        if (ops.len < 2 or ops[1] != .value) continue;
        const d = va.defInst(func, ops[1].value) orelse continue;
        if (fp_canon.producesArithNan(va.opcodeOf(func, d) orelse continue)) return true;
    }
    return false;
}

fn emitBodyCopies(
    ctx: *Ctx,
    plan: *const Plan,
    vpre: *va.Builder,
    vb: *va.Builder,
    inv_cache: *std.AutoHashMapUnmanaged(u32, ids.ValueId),
    iv_vec_map: *const std.AutoHashMapUnmanaged(IvVecKey, IvVecInfo),
    cur_vi: ids.ValueId,
    cur_vaccs: []const ids.ValueId,
    n_copies: u32,
    acc_next: *std.ArrayList(Operand),
    /// Where a trip goes on that would convert a value out of range, before it stores (`Plan.checks`).
    bail: ids.BlockId,
) Error!void {
    const control = ctx.func.work_loc;
    defer ctx.func.work_loc = control;
    if (plan.int != null) return int_mod.emitCopies(ctx, plan, vpre, vb, inv_cache, cur_vi, cur_vaccs, n_copies, acc_next);
    if (plan.mixed) return emitMixedCopies(ctx, plan, vpre, vb, inv_cache, cur_vi, n_copies);
    const allocator = ctx.allocator;
    const mod = ctx.mod;
    const func = ctx.func;
    const b = plan.body;
    const vf = plan.vf;
    const iv_ty = plan.iv.ty;
    const n_body = func.blocks.items[b.toIndex().?].insts.items.len - 1;

    var vmap: std.AutoHashMapUnmanaged(u32, ids.ValueId) = .empty;
    defer vmap.deinit(allocator);
    var splat_bases: std.AutoHashMapUnmanaged(IvVecKey, ids.ValueId) = .empty;
    defer splat_bases.deinit(allocator);

    var iv_it = iv_vec_map.iterator();
    while (iv_it.next()) |entry| {
        const key = entry.key_ptr.*;
        const info = entry.value_ptr.*;
        const base_s: ids.ValueId = if (key.op) |cop|
            try vb.value(cop, info.dst_ty, &.{.{ .value = cur_vi }}, info.dst_ty, .none)
        else
            cur_vi;
        try splat_bases.put(allocator, key, try vb.splat(info.vec_ty, base_s));
    }

    try acc_next.resize(allocator, plan.reductions.items.len * n_copies);
    // P6.R2: with the stores last, the NaN tests of all copies' stored values can share compares.
    const sink = plan.checks > 0 or (n_copies > 1 and plan.sink_stores and ctx.target.arch == .x86_64 and storesArithFp(func, b));
    // The largest magnitude of all lanes that convert to an integer; a NaN stays one.
    // On x86-64 it is a `bool`: whether every lane is small enough.
    var largest: ?ids.ValueId = null;
    // P6.U1: what the `fptosi` results of this copy were before they became integers.
    var truncs: std.AutoHashMapUnmanaged(u32, ids.ValueId) = .empty;
    defer truncs.deinit(allocator);
    var sunk: std.ArrayList(struct { addr: ids.ValueId, val: ids.ValueId, ma: module_mod.MemAttrs }) = .empty;
    defer sunk.deinit(allocator);

    for (0..n_copies) |u| {
        for (plan.reductions.items, 0..) |r, ri| try vmap.put(allocator, @intCast(r.param.toIndex().?), cur_vaccs[ri * n_copies + u]);
        if (plan.iv_direct_ty) |dty| {
            const key: IvVecKey = .{ .op = null, .dst_ty = dty.raw() };
            const info = iv_vec_map.get(key).?;
            const v_iv = try vb.binop(.add, .{ .value = splat_bases.get(key).? }, .{ .value = info.steps[u] }, info.vec_ty);
            try vmap.put(allocator, @intCast(plan.iv.param.toIndex().?), v_iv);
        }
        const lane_base: i64 = @as(i64, @intCast(u)) * vf;
        var k: usize = 0;
        while (k < n_body) : (k += 1) {
            const iid = func.blocks.items[b.toIndex().?].insts.items[k];
            func.workFor(iid);
            const ii: u32 = @intCast(iid.toIndex().?);
            if (!func.insts.items[ii].alive) continue;
            if (ids.InstId.eql(iid, plan.iv.inc_inst) or plan.index_off.contains(ii)) continue;
            const op = va.opcodeOf(func, iid).?;
            var os: [4]Operand = undefined;
            const ops_src = va.instOps(func, iid, &os).?;
            var ops_buf: [4]Operand = undefined;
            @memcpy(ops_buf[0..ops_src.len], ops_src);
            const ops = ops_buf[0..ops_src.len];
            if (plan.wide_insts.contains(ii)) continue;
            const wide_ri: ?usize = for (plan.reductions.items, 0..) |r, ri| {
                if (r.wide != null and ids.InstId.eql(r.inst, iid)) break ri;
            } else null;
            if (wide_ri) |ri| {
                const r = plan.reductions.items[ri];
                const w = r.wide.?;
                const vt = try mod.types.internVec(vf, w.elem);
                var src: [2]ids.ValueId = undefined;
                for (w.src[0..w.n], 0..) |o, oi| {
                    src[oi] = (if (o == .value) vmap.get(@intCast(o.value.toIndex().?)) else null) orelse
                        try invariantVector(ctx, vpre, inv_cache, o, w.elem, vt);
                }
                acc_next.items[ri * n_copies + u] = .{ .value = try emitWideSum(ctx, vpre, vb, r, src[0..w.n], cur_vaccs[ri * n_copies + u]) };
                continue;
            }
            switch (op) {
                .const_op, .ptrindex, .ptradd => {},
                .sext, .zext, .trunc => {
                    const cv = plan.iv_convs.get(ii).?;
                    const key: IvVecKey = .{ .op = cv.op, .dst_ty = cv.dst_ty.raw() };
                    const info = iv_vec_map.get(key).?;
                    const v_iv = try vb.binop(.add, .{ .value = splat_bases.get(key).? }, .{ .value = info.steps[u] }, info.vec_ty);
                    try vmap.put(allocator, @intCast(func.instResults(iid).?[0].toIndex().?), v_iv);
                },
                .load, .store => {
                    if (!definedInLoop(func, ops[0].value, plan.header, b)) {
                        const res = func.instResults(iid).?[0];
                        if (u == 0) try vmap.put(allocator, @intCast(res.toIndex().?), try loadSplat(mod, vb, ops[0].value, va.valueType(func, res), vf, va.memAlign(func, iid)));
                        continue;
                    }
                    const ai = va.defInst(func, ops[0].value).?;
                    const info = plan.addr_info.get(@intCast(ai.toIndex().?)).?;
                    const vt = try mod.types.internVec(vf, info.elem_ty);
                    const ma = va.memAlign(func, iid);
                    if (info.stride > 1) {
                        const x = accessOf(plan, iid);
                        if (!groups.leads(plan, x)) continue;
                        const perm: groups.Perm = .init(ctx, plan, vb, plan.elem_bits);
                        var ch: [4]groups.Parts = undefined;
                        if (op == .load) try perm.load(x, cur_vi, @intCast(lane_base), 1, &ch);
                        for (plan.accesses.items) |y| {
                            if (!groups.sameWindow(plan, x, y)) continue;
                            const c = &ch[groups.channel(plan, y)][0];
                            if (op == .load) {
                                try vmap.put(allocator, @intCast(func.instResults(y.inst).?[0].toIndex().?), try perm.cast(c.*, vt));
                                continue;
                            }
                            var ys: [4]Operand = undefined;
                            const v = va.instOps(func, y.inst, &ys).?[1];
                            c.* = vmap.get(@intCast(v.value.toIndex().?)) orelse try invariantVector(ctx, vpre, inv_cache, liftBodyConst(func, v, b), info.elem_ty, vt);
                        }
                        if (op == .store) try perm.store(x, cur_vi, @intCast(lane_base), 1, &ch);
                        continue;
                    }
                    if (info.reverse) {
                        const rev_c: i64 = info.offset - lane_base - @as(i64, vf - 1);
                        const low: Operand = if (info.base_off) |o|
                            .{ .value = try vpre.binop(.add, .{ .value = o }, .{ .literal = .{ .int = rev_c } }, iv_ty) }
                        else
                            .{ .literal = .{ .int = rev_c } };
                        const idx = try vb.binop(.sub, low, .{ .value = cur_vi }, iv_ty);
                        const addr = try vb.value(.ptrindex, info.elem_ty, &.{ .{ .value = info.base }, .{ .value = idx } }, va.valueType(func, ops[0].value), .none);
                        if (op == .store) {
                            const val = vmap.get(@intCast(ops[1].value.toIndex().?)) orelse try invariantVector(ctx, vpre, inv_cache, liftBodyConst(func, ops[1], b), info.elem_ty, vt);
                            if (sink) {
                                try sunk.append(allocator, .{ .addr = addr, .val = val, .ma = ma });
                            } else _ = try vb.emit(.store, types.TypePool.void_id, &.{ .{ .value = addr }, .{ .value = val } }, null, .{ .mem_attrs = ma });
                            continue;
                        }
                        const res = func.instResults(iid).?[0];
                        const raw = try vb.value(.load, vt, &.{.{ .value = addr }}, vt, .{ .mem_attrs = ma });
                        if (plan.down) {
                            try vmap.put(allocator, @intCast(res.toIndex().?), raw);
                            continue;
                        }
                        const start = func.shuffle_indices.items.len;
                        var lane_i: u32 = 0;
                        while (lane_i < vf) : (lane_i += 1) {
                            try func.shuffle_indices.append(allocator, vf - 1 - lane_i);
                        }
                        const vl = try vb.value(.shuffle, types.TypePool.void_id, &.{ .{ .value = raw }, .{ .value = raw } }, vt, .{ .shuffle_mask = .{ .start = @intCast(start), .len = @intCast(vf) } });
                        try vmap.put(allocator, @intCast(res.toIndex().?), vl);
                        continue;
                    }
                    if (info.period != 0) {
                        const addr = try groups.addressIn(vb, accessOf(plan, iid), iv_ty, cur_vi, info.offset + lane_base);
                        const vl = try vb.value(.load, vt, &.{.{ .value = addr }}, vt, .{ .mem_attrs = ma });
                        try vmap.put(allocator, @intCast(func.instResults(iid).?[0].toIndex().?), vl);
                        continue;
                    }
                    const base_vi: ids.ValueId = if (info.base_off) |bo| try vb.binop(.add, .{ .value = bo }, .{ .value = cur_vi }, iv_ty) else cur_vi;
                    const off = info.offset + lane_base;
                    const idx: ids.ValueId = if (off == 0) base_vi else try vb.binop(.add, .{ .value = base_vi }, .{ .literal = .{ .int = off } }, iv_ty);
                    const addr = try vb.value(.ptrindex, info.elem_ty, &.{ .{ .value = info.base }, .{ .value = idx } }, va.valueType(func, ops[0].value), .none);
                    if (op == .load) {
                        const res = func.instResults(iid).?[0];
                        const vl = try vb.value(.load, vt, &.{.{ .value = addr }}, vt, .{ .mem_attrs = ma });
                        try vmap.put(allocator, @intCast(res.toIndex().?), vl);
                    } else {
                        const sv = ops[1].value;
                        const vec_val = vmap.get(@intCast(sv.toIndex().?)) orelse try invariantVector(ctx, vpre, inv_cache, liftBodyConst(func, ops[1], b), info.elem_ty, vt);
                        if (sink) {
                            try sunk.append(allocator, .{ .addr = addr, .val = vec_val, .ma = ma });
                        } else _ = try vb.emit(.store, types.TypePool.void_id, &.{ .{ .value = addr }, .{ .value = vec_val } }, null, .{ .mem_attrs = ma });
                    }
                },
                else => {
                    var mm_idx: ?usize = null;
                    var mm_cmp = false;
                    for (plan.reductions.items, 0..) |r, ri| {
                        if (!r.op.isMinMax()) continue;
                        if (ids.InstId.eql(r.inst, iid)) mm_idx = ri;
                        if (r.cmp) |c| if (ids.InstId.eql(c, iid)) {
                            mm_cmp = true;
                        };
                    }
                    if (mm_cmp) continue;
                    const chain_idx: ?usize = for (plan.reductions.items, 0..) |r, ri| {
                        if (r.op == .chain and ids.InstId.eql(r.inst, iid)) break ri;
                    } else null;
                    if (chain_idx) |ri| {
                        const r = plan.reductions.items[ri];
                        const vt = try mod.types.internVec(vf, r.elem.ty);
                        const other: ids.ValueId = (if (r.other == .value) vmap.get(@intCast(r.other.value.toIndex().?)) else null) orelse
                            try invariantVector(ctx, vpre, inv_cache, liftBodyConst(func, r.other, b), r.elem.ty, vt);
                        const p_first = ops[0] == .value and ids.ValueId.eql(ops[0].value, r.param);
                        // One copy goes on from the result of the one before.
                        var acc = if (u == 0) cur_vaccs[ri * n_copies] else acc_next.items[ri * n_copies + u - 1].value;
                        for (0..vf) |lane| {
                            const x: Operand = .{ .value = try vb.binop(.extractlane, .{ .value = other }, .{ .literal = .{ .int = @intCast(lane) } }, r.elem.ty) };
                            acc = try vb.binop(op, if (p_first) .{ .value = acc } else x, if (p_first) x else .{ .value = acc }, r.elem.ty);
                        }
                        acc_next.items[ri * n_copies + u] = .{ .value = acc };
                        continue;
                    }
                    if (mm_idx) |ri| {
                        const r = plan.reductions.items[ri];
                        const vt = try mod.types.internVec(vf, r.elem.ty);
                        const other: ids.ValueId = (if (r.other == .value) vmap.get(@intCast(r.other.value.toIndex().?)) else null) orelse
                            try invariantVector(ctx, vpre, inv_cache, liftBodyConst(func, r.other, b), r.elem.ty, vt);
                        const acc = cur_vaccs[ri * n_copies + u];
                        acc_next.items[ri * n_copies + u] = .{ .value = try emitCombine(vb, r.op, .{ .value = acc }, .{ .value = other }, vt, vf) };
                        continue;
                    }
                    var cond_ri: ?usize = null;
                    for (plan.reductions.items, 0..) |r, ri| {
                        if (r.cond_sel) |csel| {
                            if (ids.InstId.eql(csel, iid)) cond_ri = ri;
                        }
                    }
                    if (cond_ri != null) continue;
                    if (isConversion(op)) {
                        const res = func.instResults(iid).?[0];
                        const from = va.valueType(func, ops[0].value);
                        const src_vt = try mod.types.internVec(vf, from);
                        const vt = try mod.types.internVec(vf, va.valueType(func, res));
                        const src = vmap.get(@intCast(ops[0].value.toIndex().?)) orelse try invariantVector(ctx, vpre, inv_cache, ops[0], from, src_vt);
                        if (op == .fptosi) {
                            const size = try vb.value(.fabs, types.TypePool.void_id, &.{.{ .value = src }}, src_vt, .none);
                            if (ctx.target.arch == .x86_64) {
                                const mt = try mod.types.internVec(vf, types.TypePool.bool_id);
                                const limit = try vpre.splat(src_vt, try vpre.constant(from, .{ .float_f64 = conversionLimit(ctx, plan.elem_bits) }));
                                const lanes = try vb.binop(.fcmp_olt, .{ .value = size }, .{ .value = limit }, mt);
                                const fits = try vb.value(.reduce_all, types.TypePool.void_id, &.{.{ .value = lanes }}, types.TypePool.bool_id, .none);
                                largest = if (largest) |l| try vb.binop(.bit_and, .{ .value = l }, .{ .value = fits }, types.TypePool.bool_id) else fits;
                            } else largest = if (largest) |l| try vb.binop(.fmax, .{ .value = l }, .{ .value = size }, src_vt) else size;
                        }
                        if (ctx.target.arch == .x86_64 and plan.elem_bits == 64) {
                            const f64_ty = types.TypePool.f64_id;
                            if (op == .sitofp) {
                                // Adding zero turns the -0 of a small negative number into the integer's 0.
                                const zero = try vpre.splat(vt, try vpre.constant(f64_ty, .{ .float_f64 = 0 }));
                                const t = truncs.get(@intCast(ops[0].value.toIndex().?)).?;
                                try vmap.put(allocator, @intCast(res.toIndex().?), try vb.binop(.fadd, .{ .value = t }, .{ .value = zero }, vt));
                                continue;
                            }
                            const magic: f64 = 0x1.8p52;
                            const add = try vpre.splat(src_vt, try vpre.constant(f64_ty, .{ .float_f64 = magic }));
                            const sub = try vpre.splat(vt, try vpre.constant(va.valueType(func, res), .{ .int = @as(i64, @bitCast(magic)) }));
                            const t = try vb.value(.ftrunc, types.TypePool.void_id, &.{.{ .value = src }}, src_vt, .none);
                            try truncs.put(allocator, @intCast(res.toIndex().?), t);
                            const sum = try vb.binop(.fadd, .{ .value = t }, .{ .value = add }, src_vt);
                            const raw = try vb.value(.bitcast, vt, &.{.{ .value = sum }}, vt, .none);
                            try vmap.put(allocator, @intCast(res.toIndex().?), try vb.binop(.sub, .{ .value = raw }, .{ .value = sub }, vt));
                            continue;
                        }
                        try vmap.put(allocator, @intCast(res.toIndex().?), try vb.value(if (op == .fptosi) .fptosi_saturating else op, vt, &.{.{ .value = src }}, vt, .none));
                        continue;
                    }
                    if (isUnary(op)) {
                        const res = func.instResults(iid).?[0];
                        const ety = va.valueType(func, res);
                        const vt = try mod.types.internVec(vf, ety);
                        const src = vmap.get(@intCast(ops[0].value.toIndex().?)) orelse try invariantVector(ctx, vpre, inv_cache, ops[0], ety, vt);
                        try vmap.put(allocator, @intCast(res.toIndex().?), try vb.value(op, types.TypePool.void_id, &.{.{ .value = src }}, vt, .none));
                        continue;
                    }
                    if (maskOp(func, iid) != null) continue;
                    if (isCompare(op) or op == .select) {
                        const res = func.instResults(iid).?[0];
                        const data = if (op == .select) ops[1..] else ops;
                        const data_ty = if (op == .select) va.valueType(func, res) else switch (data[0]) {
                            .value => |v| va.valueType(func, v),
                            .literal => va.valueType(func, data[1].value),
                        };
                        const vt = try mod.types.internVec(vf, data_ty);
                        var dv: [2]Operand = undefined;
                        for (data, 0..) |o, oi| {
                            const mapped: ?ids.ValueId = if (o == .value) vmap.get(@intCast(o.value.toIndex().?)) else null;
                            dv[oi] = .{ .value = mapped orelse try invariantVector(ctx, vpre, inv_cache, liftBodyConst(func, o, b), data_ty, vt) };
                        }
                        const vres = if (op == .select)
                            try emitMaskSelect(vb, ops[0].value, dv[0], dv[1], vt, &vmap, laneMask)
                        else
                            try vb.binop(op, dv[0], dv[1], try mod.types.internVec(vf, types.TypePool.bool_id));
                        try vmap.put(allocator, @intCast(res.toIndex().?), vres);
                        continue;
                    }
                    const lane_op = va.LaneOp.fromOpcode(op).?;
                    const res = func.instResults(iid).?[0];
                    const res_ty = va.valueType(func, res);
                    const vt = try mod.types.internVec(vf, res_ty);
                    var vops: [2]Operand = undefined;
                    for (ops, 0..) |o, oi| {
                        const mapped: ?ids.ValueId = if (o == .value) vmap.get(@intCast(o.value.toIndex().?)) else null;
                        if (mapped) |m| {
                            vops[oi] = .{ .value = m };
                            continue;
                        }
                        vops[oi] = .{ .value = try invariantVector(ctx, vpre, inv_cache, liftBodyConst(func, o, b), res_ty, vt) };
                    }
                    var red_idx: ?usize = null;
                    for (plan.reductions.items, 0..) |r, ri| {
                        if (ids.InstId.eql(r.inst, iid)) red_idx = ri;
                    }
                    if (red_idx) |ri| {
                        const r = plan.reductions.items[ri];
                        if (r.cond_sel != null) {
                            const p_first = ops[0] == .value and ids.ValueId.eql(ops[0].value, r.param);
                            const x = if (p_first) vops[1] else vops[0];
                            const acc = if (p_first) vops[0] else vops[1];
                            const idv: Operand = .{ .value = try invariantVector(ctx, vpre, inv_cache, .{ .literal = va.reductionIdentity(lane_op).? }, res_ty, vt) };
                            const masked: Operand = .{ .value = try emitMaskSelect(vb, r.cond_mask, if (r.cond_true) x else idv, if (r.cond_true) idv else x, vt, &vmap, laneMask) };
                            acc_next.items[ri * n_copies + u] = .{ .value = if (p_first) try vb.binop(lane_op.opcode(), acc, masked, vt) else try vb.binop(lane_op.opcode(), masked, acc, vt) };
                        } else {
                            acc_next.items[ri * n_copies + u] = .{ .value = try vb.binop(lane_op.opcode(), vops[0], vops[1], vt) };
                        }
                    } else {
                        const vres = try vb.binop(lane_op.opcode(), vops[0], vops[1], vt);
                        try vmap.put(allocator, @intCast(res.toIndex().?), vres);
                    }
                },
            }
        }
    }
    if (largest) |l| try emitConversionCheck(ctx, vpre, vb, l, plan.elem_bits, bail);
    for (sunk.items) |st| _ = try vb.emit(.store, types.TypePool.void_id, &.{ .{ .value = st.addr }, .{ .value = st.val } }, null, .{ .mem_attrs = st.ma });
}

/// Leaves to `bail` unless every lane of `largest` is below the first magnitude `fptosi` traps for. The
/// lowest integer itself also leaves: the scalar loop converts it.
fn emitConversionCheck(ctx: *Ctx, vpre: *va.Builder, vb: *va.Builder, largest: ids.ValueId, bits: u16, bail: ids.BlockId) Error!void {
    const T = types.TypePool;
    const ty = if (bits == 64) T.f64_id else T.f32_id;
    if (ctx.target.arch == .x86_64) {
        // `largest` says whether every lane is small enough.
        const next = try ctx.func.createBlock(ctx.allocator, ctx.mod.ctx.limits);
        try vb.branch(largest, next, &.{}, bail, &.{});
        vb.block = next;
        return;
    }
    const top = try vb.value(.reduce_fmax, T.void_id, &.{.{ .value = largest }}, ty, .none);
    const limit = try vpre.constant(ty, .{ .float_f64 = conversionLimit(ctx, bits) });
    const fits = try vb.binop(.fcmp_olt, .{ .value = top }, .{ .value = limit }, T.bool_id);
    const rest = try ctx.func.createBlock(ctx.allocator, ctx.mod.ctx.limits);
    try vb.branch(fits, rest, &.{}, bail, &.{});
    vb.block = rest;
}

/// One vector trip of a `Plan.mixed` body: 32-bit values are `vec<4, T>`, 64-bit values are
/// `parts64` vectors of `4 / parts64` lanes.
fn emitMixedCopies(ctx: *Ctx, plan: *const Plan, vpre: *va.Builder, vb: *va.Builder, inv_cache: *std.AutoHashMapUnmanaged(u32, ids.ValueId), cur_vi: ids.ValueId, n_copies: u32) Error!void {
    const func = ctx.func;
    const pool = &ctx.mod.types;
    const T = types.TypePool;
    const Parts = [2]ids.ValueId;
    const M = struct {
        ctx: *Ctx,
        plan: *const Plan,
        vpre: *va.Builder,
        inv_cache: *std.AutoHashMapUnmanaged(u32, ids.ValueId),
        map: std.AutoHashMapUnmanaged(u32, Parts) = .empty,

        fn parts(self: *const @This(), ty: ids.TypeId) u32 {
            return if (va.elemInfo(&self.ctx.mod.types, self.ctx.target, ty).?.bits == 64) self.plan.parts64 else 1;
        }
        fn vecTy(self: *const @This(), ty: ids.TypeId) Error!ids.TypeId {
            return self.ctx.mod.types.internVec(self.plan.vf / self.parts(ty), ty);
        }
        fn get(self: *@This(), o: Operand, ty: ids.TypeId) Error!Parts {
            if (o == .value) if (self.map.get(@intCast(o.value.toIndex().?))) |p| return p;
            const v = try invariantVector(self.ctx, self.vpre, self.inv_cache, liftBodyConst(self.ctx.func, o, self.plan.body), ty, try self.vecTy(ty));
            return .{ v, v };
        }
    };
    var m: M = .{ .ctx = ctx, .plan = plan, .vpre = vpre, .inv_cache = inv_cache };
    defer m.map.deinit(ctx.allocator);
    const shuffle = struct {
        fn f(c: *Ctx, b: *va.Builder, x: ids.ValueId, y: ids.ValueId, lanes: []const u32) Error!ids.ValueId {
            const start = c.func.shuffle_indices.items.len;
            try c.func.shuffle_indices.appendSlice(c.allocator, lanes);
            const ty = try c.mod.types.internVec(@intCast(lanes.len), T.f32_id);
            return b.value(.shuffle, T.void_id, &.{ .{ .value = x }, .{ .value = y } }, ty, .{ .shuffle_mask = .{ .start = @intCast(start), .len = @intCast(lanes.len) } });
        }
    }.f;

    const n_body = func.blocks.items[plan.body.toIndex().?].insts.items.len - 1;
    for (0..n_copies) |u| {
        for (0..n_body) |k| {
            const iid = func.blocks.items[plan.body.toIndex().?].insts.items[k];
            func.workFor(iid);
            const ii: u32 = @intCast(iid.toIndex().?);
            if (!func.insts.items[ii].alive or ids.InstId.eql(iid, plan.iv.inc_inst) or plan.index_off.contains(ii)) continue;
            const op = va.opcodeOf(func, iid).?;
            var os: [4]Operand = undefined;
            var ops_buf: [4]Operand = undefined;
            const ops_src = va.instOps(func, iid, &os).?;
            @memcpy(ops_buf[0..ops_src.len], ops_src);
            const ops = ops_buf[0..ops_src.len];
            var out: Parts = undefined;
            switch (op) {
                .const_op, .ptrindex, .ptradd => continue,
                .load, .store => {
                    if (!definedInLoop(func, ops[0].value, plan.header, plan.body)) {
                        const res = func.instResults(iid).?[0];
                        const ty = va.valueType(func, res);
                        if (u != 0) continue;
                        const v = try loadSplat(ctx.mod, vb, ops[0].value, ty, plan.vf / m.parts(ty), va.memAlign(func, iid));
                        try m.map.put(ctx.allocator, @intCast(res.toIndex().?), .{ v, v });
                        continue;
                    }
                    const info = plan.addr_info.get(@intCast(va.defInst(func, ops[0].value).?.toIndex().?)).?;
                    const vt = try m.vecTy(info.elem_ty);
                    const ma = va.memAlign(func, iid);
                    const addr_ty = va.valueType(func, ops[0].value);
                    const n = m.parts(info.elem_ty);
                    if (info.stride > 1) {
                        const x = accessOf(plan, iid);
                        if (!groups.leads(plan, x)) continue;
                        const perm: groups.Perm = .init(ctx, plan, vb, @intCast(8 * x.size));
                        const first: u32 = @as(u32, @intCast(u)) * plan.vf;
                        var ch: [4]groups.Parts = undefined;
                        if (op == .load) try perm.load(x, cur_vi, first, n, &ch);
                        for (plan.accesses.items) |y| {
                            if (!groups.sameWindow(plan, x, y)) continue;
                            const c = &ch[groups.channel(plan, y)];
                            if (op == .load) {
                                var v: Parts = undefined;
                                for (0..n) |p| v[p] = try perm.cast(c[p], vt);
                                try m.map.put(ctx.allocator, @intCast(func.instResults(y.inst).?[0].toIndex().?), v);
                                continue;
                            }
                            var ys: [4]Operand = undefined;
                            const v = try m.get(va.instOps(func, y.inst, &ys).?[1], info.elem_ty);
                            for (0..n) |p| c[p] = v[p];
                        }
                        if (op == .store) try perm.store(x, cur_vi, first, n, &ch);
                        continue;
                    }
                    const val: Parts = if (op == .store) try m.get(ops[1], info.elem_ty) else undefined;
                    const base = if (info.base_off) |bo| try vb.binop(.add, .{ .value = bo }, .{ .value = cur_vi }, plan.iv.ty) else cur_vi;
                    for (0..n) |p| {
                        const off = info.offset + @as(i64, @intCast(u * plan.vf + p * (plan.vf / n)));
                        const idx = if (off == 0) base else try vb.binop(.add, .{ .value = base }, .{ .literal = .{ .int = off } }, plan.iv.ty);
                        const addr = try vb.value(.ptrindex, info.elem_ty, &.{ .{ .value = info.base }, .{ .value = idx } }, addr_ty, .none);
                        if (op == .load) {
                            out[p] = try vb.value(.load, vt, &.{.{ .value = addr }}, vt, .{ .mem_attrs = ma });
                        } else _ = try vb.emit(.store, T.void_id, &.{ .{ .value = addr }, .{ .value = val[p] } }, null, .{ .mem_attrs = ma });
                    }
                    if (op == .store) continue;
                },
                .fpext => {
                    const x = (try m.get(ops[0], T.f32_id))[0];
                    const vt = try m.vecTy(T.f64_id);
                    for (0..plan.parts64) |p| {
                        const lo: u32 = @intCast(2 * p);
                        const src = if (plan.parts64 == 1) x else try shuffle(ctx, vb, x, x, &.{ lo, lo + 1 });
                        out[p] = try vb.value(.fpext, vt, &.{.{ .value = src }}, vt, .none);
                    }
                },
                .fptrunc => {
                    const x = try m.get(ops[0], T.f64_id);
                    const vt = try pool.internVec(plan.vf / plan.parts64, T.f32_id);
                    for (0..plan.parts64) |p| out[p] = try vb.value(.fptrunc, vt, &.{.{ .value = x[p] }}, vt, .none);
                    if (plan.parts64 == 2) out[0] = try shuffle(ctx, vb, out[0], out[1], &.{ 0, 1, 2, 3 });
                },
                else => {
                    const ty = va.valueType(func, func.instResults(iid).?[0]);
                    const vt = try m.vecTy(ty);
                    const a = try m.get(ops[0], ty);
                    if (isUnary(op)) {
                        for (0..m.parts(ty)) |p| out[p] = try vb.value(op, T.void_id, &.{.{ .value = a[p] }}, vt, .none);
                    } else {
                        const b = try m.get(ops[1], ty);
                        for (0..m.parts(ty)) |p| out[p] = try vb.binop(op, .{ .value = a[p] }, .{ .value = b[p] }, vt);
                    }
                },
            }
            try m.map.put(ctx.allocator, @intCast(func.instResults(iid).?[0].toIndex().?), out);
        }
    }
}

fn emitHorizontalExit(
    allocator: std.mem.Allocator,
    func: *module_mod.Function,
    plan: *const Plan,
    ex: *va.Builder,
    exit_vi: ids.ValueId,
    final_vaccs: []const ids.ValueId,
    pre_args: []const Operand,
) Error!void {
    const h = plan.header;
    var h_args: std.ArrayList(Operand) = .empty;
    defer h_args.deinit(allocator);
    try h_args.resize(allocator, func.blocks.items[h.toIndex().?].params.items.len);
    h_args.items[plan.iv.param_idx] = .{ .value = exit_vi };
    for (plan.reductions.items, 0..) |r, ri| {
        const vacc = final_vaccs[ri];
        if (r.op == .chain) {
            h_args.items[r.param_idx] = .{ .value = vacc };
            continue;
        }
        const folded: ids.ValueId = if (r.acc) |a| blk: {
            const x = try ex.value(a.op.reduceOpcode().?, types.TypePool.void_id, &.{.{ .value = vacc }}, a.ty, .none);
            break :blk try ex.value(if (a.signed) .sext else .zext, r.elem.ty, &.{.{ .value = x }}, r.elem.ty, .none);
        } else if (r.op.reduceOpcode()) |rop|
            try ex.value(rop, types.TypePool.void_id, &.{.{ .value = vacc }}, r.elem.ty, .none)
        else blk: {
            var cur = try ex.binop(.extractlane, .{ .value = vacc }, .{ .literal = .{ .int = 0 } }, r.elem.ty);
            var lane: u32 = 1;
            while (lane < plan.accLanes(r)) : (lane += 1) {
                const e = try ex.binop(.extractlane, .{ .value = vacc }, .{ .literal = .{ .int = lane } }, r.elem.ty);
                cur = try ex.binop(r.op.opcode(), .{ .value = cur }, .{ .value = e }, r.elem.ty);
            }
            break :blk cur;
        };
        const init_op = pre_args[r.param_idx];
        if (r.acc == null and (r.op.startsFromValue() or (r.op == .add or r.op == .bit_xor) and va.constIntOperand(func, init_op) == 0)) {
            h_args.items[r.param_idx] = .{ .value = folded };
            continue;
        }
        const init_v: Operand = if (init_op == .literal) .{ .value = try ex.constant(r.elem.ty, init_op.literal) } else init_op;
        const combined = try emitCombine(ex, r.op, init_v, .{ .value = folded }, r.elem.ty, null);
        // Not the identity of the type: the accumulator counts only if a vector trip ran.
        if (r.op == .fmin or r.op == .fmax or r.acc != null) {
            const ran = try ex.binop(.icmp_ne, .{ .value = exit_vi }, pre_args[plan.iv.param_idx], types.TypePool.bool_id);
            h_args.items[r.param_idx] = .{ .value = try ex.value(.select, types.TypePool.void_id, &.{ .{ .value = ran }, .{ .value = combined }, init_v }, r.elem.ty, .none) };
        } else h_args.items[r.param_idx] = .{ .value = combined };
    }
    try ex.jump(h, h_args.items);
}

/// The value `i` must be below for `trip` more iterations: `sat(bound - (trip - 1 + reserve))`,
/// computed here for a constant bound that is small and not negative. A loop that counts from zero
/// in steps of `trip` (a power of two) ends at the last multiple of it, `bound & -trip`, instead:
/// one operation for three to five. A negative bound stays negative.
fn tripLimit(func: *const module_mod.Function, vpre: *va.Builder, plan: *const Plan, sat_op: opcodes.Opcode, bound: Operand, init: Operand, trip: i64, multiple: bool) Error!ids.ValueId {
    const k = trip - 1 + plan.reserve;
    if (va.constIntOperand(func, plan.iv.bound)) |n| if (n >= 0 and n <= std.math.maxInt(i32)) {
        return vpre.constant(plan.iv.ty, .{ .int = if (plan.iv.signed) n - k else @max(0, n - k) });
    };
    if (multiple and plan.reserve == 0 and va.constIntOperand(func, init) == 0 and std.math.isPowerOfTwo(trip))
        return vpre.binop(.bit_and, bound, .{ .literal = .{ .int = -trip } }, plan.iv.ty);
    return vpre.binop(sat_op, bound, .{ .literal = .{ .int = k } }, plan.iv.ty);
}

/// Whether the rest of the loop is worth one overlapping vector trip: long vectors, and a trip count
/// that is not known to leave nothing or to be below one vector.
fn hasOverlapTail(func: *const module_mod.Function, plan: *const Plan, pre_args: []const Operand) bool {
    if (!plan.repeatable or plan.vf < 8) return false;
    if (func.blocks.items[plan.header.toIndex().?].params.items.len != 1) return false;
    const init = va.constIntOperand(func, pre_args[plan.iv.param_idx]) orelse return true;
    const n = va.constIntOperand(func, plan.iv.bound) orelse return true;
    const trips = @as(i128, n) - init - plan.reserve;
    return trips >= plan.vf and @rem(trips, @as(i128, plan.vf)) != 0;
}

/// Whether the trip count is known and the vector trips cover all of it, so that they leave with the
/// induction variable equal to its bound.
fn coversTrips(func: *const module_mod.Function, plan: *const Plan) bool {
    const max = std.math.maxInt(i32);
    if (plan.reserve != 0 or plan.checks != 0) return false;
    const init = va.constIntOperand(func, plan.pre_args[plan.iv.param_idx]) orelse return false;
    const n = va.constIntOperand(func, plan.iv.bound) orelse return false;
    return init >= 0 and n >= init and n <= max and @rem(n - init, @as(i64, plan.vf)) == 0;
}

/// A vector loop that covers every trip: `from` jumps to the header of the scalar loop, whose test fails.
pub const FullExit = struct { from: ids.BlockId, header: ids.BlockId, body: ids.BlockId, guarded: bool };

/// Lets the vector loops of `exits` continue behind their scalar loops, and removes scalar loops that
/// nothing enters any more. Runs after all loops are vectorized: until then a scalar loop's exit edge
/// is the only entry of the next loop's preheader.
pub fn skipScalarLoops(allocator: std.mem.Allocator, func: *module_mod.Function, exits: []const FullExit) Error!void {
    var args: std.ArrayList(Operand) = .empty;
    defer args.deinit(allocator);
    for (exits) |x| {
        const h_term = terminator(func, x.header) orelse continue;
        const jump = terminator(func, x.from) orelse continue;
        const leave = func.instExtra(h_term).?.branch.else_edge;
        const vals = func.instExtra(jump).?.jump.args;
        const params = func.blocks.items[x.header.toIndex().?].params.items;
        // A scalar loop that stays reaches the exit as well: its values may be used only by its edge.
        if (x.guarded and try usedOutside(allocator, func, params, x)) continue;
        args.clearRetainingCapacity();
        for (leave.args.slice(Operand, func.edge_arg_pool.items)) |a| {
            const k = for (params, 0..) |p, k| {
                if (a == .value and ids.ValueId.eql(a.value, p)) break k;
            } else null;
            try args.append(allocator, if (k) |i| func.edge_arg_pool.items[vals.start + i] else a);
        }
        const span = try func.appendEdgeArgs(allocator, args.items);
        func.inst_extras.items[jump.toIndex().?] = .{ .jump = .{ .target = leave.target, .args = span } };
        if (x.guarded) continue;
        for ([_]ids.BlockId{ x.header, x.body }) |b| {
            const blk = &func.blocks.items[b.toIndex().?];
            for (blk.insts.items) |iid| func.insts.items[iid.toIndex().?].alive = false;
            blk.insts.clearRetainingCapacity();
            blk.alive = false;
        }
        for (params, 0..) |p, k| _ = use_def_mod.replaceAllUses(func, p, func.edge_arg_pool.items[vals.start + k].value);
        func.blocks.items[x.header.toIndex().?].params.clearRetainingCapacity();
    }
}

fn usedOutside(allocator: std.mem.Allocator, func: *const module_mod.Function, params: []const ids.ValueId, x: FullExit) Error!bool {
    var ud = try use_def_mod.UseDefAnalysis.compute(allocator, func);
    defer ud.deinit(allocator);
    for (params) |p| for (ud.usesOf(p)) |u| {
        const b = func.insts.items[u.inst.toIndex().?].block;
        if (!ids.BlockId.eql(b, x.header) and !ids.BlockId.eql(b, x.body)) return true;
    };
    return false;
}

/// Emits the vector loop; returns the block that enters the scalar loop behind it.
fn emit(ctx: *Ctx, plan: *const Plan) Error!ids.BlockId {
    const allocator = ctx.allocator;
    const mod = ctx.mod;
    const func = ctx.func;
    const limits = mod.ctx.limits;
    const h = plan.header;
    const vf = plan.vf;
    const ic = plan.ic;
    const iv_ty = plan.iv.ty;

    // The control of the new loops belongs to the test of the old one.
    const head = func.blocks.items[h.toIndex().?].insts.items;
    func.workFor(head[head.len - 1]);
    defer func.work_loc = 0;

    // P6.Y3: too few iterations for one vector go straight to the scalar loop. They would otherwise
    // set up the constants and accumulators, and fold those behind the loop, for nothing.
    const check = plan.reductions.items.len != 0 and !ctx.opts.reading_loops_only and
        (va.constIntOperand(func, plan.pre_args[plan.iv.param_idx]) == null or va.constIntOperand(func, plan.iv.bound) == null);
    const first_id: ids.BlockId = if (check) try func.createBlock(allocator, limits) else .invalid;
    const vpre_id = try func.createBlock(allocator, limits);
    const vh_id = try func.createBlock(allocator, limits);
    const vb_id = try func.createBlock(allocator, limits);
    const vx_id = try func.createBlock(allocator, limits);

    const vi = try func.addBlockParam(allocator, vh_id, iv_ty, &mod.types, limits);
    var vaccs: std.ArrayList(ids.ValueId) = .empty;
    defer vaccs.deinit(allocator);
    for (plan.reductions.items) |r| {
        const vt = try plan.accVec(&mod.types, r);
        if (r.op == .chain) {
            // All copies share it.
            try vaccs.appendNTimes(allocator, try func.addBlockParam(allocator, vh_id, vt, &mod.types, limits), ic);
        } else for (0..ic) |_| try vaccs.append(allocator, try func.addBlockParam(allocator, vh_id, vt, &mod.types, limits));
    }

    const pre_args = try allocator.dupe(Operand, plan.pre_args);
    defer allocator.free(pre_args);

    var vpre: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = vpre_id };
    var vh: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = vh_id };
    var vb: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = vb_id };
    var vx: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = vx_id };

    var inv_cache: std.AutoHashMapUnmanaged(u32, ids.ValueId) = .empty;
    defer inv_cache.deinit(allocator);

    var acc_init: std.ArrayList(Operand) = .empty;
    defer acc_init.deinit(allocator);
    for (plan.reductions.items) |r| {
        const vt = try plan.accVec(&mod.types, r);
        if (r.op == .chain) {
            const start = pre_args[r.param_idx];
            try acc_init.append(allocator, if (start == .literal) .{ .value = try vpre.constant(vt, start.literal) } else start);
            continue;
        }
        const idc = if (r.acc) |a| try vpre.constant(a.ty, a.op.identity(a.bits)) else if (r.op.startsFromValue()) switch (pre_args[r.param_idx]) {
            .value => |v| v,
            .literal => |l| try vpre.constant(r.elem.ty, l),
        } else try vpre.constant(r.elem.ty, r.op.identity(r.elem.bits));
        const ident = try vpre.splat(vt, idc);
        for (0..ic) |_| try acc_init.append(allocator, .{ .value = ident });
    }

    const bound: Operand = switch (plan.iv.bound) {
        .value => plan.iv.bound,
        .literal => |l| .{ .value = try vpre.constant(iv_ty, l) },
    };
    // Run a vector trip while `vi + K <= n` over the mathematical integers (`K = vf * ic`), i.e.
    // `vi < n` and at least `K` elements remain. That is `vi < sat(n - (K-1))`: exact when the
    // subtraction does not saturate, and unsatisfiable on both sides when it does (`vi <= n - K`
    // would be below the type's minimum). The limit is computed once in `vpre`, so the per-trip
    // guard is a single compare (see `loop_unroll.zig` for the same rewrite).
    const sat_op: opcodes.Opcode = if (plan.iv.signed) .sub_saturating_s else .sub_saturating_u;
    const lt_op: opcodes.Opcode = if (plan.iv.signed) .icmp_slt else .icmp_ult;
    const lim = try tripLimit(func, &vpre, plan, sat_op, bound, pre_args[plan.iv.param_idx], @as(i64, vf) * ic, true);
    // P6.Y2: a trip count of exactly one vector trip needs no loop: the body goes on to `vx`, which
    // then receives the state as parameters of its own.
    const once = plan.reserve == 0 and plan.checks == 0 and once: {
        const lo = va.constIntOperand(func, pre_args[plan.iv.param_idx]) orelse break :once false;
        const hi = va.constIntOperand(func, plan.iv.bound) orelse break :once false;
        break :once lo >= 0 and hi <= std.math.maxInt(i32) and hi - lo == @as(i64, vf) * ic;
    };
    var xi = vi;
    var xaccs = vaccs;
    if (once) {
        if (ctx.opts.one_trip_headers) |set| try set.put(allocator, unroll_mod.skipKey(ctx.func_id.toIndex().?, plan.header), {});
        try vh.jump(vb_id, &.{});
        xaccs = .empty;
        xi = try func.addBlockParam(allocator, vx_id, iv_ty, &mod.types, limits);
        for (vaccs.items, 0..) |v, k| {
            const shared = k % ic != 0 and plan.reductions.items[k / ic].op == .chain;
            try xaccs.append(allocator, if (shared) xaccs.items[k - 1] else try func.addBlockParam(allocator, vx_id, va.valueType(func, v), &mod.types, limits));
        }
    } else {
        const c_run = try vh.binop(lt_op, .{ .value = vi }, .{ .value = lim }, types.TypePool.bool_id);
        try vh.branch(c_run, vb_id, &.{}, vx_id, &.{});
    }
    defer if (once) xaccs.deinit(allocator);

    // Precompute hoisted step vectors in `vpre` (dominates both main loop and vector epilogue).
    var iv_vec_map: std.AutoHashMapUnmanaged(IvVecKey, IvVecInfo) = .empty;
    defer iv_vec_map.deinit(allocator);
    if (plan.iv_direct_ty) |dty| {
        const vt = try mod.types.internVec(vf, dty);
        var info: IvVecInfo = .{ .dst_ty = dty, .vec_ty = vt, .steps = undefined };
        for (0..ic) |u| info.steps[u] = try buildStepVec(&vpre, ctx.target, dty, vt, vf, @as(i64, @intCast(u)) * vf);
        try iv_vec_map.put(allocator, .{ .op = null, .dst_ty = dty.raw() }, info);
    }
    var conv_it = plan.iv_convs.valueIterator();
    while (conv_it.next()) |cv| {
        const key: IvVecKey = .{ .op = cv.op, .dst_ty = cv.dst_ty.raw() };
        if (iv_vec_map.contains(key)) continue;
        const vt = try mod.types.internVec(vf, cv.dst_ty);
        var info: IvVecInfo = .{ .dst_ty = cv.dst_ty, .vec_ty = vt, .steps = undefined };
        for (0..ic) |u| info.steps[u] = try buildStepVec(&vpre, ctx.target, cv.dst_ty, vt, vf, @as(i64, @intCast(u)) * vf);
        try iv_vec_map.put(allocator, key, info);
    }

    var acc_next: std.ArrayList(Operand) = .empty;
    defer acc_next.deinit(allocator);
    try emitBodyCopies(ctx, plan, &vpre, &vb, &inv_cache, &iv_vec_map, vi, vaccs.items, ic, &acc_next, vx_id);

    const vni = try vb.binop(.add, .{ .value = vi }, .{ .literal = .{ .int = @as(i64, vf) * ic } }, iv_ty);
    var vb_args: std.ArrayList(Operand) = .empty;
    defer vb_args.deinit(allocator);
    try vb_args.append(allocator, .{ .value = vni });
    for (acc_next.items, 0..) |a, k| {
        if (plan.reductions.items[k / ic].op != .chain or k % ic == ic - 1) try vb_args.append(allocator, a);
    }
    try vb.jump(if (once) vx_id else vh_id, vb_args.items);

    var folded_vaccs: std.ArrayList(ids.ValueId) = .empty;
    defer folded_vaccs.deinit(allocator);
    for (plan.reductions.items, 0..) |r, ri| {
        var vacc = xaccs.items[ri * ic];
        if (r.op != .chain) for (1..ic) |u| {
            vacc = try emitCombine(&vx, if (r.acc) |a| a.op else r.op, .{ .value = vacc }, .{ .value = xaccs.items[ri * ic + u] }, va.valueType(func, vacc), plan.accLanes(r));
        };
        try folded_vaccs.append(allocator, vacc);
    }

    var need_vec_epilogue = ic > 1;
    var last = vx_id;
    if (need_vec_epilogue) {
        if (va.constIntOperand(func, pre_args[plan.iv.param_idx])) |init_c| {
            if (va.constIntOperand(func, plan.iv.bound)) |bound_c| {
                const trip: i128 = @as(i128, bound_c) - @as(i128, init_c);
                if (trip >= 0 and @rem(trip, @as(i128, vf) * ic) < vf) need_vec_epilogue = false;
            }
        }
    }

    const tail = ctx.opts.overlap_tail and hasOverlapTail(func, plan, pre_args);
    const tail_lim: ids.ValueId = if (!tail) .invalid else try tripLimit(func, &vpre, plan, sat_op, bound, pre_args[plan.iv.param_idx], vf, false);
    var tail_from: va.Builder = vx;
    var tail_vi = xi;
    if (!need_vec_epilogue) {
        if (!tail) try emitHorizontalExit(allocator, func, plan, &vx, xi, folded_vaccs.items, pre_args);
    } else {
        // Run an `ic=1` vector epilogue loop on the folded accumulators.
        var eh_args: std.ArrayList(Operand) = .empty;
        defer eh_args.deinit(allocator);
        try eh_args.append(allocator, .{ .value = xi });
        for (folded_vaccs.items) |vacc| try eh_args.append(allocator, .{ .value = vacc });

        const eh_id = try func.createBlock(allocator, limits);
        const eb_id = try func.createBlock(allocator, limits);
        const ex_id = try func.createBlock(allocator, limits);
        last = ex_id;
        try vx.jump(eh_id, eh_args.items);

        const ei = try func.addBlockParam(allocator, eh_id, iv_ty, &mod.types, limits);
        var ep_accs: std.ArrayList(ids.ValueId) = .empty;
        defer ep_accs.deinit(allocator);
        for (plan.reductions.items) |r| {
            const vt = try plan.accVec(&mod.types, r);
            try ep_accs.append(allocator, try func.addBlockParam(allocator, eh_id, vt, &mod.types, limits));
        }

        var eh: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = eh_id };
        var eb: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = eb_id };
        var ex: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = ex_id };

        // Same single-compare guard with `K = vf`; `vpre` dominates the epilogue as well.
        const ep_lim = if (tail) tail_lim else try tripLimit(func, &vpre, plan, sat_op, bound, pre_args[plan.iv.param_idx], vf, true);
        const ep_run = try eh.binop(lt_op, .{ .value = ei }, .{ .value = ep_lim }, types.TypePool.bool_id);
        try eh.branch(ep_run, eb_id, &.{}, ex_id, &.{});

        var ep_next: std.ArrayList(Operand) = .empty;
        defer ep_next.deinit(allocator);
        try emitBodyCopies(ctx, plan, &vpre, &eb, &inv_cache, &iv_vec_map, ei, ep_accs.items, 1, &ep_next, ex_id);

        const eni = try eb.binop(.add, .{ .value = ei }, .{ .literal = .{ .int = @as(i64, vf) } }, iv_ty);
        var eb_args: std.ArrayList(Operand) = .empty;
        defer eb_args.deinit(allocator);
        try eb_args.append(allocator, .{ .value = eni });
        for (ep_next.items) |a| try eb_args.append(allocator, a);
        try eb.jump(eh_id, eb_args.items);

        if (!tail) try emitHorizontalExit(allocator, func, plan, &ex, ei, ep_accs.items, pre_args);
        tail_from = ex;
        tail_vi = ei;
    }
    if (tail) {
        // `tail_lim - 1` starts the last `vf` iterations before the reserve; it is not below the
        // first iteration exactly when a vector trip was possible at all.
        const tb_id = try func.createBlock(allocator, limits);
        var tb: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = tb_id };
        const one: Operand = .{ .literal = .{ .int = 1 } };
        const start = try vpre.binop(.sub, .{ .value = tail_lim }, one, iv_ty);
        const end = try vpre.binop(.add, .{ .value = start }, .{ .literal = .{ .int = vf } }, iv_ty);
        const ran = try vpre.binop(lt_op, pre_args[plan.iv.param_idx], .{ .value = tail_lim }, types.TypePool.bool_id);
        const left = try tail_from.binop(lt_op, .{ .value = tail_vi }, .{ .value = end }, types.TypePool.bool_id);
        const go = try tail_from.binop(.bit_and, .{ .value = ran }, .{ .value = left }, types.TypePool.bool_id);
        // Without reductions the induction variable is the only parameter of the scalar loop.
        try tail_from.branch(go, tb_id, &.{}, h, &.{.{ .value = tail_vi }});
        var none: std.ArrayList(Operand) = .empty;
        defer none.deinit(allocator);
        try emitBodyCopies(ctx, plan, &vpre, &tb, &inv_cache, &iv_vec_map, start, &.{}, 1, &none, .invalid);
        try tb.jump(h, &.{.{ .value = end }});
    }

    // Runtime alias guards: disjoint byte ranges `[base+(init+o)*sz, base+(n+o)*sz)`.
    var vh_args: std.ArrayList(Operand) = .empty;
    defer vh_args.deinit(allocator);
    try vh_args.append(allocator, pre_args[plan.iv.param_idx]);
    for (acc_init.items) |a| try vh_args.append(allocator, a);
    if (plan.guards.items.len > 0) {
        const isz = types.TypePool.isize_id;
        const init_v: ids.ValueId = switch (pre_args[plan.iv.param_idx]) {
            .value => |v| v,
            .literal => |l| try vpre.constant(isz, l),
        };
        const bound_v: ids.ValueId = bound.value;
        // One `ptrtoint` per base and one byte range per (base, offset, size).
        const RangeKey = struct { base: u32, base_off: ?u32, lo: i64, hi: i64, size: u64, stride: u8, period: u32, reverse: bool };
        var addr_cache: std.AutoHashMapUnmanaged(u32, ids.ValueId) = .empty;
        defer addr_cache.deinit(allocator);
        var range_cache: std.AutoHashMapUnmanaged(RangeKey, [2]ids.ValueId) = .empty;
        defer range_cache.deinit(allocator);
        var ok: ?ids.ValueId = null;
        for (plan.guards.items) |g| {
            const pair = [2]Access{ plan.accesses.items[g.a], plan.accesses.items[g.b] };
            const offs = [2][2]i64{ g.off_a, g.off_b };
            if (g.near) {
                // Not `-vf < a - b < 0` in elements, or in the other direction for falling addresses.
                var at: [2]ids.ValueId = undefined;
                for (pair, &at) |acc, *v| {
                    const c: Operand = .{ .literal = .{ .int = acc.offset } };
                    v.* = if (acc.base_off) |o| (if (acc.offset == 0) o else try vpre.binop(.add, .{ .value = o }, c, isz)) else try vpre.constant(isz, c.literal);
                }
                if (pair[0].reverse) std.mem.swap(ids.ValueId, &at[0], &at[1]);
                const by = try vpre.binop(.sub, .{ .value = at[0] }, .{ .value = at[1] }, isz);
                const up = try vpre.binop(.add, .{ .value = by }, .{ .literal = .{ .int = vf - 1 } }, isz);
                const far = try vpre.binop(.icmp_uge, .{ .value = up }, .{ .value = try vpre.constant(isz, .{ .int = vf - 1 }) }, types.TypePool.bool_id);
                ok = if (ok) |prev| try vpre.binop(.bit_and, .{ .value = prev }, .{ .value = far }, types.TypePool.bool_id) else far;
                continue;
            }
            var starts: [2]ids.ValueId = undefined;
            var ends: [2]ids.ValueId = undefined;
            for (pair, 0..) |acc, pi| {
                const key: RangeKey = .{
                    .base = @intCast(acc.base.toIndex().?),
                    .base_off = if (acc.base_off) |o| @intCast(o.toIndex().?) else null,
                    .lo = offs[pi][0],
                    .hi = offs[pi][1],
                    .size = acc.size,
                    .stride = acc.stride,
                    .period = acc.period,
                    .reverse = acc.reverse,
                };
                if (range_cache.get(key)) |r| {
                    starts[pi] = r[0];
                    ends[pi] = r[1];
                    continue;
                }
                const addr = addr_cache.get(key.base) orelse blk: {
                    const a = try vpre.value(.ptrtoint, isz, &.{.{ .value = acc.base }}, isz, .none);
                    try addr_cache.put(allocator, key.base, a);
                    break :blk a;
                };
                // Strided: `[stride*init + o, stride*(n-1) + o + 1)`.
                const st: Operand = .{ .literal = .{ .int = acc.stride } };
                const end_off = if (acc.reverse) offs[pi][1] else offs[pi][1] + 1 - @as(i64, acc.stride);
                // A periodic index stays in `[0, period)`.
                var lo_i = if (acc.period != 0) try vpre.constant(isz, .{ .int = 0 }) else if (acc.stride == 1) init_v else try vpre.binop(.mul, .{ .value = init_v }, st, isz);
                var hi_i = if (acc.period != 0) try vpre.constant(isz, .{ .int = acc.period }) else if (acc.stride == 1) bound_v else try vpre.binop(.mul, .{ .value = bound_v }, st, isz);
                if (acc.reverse) {
                    // `[o - (n - 1), o - init + 1)`.
                    lo_i = try vpre.binop(.sub, .{ .literal = .{ .int = 1 } }, .{ .value = bound_v }, isz);
                    hi_i = try vpre.binop(.sub, .{ .literal = .{ .int = 1 } }, .{ .value = init_v }, isz);
                }
                if (offs[pi][0] != 0) lo_i = try vpre.binop(.add, .{ .value = lo_i }, .{ .literal = .{ .int = offs[pi][0] } }, isz);
                if (end_off != 0) hi_i = try vpre.binop(.add, .{ .value = hi_i }, .{ .literal = .{ .int = end_off } }, isz);
                if (acc.base_off) |o| {
                    lo_i = try vpre.binop(.add, .{ .value = lo_i }, .{ .value = o }, isz);
                    hi_i = try vpre.binop(.add, .{ .value = hi_i }, .{ .value = o }, isz);
                }
                const lo_b = if (acc.size == 1) lo_i else try vpre.binop(.mul, .{ .value = lo_i }, .{ .literal = .{ .int = @intCast(acc.size) } }, isz);
                const hi_b = if (acc.size == 1) hi_i else try vpre.binop(.mul, .{ .value = hi_i }, .{ .literal = .{ .int = @intCast(acc.size) } }, isz);
                starts[pi] = try vpre.binop(.add, .{ .value = addr }, .{ .value = lo_b }, isz);
                ends[pi] = try vpre.binop(.add, .{ .value = addr }, .{ .value = hi_b }, isz);
                try range_cache.put(allocator, key, .{ starts[pi], ends[pi] });
            }
            const d0 = try vpre.binop(.icmp_ule, .{ .value = ends[0] }, .{ .value = starts[1] }, types.TypePool.bool_id);
            const d1 = try vpre.binop(.icmp_ule, .{ .value = ends[1] }, .{ .value = starts[0] }, types.TypePool.bool_id);
            const disj = try vpre.binop(.bit_or, .{ .value = d0 }, .{ .value = d1 }, types.TypePool.bool_id);
            ok = if (ok) |prev| try vpre.binop(.bit_and, .{ .value = prev }, .{ .value = disj }, types.TypePool.bool_id) else disj;
        }
        try vpre.branch(ok.?, vh_id, vh_args.items, h, pre_args);
    } else {
        try vpre.jump(vh_id, vh_args.items);
    }

    if (check) {
        var first: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = first_id };
        const end: Operand = switch (plan.iv.bound) {
            .value => plan.iv.bound,
            .literal => |l| .{ .value = try first.constant(iv_ty, l) },
        };
        const init = pre_args[plan.iv.param_idx];
        const least = try tripLimit(func, &first, plan, sat_op, end, init, vf, true);
        const enough = try first.binop(lt_op, init, .{ .value = least }, types.TypePool.bool_id);
        try first.branch(enough, vpre_id, &.{}, h, pre_args);
    }
    // Redirect the preheader to the vector preheader.
    func.inst_extras.items[plan.pre_term.toIndex().?] = .{ .jump = .{ .target = if (check) first_id else vpre_id } };
    return last;
}

/// Vectorizes eligible loops of `func_id`. Returns the number of loops transformed. On any
/// rejection the function is left untouched and a `missed` remark records the reason.
pub fn run(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func_id: ids.FuncId,
    target: target_mod.Target,
    cm: cost_mod.VectorCostModel,
    opts: Options,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) Error!u32 {
    const f_idx = func_id.toIndex() orelse return error.InvalidFunction;
    var done_headers: std.AutoHashMapUnmanaged(u32, void) = .empty;
    defer done_headers.deinit(allocator);
    var transformed: u32 = 0;
    var simplified = false;
    // P6.Z1: the function before the body of loop `converted` lost its branches, which it gets back
    // if it stays scalar. Only for loops that run slower without them.
    var before: ?module_mod.Function = null;
    var converted: u32 = undefined;
    defer if (before) |*f| f.deinit(allocator);
    var full_exits: std.ArrayList(FullExit) = .empty;
    defer full_exits.deinit(allocator);

    outer: while (!budget.exhausted) {
        const func = &mod.functions.items[f_idx];
        if (func.is_declaration) return 0;
        var cfg = try cfg_mod.CfgAnalysis.compute(allocator, func);
        defer cfg.deinit(allocator);
        var li = try loops_mod.LoopInfo.compute(allocator, func, &cfg);
        defer li.deinit(allocator);
        if (li.skipped_irreducible) {
            if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = func_id, .kind = .missed, .reason = "missed: irreducible CFG skipped safely" });
            return transformed;
        }
        // M05P/P4.1 loop simplification, once per function: loops entered from a two-way branch
        // get a dedicated preheader before any analysis.
        if (!simplified) {
            simplified = true;
            if ((try loops_mod.insertMissingPreheaders(allocator, mod, func, &cfg, &li)) > 0) continue :outer;
        }
        var ud = try use_def_mod.UseDefAnalysis.compute(allocator, func);
        defer ud.deinit(allocator);
        var aa = try alias_mod.AliasAnalysis.compute(allocator, mod, func_id, &ud, target);
        defer aa.deinit(allocator);
        try aa.findCounters(allocator, mod, func, &cfg);

        for (li.loops) |lp| {
            const hk: u32 = @intCast(lp.header.toIndex().?);
            if (done_headers.contains(hk)) continue;
            // The converted loop comes first in the round after its conversion. Should another one
            // come first, the conversion stands: the copy would undo that loop's changes as well.
            if (before != null and converted != hk) {
                before.?.deinit(allocator);
                before = null;
            }
            try done_headers.put(allocator, hk, {});
            if (!budget.consumeVisit(@max(1, lp.body_blocks.len))) break :outer;

            if (opts.count_down and before == null and downward(func, &ud, lp)) {
                before = try func.clone(allocator);
                converted = hk;
                try countUp(allocator, mod, func, lp);
                if (!budget.consumeRewrite(1)) break :outer;
                _ = done_headers.remove(hk);
                _ = mod.bumpRevision();
                continue :outer;
            }
            if (opts.if_convert and lp.body_blocks.len > 2 and canonicalHeader(func, lp.header)) {
                if (try if_convert_mod.convertLoop(allocator, mod, func, &cfg, lp, .{ .cond_stores = opts.min_gain == null }, &before)) {
                    converted = hk;
                    if (!budget.consumeRewrite(1)) break :outer;
                    // Analyse the now single-block body in the next round.
                    _ = done_headers.remove(hk);
                    if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = func_id, .kind = .applied, .reason = "if-converted loop body (speculated arms, selects)" });
                    continue :outer;
                }
            }
            if (canonicalHeader(func, lp.header) and try addNegated(allocator, mod, func, &ud, lp)) {
                _ = done_headers.remove(hk);
                _ = mod.bumpRevision();
                continue :outer;
            }
            var ctx: Ctx = .{
                .allocator = allocator,
                .mod = mod,
                .func = func,
                .func_id = func_id,
                .target = target,
                .cm = cm,
                .opts = opts,
                .ud = &ud,
                .aa = &aa,
            };
            // Widest legal and profitable width first (AVX2: 256, then 128 bits); the reported miss
            // is the reason at the widest width.
            var plan: Plan = .{ .header = lp.header, .body = lp.header, .pre = lp.header, .pre_term = .invalid, .iv = undefined, .pre_args = &.{} };
            defer plan.deinit(allocator);
            var first_why: ?Reject = if (cm.widths().len == 0) .no_simd else null;
            var found = false;
            for (cm.widths()) |w| {
                plan.deinit(allocator);
                plan = .{ .header = lp.header, .body = lp.header, .pre = lp.header, .pre_term = .invalid, .iv = undefined, .pre_args = &.{} };
                ctx.vec_bits = w;
                if (try analyze(&ctx, lp, &plan)) |why| {
                    if (first_why == null) first_why = why;
                    continue;
                }
                found = true;
                break;
            }
            if (!found) {
                if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = func_id, .kind = .missed, .reason = first_why.?.text() });
                if (before) |f| {
                    func.deinit(allocator);
                    func.* = f;
                    before = null;
                    _ = mod.bumpRevision();
                    continue :outer;
                }
                continue;
            }
            if (!budget.consumeRewrite(1) or !budget.consumeGrowth(4 + plan.accesses.items.len * 3 * plan.ic + plan.guards.items.len * 16)) {
                if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = func_id, .kind = .budget_exhausted, .reason = "budget exhausted before loop vectorization" });
                break :outer;
            }
            const first_new_block = func.blocks.items.len;
            defer ctx.splats.deinit(allocator);
            const full = coversTrips(func, &plan);
            const from = try emit(&ctx, &plan);
            if (full) try full_exits.append(allocator, .{ .from = from, .header = plan.header, .body = plan.body, .guarded = plan.guards.items.len > 0 });
            if (opts.vectorized_headers) |set| try set.put(allocator, unroll_mod.skipKey(f_idx, lp.header), {});
            // New vector loop headers are never re-vectorized.
            var nb = first_new_block;
            while (nb < mod.functions.items[f_idx].blocks.items.len) : (nb += 1) {
                try done_headers.put(allocator, @intCast(nb), {});
                // Nor unrolled: the cost model chose their copies.
                if (opts.vectorized_headers) |set| try set.put(allocator, unroll_mod.skipKey(f_idx, @fromBackingInt(@intCast(nb))), {});
            }
            mod.requires_simd = true;
            _ = mod.bumpRevision();
            transformed += 1;
            if (before) |*f| f.deinit(allocator);
            before = null;
            if (remarks) |rl| try rl.record(.{
                .pass_id = pass_id,
                .func = func_id,
                .kind = .applied,
                .reason = if (plan.guards.items.len > 0) "vectorized loop with runtime alias guard and scalar epilogue" else "vectorized loop with scalar epilogue",
            });
            continue :outer;
        }
        break;
    }
    try skipScalarLoops(allocator, &mod.functions.items[f_idx], full_exits.items);
    if (full_exits.items.len > 0) _ = mod.bumpRevision();
    return transformed;
}

test "P6.R8 a vector loop that covers a known trip count leaves no scalar loop" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    for ([_]struct { n: []const u8, blocks: u32 }{ .{ .n = "64", .blocks = 6 }, .{ .n = "65", .blocks = 8 } }) |c| {
        var diags = diag.DiagnosticBag.init(alloc, 16);
        defer diags.deinit();
        const src = try std.fmt.allocPrint(alloc,
            \\hir 0.1
            \\module @t
            \\func @f(%a: ptr) -> i32 [cc(c), export] {{
            \\entry:
            \\    jump lp(0, 0)
            \\lp(%i: isize, %s: i32):
            \\    %go = icmp.slt %i, {s}
            \\    branch %go, body, done
            \\body:
            \\    %p = ptrindex.i32 %a, %i
            \\    %x = load.i32 %p [align(4)]
            \\    %s1 = add %s, %x
            \\    %i1 = add %i, 1
            \\    jump lp(%i1, %s1)
            \\done:
            \\    ret %s
            \\}}
        , .{c.n});
        defer alloc.free(src);
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var b = budget_mod.WorkBudget.forOptLevel(2);
        const t = target_mod.Target.aarch64_macos;
        try std.testing.expectEqual(1, try run(alloc, &mod, @fromBackingInt(0), t, cost_mod.VectorCostModel.init(t, .baselineFor(t)), .{}, &b, null));
        try verifier.verify(&mod, &diags, .{});
        var live: u32 = 0;
        for (mod.functions.items[0].blocks.items) |blk| live += @intFromBool(blk.alive);
        try std.testing.expectEqual(c.blocks, live);
    }
}

test "P6.R7 stencils: rows above and below, guarded loads between two others; loads beyond them stay branches" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("pipeline.zig");
    const alloc = std.testing.allocator;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    const src = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "tests/fixtures/stencil.hir", alloc, .limited(1 << 20));
    defer alloc.free(src);
    const Want = struct { name: []const u8, vector: bool };
    const wants = [_]Want{
        .{ .name = "st_life", .vector = true },
        .{ .name = "st_edge", .vector = true },
        .{ .name = "st_beyond", .vector = false },
        .{ .name = "st_rows", .vector = false },
        .{ .name = "st_blur", .vector = true },
        .{ .name = "st_empty", .vector = true },
        .{ .name = "st_inplace", .vector = true },
    };
    for ([_]target_mod.Target{ .x86_64_linux, .aarch64_macos }) |t| {
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        _ = try pipeline.run(alloc, &mod, t, .o2, null);
        try verifier.verify(&mod, &diags, .{});
        for (mod.functions.items) |*f| {
            const w = for (wants) |w| {
                if (std.mem.eql(u8, w.name, mod.symbols.resolve(f.name).?)) break w;
            } else return error.TestUnexpectedResult;
            var vector = false;
            for (f.insts.items) |inst| {
                if (inst.alive and opcodes.fromId(inst.opcode) == .load and mod.types.get(inst.ty).? == .vec) vector = true;
            }
            errdefer std.debug.print("{s} {t}\n", .{ w.name, t.arch });
            try std.testing.expectEqual(w.vector, vector);
        }
    }
}

test "P6.R15 the last vector trip overlaps the one before it only when iterations may run twice" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const printer = @import("../hir/printer.zig");
    const features_mod = @import("../target/features.zig");
    const vectorize = @import("vectorize.zig");
    const alloc = std.testing.allocator;
    const store = "    %s = add %x, 3\n    %q = ptrindex.i8 {d}, %i\n    store %q, %s [align(1)]\n";
    const Case = struct { from: []const u8 = "0", to: []const u8 = "%n", dst: []const u8 = "%d", sum: bool = false, tail: bool };
    for ([_]Case{
        .{ .tail = true },
        .{ .from = "5", .tail = true },
        .{ .dst = "%a", .tail = false }, // in place: the second run would add 3 again
        .{ .sum = true, .tail = false }, // counted twice
        .{ .to = "40", .tail = true },
        .{ .to = "48", .tail = false }, // nothing is left
    }) |c| {
        var src: std.Io.Writer.Allocating = .init(alloc);
        defer src.deinit();
        const w = &src.writer;
        try w.print("hir 0.1\nmodule @m\nfunc @f(%a: ptr, %d: ptr, %n: isize) -> i8 {{\nentry:\n    jump h({s}{s})\nh(%i: isize{s}):\n    %c = icmp.slt %i, {s}\n    branch %c, b, x\nb:\n    %p = ptrindex.i8 %a, %i\n    %x = load.i8 %p [align(1)]\n", .{ c.from, if (c.sum) ", 0" else "", if (c.sum) ", %t: i8" else "", c.to });
        const at = std.mem.indexOf(u8, store, "{d}").?;
        try w.print("{s}{s}{s}", .{ store[0..at], c.dst, store[at + 3 ..] });
        if (c.sum) try w.writeAll("    %t1 = add %t, %x\n");
        try w.print("    %i1 = add %i, 1\n    jump h(%i1{s})\nx:\n    ret {s}\n}}\n", .{ if (c.sum) ", %t1" else "", if (c.sum) "%t" else "0" });
        for ([_]target_mod.Target{ .x86_64_linux, .aarch64_macos }) |t| {
            var stores: [2]usize = undefined;
            for (&stores, [_]bool{ false, true }) |*k, on| {
                var ctx = context.Context.init(alloc, .{});
                defer ctx.deinit() catch unreachable;
                var diags = diag.DiagnosticBag.init(alloc, 16);
                defer diags.deinit();
                var m = try parser.parse(&ctx, src.written(), &diags);
                defer m.deinit();
                try verifier.verify(&m, &diags, .{});
                var budget = budget_mod.WorkBudget.forOptLevel(2);
                const stats = try vectorize.run(alloc, &m, t, features_mod.TargetFeatures.baselineFor(t), .{ .loop = .{ .overlap_tail = on } }, &budget, null);
                try std.testing.expectEqual(@as(u32, 1), stats.loops_vectorized);
                try verifier.verify(&m, &diags, .{});
                var out: std.Io.Writer.Allocating = .init(alloc);
                defer out.deinit();
                try printer.printModule(&m, &out.writer);
                k.* = std.mem.count(u8, out.written(), "load.vec<16, i8>");
            }
            errdefer std.debug.print("overlap {s}..{s} {s} {t}: {any}\n", .{ c.from, c.to, c.dst, t.arch, stores });
            try std.testing.expectEqual(stores[0] + @intFromBool(c.tail), stores[1]);
        }
    }
}

test "P5.3 vector loops start minima from the value itself, end at a multiple, and Os takes only loops that read" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const printer = @import("../hir/printer.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @t
        \\func @low(%n: isize, %m: i32) -> i32 {
        \\entry:
        \\    %a = stackalloc.i32 32 [align(16)]
        \\    jump fl(0)
        \\fl(%k: isize):
        \\    %fg = icmp.slt %k, 32
        \\    branch %fg, fb, lp(0, %m)
        \\fb:
        \\    %fp = ptrindex.i32 %a, %k
        \\    %v = trunc.i32 %k
        \\    %w = sub 3, %v
        \\    store %fp, %w [align(4)]
        \\    %k1 = add %k, 1
        \\    jump fl(%k1)
        \\lp(%i: isize, %s: i32):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %p = ptrindex.i32 %a, %i
        \\    %x = load.i32 %p [align(4)]
        \\    %c = icmp.slt %x, %s
        \\    %s1 = select %c, %x, %s
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %s1)
        \\done:
        \\    ret %s
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    const t = target_mod.Target.aarch64_macos;
    const cm = cost_mod.VectorCostModel.init(t, .baselineFor(t));
    var base = try parser.parse(&ctx, src, &diags);
    defer base.deinit();
    try verifier.verify(&base, &diags, .{});
    for ([_]Options{ .{ .reading_loops_only = true }, .{}, .{ .interleave = 2 } }) |opts| {
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var b = budget_mod.WorkBudget.forOptLevel(2);
        const n_vec = try run(alloc, &mod, @fromBackingInt(0), t, cm, opts, &b, null);
        try std.testing.expectEqual(@as(u32, if (opts.reading_loops_only) 1 else 2), n_vec);
        try verifier.verify(&mod, &diags, .{});
        var aw: std.Io.Writer.Allocating = .init(alloc);
        defer aw.deinit();
        try printer.printModule(&mod, &aw.writer);
        try std.testing.expect(std.mem.indexOf(u8, aw.written(), "sub.saturating.s %n") == null);
        try std.testing.expect(std.mem.indexOf(u8, aw.written(), "2147483647") == null);
        for ([_]i64{ std.math.minInt(i64), -9, -4, -1, 0, 1, 3, 4, 5, 7, 8, 9, 15, 16, 31, 32 }) |n| for ([_]i32{ 5, -10, -1000 }) |m| {
            const args = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .i32_val = @bitCast(m) } };
            var r0 = try interp.runFunction(alloc, &base, "low", &args, .{ .target = t });
            defer r0.deinit();
            var r1 = try interp.runFunction(alloc, &mod, "low", &args, .{ .target = t });
            defer r1.deinit();
            try std.testing.expectEqual(r0.status.returned[0].i32_val, r1.status.returned[0].i32_val);
        };
    }
}

test "P6.Y3 counts, conditional sums, selects of other widths and sums in program order" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const features_mod = @import("../target/features.zig");
    const vectorize = @import("vectorize.zig");
    const alloc = std.testing.allocator;
    const Case = struct { ty: []const u8 = "i64", start: []const u8 = "0", load: []const u8 = "i8", body: []const u8, vector: bool };
    const heavy = "    %p = fmul %x, %x\n    %q = fmul %y, %y\n    %u = fadd %p, %q\n    %v = fsqrt %u\n";
    for ([_]Case{
        .{ .body = "    %c = icmp.ne %x, %y\n    %z = booltoint.i64 %c\n    %s1 = add %s, %z\n", .vector = true },
        .{ .body = "    %c = icmp.sgt %x, %y\n    %z = sext.i64 %x\n    %t = add %s, %z\n    %s1 = select %c, %t, %s\n", .vector = true },
        .{ .ty = "i32", .body = "    %c = icmp.eq %x, 0\n    %k0 = const.i32 -2\n    %k1 = const.i32 -1\n    %w = select %c, %k0, %k1\n    %o = ptrindex.i32 %d, %i\n    store %o, %w [align(4)]\n    %s1 = add %s, 1\n", .vector = true },
        .{ .ty = "f64", .start = "0.0", .load = "f64", .body = heavy ++ "    %s1 = fadd %s, %v\n", .vector = true },
        .{ .ty = "f64", .start = "0.0", .load = "f64", .body = heavy ++ "    %s1 = fsub %s, %v\n", .vector = true },
        // `v - s` turns the sign of the sum in every iteration.
        .{ .ty = "f64", .start = "0.0", .load = "f64", .body = heavy ++ "    %s1 = fsub %v, %s\n", .vector = false },
        // Only the chain of additions counts here.
        .{ .ty = "f64", .start = "0.0", .load = "f64", .body = "    %p = fmul %x, %y\n    %s1 = fadd %s, %p\n", .vector = false },
        // An element that the program leaves alone is not written (HIR §6).
        .{ .load = "i32", .body = "    %c = icmp.slt %x, %y\n    branch %c, st, nx\nst:\n    store %qy, %x [align(4)]\n    jump nx\nnx:\n    %s1 = add %s, 1\n", .vector = false },
    }, 0..) |c, ci| {
        var src: std.Io.Writer.Allocating = .init(alloc);
        defer src.deinit();
        const w = &src.writer;
        try w.print("hir 0.1\nmodule @m\nfunc @f(%a: ptr, %b: ptr, %d: ptr, %n: isize) -> {0s} {{\nentry:\n    %s0 = const.{0s} {1s}\n    jump h(0, %s0)\nh(%i: isize, %s: {0s}):\n    %go = icmp.slt %i, %n\n    branch %go, b, x\nb:\n", .{ c.ty, c.start });
        for ([_][3][]const u8{ .{ "x", "a", "qx" }, .{ "y", "b", "qy" } }) |l| try w.print("    %{s} = ptrindex.{s} %{s}, %i\n    %{s} = load.{s} %{s} [align(1)]\n", .{ l[2], c.load, l[1], l[0], c.load, l[2] });
        try w.print("{s}    %i1 = add %i, 1\n    jump h(%i1, %s1)\nx:\n    ret %s\n}}\n", .{c.body});
        for ([_]target_mod.Target{ .x86_64_linux, .aarch64_macos }) |t| {
            errdefer std.debug.print("case {d} {t}\n", .{ ci, t.arch });
            var ctx = context.Context.init(alloc, .{});
            defer ctx.deinit() catch unreachable;
            var diags = diag.DiagnosticBag.init(alloc, 16);
            defer diags.deinit();
            var m = try parser.parse(&ctx, src.written(), &diags);
            defer m.deinit();
            try verifier.verify(&m, &diags, .{});
            var budget = budget_mod.WorkBudget.forOptLevel(2);
            const stats = try vectorize.run(alloc, &m, t, features_mod.TargetFeatures.baselineFor(t), .{}, &budget, null);
            try std.testing.expectEqual(@as(u32, @intFromBool(c.vector)), stats.loops_vectorized);
            try verifier.verify(&m, &diags, .{});
        }
    }
}

test "P6.Z1 a loop that stays scalar gets its branches back, and the gain must pay for guards and operations" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const printer = @import("../hir/printer.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    // @f: a slow operation behind a branch, no guard. @g: a copy loop that needs a guard.
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%a: ptr, %n: isize) -> void [cc(c), export] {
        \\entry:
        \\    jump lp(0)
        \\lp(%i: isize):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %p = ptrindex.f32 %a, %i
        \\    %x = load.f32 %p [align(4)]
        \\    %c = fcmp.ogt %x, 1.0
        \\    branch %c, big, put(%x)
        \\big:
        \\    %r = fsqrt %x
        \\    jump put(%r)
        \\put(%v: f32):
        \\    store %p, %v [align(4)]
        \\    %i1 = add %i, 1
        \\    jump lp(%i1)
        \\done:
        \\    ret
        \\}
        \\func @g(%a: ptr, %b: ptr, %n: isize) -> void [cc(c), export] {
        \\entry:
        \\    jump lp(0)
        \\lp(%i: isize):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %p = ptrindex.i32 %a, %i
        \\    %x = load.i32 %p [align(4)]
        \\    %y = add %x, 7
        \\    %q = ptrindex.i32 %b, %i
        \\    store %q, %y [align(4)]
        \\    %i1 = add %i, 1
        \\    jump lp(%i1)
        \\done:
        \\    ret
        \\}
    ;
    const t = target_mod.Target.aarch64_macos;
    const cases = [_]struct { gain: ?MinGain, f: u32, g: u32 }{
        .{ .gain = null, .f = 1, .g = 1 },
        .{ .gain = .{ .base = 100, .per_op = 0, .guarded = 0 }, .f = 1, .g = 1 },
        .{ .gain = .{ .base = 100, .per_op = 0, .guarded = 5000 }, .f = 1, .g = 0 },
        .{ .gain = .{ .base = 100, .per_op = 2000, .guarded = 0 }, .f = 0, .g = 0 },
    };
    for (cases) |c| {
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var before: std.Io.Writer.Allocating = .init(alloc);
        defer before.deinit();
        try printer.printModule(&mod, &before.writer);
        for ([_]u32{ c.f, c.g }, 0..) |want, i| {
            var b = budget_mod.WorkBudget.forOptLevel(2);
            try std.testing.expectEqual(want, try run(alloc, &mod, @fromBackingInt(@as(u32, @intCast(i))), t, cost_mod.VectorCostModel.init(t, .baselineFor(t)), .{ .min_gain = c.gain }, &b, null));
        }
        try verifier.verify(&mod, &diags, .{});
        if (c.f + c.g > 0) continue;
        var after: std.Io.Writer.Allocating = .init(alloc);
        defer after.deinit();
        try printer.printModule(&mod, &after.writer);
        try std.testing.expectEqualStrings(before.written(), after.written());
    }
}

test "P6.Z2 an index modulo a power of two loads whole vectors only when they never cross its end" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const features_mod = @import("../target/features.zig");
    const vectorize = @import("vectorize.zig");
    const alloc = std.testing.allocator;
    const Case = struct { start: []const u8 = "0", index: []const u8, to: []const u8 = "%i", vector: bool };
    for ([_]Case{
        .{ .index = "srem %i, 64", .vector = true },
        .{ .index = "urem %i, 64", .vector = true },
        .{ .index = "and %i, 63", .vector = true },
        .{ .start = "32", .index = "srem %i, 64", .vector = true },
        // Not a power of two, or a mask with a hole.
        .{ .index = "srem %i, 48", .vector = false },
        .{ .index = "and %i, 62", .vector = false },
        // Shorter than a vector; a vector would cross the end; the start is not known.
        .{ .index = "srem %i, 2", .vector = false },
        .{ .start = "3", .index = "srem %i, 64", .vector = false },
        .{ .start = "%n0", .index = "and %i, 63", .vector = false },
        // The remainder of a negative number is negative.
        .{ .start = "-32", .index = "srem %i, 64", .vector = false },
        // Iterations write the same element again.
        .{ .index = "srem %i, 64", .to = "%j", .vector = false },
    }, 0..) |c, ci| {
        const src = try std.fmt.allocPrint(alloc,
            \\hir 0.1
            \\module @m
            \\func @f(%a: ptr, %b: ptr, %d: ptr, %n: isize, %n0: isize) -> void {{
            \\entry:
            \\    jump h({s})
            \\h(%i: isize):
            \\    %go = icmp.slt %i, %n
            \\    branch %go, b, x
            \\b:
            \\    %j = {s}
            \\    %p = ptrindex.i32 %a, %i
            \\    %v = load.i32 %p [align(4)]
            \\    %q = ptrindex.i32 %b, %j
            \\    %w = load.i32 %q [align(4)]
            \\    %s = xor %v, %w
            \\    %o = ptrindex.i32 %d, {s}
            \\    store %o, %s [align(4)]
            \\    %i1 = add %i, 1
            \\    jump h(%i1)
            \\x:
            \\    ret
            \\}}
        , .{ c.start, c.index, c.to });
        defer alloc.free(src);
        for ([_]target_mod.Target{ .x86_64_linux, .aarch64_macos }) |t| {
            errdefer std.debug.print("case {d} {t}\n", .{ ci, t.arch });
            var ctx = context.Context.init(alloc, .{});
            defer ctx.deinit() catch unreachable;
            var diags = diag.DiagnosticBag.init(alloc, 16);
            defer diags.deinit();
            var m = try parser.parse(&ctx, src, &diags);
            defer m.deinit();
            try verifier.verify(&m, &diags, .{});
            var budget = budget_mod.WorkBudget.forOptLevel(2);
            const stats = try vectorize.run(alloc, &m, t, features_mod.TargetFeatures.baselineFor(t), .{}, &budget, null);
            try std.testing.expectEqual(@as(u32, @intFromBool(c.vector)), stats.loops_vectorized);
            try verifier.verify(&m, &diags, .{});
        }
    }
}

test "P6.V3 conversions: tested before the stores, only where whole vectors convert" {
    const context = @import("../core/context.zig");
    const interp = @import("../interp/interp.zig");
    const testing = std.testing;
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%n: isize, %bad: isize, %v: f64) -> i64 {
        \\entry:
        \\    %a = stackalloc.f64 40 [align(8)]
        \\    %b = stackalloc.i64 40 [align(8)]
        \\    jump fill(0)
        \\fill(%j: isize):
        \\    %gj = icmp.slt %j, 40
        \\    branch %gj, put, start
        \\put:
        \\    %c = icmp.eq %j, %bad
        \\    %x0 = select %c, %v, 2.5
        \\    %pj = ptrindex.f64 %a, %j
        \\    store %pj, %x0 [align(8)]
        \\    %j1 = add %j, 1
        \\    jump fill(%j1)
        \\start:
        \\    jump lp(0, 0)
        \\lp(%i: isize, %s: i64):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %p = ptrindex.f64 %a, %i
        \\    %x = load.f64 %p [align(8)]
        \\    %k = CONV.i64 %x
        \\    %s1 = add %s, %k
        \\    %q = ptrindex.i64 %b, %i
        \\    store %q, %k [align(8)]
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %s1)
        \\done:
        \\    ret %s
        \\}
    ;
    const Case = struct { conv: []const u8, target: target_mod.Target, on: bool = true, avx2: bool = false, whole: bool };
    for ([_]Case{
        .{ .conv = "fptosi", .target = .aarch64_macos, .whole = true },
        .{ .conv = "fptosi.saturating", .target = .aarch64_macos, .whole = true },
        .{ .conv = "fptosi", .target = .aarch64_macos, .on = false, .whole = false },
        // P6.U1: 64 bits need AVX2 (`round`).
        .{ .conv = "fptosi", .target = .x86_64_linux, .whole = false },
        .{ .conv = "fptosi", .target = .x86_64_linux, .avx2 = true, .whole = true },
        .{ .conv = "fptosi.saturating", .target = .x86_64_linux, .avx2 = true, .whole = false },
        // Its lanes have no test yet.
        .{ .conv = "fptoui", .target = .aarch64_macos, .whole = false },
    }) |c| {
        errdefer std.debug.print("{s} {s} {}\n", .{ c.conv, c.target.canonical_triple, c.on });
        const text = try std.mem.replaceOwned(u8, testing.allocator, src, "CONV", c.conv);
        defer testing.allocator.free(text);
        var ctx = context.Context.init(testing.allocator, .{});
        defer ctx.deinit() catch unreachable;
        var diags = @import("../core/diag.zig").DiagnosticBag.init(testing.allocator, 8);
        defer diags.deinit();
        var base = try @import("../hir/parser.zig").parse(&ctx, text, &diags);
        defer base.deinit();
        try @import("../hir/verifier.zig").verify(&base, &diags, .{});
        var mod = try @import("../hir/parser.zig").parse(&ctx, text, &diags);
        defer mod.deinit();
        try @import("../hir/verifier.zig").verify(&mod, &diags, .{});
        var budget = budget_mod.WorkBudget.forOptLevel(3);
        const feats: @import("../target/features.zig").TargetFeatures = if (c.avx2) .{ .x86_64 = .{ .sse2 = true, .sse4_1 = true, .avx = true, .avx2 = true } } else .baselineFor(c.target);
        const cm = cost_mod.VectorCostModel.init(c.target, feats);
        _ = try run(testing.allocator, &mod, @fromBackingInt(0), c.target, cm, .{ .conversions = c.on, .interleave = 2 }, &budget, null);
        var whole = false;
        for (mod.functions.items[0].insts.items) |inst| {
            const op = opcodes.fromId(inst.opcode).?;
            // `ftrunc` only comes from the vector form of 64 bits.
            if (inst.alive) whole = whole or op == .ftrunc or (isConversion(op) and mod.types.get(inst.ty).? == .vec);
        }
        try testing.expectEqual(c.whole, whole);
        try @import("../hir/verifier.zig").verify(&mod, &diags, .{});
        for ([_]u64{ 0, 3, 17, 40 }) |trips| for ([_]u64{ 0, 5, 14, 99 }) |bad| for ([_]f64{ -7.9, -0x1p63, 0x1p63, std.math.nan(f64) }) |v| {
            const args = [_]interp.RuntimeValue{ .{ .isize_val = trips }, .{ .isize_val = bad }, .{ .f64_bits = @bitCast(v) } };
            var ra = try interp.runFunction(testing.allocator, &base, "f", &args, .{});
            defer ra.deinit();
            var rb = try interp.runFunction(testing.allocator, &mod, "f", &args, .{});
            defer rb.deinit();
            try testing.expectEqual(std.meta.activeTag(ra.status), std.meta.activeTag(rb.status));
            if (ra.status == .returned) try testing.expect(ra.status.returned[0].eqlBits(rb.status.returned[0]));
        };
    }
}
