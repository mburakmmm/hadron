const std = @import("std");
const target_mod = @import("target.zig");
const features_mod = @import("features.zig");

pub const LegalizeKind = enum {
    native,
    split_power_of_two,
    split_with_scalar_tail,
    scalarize,
};

pub const ChunkKind = enum {
    vector,
    scalar,
};

pub const VectorChunk = struct {
    kind: ChunkKind,
    lane_offset: u32,
    lanes: u32,
};

pub const max_plan_chunks: usize = 64;

pub const LegalizationPlan = struct {
    kind: LegalizeKind,
    native_bits: u16,
    min_vec_bits: u16,
    chunks: [max_plan_chunks]VectorChunk = undefined,
    chunk_len: usize = 0,

    pub fn slice(self: *const LegalizationPlan) []const VectorChunk {
        return self.chunks[0..self.chunk_len];
    }
};

/// Returns the maximum native fixed-vector register width in bits supported by `(target, features)`.
pub fn nativeVectorBits(target: target_mod.Target, features: features_mod.TargetFeatures) u16 {
    return switch (target.arch) {
        .aarch64 => if (features == .aarch64 and features.aarch64.neon) 128 else 0,
        .x86_64 => if (features == .x86_64) blk: {
            if (features.x86_64.avx2) break :blk 256;
            if (features.x86_64.sse2) break :blk 128;
            break :blk 0;
        } else 0,
    };
}

/// Returns the minimum sub-vector width in bits with native vector instructions.
pub fn minVectorBits(target: target_mod.Target, features: features_mod.TargetFeatures) u16 {
    const max_bits = nativeVectorBits(target, features);
    if (max_bits == 0) return 0;
    return switch (target.arch) {
        .aarch64 => 64,
        .x86_64 => 128,
    };
}

/// Computes a deterministic splitting/scalarization plan for fixed vector `vec<lanes, elem_bits>`.
/// Invariants:
/// - Chunks partition `[0 .. lanes)` contiguously in ascending lane order.
/// - Odd widths (e.g. `vec<3, f32>`, `vec<5, i32>`, `vec<7, i16>`) split into power-of-two hardware
///   vectors plus an explicit `.scalar` tail chunk, or `.scalarize` when below `minVectorBits`.
pub fn planFixedVector(
    target: target_mod.Target,
    features: features_mod.TargetFeatures,
    elem_bits: u16,
    lanes: u32,
) LegalizationPlan {
    const max_bits = nativeVectorBits(target, features);
    const min_bits = minVectorBits(target, features);

    var plan: LegalizationPlan = .{
        .kind = .scalarize,
        .native_bits = max_bits,
        .min_vec_bits = min_bits,
    };

    const valid_elem = (elem_bits >= 8 and elem_bits <= 64 and std.math.isPowerOfTwo(elem_bits));
    if (lanes == 0) {
        return plan;
    }
    if (max_bits == 0 or min_bits == 0 or lanes == 1 or !valid_elem or elem_bits >= max_bits) {
        plan.chunks[0] = .{ .kind = .scalar, .lane_offset = 0, .lanes = lanes };
        plan.chunk_len = 1;
        return plan;
    }

    const min_lanes_for_vec: u32 = @max(@as(u32, 2), @as(u32, min_bits / elem_bits));
    const max_lanes_per_chunk: u32 = @max(@as(u32, 2), @as(u32, max_bits / elem_bits));

    var rem: u32 = lanes;
    var offset: u32 = 0;

    while (rem >= min_lanes_for_vec) {
        if (plan.chunk_len + 1 >= max_plan_chunks) {
            // Fall back cleanly to a scalarized plan rather than overflowing static plan storage.
            plan.kind = .scalarize;
            plan.chunks[0] = .{ .kind = .scalar, .lane_offset = 0, .lanes = lanes };
            plan.chunk_len = 1;
            return plan;
        }
        var chunk_lanes: u32 = max_lanes_per_chunk;
        while (chunk_lanes > rem) {
            chunk_lanes /= 2;
        }
        if (chunk_lanes < min_lanes_for_vec) break;
        plan.chunks[plan.chunk_len] = .{
            .kind = .vector,
            .lane_offset = offset,
            .lanes = chunk_lanes,
        };
        plan.chunk_len += 1;
        offset += chunk_lanes;
        rem -= chunk_lanes;
    }

    if (rem > 0) {
        plan.chunks[plan.chunk_len] = .{
            .kind = .scalar,
            .lane_offset = offset,
            .lanes = rem,
        };
        plan.chunk_len += 1;
    }

    const vec_chunks = if (rem > 0) plan.chunk_len - 1 else plan.chunk_len;
    if (vec_chunks == 0) {
        plan.kind = .scalarize;
    } else if (rem > 0) {
        plan.kind = .split_with_scalar_tail;
    } else if (vec_chunks == 1) {
        plan.kind = .native;
    } else {
        plan.kind = .split_power_of_two;
    }
    return plan;
}

