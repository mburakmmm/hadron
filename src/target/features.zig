const std = @import("std");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const target_mod = @import("target.zig");

/// Explicit AArch64 ISA feature flags.
pub const AArch64Features = struct {
    fp: bool = true,
    neon: bool = true,
    lse: bool = false,
    fp16: bool = false,
    bf16: bool = false,
    dotprod: bool = false,
    sve: bool = false,
    sve2: bool = false,

    pub fn appleBaseline() AArch64Features {
        return .{
            .fp = true,
            .neon = true,
        };
    }

    pub fn linuxBaseline() AArch64Features {
        return .{
            .fp = true,
            .neon = true,
        };
    }
};

/// Explicit x86-64 ISA feature flags.
pub const X86_64Features = struct {
    sse2: bool = true,
    sse4_1: bool = false,
    popcnt: bool = false,
    bmi1: bool = false,
    lzcnt: bool = false,
    avx: bool = false,
    avx2: bool = false,
    fma: bool = false,

    pub fn baseline() X86_64Features {
        return .{ .sse2 = true };
    }
};

pub const TargetFeatures = union(target_mod.Arch) {
    aarch64: AArch64Features,
    x86_64: X86_64Features,

    pub fn baselineFor(target: target_mod.Target) TargetFeatures {
        return switch (target.arch) {
            .aarch64 => .{
                .aarch64 = if (target.os == .macos) AArch64Features.appleBaseline() else AArch64Features.linuxBaseline(),
            },
            .x86_64 => .{ .x86_64 = X86_64Features.baseline() },
        };
    }
};

pub const FeatureParseError = error{
    InvalidCpu,
    InvalidFeature,
    UnsupportedFeature,
};

/// Validates explicit `--cpu` and `--features` (`+f1,-f2`) against `target` without host contamination.
pub fn parseCpuAndFeatures(
    target: target_mod.Target,
    cpu: ?[]const u8,
    feature_list: ?[]const u8,
) FeatureParseError!TargetFeatures {
    var out = TargetFeatures.baselineFor(target);

    if (cpu) |c| {
        if (c.len == 0) return error.InvalidCpu;
        switch (target.arch) {
            .aarch64 => {
                if (std.mem.eql(u8, c, "generic") or
                    std.mem.eql(u8, c, "apple-m1") or
                    std.mem.eql(u8, c, "apple-m2") or
                    std.mem.eql(u8, c, "apple-m3") or
                    std.mem.eql(u8, c, "apple-m4") or
                    std.mem.eql(u8, c, "neoverse-n1"))
                {
                    // Supported O0 baseline profiles.
                } else {
                    return error.InvalidCpu;
                }
            },
            .x86_64 => {
                if (std.mem.eql(u8, c, "generic") or std.mem.eql(u8, c, "x86-64")) {
                    // Baseline SSE2.
                } else if (std.mem.eql(u8, c, "x86-64-v2")) {
                    out.x86_64.sse4_1 = true;
                    out.x86_64.popcnt = true;
                } else if (std.mem.eql(u8, c, "x86-64-v3")) {
                    // Requires AVX/AVX2/FMA which belong to M05 vector engine.
                    return error.UnsupportedFeature;
                } else {
                    return error.InvalidCpu;
                }
            },
        }
    }

    if (feature_list) |flist| {
        if (flist.len == 0) return error.InvalidFeature;
        var it = std.mem.splitScalar(u8, flist, ',');
        while (it.next()) |tok| {
            if (tok.len < 2) return error.InvalidFeature;
            const enable = switch (tok[0]) {
                '+' => true,
                '-' => false,
                else => return error.InvalidFeature,
            };
            const name = tok[1..];
            switch (target.arch) {
                .aarch64 => {
                    if (std.mem.eql(u8, name, "fp")) {
                        if (!enable) return error.UnsupportedFeature;
                        out.aarch64.fp = true;
                    } else if (std.mem.eql(u8, name, "neon")) {
                        if (!enable) return error.UnsupportedFeature;
                        out.aarch64.neon = true;
                    } else if (std.mem.eql(u8, name, "lse") or
                        std.mem.eql(u8, name, "fp16") or
                        std.mem.eql(u8, name, "bf16") or
                        std.mem.eql(u8, name, "dotprod") or
                        std.mem.eql(u8, name, "sve") or
                        std.mem.eql(u8, name, "sve2"))
                    {
                        if (enable) return error.UnsupportedFeature;
                    } else {
                        return error.InvalidFeature;
                    }
                },
                .x86_64 => {
                    if (std.mem.eql(u8, name, "sse2")) {
                        if (!enable) return error.UnsupportedFeature;
                        out.x86_64.sse2 = true;
                    } else if (std.mem.eql(u8, name, "sse4.1") or std.mem.eql(u8, name, "sse4_1")) {
                        out.x86_64.sse4_1 = enable;
                    } else if (std.mem.eql(u8, name, "popcnt")) {
                        out.x86_64.popcnt = enable;
                    } else if (std.mem.eql(u8, name, "bmi1")) {
                        out.x86_64.bmi1 = enable;
                    } else if (std.mem.eql(u8, name, "lzcnt")) {
                        out.x86_64.lzcnt = enable;
                    } else if (std.mem.eql(u8, name, "avx") or
                        std.mem.eql(u8, name, "avx2") or
                        std.mem.eql(u8, name, "fma") or
                        std.mem.eql(u8, name, "avx512f"))
                    {
                        if (enable) return error.UnsupportedFeature;
                    } else {
                        return error.InvalidFeature;
                    }
                },
            }
        }
    }

    return out;
}

