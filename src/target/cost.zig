const std = @import("std");
const target_mod = @import("target.zig");
const features_mod = @import("features.zig");

/// Baseline per-target scalar instruction and spill cost weights for optimizer/regalloc decisions.
pub const TargetCostModel = struct {
    alu_cost: u32,
    mul_cost: u32,
    div_cost: u32,
    fp_alu_cost: u32,
    fp_div_cost: u32,
    load_cost: u32,
    store_cost: u32,
    call_cost: u32,
    branch_cost: u32,
    spill_cost: u32,
    loop_weight_factor: u32,

    pub fn forTarget(target: target_mod.Target) TargetCostModel {
        return switch (target.arch) {
            .aarch64 => .{
                .alu_cost = 1,
                .mul_cost = 3,
                .div_cost = 12,
                .fp_alu_cost = 2,
                .fp_div_cost = 10,
                .load_cost = 4,
                .store_cost = 2,
                .call_cost = 8,
                .branch_cost = 2,
                .spill_cost = 5,
                .loop_weight_factor = 10,
            },
            .x86_64 => .{
                .alu_cost = 1,
                .mul_cost = 3,
                .div_cost = 16,
                .fp_alu_cost = 2,
                .fp_div_cost = 12,
                .load_cost = 4,
                .store_cost = 2,
                .call_cost = 10,
                .branch_cost = 2,
                .spill_cost = 6,
                .loop_weight_factor = 10,
            },
        };
    }
};

