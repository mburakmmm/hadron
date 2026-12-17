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
        const native: ?u32 = switch (class) {
            .load => s.load_cost,
            .store => s.store_cost,
            .fp_alu => if (is_float) s.fp_alu_cost else null,
            .fp_div => if (is_float) s.fp_div_cost * 2 else null,
            .int_alu => if (!is_float and elem_bits >= 32) s.alu_cost else null,
            .int_mul => if (!is_float and elem_bits == 32) s.mul_cost + 1 else null,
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

    fn xmmCost(self: VectorCostModel, class: VecOpClass, elem_bits: u16, is_float: bool, lanes: u32) ?u32 {
        const s = self.scalar;
        return switch (class) {
            .int_alu => if (is_float) null else s.alu_cost,
            .int_mul => blk: {
                if (is_float) break :blk null;
                switch (self.target.arch) {
                    // NEON has no `mul.2d`; emit.zig expands it to per-lane GPR multiplies.
                    .aarch64 => break :blk if (elem_bits == 64) lanes * (s.mul_cost + 3) else s.mul_cost + 1,
                    // SSE2 has only `pmullw`; i32 needs SSE4.1 `pmulld`, otherwise the MIR backend
                    // combines two `pmuludq`; i8 widens to i16 lanes and i64 combines three `pmuludq`.
                    .x86_64 => {
                        if (elem_bits == 16) break :blk s.mul_cost + 1;
                        if (elem_bits == 32) break :blk if (self.features == .x86_64 and self.features.x86_64.sse4_1) s.mul_cost + 1 else 2 * s.mul_cost + 4;
                        break :blk if (elem_bits == 8) 2 * s.mul_cost + 6 else 3 * s.mul_cost + 6;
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