test "fixed-vector legalization across NEON, SSE2, AVX2, wide, and odd widths" {
    const arm = target_mod.Target.aarch64_macos;
    const arm_feat = features_mod.TargetFeatures.baselineFor(arm);
    const x64 = target_mod.Target.x86_64_linux;
    const sse2_feat = features_mod.TargetFeatures.baselineFor(x64);
    const avx2_feat: features_mod.TargetFeatures = .{ .x86_64 = .{ .sse2 = true, .sse4_1 = true, .avx = true, .avx2 = true } };

    // Native 128-bit and 256-bit
    const p_v4f32_arm = planFixedVector(arm, arm_feat, 32, 4);
    try std.testing.expectEqual(LegalizeKind.native, p_v4f32_arm.kind);
    try std.testing.expectEqual(@as(usize, 1), p_v4f32_arm.slice().len);
    try std.testing.expectEqual(@as(u32, 4), p_v4f32_arm.slice()[0].lanes);

    const p_v8f32_avx2 = planFixedVector(x64, avx2_feat, 32, 8);
    try std.testing.expectEqual(LegalizeKind.native, p_v8f32_avx2.kind);

    // Wide vector splitting on 128-bit targets
    const p_v8f32_arm = planFixedVector(arm, arm_feat, 32, 8);
    try std.testing.expectEqual(LegalizeKind.split_power_of_two, p_v8f32_arm.kind);
    try std.testing.expectEqual(@as(usize, 2), p_v8f32_arm.slice().len);
    try std.testing.expectEqual(@as(u32, 4), p_v8f32_arm.slice()[0].lanes);
    try std.testing.expectEqual(@as(u32, 4), p_v8f32_arm.slice()[1].lane_offset);

    // Odd-width split + scalar tail on NEON (min 64-bit) vs scalarize on SSE2 (min 128-bit)
    const p_v3f32_arm = planFixedVector(arm, arm_feat, 32, 3);
    try std.testing.expectEqual(LegalizeKind.split_with_scalar_tail, p_v3f32_arm.kind);
    try std.testing.expectEqual(@as(usize, 2), p_v3f32_arm.slice().len);
    try std.testing.expectEqual(ChunkKind.vector, p_v3f32_arm.slice()[0].kind);
    try std.testing.expectEqual(@as(u32, 2), p_v3f32_arm.slice()[0].lanes);
    try std.testing.expectEqual(ChunkKind.scalar, p_v3f32_arm.slice()[1].kind);
    try std.testing.expectEqual(@as(u32, 1), p_v3f32_arm.slice()[1].lanes);
    try std.testing.expectEqual(@as(u32, 2), p_v3f32_arm.slice()[1].lane_offset);

    const p_v3f32_sse2 = planFixedVector(x64, sse2_feat, 32, 3);
    try std.testing.expectEqual(LegalizeKind.scalarize, p_v3f32_sse2.kind);

    // Odd-width vec<5, i32> -> vec<4, i32> + 1 scalar lane on both NEON and SSE2
    const p_v5i32_sse2 = planFixedVector(x64, sse2_feat, 32, 5);
    try std.testing.expectEqual(LegalizeKind.split_with_scalar_tail, p_v5i32_sse2.kind);
    try std.testing.expectEqual(@as(u32, 4), p_v5i32_sse2.slice()[0].lanes);
    try std.testing.expectEqual(@as(u32, 1), p_v5i32_sse2.slice()[1].lanes);

    // Sub-word and mask fallback
    const p_v4i8_arm = planFixedVector(arm, arm_feat, 8, 4);
    try std.testing.expectEqual(LegalizeKind.scalarize, p_v4i8_arm.kind);
    const p_v4bool_arm = planFixedVector(arm, arm_feat, 1, 4);
    try std.testing.expectEqual(LegalizeKind.scalarize, p_v4bool_arm.kind);

    // SIMD disabled -> full scalarization
    const no_neon = features_mod.TargetFeatures{ .aarch64 = .{ .fp = true, .neon = false } };
    try std.testing.expectEqual(LegalizeKind.scalarize, planFixedVector(arm, no_neon, 32, 4).kind);
}