/// Per-CPU tuning model (M05P/P4.3) selected by `TargetFeatures.*.tune` (`--cpu`). It decides only
/// how much of an already-legal transform to do (interleaved vector copies, unroll factor); it never
/// enables an instruction, so every tuning produces code that is correct on every CPU of the
/// target's feature set. Floating-point contraction is not a tuning choice: no model enables it, and
/// fused multiply-add is only selected from an explicit HIR `fma` (HIR §5.2).
pub const CpuModel = struct {
    tune: features_mod.Tune,
    /// Issue resources the interleave/unroll choices are derived from (vendor optimization guides;
    /// `generic` keeps the pre-P4.3 decisions).
    /// SIMD/FP pipes that can each start an independent vector add per cycle.
    vec_pipes: u32,
    /// Latency in cycles of a dependent vector integer add / FP add (a reduction's loop-carried chain).
    vec_add_latency: u32,
    /// Vector loads per cycle.
    load_ports: u32,
    /// O3 interleaved vector copies per vector-loop trip (split reduction accumulators).
    interleave: u32,
    /// More than 2 interleaved copies only for loop bodies of at most this many vector operations.
    wide_interleave_max_ops: u32 = 8,
    /// ... and only while (distinct base pointers) * copies fits this many address registers: the
    /// GPRs left after the stack/frame pointers, the induction variable and the bound (x86-64: 16 - 4;
    /// AArch64: 31 minus x18, fp, lr and those two = 24). Beyond it the register allocator, which
    /// spills whole live ranges, starts spilling pointers that later hot loops use.
    wide_interleave_addr_regs: u32 = 24,
    /// O3 scalar loop unrolling bounds (`loop_unroll.Options`).
    unroll_max_factor: u32,
    unroll_max_insts: u32,
    /// Loops with at most this many latches get their test copied into each (`loop_rotate.Options`).
    /// P6.R4, `bsearch` (an unpredictable branch, one latch per side): two copies win 6-8 % on an
    /// i5-12450H and lose 7-9 % on an M4 (median over 8 code offsets).
    rotate_max_latches: u32 = 2,
    /// P6.R7: turn a branch on loaded data into a `select` also where the loop compares the selected
    /// value later on. A guessed branch lets that comparison start early, a `select` does not:
    /// `runs` wins 39 % on an i5-12450H and loses 15 % on an M4.
    select_compared: bool = true,
    /// M05P/P3.4 post-allocation list-scheduler issue width and instruction latencies (cycles).
    issue_width: u8 = 4,
    int_alu_lat: u8 = 1,
    int_mul_lat: u8 = 3,
    int_div_lat: u8 = 12,
    load_lat: u8 = 4,
    store_lat: u8 = 1,
    fp_alu_lat: u8 = 3,
    fp_mul_lat: u8 = 3,
    fp_fma_lat: u8 = 4,
    fp_div_lat: u8 = 10,
    vec_alu_lat: u8 = 2,
    vec_fp_lat: u8 = 3,
    vec_mul_lat: u8 = 3,

    pub fn forFeatures(features: features_mod.TargetFeatures) CpuModel {
        return switch (features) {
            .aarch64 => |f| forTune(.aarch64, f.tune),
            .x86_64 => |f| forTune(.x86_64, f.tune),
        };
    }

    /// Values measured on the runtime suite (ROADMAP P4.3): interleave 4 and an unroll budget of
    /// 128 instructions won on Apple M4 and on an Alder Lake P-core (SSE2 and AVX2 objects). Generic
    /// AArch64 keeps the pre-P4.3 choices (2, 64): no non-Apple AArch64 core was measured.
    pub fn forTune(arch: target_mod.Arch, tune: features_mod.Tune) CpuModel {
        return switch (arch) {
            .aarch64 => switch (tune) {
                // Firestorm-class cores: 4 SIMD/FP pipes, 3 loads per cycle, vector FP add 3 cycles.
                .apple_m => .{
                    .tune = .apple_m,
                    .vec_pipes = 4,
                    .vec_add_latency = 3,
                    .load_ports = 3,
                    .interleave = 4,
                    .unroll_max_factor = 4,
                    .unroll_max_insts = 128,
                    .rotate_max_latches = 1,
                    .select_compared = false,
                    .issue_width = 6,
                    .int_alu_lat = 1,
                    .int_mul_lat = 3,
                    .int_div_lat = 12,
                    .load_lat = 4,
                    .store_lat = 1,
                    .fp_alu_lat = 3,
                    .fp_mul_lat = 3,
                    .fp_fma_lat = 4,
                    .fp_div_lat = 10,
                    .vec_alu_lat = 2,
                    .vec_fp_lat = 3,
                    .vec_mul_lat = 3,
                },
                // `zen4` is rejected for AArch64 by `parseCpuAndFeatures`.
                .generic, .zen4 => .{
                    .tune = .generic,
                    .vec_pipes = 2,
                    .vec_add_latency = 3,
                    .load_ports = 2,
                    .interleave = 2,
                    .unroll_max_factor = 4,
                    .unroll_max_insts = 64,
                    .issue_width = 3,
                    .int_alu_lat = 1,
                    .int_mul_lat = 3,
                    .int_div_lat = 12,
                    .load_lat = 4,
                    .store_lat = 1,
                    .fp_alu_lat = 3,
                    .fp_mul_lat = 4,
                    .fp_fma_lat = 4,
                    .fp_div_lat = 12,
                    .vec_alu_lat = 2,
                    .vec_fp_lat = 3,
                    .vec_mul_lat = 4,
                },
            },
            .x86_64 => switch (tune) {
                // Measured on a Ryzen 5 8500G (Windows, P4.3), cycles: add 1, multiply 3, divide 12 (32 bits)
                // and 15 (64), load 4; FP add and multiply 3, fused 4, divide 13; vector add 1, multiply 3.
                // Per cycle: 4 vector integer adds, 2 FP adds and 2 FP multiplies, 3 integer loads,
                // 2 vector loads, 2 integer stores, 1 vector store of 256 bits, 5.6 mixed instructions.
                // Interleave 2, unroll budget 64, one latch copy and `select_compared` off were each
                // within 1 % of these choices on the open sets.
                .zen4 => .{
                    .tune = .zen4,
                    .vec_pipes = 2,
                    .vec_add_latency = 3,
                    .load_ports = 2,
                    .interleave = 4,
                    .unroll_max_factor = 4,
                    .unroll_max_insts = 128,
                    .wide_interleave_addr_regs = 12,
                    .issue_width = 6,
                    .int_alu_lat = 1,
                    .int_mul_lat = 3,
                    .int_div_lat = 14,
                    .load_lat = 4,
                    .store_lat = 1,
                    .fp_alu_lat = 3,
                    .fp_mul_lat = 3,
                    .fp_fma_lat = 4,
                    .fp_div_lat = 13,
                    .vec_alu_lat = 1,
                    .vec_fp_lat = 3,
                    .vec_mul_lat = 3,
                },
                // `apple_m` is rejected for x86-64 by `parseCpuAndFeatures`.
                .generic, .apple_m => .{
                    .tune = .generic,
                    .vec_pipes = 2,
                    .vec_add_latency = 3,
                    .load_ports = 2,
                    .interleave = 4,
                    .unroll_max_factor = 4,
                    .unroll_max_insts = 128,
                    .wide_interleave_addr_regs = 12,
                    .issue_width = 4,
                    .int_alu_lat = 1,
                    .int_mul_lat = 3,
                    .int_div_lat = 16,
                    .load_lat = 4,
                    .store_lat = 1,
                    .fp_alu_lat = 3,
                    .fp_mul_lat = 4,
                    .fp_fma_lat = 4,
                    .fp_div_lat = 12,
                    .vec_alu_lat = 1,
                    .vec_fp_lat = 3,
                    .vec_mul_lat = 4,
                },
            },
        };
    }
};