pub const LegalizationAction = enum {
    native,
    expand,
    helper,
    unsupported,
};

pub const LegalizationDecision = struct {
    action: LegalizationAction,
    reason: []const u8,
};

/// Classifies whether an HIR opcode + primary type is native, expanded, helper-backed,
/// or unsupported for M02 scalar lowering on AArch64.
pub fn legalizeScalarOp(
    target: target_mod.Target,
    features: AArch64Features,
    op: opcodes.Opcode,
    ty_data: types.TypeData,
) LegalizationDecision {
    if (target.arch != .aarch64) {
        return .{ .action = .unsupported, .reason = "target architecture is not AArch64 (M03)" };
    }

    // Reject vector, scalable, and wide/half scalar types deferred to M05.
    switch (ty_data) {
        .vec, .svec => return .{ .action = .unsupported, .reason = "SIMD vector lowering belongs to M05" },
        .i128, .f16, .bf16, .f128 => return .{ .action = .unsupported, .reason = "extended numeric width belongs to M05" },
        .array, .struct_type => return .{ .action = .unsupported, .reason = "aggregate SSA values require scalarization/ABI decomposition" },
        else => {},
    }

    const is_fp_type = (ty_data == .f32 or ty_data == .f64);
    if (is_fp_type and !features.fp) {
        return .{ .action = .unsupported, .reason = "target lacks AArch64 baseline FP feature" };
    }

    return switch (op) {
        .const_op,
        .add,
        .sub,
        .mul,
        .neg,
        .bit_and,
        .bit_or,
        .bit_xor,
        .bit_not,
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
        .select,
        .jump,
        .branch,
        .ret,
        .addr,
        .ptradd,
        .ptrindex,
        .fieldaddr,
        .load,
        .store,
        .ptrcmp_eq,
        .ptrcmp_ne,
        .ptrcmp_lt,
        .ptrcmp_le,
        .ptrcmp_gt,
        .ptrcmp_ge,
        .ptrtoint,
        .inttoptr,
        .addrspacecast,
        .call,
        .call_indirect,
        .trunc,
        .zext,
        .sext,
        .booltoint,
        .inttobool,
        .bitcast,
        .clz,
        .bswap,
        .rotr,
        => .{ .action = .native, .reason = "direct AArch64 instruction sequence" },

        .sdiv,
        .udiv,
        .shl,
        .lshr,
        .ashr,
        .rotl,
        .ctz,
        .popcnt,
        .bitrev,
        .srem,
        .urem,
        .add_checked_s,
        .add_checked_u,
        .sub_checked_s,
        .sub_checked_u,
        .mul_checked_s,
        .mul_checked_u,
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
        .guard,
        .switch_term,
        .stackalloc,
        .trap,
        => .{ .action = .expand, .reason = "expanded into checked/branching AArch64 sequence" },

        .fadd,
        .fsub,
        .fmul,
        .fdiv,
        .fsqrt,
        .fneg,
        .fabs,
        .fma,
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
        .sitofp,
        .uitofp,
        .fpext,
        .fptrunc,
        => .{ .action = .native, .reason = "direct AArch64 scalar FP instruction" },

        .fcopysign,
        .fmin,
        .fmax,
        .fminnum,
        .fmaxnum,
        .fisnan,
        .fisinf,
        .fisfinite,
        .fsignbit,
        .ffloor,
        .fceil,
        .ftrunc,
        .froundeven,
        .fptosi,
        .fptoui,
        .fptosi_saturating,
        .fptoui_saturating,
        => .{ .action = .expand, .reason = "expanded to strict HIR IEEE-754/NaN sequence" },

        .memcpy, .memmove, .memset => .{ .action = .helper, .reason = "lowered via bounded loop or runtime helper" },

        .fpconvert => .{ .action = .unsupported, .reason = "f16/bf16 conversion belongs to M05" },
    };
}

