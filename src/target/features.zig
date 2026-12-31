const std = @import("std");
const builtin = @import("builtin");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("target.zig");

/// Micro-architecture tuning selected by `--cpu` (M05P/P4.3). It never enables an instruction:
/// it only picks the per-CPU cost model (`cost.CpuModel`) used by the vectorizer and unroller, so
/// it is not part of the canonical `+f1,+f2` feature list.
pub const Tune = enum {
    /// Conservative tuning for any CPU of the architecture.
    generic,
    /// Apple M-series performance cores (M1-M4).
    apple_m,
    /// AMD Zen 4.
    zen4,
};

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
    tune: Tune = .generic,

    /// arm64 Darwin only runs on Apple cores, so its baseline is tuned for them.
    pub fn appleBaseline() AArch64Features {
        return .{
            .fp = true,
            .neon = true,
            .lse = true, // every Apple silicon Mac (ARMv8.4 or later)
            .dotprod = true, // likewise
            .tune = .apple_m,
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
    bmi2: bool = false,
    lzcnt: bool = false,
    avx: bool = false,
    avx2: bool = false,
    fma: bool = false,
    tune: Tune = .generic,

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

/// Writes the effective feature set as a canonical, deterministic `+f1,+f2` list in the same
/// spelling `parseCpuAndFeatures` accepts (declaration order; `sse4_1` is spelled `sse4.1`).
/// Returns the written slice, or `error.NoSpaceLeft` if `buf` is too small.
pub fn writeCanonical(tf: TargetFeatures, buf: []u8) error{NoSpaceLeft}![]const u8 {
    var len: usize = 0;
    switch (tf) {
        inline else => |f| {
            inline for (@typeInfo(@TypeOf(f)).@"struct".field_names) |fname| {
                if (comptime @TypeOf(@field(f, fname)) != bool) continue; // `tune` is not an ISA feature
                if (@field(f, fname)) {
                    const name = comptime if (std.mem.eql(u8, fname, "sse4_1")) "sse4.1" else fname;
                    const sep: []const u8 = if (len == 0) "+" else ",+";
                    if (len + sep.len + name.len > buf.len) return error.NoSpaceLeft;
                    @memcpy(buf[len..][0..sep.len], sep);
                    len += sep.len;
                    @memcpy(buf[len..][0..name.len], name);
                    len += name.len;
                }
            }
        },
    }
    return buf[0..len];
}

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
                if (std.mem.eql(u8, c, "generic") or std.mem.eql(u8, c, "neoverse-n1")) {
                    out.aarch64.tune = .generic;
                } else if (std.mem.eql(u8, c, "apple-m1") or
                    std.mem.eql(u8, c, "apple-m2") or
                    std.mem.eql(u8, c, "apple-m3") or
                    std.mem.eql(u8, c, "apple-m4"))
                {
                    out.aarch64.tune = .apple_m;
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
                } else if (std.mem.eql(u8, c, "x86-64-v3") or std.mem.eql(u8, c, "znver4")) {
                    // Zen 4 also has AVX-512, which Hadron does not lower: it gets the v3 set.
                    if (c[0] == 'z') out.x86_64.tune = .zen4;
                    out.x86_64.sse2 = true;
                    out.x86_64.sse4_1 = true;
                    out.x86_64.popcnt = true;
                    out.x86_64.bmi1 = true;
                    out.x86_64.bmi2 = true;
                    out.x86_64.lzcnt = true;
                    out.x86_64.avx = true;
                    out.x86_64.avx2 = true;
                    out.x86_64.fma = true;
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
                    } else if (std.mem.eql(u8, name, "lse")) {
                        out.aarch64.lse = enable;
                    } else if (std.mem.eql(u8, name, "dotprod")) {
                        out.aarch64.dotprod = enable;
                    } else if (std.mem.eql(u8, name, "fp16") or
                        std.mem.eql(u8, name, "bf16") or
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
                    } else if (std.mem.eql(u8, name, "bmi2")) {
                        out.x86_64.bmi2 = enable;
                    } else if (std.mem.eql(u8, name, "lzcnt")) {
                        out.x86_64.lzcnt = enable;
                    } else if (std.mem.eql(u8, name, "avx")) {
                        out.x86_64.avx = enable;
                        if (!enable) {
                            out.x86_64.avx2 = false;
                            out.x86_64.fma = false;
                        }
                    } else if (std.mem.eql(u8, name, "avx2")) {
                        out.x86_64.avx2 = enable;
                        if (enable) out.x86_64.avx = true;
                    } else if (std.mem.eql(u8, name, "fma")) {
                        out.x86_64.fma = enable;
                        if (enable) out.x86_64.avx = true;
                    } else if (std.mem.eql(u8, name, "avx512f")) {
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

const CpuidRegs = struct {
    eax: u32,
    ebx: u32,
    ecx: u32,
    edx: u32,
};

fn x86Cpuid(leaf: u32, subleaf: u32) CpuidRegs {
    if (comptime builtin.cpu.arch != .x86_64) unreachable;
    var eax: u32 = undefined;
    var ebx: u32 = undefined;
    var ecx: u32 = undefined;
    var edx: u32 = undefined;
    asm volatile ("cpuid"
        : [eax] "={eax}" (eax),
          [ebx] "={ebx}" (ebx),
          [ecx] "={ecx}" (ecx),
          [edx] "={edx}" (edx),
        : [in_eax] "{eax}" (leaf),
          [in_ecx] "{ecx}" (subleaf),
    );
    return .{ .eax = eax, .ebx = ebx, .ecx = ecx, .edx = edx };
}

fn x86Xgetbv0() u64 {
    if (comptime builtin.cpu.arch != .x86_64) unreachable;
    var lo: u32 = undefined;
    var hi: u32 = undefined;
    asm volatile ("xgetbv"
        : [lo] "={eax}" (lo),
          [hi] "={edx}" (hi),
        : [idx] "{ecx}" (@as(u32, 0)),
    );
    return (@as(u64, hi) << 32) | lo;
}

/// Checks whether the current runtime host CPU AND OS extended-register state support `features`.
/// On x86-64, checks `OSXSAVE` and `XCR0[2:1]` (`XGETBV`) before allowing AVX/AVX2/FMA execution.
pub fn hostSupportsFeatures(target: target_mod.Target, features: TargetFeatures) bool {
    const arch_matches = switch (target.arch) {
        .aarch64 => builtin.cpu.arch == .aarch64,
        .x86_64 => builtin.cpu.arch == .x86_64,
    };
    if (!arch_matches or @as(target_mod.Arch, features) != target.arch) return false;
    switch (features) {
        .aarch64 => |af| {
            // LSE and the dot products are only known to exist on Apple hosts; elsewhere they would
            // need a HWCAP query.
            return af.fp and af.neon and (!(af.lse or af.dotprod) or builtin.os.tag == .macos) and !af.fp16 and !af.bf16 and !af.sve and !af.sve2;
        },
        .x86_64 => |xf| {
            if (comptime builtin.cpu.arch != .x86_64) return false;
            const leaf1 = x86Cpuid(1, 0);
            if (xf.sse2 and (leaf1.edx & (@as(u32, 1) << 26)) == 0) return false;
            if (xf.sse4_1 and (leaf1.ecx & (@as(u32, 1) << 19)) == 0) return false;
            if (xf.popcnt and (leaf1.ecx & (@as(u32, 1) << 23)) == 0) return false;

            const needs_ymm = xf.avx or xf.avx2 or xf.fma;
            if (needs_ymm) {
                const has_osxsave = (leaf1.ecx & (@as(u32, 1) << 27)) != 0;
                const has_hw_avx = (leaf1.ecx & (@as(u32, 1) << 28)) != 0;
                if (!has_osxsave or !has_hw_avx) return false;
                const xcr0 = x86Xgetbv0();
                if ((xcr0 & 0x6) != 0x6) return false;
            }
            if (xf.fma and (leaf1.ecx & (@as(u32, 1) << 12)) == 0) return false;

            if (xf.bmi1 or xf.bmi2 or xf.avx2) {
                const max_basic = x86Cpuid(0, 0).eax;
                if (max_basic < 7) return false;
                const leaf7 = x86Cpuid(7, 0);
                if (xf.bmi1 and (leaf7.ebx & (@as(u32, 1) << 3)) == 0) return false;
                if (xf.bmi2 and (leaf7.ebx & (@as(u32, 1) << 8)) == 0) return false;
                if (xf.avx2 and (leaf7.ebx & (@as(u32, 1) << 5)) == 0) return false;
            }
            if (xf.lzcnt) {
                const max_ext = x86Cpuid(0x8000_0000, 0).eax;
                if (max_ext < 0x8000_0001) return false;
                const ext1 = x86Cpuid(0x8000_0001, 0);
                if ((ext1.ecx & (@as(u32, 1) << 5)) == 0) return false;
            }
            return true;
        },
    }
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

    // Reject vector, scalable, and reserved/aggregate types.
    switch (ty_data) {
        .vec, .svec => return .{ .action = .unsupported, .reason = "SIMD vector lowering belongs to M05 vector engine" },
        .f128 => return .{ .action = .unsupported, .reason = "f128 binary128 precision is reserved and unsupported" },
        .i128 => return switch (op) {
            .const_op,
            .add,
            .sub,
            .neg,
            .bit_and,
            .bit_or,
            .bit_xor,
            .bit_not,
            .icmp_eq,
            .icmp_ne,
            .select,
            .jump,
            .branch,
            .load,
            .store,
            .trunc,
            .zext,
            .sext,
            .bitcast,
            .ret,
            => .{ .action = .expand, .reason = "legalized 128-bit integer pair sequence" },
            .mul,
            .sdiv,
            .udiv,
            .srem,
            .urem,
            .shl,
            .lshr,
            .ashr,
            .rotl,
            .rotr,
            .clz,
            .ctz,
            .popcnt,
            .bswap,
            .bitrev,
            => .{ .action = .helper, .reason = "i128 wide arithmetic/shift runtime helper contract" },
            else => .{ .action = .unsupported, .reason = "unsupported i128 scalar operation" },
        },
        .f16, .bf16 => return switch (op) {
            .const_op,
            .load,
            .store,
            .bitcast,
            .fneg,
            .fabs,
            .fcopysign,
            .fisnan,
            .fisinf,
            .fisfinite,
            .fsignbit,
            .fpext,
            .fptrunc,
            .fpconvert,
            .select,
            .jump,
            .branch,
            .ret,
            => .{ .action = .expand, .reason = "legalized IEEE binary16/bfloat16 conversion or bit sequence" },
            .fadd,
            .fsub,
            .fmul,
            .fdiv,
            .fma,
            .fsqrt,
            .fmin,
            .fmax,
            .fminnum,
            .fmaxnum,
            .ffloor,
            .fceil,
            .ftrunc,
            .froundeven,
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
            .fptosi,
            .fptoui,
            .fptosi_saturating,
            .fptoui_saturating,
            => .{ .action = .helper, .reason = "softfp/widening helper contract for f16/bf16" },
            else => .{ .action = .unsupported, .reason = "unsupported f16/bf16 operation" },
        },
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

        .fpconvert => .{ .action = .expand, .reason = "legalized FP format conversion" },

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
        => .{ .action = .unsupported, .reason = "vector lowering uses vec_legalize" },

        .atomic_load,
        .atomic_store,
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
        .atomic_cmpxchg,
        .atomic_cmpxchg_weak,
        .fence,
        => legalizeAtomicOp(target, op, ty_data, .system),
    };
}

/// Target legalization decision for atomic memory operations and fences (M05-V04).
pub fn legalizeAtomicOp(
    target: target_mod.Target,
    op: opcodes.Opcode,
    scalar_ty: types.TypeData,
    scope: module_mod.AtomicScope,
) LegalizationDecision {
    if (target.arch != .aarch64 and target.arch != .x86_64) {
        return .{ .action = .unsupported, .reason = "target architecture does not support CPU atomics" };
    }
    if (scope != .system) {
        return .{ .action = .unsupported, .reason = "non-system atomic scope unsupported on CPU targets" };
    }
    if (op == .fence) {
        return .{ .action = .native, .reason = "hardware memory barrier / compiler fence" };
    }
    switch (scalar_ty) {
        .i8, .i16, .i32, .i64 => {},
        else => return .{ .action = .unsupported, .reason = "unsupported atomic width/type (only i8, i16, i32, i64 supported)" },
    }
    return switch (op) {
        .atomic_load, .atomic_store => .{ .action = .native, .reason = "native ordered atomic load/store" },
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
        .atomic_cmpxchg,
        .atomic_cmpxchg_weak,
        => .{ .action = .expand, .reason = "native LL/SC (AArch64) or LOCK XADD/XCHG/CMPXCHG (x86-64)" },
        else => .{ .action = .unsupported, .reason = "not an atomic opcode" },
    };
}

test "aarch64 legalization decisions and unsupported rejections" {
    const t = target_mod.Target.aarch64_macos;
    const f = AArch64Features.appleBaseline();

    try std.testing.expectEqual(LegalizationAction.native, legalizeScalarOp(t, f, .add, .i64).action);
    try std.testing.expectEqual(LegalizationAction.expand, legalizeScalarOp(t, f, .sdiv, .i32).action);
    try std.testing.expectEqual(LegalizationAction.native, legalizeScalarOp(t, f, .fadd, .f64).action);
    try std.testing.expectEqual(LegalizationAction.helper, legalizeScalarOp(t, f, .memcpy, .{ .ptr = .host }).action);

    try std.testing.expectEqual(LegalizationAction.expand, legalizeScalarOp(t, f, .add, .i128).action);
    try std.testing.expectEqual(LegalizationAction.helper, legalizeScalarOp(t, f, .sdiv, .i128).action);
    try std.testing.expectEqual(LegalizationAction.expand, legalizeScalarOp(t, f, .fpconvert, .bf16).action);
    try std.testing.expectEqual(LegalizationAction.helper, legalizeScalarOp(t, f, .fadd, .f16).action);
    try std.testing.expectEqual(LegalizationAction.unsupported, legalizeScalarOp(t, f, .fadd, .f128).action);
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

    const v3 = try parseCpuAndFeatures(x64, "x86-64-v3", null);
    try std.testing.expect(v3.x86_64.sse4_1 and v3.x86_64.avx and v3.x86_64.avx2 and v3.x86_64.fma and v3.x86_64.bmi1 and v3.x86_64.bmi2 and v3.x86_64.lzcnt);

    const avx_only = try parseCpuAndFeatures(x64, null, "+avx2,+fma,-avx");
    try std.testing.expect(!avx_only.x86_64.avx and !avx_only.x86_64.avx2 and !avx_only.x86_64.fma);

    // Host capability smoke check respects host architecture and OS feature state.
    if (@import("builtin").cpu.arch == .aarch64) {
        // LSE and the dot products of the Apple baseline are only assumed on Apple hosts.
        try std.testing.expectEqual(builtin.os.tag == .macos, hostSupportsFeatures(mac, .{ .aarch64 = AArch64Features.appleBaseline() }));
        try std.testing.expect(hostSupportsFeatures(target_mod.Target.aarch64_linux, .{ .aarch64 = AArch64Features.linuxBaseline() }));
        try std.testing.expect(!hostSupportsFeatures(x64, .{ .x86_64 = X86_64Features.baseline() }));
    }

    // Unimplemented M05 extensions or disabling baseline requirements
    try std.testing.expectError(error.UnsupportedFeature, parseCpuAndFeatures(x64, null, "+avx512f"));
    try std.testing.expectError(error.UnsupportedFeature, parseCpuAndFeatures(mac, null, "+sve2"));
    try std.testing.expectError(error.UnsupportedFeature, parseCpuAndFeatures(x64, null, "-sse2"));
    try std.testing.expectError(error.UnsupportedFeature, parseCpuAndFeatures(mac, null, "-fp"));
    try std.testing.expectError(error.UnsupportedFeature, parseCpuAndFeatures(mac, null, "-neon"));
}

test "M05-V04 atomic capability legalization accepts i8..i64 system scope and rejects i128/f64/non-system" {
    for ([_]target_mod.Target{
        target_mod.Target.aarch64_macos,
        target_mod.Target.aarch64_linux,
        target_mod.Target.x86_64_linux,
        target_mod.Target.x86_64_windows,
    }) |tgt| {
        try std.testing.expectEqual(LegalizationAction.native, legalizeAtomicOp(tgt, .fence, .void, .system).action);
        try std.testing.expectEqual(LegalizationAction.native, legalizeAtomicOp(tgt, .atomic_load, .i8, .system).action);
        try std.testing.expectEqual(LegalizationAction.native, legalizeAtomicOp(tgt, .atomic_store, .i16, .system).action);
        try std.testing.expectEqual(LegalizationAction.expand, legalizeAtomicOp(tgt, .atomic_rmw_add, .i32, .system).action);
        try std.testing.expectEqual(LegalizationAction.expand, legalizeAtomicOp(tgt, .atomic_cmpxchg, .i64, .system).action);

        try std.testing.expectEqual(LegalizationAction.unsupported, legalizeAtomicOp(tgt, .atomic_load, .i128, .system).action);
        try std.testing.expectEqual(LegalizationAction.unsupported, legalizeAtomicOp(tgt, .atomic_load, .f64, .system).action);
        try std.testing.expectEqual(LegalizationAction.unsupported, legalizeAtomicOp(tgt, .atomic_rmw_add, .i32, .workgroup).action);
        try std.testing.expectEqual(LegalizationAction.unsupported, legalizeAtomicOp(tgt, .fence, .void, .device).action);
    }
}

test "canonical feature list round-trips through parseCpuAndFeatures" {
    var buf: [256]u8 = undefined;
    const x64 = target_mod.Target.x86_64_linux;
    try std.testing.expectEqualStrings("+sse2", try writeCanonical(TargetFeatures.baselineFor(x64), &buf));
    const v3 = try parseCpuAndFeatures(x64, "x86-64-v3", null);
    const v3_str = try writeCanonical(v3, &buf);
    try std.testing.expectEqualStrings("+sse2,+sse4.1,+popcnt,+bmi1,+bmi2,+lzcnt,+avx,+avx2,+fma", v3_str);
    const again = try parseCpuAndFeatures(x64, null, v3_str);
    try std.testing.expectEqualDeep(v3, again);
    try std.testing.expectEqualStrings("+fp,+neon,+lse,+dotprod", try writeCanonical(TargetFeatures.baselineFor(target_mod.Target.aarch64_macos), &buf));
    var tiny: [4]u8 = undefined;
    try std.testing.expectError(error.NoSpaceLeft, writeCanonical(v3, &tiny));
}

test "M05P/P4.3 --cpu selects the tuning, never extra ISA features beyond the profile; tune is not a canonical feature" {
    const mac = target_mod.Target.aarch64_macos;
    const arm = target_mod.Target.aarch64_linux;
    const x64 = target_mod.Target.x86_64_linux;
    try std.testing.expectEqual(Tune.apple_m, TargetFeatures.baselineFor(mac).aarch64.tune);
    try std.testing.expectEqual(Tune.generic, TargetFeatures.baselineFor(arm).aarch64.tune);
    try std.testing.expectEqual(Tune.generic, TargetFeatures.baselineFor(x64).x86_64.tune);
    for ([_][]const u8{ "apple-m1", "apple-m2", "apple-m3", "apple-m4" }) |c| {
        const f = try parseCpuAndFeatures(arm, c, null);
        try std.testing.expectEqual(Tune.apple_m, f.aarch64.tune);
        try std.testing.expect(!f.aarch64.sve and !f.aarch64.dotprod);
    }
    // An explicit generic profile overrides the Apple default of arm64 Darwin.
    try std.testing.expectEqual(Tune.generic, (try parseCpuAndFeatures(mac, "generic", null)).aarch64.tune);
    try std.testing.expectEqual(Tune.generic, (try parseCpuAndFeatures(arm, "neoverse-n1", null)).aarch64.tune);

    const z4 = try parseCpuAndFeatures(x64, "znver4", null);
    const v3 = try parseCpuAndFeatures(x64, "x86-64-v3", null);
    try std.testing.expectEqual(Tune.zen4, z4.x86_64.tune);
    try std.testing.expectEqual(Tune.generic, v3.x86_64.tune);
    var b1: [128]u8 = undefined;
    var b2: [128]u8 = undefined;
    try std.testing.expectEqualStrings(try writeCanonical(v3, &b1), try writeCanonical(z4, &b2));
    try std.testing.expect(std.mem.indexOf(u8, try writeCanonical(z4, &b1), "tune") == null);
    // Feature toggles keep the tuning.
    const z4_noavx = try parseCpuAndFeatures(x64, "znver4", "-avx");
    try std.testing.expectEqual(Tune.zen4, z4_noavx.x86_64.tune);
    try std.testing.expect(!z4_noavx.x86_64.avx2 and !z4_noavx.x86_64.fma);

    // Profiles of the other architecture are rejected.
    try std.testing.expectError(error.InvalidCpu, parseCpuAndFeatures(arm, "znver4", null));
    try std.testing.expectError(error.InvalidCpu, parseCpuAndFeatures(x64, "apple-m4", null));
    try std.testing.expectError(error.InvalidCpu, parseCpuAndFeatures(x64, "znver5", null));
}