/// Vector/scalar operation classes priced by `VectorCostModel` for SLP and loop vectorizer
/// profitability decisions.
pub const VecOpClass = enum {
    int_alu,
    int_mul,
    fp_alu,
    fp_div,
    load,
    store,
    splat,
    reduce_add,
    extract_lane,
    /// Integer min/max as lane compare + select (M05P/P4.2 reductions).
    int_minmax,
    /// HIR `fmin`/`fmax` (NaN-propagating, -0 < +0).
    fp_minmax,
    /// `shl`/`lshr` by a constant amount below the element width (M05P/P4.4).
    shift_imm,
    /// `ashr` by a constant amount below the element width.
    ashr_imm,
    /// P6.R15: the same by an amount of each lane, masked below the element width.
    shift_var,
    ashr_var,
    /// M05P/P4.4 lane-mask compare (`icmp`/`fcmp` feeding `vselect`).
    vcmp,
    /// M05P/P4.4 lane-wise `vselect` on a compare mask.
    vselect,
    /// P6.R9: saturating `add`/`sub`, signed and unsigned.
    int_sat_s,
    int_sat_u,
};

/// Fixed-width vector cost model. Costs are deterministic integer weights tied to the lowering the
/// Hadron backends actually perform (`src/targets/aarch64/{selector,emit}.zig`,
/// `src/targets/x86_64/{isel,mir_emit}.zig`), including operations that the backend expands
/// (NEON `mul.2d`, SSE2 `pmulld`/`pmullb` absence, AVX2 ymm operations without a VEX.256 form that
/// are split into two xmm halves and joined). `null` means no native vector lowering exists and the
/// vectorizer must not emit the operation for this `(target, features)`.
pub const VectorCostModel = struct {
    scalar: TargetCostModel,
    target: target_mod.Target,
    features: features_mod.TargetFeatures,
    /// Maximum vector register width in bits the vectorizers may choose: 256 on x86-64 with AVX2 (the
    /// H04 MIR backend holds such vectors in ymm registers), otherwise 128. NEON stays 128-bit.
    max_vector_bits: u16,
    /// Narrowest vector width the vectorizers may fall back to (128 bits on every P0 target).
    min_vector_bits: u16,

    pub fn init(target: target_mod.Target, features: features_mod.TargetFeatures) VectorCostModel {
        const native: u16 = switch (target.arch) {
            .aarch64 => if (features == .aarch64 and features.aarch64.neon and features.aarch64.fp) 128 else 0,
            .x86_64 => if (features == .x86_64 and features.x86_64.sse2)
                (if (features.x86_64.avx2) @as(u16, 256) else 128)
            else
                0,
        };
        return .{
            .scalar = TargetCostModel.forTarget(target),
            .target = target,
            .features = features,
            .max_vector_bits = native,
            .min_vector_bits = if (native == 0) 0 else 128,
        };
    }

    /// Vector widths the vectorizers may try, widest first.
    pub fn widths(self: VectorCostModel) []const u16 {
        return switch (self.max_vector_bits) {
            256 => &.{ 256, 128 },
            128 => &.{128},
            else => &.{},
        };
    }

    /// Scalar cost of one instance of `class` on `elem_bits`-wide elements.
    pub fn scalarCost(self: VectorCostModel, class: VecOpClass) u32 {
        const s = self.scalar;
        return switch (class) {
            .int_alu => s.alu_cost,
            .int_mul => s.mul_cost,
            .fp_alu => s.fp_alu_cost,
            .fp_div => s.fp_div_cost,
            .load => s.load_cost,
            .store => s.store_cost,
            .splat, .extract_lane => s.alu_cost,
            .reduce_add => s.alu_cost,
            .int_minmax => 2 * s.alu_cost,
            .shift_imm, .ashr_imm, .shift_var, .ashr_var => s.alu_cost,
            .vcmp, .vselect => s.alu_cost,
            .int_sat_s => 5 * s.alu_cost,
            .int_sat_u => 3 * s.alu_cost,
            // Scalar HIR fmin/fmax: AArch64 has it natively; x86-64 needs NaN/zero fix-ups.
            .fp_minmax => switch (self.target.arch) {
                .aarch64 => s.fp_alu_cost,
                .x86_64 => s.fp_alu_cost + 4,
            },
        };
    }

    /// Cost of one vector instance of `class` over `lanes` lanes of `elem_bits` (integer or FP per
    /// `is_float`), or `null` when the backend has no correct vector lowering.
    pub fn vectorCost(self: VectorCostModel, class: VecOpClass, elem_bits: u16, is_float: bool, lanes: u32) ?u32 {
        if (self.max_vector_bits == 0) return null;
        const total_bits: u64 = @as(u64, elem_bits) * lanes;
        if (total_bits != 128 and !(total_bits == 256 and self.max_vector_bits == 256)) return null;
        if (is_float and elem_bits != 32 and elem_bits != 64) return null;
        if (!is_float and elem_bits != 8 and elem_bits != 16 and elem_bits != 32 and elem_bits != 64) return null;
        if (total_bits == 256) return self.ymmCost(class, elem_bits, is_float, lanes);
        return self.xmmCost(class, elem_bits, is_float, lanes);
    }

    /// AVX2 256-bit forms (x86-64 MIR backend): loads, stores, f32/f64 arithmetic, i32/i64 add/sub,
    /// i32 multiply and bitwise operations have VEX.256 encodings; everything else is selected as two
    /// 128-bit operations between a `vextractf128` split and a `vinsertf128` join.
    fn ymmCost(self: VectorCostModel, class: VecOpClass, elem_bits: u16, is_float: bool, lanes: u32) ?u32 {
        const s = self.scalar;
        // The ymm `fmin`/`fmax` fix-up sequence is not lowered; such loops use 128-bit vectors.
        if (class == .fp_minmax) return null;
        const native: ?u32 = switch (class) {
            .load => s.load_cost,
            .store => s.store_cost,
            .fp_alu => if (is_float) s.fp_alu_cost else null,
            .fp_div => if (is_float) s.fp_div_cost * 2 else null,
            .int_alu => if (!is_float) s.alu_cost else null,
            // P6.X: 64-bit lanes take three `vpmuludq` (two start per cycle, one `imul`) and five simple steps.
            .int_mul => if (is_float or elem_bits == 8) null else if (elem_bits == 64) 2 * s.mul_cost + 5 * s.alu_cost else s.mul_cost + 1,
            .shift_imm => if (!is_float and elem_bits != 8) s.alu_cost else null,
            .ashr_imm => if (!is_float and (elem_bits == 16 or elem_bits == 32)) s.alu_cost else null,
            .shift_var => if (!is_float and elem_bits >= 32) s.alu_cost else null,
            .ashr_var => if (!is_float and elem_bits == 32) s.alu_cost else null,
            // P6.R5: `vpcmp*`/`vcmpp*`, `vpblendvb`, `vpmin*`/`vpmax*`; 64-bit lanes compare and blend.
            .vcmp => s.alu_cost,
            .vselect => s.alu_cost + 1,
            .int_minmax => if (is_float) null else if (elem_bits == 64) 2 * s.alu_cost + 1 else s.alu_cost,
            else => null,
        };
        if (native) |c| return c;
        const half = self.xmmCost(class, elem_bits, is_float, lanes / 2) orelse return null;
        // Two halves plus the split of each input and the join of the result.
        return switch (class) {
            // Horizontal folds and lane reads only split their input.
            .reduce_add => 2 * half + 1,
            .extract_lane => half + 1,
            .splat => half + 1,
            else => 2 * half + 3,
        };
    }

    /// P6.R5: cost of converting four lanes between f32 and f64 (`wide`: to f64) when 64-bit lanes are
    /// held in vectors of `vec_bits`.
    pub fn fpResizeCost(self: VectorCostModel, wide: bool, vec_bits: u16) u32 {
        const c = self.scalar.fp_alu_cost;
        if (vec_bits == 256) return c + 1;
        // Two conversions; x86-64 moves the high half with a shuffle.
        return 2 * c + switch (self.target.arch) {
            .aarch64 => 0,
            .x86_64 => @as(u32, if (wide) 1 else 2) * self.scalar.alu_cost,
        };
    }

    /// P6.R5: cost of adding one `vec_bits` vector of `narrow`-bit integers (`n` == 2: of their
    /// products) to a vector of `wide`-bit sums, as `loop_vectorize.emitWideSum` and
    /// `pair_fold.zig` lower it. `null` when the back end cannot.
    pub fn wideSumCost(self: VectorCostModel, narrow: u16, wide: u16, n: u8, signed: [2]bool, vec_bits: u16) ?u32 {
        const s = self.scalar;
        const mixed = n == 2 and signed[0] != signed[1];
        const any_signed = signed[0] or (n == 2 and signed[1]);
        var cost: u32 = s.alu_cost; // into the accumulator
        var bits = narrow;
        if (n == 2) {
            switch (self.target.arch) {
                .aarch64 => {
                    if (narrow == 8 and wide == 32 and !mixed and self.features == .aarch64 and self.features.aarch64.dotprod) return s.mul_cost;
                    // `smull`, `smull2`, `addp`; otherwise shifts and lane products.
                    if (narrow == 32 and mixed) return null;
                    cost += if (narrow != 8 and !mixed) 2 * s.mul_cost + s.alu_cost else 2 * s.mul_cost + 6 * s.alu_cost;
                },
                .x86_64 => {
                    if (narrow == 32) return null; // signed: no `psraq`; unsigned: three `pmuludq` per product
                    const pmaddwd = narrow == 16 and signed[0] and signed[1];
                    cost += if (pmaddwd) s.mul_cost else 6 * (s.alu_cost + 1) + 2 * (self.vectorCost(.int_mul, 2 * narrow, false, vec_bits / (2 * narrow)) orelse return null);
                },
            }
            bits *= 2;
        }
        while (bits < wide) : (bits *= 2) {
            const step: u32 = switch (self.target.arch) {
                .aarch64 => s.alu_cost,
                .x86_64 => if (bits == 32 and any_signed) 6 * s.alu_cost else 4 * s.alu_cost,
            };
            cost += step * n;
        }
        return cost;
    }

    fn xmmCost(self: VectorCostModel, class: VecOpClass, elem_bits: u16, is_float: bool, lanes: u32) ?u32 {
        const s = self.scalar;
        return switch (class) {
            .int_alu => if (is_float) null else s.alu_cost,
            .int_mul => blk: {
                if (is_float) break :blk null;
                switch (self.target.arch) {
                    // NEON has no `mul.2d`; emit.zig expands it to per-lane GPR multiplies, with three moves
                    // between the register files per lane (M4: a hash loop ran 2.2 times as long at one each).
                    .aarch64 => break :blk if (elem_bits == 64) lanes * (s.mul_cost + 3 * 2) else s.mul_cost + 1,
                    // SSE2 has only `pmullw`; i32 needs SSE4.1 `pmulld`, otherwise the MIR backend
                    // combines two `pmuludq`; i8 widens to i16 lanes and i64 combines three `pmuludq`.
                    .x86_64 => {
                        if (elem_bits == 16) break :blk s.mul_cost + 1;
                        if (elem_bits == 32) break :blk if (self.features == .x86_64 and self.features.x86_64.sse4_1) s.mul_cost + 1 else 2 * s.mul_cost + 4;
                        break :blk if (elem_bits == 8) 2 * s.mul_cost + 6 else 3 * s.mul_cost + 10;
                    },
                }
            },
            .fp_alu => if (is_float) s.fp_alu_cost else null,
            .fp_div => if (is_float) s.fp_div_cost * 2 else null,
            .load => s.load_cost,
            .store => s.store_cost,
            .splat => s.alu_cost + 1,
            .reduce_add => if (is_float) null else switch (self.target.arch) {
                .aarch64 => s.alu_cost + 2,
                .x86_64 => lanes * (s.alu_cost + s.load_cost),
            },
            .extract_lane => s.alu_cost + 1,
            .int_minmax => if (is_float) null else switch (self.target.arch) {
                // `cmgt`/`cmhi` + `bsl`.
                .aarch64 => 2 * s.alu_cost,
                // `pcmpgt` + and/andn/or; unsigned compares bias both inputs; i64 compares without
                // SSE4.2 are emulated from 32-bit halves.
                .x86_64 => if (elem_bits == 64) 10 * s.alu_cost else 6 * s.alu_cost,
            },
            .fp_minmax => if (!is_float) null else switch (self.target.arch) {
                .aarch64 => s.fp_alu_cost,
                // NaN and signed-zero fix-up around `minps`/`maxps`.
                .x86_64 => s.fp_alu_cost + 6,
            },
            // NEON `shl`/`ushr`/`sshr #n` for every lane size; SSE2 `psll/psrl w/d/q` and
            // `psra w/d` (copy + shift): no byte shifts and no 64-bit arithmetic right shift.
            .shift_imm => if (is_float) null else switch (self.target.arch) {
                .aarch64 => s.alu_cost,
                .x86_64 => if (elem_bits == 8) null else s.alu_cost + 1,
            },
            .ashr_imm => if (is_float) null else switch (self.target.arch) {
                .aarch64 => s.alu_cost,
                .x86_64 => if (elem_bits == 8 or elem_bits == 64) null else s.alu_cost + 1,
            },
            // NEON `ushl/sshl` (right shifts negate the amount first); AVX2 `vpsllv/vpsrlv d/q`, `vpsravd`.
            .shift_var, .ashr_var => if (is_float) null else switch (self.target.arch) {
                .aarch64 => 2 * s.alu_cost,
                .x86_64 => if (self.max_vector_bits != 256 or elem_bits < 32 or (class == .ashr_var and elem_bits == 64)) null else s.alu_cost,
            },
            // NEON `cmeq/cmgt/cmhi/fcmgt...` (a second compare + `orr`/`mvn` for ne/one/ueq/ord).
            // SSE2 `pcmpeq/pcmpgt` (unsigned: biased inputs; i64 without SSE4.2: 32-bit halves),
            // `cmpps/cmppd` (one/ueq: two compares).
            .vcmp => switch (self.target.arch) {
                .aarch64 => if (is_float) s.fp_alu_cost + 1 else s.alu_cost + 1,
                .x86_64 => if (is_float) s.fp_alu_cost + 2 else if (elem_bits == 64) 8 * s.alu_cost else 3 * s.alu_cost,
            },
            // NEON `bsl`; SSE2 and/andn/or.
            .vselect => switch (self.target.arch) {
                .aarch64 => s.alu_cost,
                .x86_64 => 3 * s.alu_cost,
            },
            // NEON `sqadd` and the like for every lane size; SSE2 `padds`/`psubs` for bytes and
            // words, longer sequences for wider lanes.
            .int_sat_s => if (is_float) null else switch (self.target.arch) {
                .aarch64 => s.alu_cost,
                .x86_64 => if (elem_bits <= 16) s.alu_cost else 14 * s.alu_cost,
            },
            .int_sat_u => if (is_float) null else switch (self.target.arch) {
                .aarch64 => s.alu_cost,
                .x86_64 => if (elem_bits <= 16) s.alu_cost else 9 * s.alu_cost,
            },
        };
    }
};