test "aarch64 legalization decisions and unsupported rejections" {
    const t = target_mod.Target.aarch64_macos;
    const f = AArch64Features.appleBaseline();

    try std.testing.expectEqual(LegalizationAction.native, legalizeScalarOp(t, f, .add, .i64).action);
    try std.testing.expectEqual(LegalizationAction.expand, legalizeScalarOp(t, f, .sdiv, .i32).action);
    try std.testing.expectEqual(LegalizationAction.native, legalizeScalarOp(t, f, .fadd, .f64).action);
    try std.testing.expectEqual(LegalizationAction.helper, legalizeScalarOp(t, f, .memcpy, .{ .ptr = .host }).action);

    try std.testing.expectEqual(LegalizationAction.unsupported, legalizeScalarOp(t, f, .add, .i128).action);
    try std.testing.expectEqual(LegalizationAction.unsupported, legalizeScalarOp(t, f, .fadd, .{ .vec = .{ .lanes = 4, .elem = types.TypePool.f32_id } }).action);
    try std.testing.expectEqual(LegalizationAction.unsupported, legalizeScalarOp(target_mod.Target.x86_64_linux, f, .add, .i64).action);
}

test "CPU and ISA feature validation rejects cross-arch, invalid, and unsupported flags" {
    const mac = target_mod.Target.aarch64_macos;
    const x64 = target_mod.Target.x86_64_linux;

    const m1 = try parseCpuAndFeatures(mac, "apple-m1", "+fp,+neon,-sve2");
    try std.testing.expect(m1.aarch64.fp and m1.aarch64.neon);

    const v2 = try parseCpuAndFeatures(x64, "x86-64-v2", "+sse2,+bmi1,-avx2");
    try std.testing.expect(v2.x86_64.sse4_1 and v2.x86_64.popcnt and v2.x86_64.bmi1);

    // Cross-architecture and unknown CPUs
    try std.testing.expectError(error.InvalidCpu, parseCpuAndFeatures(mac, "x86-64", null));
    try std.testing.expectError(error.InvalidCpu, parseCpuAndFeatures(x64, "apple-m1", null));
    try std.testing.expectError(error.InvalidCpu, parseCpuAndFeatures(x64, "bogus-cpu", null));
    try std.testing.expectError(error.InvalidCpu, parseCpuAndFeatures(mac, "", null));

    // Malformed / cross-arch features
    try std.testing.expectError(error.InvalidFeature, parseCpuAndFeatures(x64, null, "sse2"));
    try std.testing.expectError(error.InvalidFeature, parseCpuAndFeatures(x64, null, ""));
    try std.testing.expectError(error.InvalidFeature, parseCpuAndFeatures(x64, null, "+neon"));
    try std.testing.expectError(error.InvalidFeature, parseCpuAndFeatures(mac, null, "+sse2"));

    // Unimplemented M05 extensions or disabling baseline requirements
    try std.testing.expectError(error.UnsupportedFeature, parseCpuAndFeatures(x64, "x86-64-v3", null));
    try std.testing.expectError(error.UnsupportedFeature, parseCpuAndFeatures(x64, null, "+avx2"));
    try std.testing.expectError(error.UnsupportedFeature, parseCpuAndFeatures(mac, null, "+sve2"));
    try std.testing.expectError(error.UnsupportedFeature, parseCpuAndFeatures(x64, null, "-sse2"));
    try std.testing.expectError(error.UnsupportedFeature, parseCpuAndFeatures(mac, null, "-fp"));
}