test "TargetCostModel returns distinct baseline costs for aarch64 and x86_64" {
    const arm = TargetCostModel.forTarget(target_mod.Target.aarch64_macos);
    const x64 = TargetCostModel.forTarget(target_mod.Target.x86_64_linux);

    try std.testing.expectEqual(@as(u32, 1), arm.alu_cost);
    try std.testing.expectEqual(@as(u32, 3), arm.mul_cost);
    try std.testing.expect(arm.div_cost > arm.mul_cost);
    try std.testing.expect(arm.spill_cost > arm.alu_cost);
    try std.testing.expect(x64.div_cost > arm.div_cost);
    try std.testing.expect(x64.call_cost >= arm.call_cost);
}

test "M05P/P4.3 CpuModel: per-CPU interleave/unroll choices; generic AArch64 keeps the pre-P4.3 values" {
    const arm = target_mod.Target.aarch64_linux;
    const x64 = target_mod.Target.x86_64_linux;
    const g_arm = CpuModel.forFeatures(features_mod.TargetFeatures.baselineFor(arm));
    try std.testing.expectEqual(features_mod.Tune.generic, g_arm.tune);
    try std.testing.expectEqual(@as(u32, 2), g_arm.interleave);
    try std.testing.expectEqual(@as(u32, 4), g_arm.unroll_max_factor);
    try std.testing.expectEqual(@as(u32, 64), g_arm.unroll_max_insts);
    const mac = CpuModel.forFeatures(features_mod.TargetFeatures.baselineFor(.aarch64_macos));
    try std.testing.expectEqual(features_mod.Tune.apple_m, mac.tune);
    try std.testing.expectEqual(@as(u32, 4), mac.interleave);
    try std.testing.expectEqual(@as(u32, 128), mac.unroll_max_insts);
    const m4 = CpuModel.forFeatures(try features_mod.parseCpuAndFeatures(arm, "apple-m4", null));
    try std.testing.expectEqual(mac, m4);
    const g_x = CpuModel.forFeatures(features_mod.TargetFeatures.baselineFor(x64));
    try std.testing.expectEqual(@as(u32, 4), g_x.interleave);
    try std.testing.expectEqual(@as(u32, 128), g_x.unroll_max_insts);
    const z4 = CpuModel.forFeatures(try features_mod.parseCpuAndFeatures(x64, "znver4", null));
    try std.testing.expectEqual(features_mod.Tune.zen4, z4.tune);
    // Every model stays within the vectorizer's and unroller's hard caps.
    for ([_]CpuModel{ g_arm, mac, g_x, z4 }) |m| {
        try std.testing.expect(m.interleave >= 1 and m.interleave <= 4);
        try std.testing.expect(m.unroll_max_factor >= 2 and m.unroll_max_factor <= 4);
        try std.testing.expect(m.wide_interleave_max_ops > 0);
        try std.testing.expect(m.issue_width >= 1 and m.load_lat > m.int_alu_lat);
    }
    try std.testing.expect(mac.issue_width > g_arm.issue_width);
    try std.testing.expect(mac.fp_mul_lat < g_arm.fp_mul_lat);
    try std.testing.expect(z4.issue_width > g_x.issue_width);
    // Measured (P4.3): integer divide, FP divide, vector loads per cycle.
    try std.testing.expectEqual([3]u32{ 14, 13, 2 }, [3]u32{ z4.int_div_lat, z4.fp_div_lat, z4.load_ports });
}
