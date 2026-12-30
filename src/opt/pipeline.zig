const std = @import("std");
const ids = @import("../core/ids.zig");
const diag_mod = @import("../core/diag.zig");
const module_mod = @import("../hir/module.zig");
const verifier_mod = @import("../hir/verifier.zig");
const target_mod = @import("../target/target.zig");
const features_mod = @import("../target/features.zig");
const cost_mod = @import("../target/cost.zig");
const budget_mod = @import("budget.zig");
const o1_mod = @import("o1.zig");
const egraph_mod = @import("egraph.zig");
const expand_mod = @import("expand.zig");
const inliner_mod = @import("inliner.zig");
const analysis_mod = @import("analysis_manager.zig");
const dce_mod = @import("dce.zig");
const vectorize_mod = @import("vectorize.zig");
const loop_vec_mod = @import("loop_vectorize.zig");
const unroll_mod = @import("loop_unroll.zig");
const lsr_mod = @import("lsr.zig");
const lsr_stride_mod = @import("lsr_stride.zig");
const loop_split_mod = @import("loop_split.zig");
const cmp_sink_mod = @import("cmp_sink.zig");
const select_operand_mod = @import("select_operand.zig");
const reduce_sink_mod = @import("reduce_sink.zig");
const nan_version_mod = @import("nan_version.zig");
const nan_pair_mod = @import("nan_pair.zig");
const call_sink_mod = @import("call_sink.zig");
const select_branch_mod = @import("select_branch.zig");
const branch_select_mod = @import("branch_select.zig");
const div_const_mod = @import("div_const.zig");
const gvn_mod = @import("gvn.zig");
const loops_mod = @import("loops.zig");
const rotate_mod = @import("loop_rotate.zig");
const carry_mod = @import("loop_carry.zig");
const profile_mod = @import("../core/profile.zig");

/// Optimization levels. Numeric values are the stable `HC_OPT_*` / CLI `-O` encoding.
pub const OptLevel = enum(u8) {
    o0 = 0,
    o1 = 1,
    o2 = 2,
    o3 = 3,
    os = 4,
    oz = 5,

    pub fn label(self: OptLevel) []const u8 {
        return switch (self) {
            .o0 => "o0",
            .o1 => "o1",
            .o2 => "o2",
            .o3 => "o3",
            .os => "os",
            .oz => "oz",
        };
    }

    pub fn fromU32(level: u32) ?OptLevel {
        return switch (level) {
            0 => .o0,
            1 => .o1,
            2 => .o2,
            3 => .o3,
            4 => .os,
            5 => .oz,
            else => null,
        };
    }
};

/// Deterministic per-level budget and cost policy (ARCHITECTURE §5.2). Higher levels only raise
/// work budgets; they never relax semantics (no fast-math, no UB assumptions).
pub const LevelPolicy = struct {
    o1_rounds: u32,
    repeat_grown_only: bool = false,
    budget_level: u32,
    enable_inline: bool,
    inline_config: inliner_mod.InlineConfig,
    egraph: bool,
    egraph_limits: egraph_mod.EGraphLimits,
    /// The loop vectorizer duplicates the loop (vector loop + scalar epilogue + guards), so it is a
    /// speed-only transform and disabled for size levels.
    loop_vectorize: bool,
    /// SLP replaces `VF` scalar stores/ops with one vector op each and never grows code when
    /// profitable, so size levels keep it.
    slp_vectorize: bool,
    max_guard_pairs: u32,
    max_loop_body_insts: u32,
    /// P6.Z1: smallest gain of a vector loop at the size levels.
    min_gain: ?loop_vec_mod.MinGain = null,
    /// O2 and O3 (H06, P6.R11): most vector iterations per vector-loop trip, with split reduction
    /// accumulators; the CPU model may choose fewer.
    interleave: u32 = 1,
    /// More than 2 of them only for bodies of at most this many vector operations.
    wide_interleave_max_ops: u32 = 0,
    /// H06, P6.R8: counted scalar loops are unrolled by 2 or 4 (scalar remainder) up to this many
    /// instructions, or fewer if the CPU model says so (0 = none).
    unroll_max_insts: u32 = 0,
    /// P6.R11: loops that run at most 16 times and make at most this many instructions become
    /// straight code (0 = none).
    full_unroll_insts: u32 = 0,
    full_unroll_calls: bool = false,
    /// The bound for loops with branches the counter decides (`loop_unroll.Options.max_decided_insts`).
    full_unroll_decided: u32 = 0,
    /// Copies of functions with long loops that run with canonical NaNs from the hardware (AArch64).
    nan_versions: bool = false,
    /// P6.Z3: loops of at most this many instructions are divided where a condition on their counter
    /// changes (0 = none).
    split_max_insts: u32 = 0,
    /// M05P/P4.1: loop strength reduction (pointer induction variables), after unrolling.
    lsr: bool = false,
    /// M05P/P6.R3: inline the partner of a mutually tail-recursive pair so that both become loops.
    mutual_recursion: bool = false,
    /// M05P/P6.R4: loops of at most this many instructions get their test at the bottom (0 = none).
    /// It copies the test, so not at the size levels, which only move tests with a known first answer
    /// (`rotate_moves`, P6.S3). Not at O1 either: +1.5 % run time for +8 %
    /// compile time (P6.R4).
    rotate_max_insts: u32 = 0,
    rotate_moves: bool = false,
    /// P6.C2: conditional constants through block parameters. Not at O1: 7.5 % of the compile time,
    /// and the simpler folding finds the rest (1 of 124 programs differs, none is slower).
    sccp: bool = true,
    /// P6.R7: branches whose arms only choose values become `select`s.
    branch_select: bool = false,

    /// `forLevel`, and at Os what the code size of the target leaves room for (P5.3, measured against
    /// clang -Os): selects, strength reduction and vector loops that gain enough for their bytes. On
    /// AArch64 a vector operation is about as long as a scalar one, so there only guards count;
    /// x86-64 pays per operation (P6.Z1: open sets in total at most 1.20 times clang).
    pub fn forTarget(level: OptLevel, arch: target_mod.Arch) LevelPolicy {
        var p = forLevel(level);
        if (level == .os) {
            p.branch_select = true;
            p.lsr = true;
            p.loop_vectorize = true;
            p.max_guard_pairs = 2;
            p.max_loop_body_insts = 64;
            p.min_gain = if (arch == .x86_64) .{ .base = 100, .per_op = 28, .guarded = 0 } else .{ .base = 100, .per_op = 0, .guarded = 60 };
        }
        return p;
    }

    pub fn forLevel(level: OptLevel) LevelPolicy {
        return switch (level) {
            .o0 => .{
                .o1_rounds = 0,
                .budget_level = 0,
                .enable_inline = false,
                .inline_config = .{},
                .egraph = false,
                .egraph_limits = .{},
                .loop_vectorize = false,
                .slp_vectorize = false,
                .max_guard_pairs = 0,
                .max_loop_body_insts = 0,
            },
            .o1 => .{
                .o1_rounds = 2,
                .repeat_grown_only = true,
                .budget_level = 1,
                .enable_inline = true,
                .inline_config = .{},
                .egraph = false,
                .egraph_limits = .{},
                // P6.R12: of the passes O2 adds, the one that pays at O1 (+21 to +55 % speed for
                // +3 % compile time); SLP, unrolling, strength reduction and e-graphs gave nothing.
                .loop_vectorize = true,
                .slp_vectorize = false,
                .max_guard_pairs = 8,
                .max_loop_body_insts = 256,
                .interleave = 4,
                .wide_interleave_max_ops = 4,
                // P6.C3: each pays for itself at O1 (geomean of 124 programs +1.8 to +3.0 % and
                // +2.4 to +2.8 %); loop rotation, partial unrolling and the e-graph do not.
                .branch_select = true,
                .full_unroll_insts = 96,
                .sccp = false,
            },
            .o2 => .{
                .o1_rounds = 2,
                .budget_level = 2,
                .enable_inline = true,
                // P6.V2: a function used once moves to its call.
                .inline_config = .{ .last_call_insts = 256 },
                .egraph = true,
                .egraph_limits = .{},
                .loop_vectorize = true,
                .slp_vectorize = true,
                .max_guard_pairs = 8,
                .max_loop_body_insts = 256,
                .lsr = true,
                .mutual_recursion = true,
                .interleave = 4,
                .wide_interleave_max_ops = 4,
                .rotate_max_insts = 24,
                .branch_select = true,
                .unroll_max_insts = 24,
                .split_max_insts = 64,
                .full_unroll_insts = 160,
                .full_unroll_calls = true,
            },
            .o3 => .{
                .o1_rounds = 3,
                .budget_level = 3,
                .enable_inline = true,
                .inline_config = .{
                    .max_callee_insts = 64,
                    .max_callee_blocks = 16,
                    .single_site_bonus_insts = 32,
                    .max_caller_growth_insts = 512,
                    .max_inlines_per_caller = 128,
                    .last_call_insts = 256,
                },
                .egraph = true,
                .egraph_limits = .{ .max_enodes = 4096, .max_eclasses = 2048, .max_iterations = 8 },
                .loop_vectorize = true,
                .slp_vectorize = true,
                .max_guard_pairs = 16,
                .max_loop_body_insts = 512,
                .interleave = 4,
                .wide_interleave_max_ops = 8,
                .unroll_max_insts = 128,
                .split_max_insts = 96,
                .lsr = true,
                .mutual_recursion = true,
                .rotate_max_insts = 24,
                .branch_select = true,
                .full_unroll_insts = 256,
                .full_unroll_decided = 640,
                .nan_versions = true,
                .full_unroll_calls = true,
            },
            .os => .{
                .rotate_moves = true,
                .o1_rounds = 2,
                .budget_level = 2,
                .enable_inline = true,
                .inline_config = .{
                    .max_callee_insts = 8,
                    .max_callee_blocks = 2,
                    .single_site_bonus_insts = 8,
                    .max_caller_growth_insts = 16,
                    .max_inlines_per_caller = 16,
                    .size_mode = true,
                    .last_call_insts = 400,
                },
                .egraph = true,
                .egraph_limits = .{},
                .loop_vectorize = false,
                .slp_vectorize = true,
                .max_guard_pairs = 0,
                .max_loop_body_insts = 0,
            },
            .oz => .{
                .rotate_moves = true,
                .o1_rounds = 3,
                .budget_level = 3,
                .enable_inline = true,
                .inline_config = .{
                    .max_callee_insts = 4,
                    .max_callee_blocks = 1,
                    .single_site_bonus_insts = 0,
                    .max_caller_growth_insts = 4,
                    .max_inlines_per_caller = 8,
                    .size_mode = true,
                    .last_call_insts = 400,
                },
                .egraph = true,
                .egraph_limits = .{ .max_enodes = 2048, .max_eclasses = 1024, .max_iterations = 6 },
                .loop_vectorize = false,
                .slp_vectorize = true,
                .max_guard_pairs = 0,
                .max_loop_body_insts = 0,
            },
        };
    }
};

pub const PassMetrics = struct {
    opt_level: OptLevel,
    rounds_executed: u32 = 0,
    any_changed: bool = false,
    budget_exhausted: bool = false,
    total_rewrites: u64 = 0,
    egraph_applied: u32 = 0,
    loops_vectorized: u32 = 0,
    slp_groups: u32 = 0,
    loops_unrolled: u32 = 0,
    /// Functions where loop strength reduction rewrote at least one loop.
    loops_strength_reduced: u32 = 0,
    remarks_applied: u32 = 0,
    remarks_missed: u32 = 0,
};

pub const PipelineError = o1_mod.O1Error;

/// Runs the pipeline for `level` with the target's baseline CPU features.
pub fn run(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    target: target_mod.Target,
    level: OptLevel,
    remarks: ?*budget_mod.RemarkLog,
) PipelineError!PassMetrics {
    return runWithFeatures(allocator, mod, target, features_mod.TargetFeatures.baselineFor(target), level, remarks);
}

/// Staged pipeline (ARCHITECTURE §5.2): bounded O1 scalar cleanup with costed inlining, LICM and
/// induction simplification -> bounded e-graph -> scalar re-clean -> loop vectorizer + SLP (cost and
/// capability gated by `features`) -> DCE of scalar leftovers -> final verifier gate.
pub fn runWithFeatures(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    target: target_mod.Target,
    features: features_mod.TargetFeatures,
    level: OptLevel,
    remarks: ?*budget_mod.RemarkLog,
) PipelineError!PassMetrics {
    return runProfiled(allocator, mod, target, features, level, remarks, null);
}

/// `runWithFeatures` that also records per-stage time into `profile` (M05P/P1.1) when non-null.
pub fn runProfiled(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    target: target_mod.Target,
    features: features_mod.TargetFeatures,
    level: OptLevel,
    remarks: ?*budget_mod.RemarkLog,
    profile: ?*profile_mod.CompileProfile,
) PipelineError!PassMetrics {
    if (!mod.isVerified()) return error.ModuleNotVerified;

    var metrics: PassMetrics = .{ .opt_level = level };
    // Correctness, not optimization: runs at every level (ARCHITECTURE §6).
    if (try expand_mod.run(allocator, mod, target, features)) {
        metrics.any_changed = true;
        try verifyTimed(allocator, mod, profile);
    }
    if (level == .o0) return metrics;
    const policy = LevelPolicy.forTarget(level, target.arch);
    const cpu = cost_mod.CpuModel.forFeatures(features);

    const start_remark_idx = if (remarks) |rl| rl.items.items.len else 0;

    const m_scalar = profile_mod.begin(profile);
    const s1 = try o1_mod.runO1(allocator, mod, target, .{
        .max_rounds = policy.o1_rounds,
        .repeat_grown_only = policy.repeat_grown_only,
        .budget_level = policy.budget_level,
        .enable_inline = policy.enable_inline,
        .inline_config = inl: {
            var c = policy.inline_config;
            c.keep_div_step = target.arch == .x86_64;
            break :inl c;
        },
        .sccp = policy.sccp,
        .tail_recursion = .{ .mutual = policy.mutual_recursion },
        .mem_limits = if (policy.inline_config.size_mode) .size else .{},
    }, remarks);
    m_scalar.end(.opt_scalar);
    metrics.rounds_executed += s1.rounds_executed;
    metrics.any_changed = s1.any_changed;
    metrics.budget_exhausted = s1.budget_exhausted;
    metrics.total_rewrites += s1.rewrites;

    if (policy.egraph) {
        const m_eg = profile_mod.begin(profile);
        defer m_eg.end(.opt_egraph);
        var eg_budget = budget_mod.WorkBudget.forOptLevel(policy.budget_level);
        var eg_changed = false;
        for (mod.functions.items, 0..) |*func, f_idx| {
            if (func.is_declaration) continue;
            var own = eg_budget.renewed();
            defer eg_budget.record(own);
            const fid: ids.FuncId = @fromBackingInt(@intCast(f_idx));
            if (try egraph_mod.run(allocator, mod, fid, target, policy.egraph_limits, &own, remarks)) {
                eg_changed = true;
                try func.trimSlack(mod.ctx.allocator);
                metrics.egraph_applied += 1;
            }
        }
        metrics.total_rewrites += eg_budget.rewrites;
        if (eg_budget.exhausted) metrics.budget_exhausted = true;

        if (eg_changed) {
            metrics.any_changed = true;
            // Inside the timed e-graph stage: counted there, not as `opt_verify` (no double count).
            try verifyOrFail(allocator, mod);
            const s2 = try o1_mod.runO1(allocator, mod, target, .{
                .max_rounds = 1,
                .budget_level = policy.budget_level,
                .enable_inline = false,
                .tail_recursion = null,
                .mem_limits = if (policy.inline_config.size_mode) .size else .{},
            }, remarks);
            metrics.rounds_executed += s2.rounds_executed;
            metrics.total_rewrites += s2.rewrites;
            if (s2.budget_exhausted) metrics.budget_exhausted = true;
        }
    }

    if (policy.nan_versions and target.arch == .aarch64) {
        const m_nan = profile_mod.begin(profile);
        defer m_nan.end(.opt_scalar);
        const n = nan_version_mod.run(allocator, mod, target, .{}) catch |e| switch (e) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return error.PostOptVerifyFailed,
        };
        if (n > 0) {
            metrics.any_changed = true;
            metrics.total_rewrites += n;
            try verifyOrFail(allocator, mod);
        }
    }

    if (policy.split_max_insts > 0) {
        const m_split = profile_mod.begin(profile);
        defer m_split.end(.opt_scalar);
        const only = try allocator.alloc(bool, mod.functions.items.len);
        defer allocator.free(only);
        var n_split: u32 = 0;
        for (only, 0..) |*o, f_idx| {
            const n = if (mod.functions.items[f_idx].is_declaration) 0 else try loop_split_mod.run(allocator, mod, f_idx, policy.split_max_insts);
            o.* = n > 0;
            n_split += n;
        }
        if (n_split > 0) {
            metrics.any_changed = true;
            metrics.total_rewrites += n_split;
            try verifyOnly(allocator, mod, only);
            const s4 = try o1_mod.runO1(allocator, mod, target, .{ .only = only, .max_rounds = 2, .sccp = true, .budget_level = policy.budget_level, .enable_inline = false, .tail_recursion = null }, remarks);
            metrics.rounds_executed += s4.rounds_executed;
            metrics.total_rewrites += s4.rewrites;
        }
    }

    // Headers of vectorized loops (their scalar epilogues): never unrolled.
    var vec_headers: unroll_mod.SkipSet = .empty;
    defer vec_headers.deinit(allocator);
    var one_trip: unroll_mod.SkipSet = .empty;
    defer one_trip.deinit(allocator);
    var vec_opts: vectorize_mod.Options = .{
        .enable_loop = policy.loop_vectorize,
        .enable_slp = policy.slp_vectorize,
        .loop = .{
            .max_guard_pairs = policy.max_guard_pairs,
            .allow_runtime_alias_guards = policy.max_guard_pairs > 0,
            .max_body_insts = policy.max_loop_body_insts,
            // Copies per trip: the CPU model's (P4.3), bounded by the level.
            .interleave = @min(policy.interleave, cpu.interleave),
            .wide_interleave_max_ops = @min(policy.wide_interleave_max_ops, cpu.wide_interleave_max_ops),
            .wide_interleave_addr_regs = cpu.wide_interleave_addr_regs,
            .vectorized_headers = &vec_headers,
            .one_trip_headers = if (level == .o2 or level == .o3) &one_trip else null,
            .reading_loops_only = (level == .os or level == .oz),
            .min_gain = policy.min_gain,
            .overlap_tail = !(level == .os or level == .oz),
            .conversions = level == .o2 or level == .o3,
        },
    };
    if (policy.loop_vectorize or policy.slp_vectorize) {
        try vectorizeStage(allocator, mod, target, features, vec_opts, policy.budget_level, &metrics, remarks, profile);
    }
    // P6.V2: a loop around a single vector trip is an innermost loop once the trip is part of its body.
    if (one_trip.count() > 0) {
        const m_clean = profile_mod.begin(profile);
        const only = try allocator.alloc(bool, mod.functions.items.len);
        defer allocator.free(only);
        @memset(only, false);
        var headers = one_trip.keyIterator();
        while (headers.next()) |k| only[unroll_mod.skipFunction(k.*)] = true;
        try verifyOnly(allocator, mod, only);
        const s = try o1_mod.runO1(allocator, mod, target, .{ .only = only, .max_rounds = 1, .sccp = false, .budget_level = policy.budget_level, .enable_inline = false, .tail_recursion = null }, remarks);
        m_clean.end(.opt_scalar);
        metrics.total_rewrites += s.rewrites;
    }

    // P6.R7: after the vectorizer, which converts whole loop bodies itself, and before the loop passes.
    if (policy.branch_select) {
        const m_sel = profile_mod.begin(profile);
        var am = analysis_mod.AnalysisManager.init(allocator);
        defer am.deinit();
        for (mod.functions.items, 0..) |*func, f_idx| {
            if (func.is_declaration) continue;
            const fid: ids.FuncId = @fromBackingInt(@intCast(f_idx));
            var b = budget_mod.WorkBudget.forOptLevel(policy.budget_level);
            if (try branch_select_mod.run(allocator, mod, f_idx, target, .{ .compared = cpu.select_compared, .extremes = level == .o2 or level == .o3, .min_mask_tests = if (level == .o2 or level == .o3) 4 else 0, .max_chain_tests = if (target.arch == .aarch64) 8 else 3 }, &b) == 0) continue;
            metrics.any_changed = true;
            metrics.total_rewrites += b.rewrites;
            _ = try dce_mod.run(allocator, &am, mod, fid, &b, remarks);
            am.invalidateFunc(fid, .{});
            try func.trimSlack(mod.ctx.allocator);
        }
        m_sel.end(.opt_scalar);
    }

    if (policy.full_unroll_insts > 0) {
        if (!mod.isVerified()) try verifyTimed(allocator, mod, profile);
        const m_full = profile_mod.begin(profile);
        var ub = budget_mod.WorkBudget.forOptLevel(policy.budget_level);
        var n_full: u32 = 0;
        const only = try allocator.alloc(bool, mod.functions.items.len);
        defer allocator.free(only);
        for (only, 0..) |*o, f_idx| {
            o.* = false;
            if (mod.functions.items[f_idx].is_declaration) continue;
            var own = ub.renewed();
            defer ub.record(own);
            const n = try unroll_mod.run(allocator, mod, f_idx, .{ .full_trip = 16, .full_calls = policy.full_unroll_calls, .max_unrolled_insts = policy.full_unroll_insts, .max_decided_insts = policy.full_unroll_decided }, &vec_headers, &own, remarks);
            o.* = n > 0;
            n_full += n;
        }
        metrics.total_rewrites += ub.rewrites;
        m_full.end(.opt_unroll);
        if (n_full > 0) {
            metrics.any_changed = true;
            metrics.loops_unrolled += n_full;
            const m_clean = profile_mod.begin(profile);
            try verifyOnly(allocator, mod, only);
            const s3 = try o1_mod.runO1(allocator, mod, target, .{ .only = only, .max_rounds = if (level == .o1) 1 else 2, .sccp = policy.sccp, .budget_level = policy.budget_level, .enable_inline = false, .tail_recursion = null }, remarks);
            m_clean.end(.opt_scalar);
            metrics.rounds_executed += s3.rounds_executed;
            metrics.total_rewrites += s3.rewrites;
            // P6.X: a loop around a fully unrolled one is an innermost loop now.
            if (policy.loop_vectorize) {
                var headers = vec_headers.keyIterator();
                while (headers.next()) |k| only[unroll_mod.skipFunction(k.*)] = false;
                vec_opts.enable_slp = false;
                vec_opts.only = only;
                try vectorizeStage(allocator, mod, target, features, vec_opts, policy.budget_level, &metrics, remarks, profile);
            }
        }
    }

    // P6.V2: before partial unrolling, whose copies then step from one address to the next.
    // The addresses of the first trip cost code in front of the loop: not at the size levels.
    if (level == .o2 or level == .o3) {
        const m_lsr = profile_mod.begin(profile);
        var am = analysis_mod.AnalysisManager.init(allocator);
        defer am.deinit();
        for (mod.functions.items, 0..) |func, f_idx| {
            if (func.is_declaration) continue;
            const fid: ids.FuncId = @fromBackingInt(@intCast(f_idx));
            var b = budget_mod.WorkBudget.forOptLevel(policy.budget_level);
            if (try lsr_stride_mod.run(allocator, &am, mod, fid, target, &b, remarks) == 0) continue;
            metrics.any_changed = true;
            metrics.loops_strength_reduced += 1;
            _ = try dce_mod.run(allocator, &am, mod, fid, &b, remarks);
            metrics.total_rewrites += b.rewrites;
            am.invalidateFunc(fid, .{});
            try mod.functions.items[f_idx].trimSlack(mod.ctx.allocator);
        }
        m_lsr.end(.opt_scalar);
    }

    // P6.Z2: before the loops are rotated, while their tests are in the header, and (P6.VX) before the
    // unroller copies them: a copied sum is folded in every copy. No `compact` here, `vec_headers`
    // names blocks by number.
    if (policy.lsr and metrics.loops_vectorized > 0) {
        const m_sink = profile_mod.begin(profile);
        for (mod.functions.items, 0..) |*func, f_idx| {
            if (func.is_declaration) continue;
            const n = try reduce_sink_mod.run(allocator, mod, f_idx);
            if (n == 0) continue;
            _ = mod.bumpRevision();
            metrics.any_changed = true;
            metrics.total_rewrites += n;
        }
        m_sink.end(.opt_scalar);
    }

    if (policy.unroll_max_insts > 0) {
        if (!mod.isVerified()) try verifyTimed(allocator, mod, profile);
        const m_unroll = profile_mod.begin(profile);
        var ub = budget_mod.WorkBudget.forOptLevel(policy.budget_level);
        const only = try allocator.alloc(bool, mod.functions.items.len);
        defer allocator.free(only);
        @memset(only, false);
        var n_unrolled: u32 = 0;
        for (mod.functions.items, 0..) |func, f_idx| {
            if (func.is_declaration) continue;
            var own = ub.renewed();
            defer ub.record(own);
            const unrolled = try unroll_mod.run(allocator, mod, f_idx, .{ .target = target, .max_factor = cpu.unroll_max_factor, .max_unrolled_insts = @min(policy.unroll_max_insts, cpu.unroll_max_insts), .max_collect_regs = if (target.arch == .aarch64) 8 else 0 }, &vec_headers, &own, remarks);
            n_unrolled += unrolled;
            only[f_idx] = unrolled > 0;
            if (unrolled > 0) try mod.functions.items[f_idx].trimSlack(mod.ctx.allocator);
        }
        metrics.total_rewrites += ub.rewrites;
        if (ub.exhausted) metrics.budget_exhausted = true;
        m_unroll.end(.opt_unroll);
        metrics.loops_unrolled += n_unrolled;
        if (n_unrolled > 0) {
            metrics.any_changed = true;
            const m_ver = profile_mod.begin(profile);
            defer m_ver.end(.opt_verify);
            try verifyOnly(allocator, mod, only);
        }
    }

    // The passes from here on touch single functions: the final gate checks only those.
    if (!mod.isVerified()) try verifyTimed(allocator, mod, profile);
    const changed = try allocator.alloc(bool, mod.functions.items.len);
    defer allocator.free(changed);
    @memset(changed, false);
    // P6.S1: the vectorizers and the unroller leave the loops they replaced behind.
    if (policy.loop_vectorize) for (mod.functions.items) |*func| {
        if (!func.is_declaration) try func.compact(mod.ctx.allocator);
    };

    if (policy.lsr) {
        const m_lsr = profile_mod.begin(profile);
        var am = analysis_mod.AnalysisManager.init(allocator);
        defer am.deinit();
        var lb = budget_mod.WorkBudget.forOptLevel(policy.budget_level);
        var lsr_changed = false;
        for (mod.functions.items, 0..) |func, f_idx| {
            if (func.is_declaration) continue;
            var own = lb.renewed();
            defer lb.record(own);
            const fid: ids.FuncId = @fromBackingInt(@intCast(f_idx));
            if (try lsr_mod.run(allocator, &am, mod, fid, target, &own, remarks)) {
                lsr_changed = true;
                changed[f_idx] = true;
                metrics.loops_strength_reduced += 1;
                // The replaced index arithmetic is dead now.
                _ = try dce_mod.run(allocator, &am, mod, fid, &own, remarks);
                try mod.functions.items[f_idx].trimSlack(mod.ctx.allocator);
            }
            am.invalidateFunc(fid, .{});
        }
        metrics.total_rewrites += lb.rewrites;
        if (lb.exhausted) metrics.budget_exhausted = true;
        m_lsr.end(.opt_scalar);
        if (lsr_changed) metrics.any_changed = true;
    }

    if (policy.rotate_moves) {
        const m_rot = profile_mod.begin(profile);
        for (0..mod.functions.items.len) |f_idx| {
            if (mod.functions.items[f_idx].is_declaration) continue;
            var rb = budget_mod.WorkBudget.forOptLevel(policy.budget_level);
            defer metrics.total_rewrites += rb.rewrites;
            if (try rotate_mod.run(allocator, mod, f_idx, target, .{ .max_loop_insts = 0, .max_latches = 1, .max_live = 6, .moves_only = true }, &rb, remarks) == 0) continue;
            changed[f_idx] = true;
            metrics.any_changed = true;
            try mod.functions.items[f_idx].trimSlack(mod.ctx.allocator);
        }
        m_rot.end(.opt_scalar);
    }
    if (policy.rotate_max_insts > 0) {
        const m_rot = profile_mod.begin(profile);
        for (0..mod.functions.items.len) |f_idx| {
            if (mod.functions.items[f_idx].is_declaration) continue;
            // Per function: the work is linear, and a late function deserves the same loops.
            var rb = budget_mod.WorkBudget.forOptLevel(policy.budget_level);
            defer metrics.total_rewrites += rb.rewrites;
            if (try rotate_mod.run(allocator, mod, f_idx, target, .{ .max_loop_insts = policy.rotate_max_insts, .max_latches = cpu.rotate_max_latches }, &rb, remarks) == 0) continue;
            changed[f_idx] = true;
            metrics.any_changed = true;
            try mod.functions.items[f_idx].compact(mod.ctx.allocator); // the old tests are dead (P5.4)
            try mod.functions.items[f_idx].trimSlack(mod.ctx.allocator);
        }
        // P6.R11: a rotated body reads what its previous trip stored from a register.
        var am = analysis_mod.AnalysisManager.init(allocator);
        defer am.deinit();
        for (0..mod.functions.items.len) |f_idx| {
            const fid: ids.FuncId = @fromBackingInt(@intCast(f_idx));
            var b = budget_mod.WorkBudget.forOptLevel(policy.budget_level);
            if (try carry_mod.run(allocator, &am, mod, fid, target, &b, remarks) == 0) continue;
            changed[f_idx] = true;
            metrics.any_changed = true;
            metrics.total_rewrites += b.rewrites;
            _ = try dce_mod.run(allocator, &am, mod, fid, &b, remarks);
            am.invalidateFunc(fid, .{});
            try mod.functions.items[f_idx].trimSlack(mod.ctx.allocator);
        }
        // Values that only travel around the loops made or changed since the scalar passes.
        for (0..mod.functions.items.len) |f_idx| {
            var b = budget_mod.WorkBudget.forOptLevel(policy.budget_level);
            if (!try dce_mod.dropDeadParams(allocator, &am, mod, @fromBackingInt(@intCast(f_idx)), &b)) continue;
            changed[f_idx] = true;
            metrics.any_changed = true;
            metrics.total_rewrites += b.rewrites;
            try mod.functions.items[f_idx].trimSlack(mod.ctx.allocator);
        }
        m_rot.end(.opt_scalar);
    }

    // P6.R10: after every pass that reads divisions or loop sizes. LICM then moves the multipliers
    // out of loops, and GVN shares them and the quotient of `/` and `%`.
    {
        const m_div = profile_mod.begin(profile);
        var am = analysis_mod.AnalysisManager.init(allocator);
        defer am.deinit();
        for (mod.functions.items, 0..) |*func, f_idx| {
            if (func.is_declaration) continue;
            const fid: ids.FuncId = @fromBackingInt(@intCast(f_idx));
            var b = budget_mod.WorkBudget.forOptLevel(policy.budget_level);
            if (!try div_const_mod.run(allocator, &am, mod, fid, target, .{ .minimal_size = level == .oz }, &b)) continue;
            changed[f_idx] = true;
            metrics.any_changed = true;
            _ = try loops_mod.runLicm(allocator, &am, mod, fid, &b, remarks);
            _ = try gvn_mod.run(allocator, &am, mod, fid, &b, remarks);
            _ = try dce_mod.run(allocator, &am, mod, fid, &b, remarks);
            am.invalidateFunc(fid, .{});
            try mod.functions.items[f_idx].trimSlack(mod.ctx.allocator);
        }
        m_div.end(.opt_scalar);
    }

    // P6.R9: after every pass that reads loops or makes `select`s.
    if (policy.rotate_max_insts > 0) {
        const m_steer = profile_mod.begin(profile);
        var steered = false;
        for (mod.functions.items, 0..) |*func, f_idx| {
            if (func.is_declaration or try select_branch_mod.run(allocator, mod, func) == 0) continue;
            changed[f_idx] = true;
            steered = true;
        }
        if (steered) {
            metrics.any_changed = true;
            _ = mod.bumpRevision();
        }
        m_steer.end(.opt_scalar);
    }

    // P6.Z3: after LICM and GVN, which put one compare in front of all its branches.
    {
        const m_cmp = profile_mod.begin(profile);
        for (mod.functions.items, 0..) |*func, f_idx| {
            if (func.is_declaration) continue;
            const n = (if (policy.rotate_max_insts > 0 and target.arch == .aarch64) try select_operand_mod.run(allocator, mod, f_idx) else 0) + try cmp_sink_mod.run(allocator, mod, f_idx, policy.rotate_max_insts > 0 and target.arch == .aarch64);
            if (n == 0) continue;
            changed[f_idx] = true;
            metrics.any_changed = true;
            metrics.total_rewrites += n;
            _ = mod.bumpRevision();
        }
        m_cmp.end(.opt_scalar);
    }

    // P6.R3: last, so that no later pass moves the operations back in front of the calls.
    {
        const m_sink = profile_mod.begin(profile);
        var moved: u32 = 0;
        for (mod.functions.items, 0..) |*func, f_idx| {
            if (func.is_declaration) continue;
            const n = try call_sink_mod.returnAtCalls(mod.ctx.allocator, allocator, func) + try call_sink_mod.run(allocator, func) +
                (if (target.arch == .x86_64 and (level == .o2 or level == .o3)) try pairNanTests(allocator, mod, f_idx, target) else 0);
            if (n > 0) changed[f_idx] = true;
            moved += n;
        }
        if (moved > 0) {
            metrics.any_changed = true;
            _ = mod.bumpRevision();
        }
        m_sink.end(.opt_scalar);
    }

    {
        const m_pack = profile_mod.begin(profile);
        for (mod.functions.items) |*func| if (!func.is_declaration) try func.compact(mod.ctx.allocator);
        m_pack.end(.opt_scalar);
    }

    if (!mod.isVerified()) {
        const m = profile_mod.begin(profile);
        defer m.end(.opt_verify);
        try verifyOnly(allocator, mod, changed);
    }

    if (remarks) |rl| {
        for (rl.items.items[start_remark_idx..]) |entry| {
            switch (entry.kind) {
                .applied => metrics.remarks_applied += 1,
                .missed, .budget_exhausted => metrics.remarks_missed += 1,
            }
        }
    }

    return metrics;
}

fn pairNanTests(allocator: std.mem.Allocator, mod: *module_mod.Module, f_idx: usize, target: target_mod.Target) PipelineError!u32 {
    return nan_pair_mod.run(allocator, mod, f_idx, target) catch |e| switch (e) {
        error.OutOfMemory => error.OutOfMemory,
        else => error.PostOptVerifyFailed,
    };
}

/// Verifies the functions marked in `only`; the others are unchanged since the last gate.
fn verifyOnly(allocator: std.mem.Allocator, mod: *module_mod.Module, only: []const bool) PipelineError!void {
    var diags = diag_mod.DiagnosticBag.init(allocator, mod.ctx.limits.max_diagnostics);
    defer diags.deinit();
    verifier_mod.verifyChanged(mod, &diags, .{}, only) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.PostOptVerifyFailed,
    };
}

/// Runs the vectorizers as `opts` says and cleans up behind them.
fn vectorizeStage(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    target: target_mod.Target,
    features: features_mod.TargetFeatures,
    opts: vectorize_mod.Options,
    budget_level: u32,
    metrics: *PassMetrics,
    remarks: ?*budget_mod.RemarkLog,
    profile: ?*profile_mod.CompileProfile,
) !void {
    if (!mod.isVerified()) try verifyTimed(allocator, mod, profile);
    const m_vec = profile_mod.begin(profile);
    defer m_vec.end(.opt_vectorize);
    var vb = budget_mod.WorkBudget.forOptLevel(budget_level);
    const vs = vectorize_mod.run(allocator, mod, target, features, opts, &vb, remarks) catch |err| switch (err) {
        error.ModuleNotVerified, error.PostOptVerifyFailed => return error.PostOptVerifyFailed,
        else => |e| return e,
    };
    metrics.loops_vectorized += vs.loops_vectorized;
    metrics.slp_groups += vs.slp_groups;
    metrics.total_rewrites += vb.rewrites;
    if (vs.budget_exhausted) metrics.budget_exhausted = true;
    if (vs.loops_vectorized + vs.slp_groups == 0) return;
    metrics.any_changed = true;
    // Remove scalar address/arith leftovers of vectorized trees (effects-preserving DCE).
    var am = analysis_mod.AnalysisManager.init(allocator);
    defer am.deinit();
    const has_vec_loop = try allocator.alloc(bool, mod.functions.items.len);
    defer allocator.free(has_vec_loop);
    @memset(has_vec_loop, false);
    var headers = opts.loop.vectorized_headers.?.keyIterator();
    while (headers.next()) |k| has_vec_loop[unroll_mod.skipFunction(k.*)] = true;
    for (mod.functions.items, 0..) |*func, f_idx| {
        if (func.is_declaration) continue;
        if (opts.only) |o| if (!o[f_idx]) continue;
        const fid: ids.FuncId = @fromBackingInt(@intCast(f_idx));
        var db = budget_mod.WorkBudget.forOptLevel(budget_level);
        _ = try dce_mod.run(allocator, &am, mod, fid, &db, remarks);
        // Every copy of an interleaved body brings its own splats of the same constants.
        if (has_vec_loop[f_idx] and try gvn_mod.run(allocator, &am, mod, fid, &db, remarks)) {
            _ = try dce_mod.run(allocator, &am, mod, fid, &db, remarks);
        }
        am.invalidateFunc(fid, .{});
        try func.trimSlack(mod.ctx.allocator);
    }
}

fn verifyTimed(allocator: std.mem.Allocator, mod: *module_mod.Module, profile: ?*profile_mod.CompileProfile) PipelineError!void {
    const m = profile_mod.begin(profile);
    defer m.end(.opt_verify);
    try verifyOrFail(allocator, mod);
}

fn verifyOrFail(allocator: std.mem.Allocator, mod: *module_mod.Module) PipelineError!void {
    var diags = diag_mod.DiagnosticBag.init(allocator, mod.ctx.limits.max_diagnostics);
    defer diags.deinit();
    verifier_mod.verify(mod, &diags, .{}) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.PostOptVerifyFailed,
    };
}

test "pipeline runs o1 and o2 cleanly with remarks and interpreter equivalence" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const interp = @import("../interp/interp.zig");

    const src =
        \\hir 0.1
        \\module @pipe_test
        \\func @f(%x: i64) -> i64 {
        \\entry:
        \\    %m3 = mul %x, 3
        \\    %m5 = mul %x, 5
        \\    %sum = add %m3, %m5
        \\    ret %sum
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag_mod.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod0 = try parser.parse(&ctx, src, &diags);
    defer mod0.deinit();
    try verifier_mod.verify(&mod0, &diags, .{});

    var mod2 = try parser.parse(&ctx, src, &diags);
    defer mod2.deinit();
    try verifier_mod.verify(&mod2, &diags, .{});

    const tgt = target_mod.Target.aarch64_macos;
    var rl = budget_mod.RemarkLog.init(std.testing.allocator, 64);
    defer rl.deinit();

    const m = try run(std.testing.allocator, &mod2, tgt, .o2, &rl);
    try std.testing.expectEqual(OptLevel.o2, m.opt_level);
    try std.testing.expect(m.any_changed);
    try std.testing.expect(m.egraph_applied >= 1);
    try std.testing.expect(m.remarks_applied >= 1);
    try std.testing.expect(mod2.isVerified());

    var r0 = try interp.runFunction(std.testing.allocator, &mod0, "f", &.{.{ .i64_val = 9 }}, .{ .target = tgt });
    defer r0.deinit();
    var r2 = try interp.runFunction(std.testing.allocator, &mod2, "f", &.{.{ .i64_val = 9 }}, .{ .target = tgt });
    defer r2.deinit();
    try std.testing.expectEqual(@as(u64, 72), r0.status.returned[0].i64_val);
    try std.testing.expectEqual(r0.status.returned[0].i64_val, r2.status.returned[0].i64_val);
}

test "V06 O1/O2/O3/Os/Oz pipelines: interpreter differential, determinism and size policy on the vectorizer fixture" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const printer = @import("../hir/printer.zig");
    const interp = @import("../interp/interp.zig");
    const testing = std.testing;

    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag_mod.DiagnosticBag.init(testing.allocator, 64);
    defer diags.deinit();

    const Parsed = struct {
        fn get(c: anytype, d: *diag_mod.DiagnosticBag, src: []const u8) !module_mod.Module {
            var m = try parser.parse(c, src, d);
            errdefer m.deinit();
            try verifier_mod.verify(&m, d, .{});
            return m;
        }
        fn print(m: *const module_mod.Module, out: *std.Io.Writer.Allocating) ![]const u8 {
            try printer.printModule(m, &out.writer);
            return out.written();
        }
    };

    var base = try Parsed.get(&ctx, &diags, vectorize_mod.fixture_src);
    defer base.deinit();

    const levels = [_]OptLevel{ .o1, .o2, .o3, .os, .oz };
    const tgts = [_]target_mod.Target{ target_mod.Target.aarch64_macos, target_mod.Target.x86_64_linux };
    for (tgts) |tgt| {
        var o2_lines: usize = 0;
        for (levels) |lvl| {
            var m = try Parsed.get(&ctx, &diags, vectorize_mod.fixture_src);
            defer m.deinit();
            var rl = budget_mod.RemarkLog.init(testing.allocator, 512);
            defer rl.deinit();
            const pm = try runWithFeatures(testing.allocator, &m, tgt, features_mod.TargetFeatures.baselineFor(tgt), lvl, &rl);
            try testing.expect(m.isVerified());
            // Finished functions keep no growth slack (P6.S1: peak heap).
            for (m.functions.items) |*f| try testing.expect(!f.hasSlack());
            const pol = LevelPolicy.forTarget(lvl, tgt.arch);
            // Os takes only the loops that read and gain enough for their size.
            if (!pol.loop_vectorize) try testing.expectEqual(@as(u32, 0), pm.loops_vectorized);
            if (pol.loop_vectorize) try testing.expect(if (lvl == .os) pm.loops_vectorized == @as(u32, if (tgt.arch == .aarch64) 5 else 4) else pm.loops_vectorized >= 5);
            if (!pol.slp_vectorize) try testing.expectEqual(@as(u32, 0), pm.slp_groups);
            try testing.expectEqual(pm.loops_vectorized + pm.slp_groups > 0, m.requires_simd);

            // Determinism: identical input and options give byte-identical IR.
            var m2 = try Parsed.get(&ctx, &diags, vectorize_mod.fixture_src);
            defer m2.deinit();
            _ = try runWithFeatures(testing.allocator, &m2, tgt, features_mod.TargetFeatures.baselineFor(tgt), lvl, null);
            var p1: std.Io.Writer.Allocating = .init(testing.allocator);
            defer p1.deinit();
            var p2: std.Io.Writer.Allocating = .init(testing.allocator);
            defer p2.deinit();
            const t1 = try Parsed.print(&m, &p1);
            try testing.expectEqualStrings(t1, try Parsed.print(&m2, &p2));
            const lines = std.mem.count(u8, t1, "\n");
            if (lvl == .o2) o2_lines = lines;
            // Size levels duplicate few loops or none, so they stay smaller than the O2 result.
            if (lvl == .os or lvl == .oz) try testing.expect(lines < o2_lines);

            const ovls = [_]i64{ 0, 1, 3, 4, 9 };
            var n: i64 = 0;
            while (n <= 37) : (n += 1) {
                for (ovls) |ovl| {
                    const args_i = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .i32_val = 0x9E3779B1 }, .{ .isize_val = @bitCast(ovl) } };
                    var rb = try interp.runFunction(testing.allocator, &base, "drive_int", &args_i, .{ .target = tgt });
                    defer rb.deinit();
                    var ro = try interp.runFunction(testing.allocator, &m, "drive_int", &args_i, .{ .target = tgt });
                    defer ro.deinit();
                    try testing.expect(rb.status == .returned and ro.status == .returned);
                    try testing.expectEqual(rb.status.returned[0].i32_val, ro.status.returned[0].i32_val);

                    const args_f = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .isize_val = @bitCast(ovl) } };
                    var fb = try interp.runFunction(testing.allocator, &base, "drive_fp", &args_f, .{ .target = tgt });
                    defer fb.deinit();
                    var fo = try interp.runFunction(testing.allocator, &m, "drive_fp", &args_f, .{ .target = tgt });
                    defer fo.deinit();
                    try testing.expect(fb.status == .returned and fo.status == .returned);
                    try testing.expectEqual(fb.status.returned[0].i32_val, fo.status.returned[0].i32_val);
                }
                const args_d = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .i32_val = 12345 } };
                var db = try interp.runFunction(testing.allocator, &base, "local_dot", &args_d, .{ .target = tgt });
                defer db.deinit();
                var do_ = try interp.runFunction(testing.allocator, &m, "local_dot", &args_d, .{ .target = tgt });
                defer do_.deinit();
                try testing.expectEqual(db.status.returned[0].i32_val, do_.status.returned[0].i32_val);

                const args_w = [_]interp.RuntimeValue{.{ .isize_val = @bitCast(n) }};
                var wb = try interp.runFunction(testing.allocator, &base, "drive_wide", &args_w, .{ .target = tgt });
                defer wb.deinit();
                var wo = try interp.runFunction(testing.allocator, &m, "drive_wide", &args_w, .{ .target = tgt });
                defer wo.deinit();
                try testing.expect(wb.status == .returned and wo.status == .returned);
                try testing.expectEqual(wb.status.returned[0].i32_val, wo.status.returned[0].i32_val);
            }
        }
    }
}

test "P6.S1 a loop that is if-converted but not vectorized keeps no growth slack at any level" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const src =
        \\hir 0.1
        \\module @slack
        \\func @f(%p: ptr, %n: isize, %x: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    jump lp(0, %x)
        \\lp(%i: isize, %acc: i64):
        \\    %more = icmp.slt %i, %n
        \\    branch %more, body, done
        \\body:
        \\    %m = and %i, 63
        \\    %q = ptrindex.i64 %p, %m
        \\    %v = load.i64 %q [align(8)]
        \\    %t = and %acc, %v
        \\    %cnd = icmp.ult %t, 3877643077
        \\    branch %cnd, th, el
        \\th:
        \\    %a1 = or %t, %v
        \\    %a2 = lshr %a1, 1
        \\    %a3 = xor %a1, %a2
        \\    jump mg(%a3)
        \\el:
        \\    %b1 = mul %t, 221465553
        \\    jump mg(%b1)
        \\mg(%r: i64):
        \\    store %q, %r [align(8)]
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %r)
        \\done:
        \\    ret %acc
        \\}
        \\
    ;
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag_mod.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();
    for ([_]OptLevel{ .o1, .o2, .o3, .os, .oz }) |lvl| {
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        try verifier_mod.verify(&m, &diags, .{});
        const tgt = target_mod.Target.aarch64_macos;
        const pm = try runWithFeatures(std.testing.allocator, &m, tgt, features_mod.TargetFeatures.baselineFor(tgt), lvl, null);
        try std.testing.expectEqual(@as(u32, 0), pm.loops_vectorized);
        for (m.functions.items) |*f| try std.testing.expect(!f.hasSlack());
    }
}

test "P6.C3 what a function becomes does not depend on how many functions come before it" {
    const parser = @import("../hir/parser.zig");
    const context = @import("../core/context.zig");
    const opcodes = @import("../hir/opcodes.zig");
    const gpa = std.testing.allocator;
    const body =
        \\(%a: ptr<host>, %n: isize) -> i32 [export] {
        \\entry:
        \\    jump head(0, 0)
        \\head(%i: isize, %s: i32):
        \\    %c = icmp.slt %i, %n
        \\    branch %c, body, done
        \\body:
        \\    %p = ptrindex.i32 %a, %i
        \\    %x = load.i32 %p [align(4)]
        \\    %y = call @mix(%x)
        \\    %s1 = add %s, %y
        \\    %i1 = add %i, 1
        \\    jump head(%i1, %s1)
        \\done:
        \\    ret %s
        \\}
        \\
    ;
    const n = 300;
    var text: std.Io.Writer.Allocating = .init(gpa);
    defer text.deinit();
    try text.writer.writeAll("hir 0.1\nmodule @many\nfunc @mix(%x: i32) -> i32 {\nentry:\n    %y = mul %x, 3\n    %z = add %y, 0\n    ret %z\n}\n");
    for (0..n) |i| try text.writer.print("func @f{d}{s}", .{ i, body });

    const target = target_mod.Target.aarch64_macos;
    for ([_]OptLevel{ .o1, .o2, .o3, .os }) |level| {
        var ctx = context.Context.init(gpa, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag_mod.DiagnosticBag.init(gpa, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, text.written(), &diags);
        defer mod.deinit();
        try verifier_mod.verify(&mod, &diags, .{});
        _ = try run(gpa, &mod, target, level, null);
        // The helper leaves the module once it is inlined everywhere.
        const all = mod.functions.items;
        try std.testing.expectEqual(@as(usize, n), all.len);
        const first = &all[all.len - n];
        const last = &all[all.len - 1];
        try std.testing.expectEqual(first.blocks.items.len, last.blocks.items.len);
        try std.testing.expectEqual(first.insts.items.len, last.insts.items.len);
        for (first.insts.items, last.insts.items) |a, b| {
            try std.testing.expectEqual(a.opcode, b.opcode);
            if (level != .os) try std.testing.expect(opcodes.fromId(b.opcode) != .call);
        }
    }
}

test "P6.R14 a short loop with a removed duplicate is still unrolled completely" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const opcodes = @import("../hir/opcodes.zig");
    const gpa = std.testing.allocator;
    // The address is computed twice, as front ends do: GVN removes one of them and DCE finds nothing.
    const src =
        \\hir 0.1
        \\module @short
        \\func @carry(%b: ptr<host>, %c0: i64) -> i64 [export] {
        \\entry:
        \\    jump head(%c0, 0)
        \\head(%c: i64, %k: isize):
        \\    %g = icmp.slt %k, 4
        \\    branch %g, body, done
        \\body:
        \\    %p = ptrindex.i64 %b, %k
        \\    %x = load.i64 %p [align(8)]
        \\    %y = add %x, %c
        \\    %o = icmp.ult %y, %c
        \\    %z = booltoint.i64 %o
        \\    %q = ptrindex.i64 %b, %k
        \\    store %q, %y [align(8)]
        \\    %k1 = add %k, 1
        \\    jump head(%z, %k1)
        \\done:
        \\    ret %c
        \\}
    ;
    var ctx = context.Context.init(gpa, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag_mod.DiagnosticBag.init(gpa, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier_mod.verify(&mod, &diags, .{});
    _ = try run(gpa, &mod, target_mod.Target.aarch64_macos, .o2, null);
    const func = &mod.functions.items[0];
    var stores: u32 = 0;
    for (func.block_order.items) |bid| for (func.blocks.items[bid.toIndex().?].insts.items) |iid| {
        const op = opcodes.fromId(func.insts.items[iid.toIndex().?].opcode).?;
        if (op == .store) stores += 1;
        try std.testing.expect(op != .branch);
    };
    try std.testing.expectEqual(4, stores);
}

test "P6.X a loop around a fully unrolled one is vectorized where products of 64-bit lanes are cheap" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const gpa = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @hash
        \\func @mix(%a: ptr<host>, %n: isize) -> i64 [export] {
        \\entry:
        \\    jump lp(0, 0)
        \\lp(%i: isize, %s: i64):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %p = ptrindex.i64 %a, %i
        \\    %x = load.i64 %p [align(8)]
        \\    jump in(0, %x)
        \\in(%k: i64, %y: i64):
        \\    %g = icmp.slt %k, 4
        \\    branch %g, ib, od
        \\ib:
        \\    %u = lshr %y, 12
        \\    %v = xor %y, %u
        \\    %w = shl %v, 25
        \\    %z = xor %v, %w
        \\    %m = mul %z, 2685821657736338717
        \\    %k1 = add %k, 1
        \\    jump in(%k1, %m)
        \\od:
        \\    %s1 = add %s, %y
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %s1)
        \\done:
        \\    ret %s
        \\}
    ;
    const t = target_mod.Target.x86_64_linux;
    for ([_][]const u8{ "x86-64-v3", "x86-64" }, [_]bool{ true, false }) |cpu, want| {
        var ctx = context.Context.init(gpa, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag_mod.DiagnosticBag.init(gpa, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier_mod.verify(&mod, &diags, .{});
        const m = try runWithFeatures(gpa, &mod, t, try features_mod.parseCpuAndFeatures(t, cpu, null), .o2, null);
        try std.testing.expectEqual(want, m.loops_vectorized == 1);
        try verifier_mod.verify(&mod, &diags, .{});
    }
}

test "P6.VX the sum of a vectorized inner loop is folded once, also when the loop around it is unrolled" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const al = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @m
        \\func @f(%a: ptr, %b: ptr, %w: isize) -> i32 [cc(c), export] {
        \\entry:
        \\    jump rows(0, 0)
        \\rows(%s: i32, %y: isize):
        \\    %more = icmp.slt %y, 16
        \\    branch %more, row, done
        \\row:
        \\    %o = mul %y, %w
        \\    %p = ptrindex.i8 %a, %o
        \\    %q = ptrindex.i8 %b, %o
        \\    jump cols(%s, 0)
        \\cols(%t: i32, %x: isize):
        \\    %in = icmp.slt %x, 16
        \\    branch %in, body, next
        \\body:
        \\    %pp = ptrindex.i8 %p, %x
        \\    %u = load.i8 %pp [align(1)]
        \\    %qp = ptrindex.i8 %q, %x
        \\    %v = load.i8 %qp [align(1)]
        \\    %u4 = zext.i32 %u
        \\    %v4 = zext.i32 %v
        \\    %d = sub %u4, %v4
        \\    %neg = icmp.slt %d, 0
        \\    %m = neg %d
        \\    %abs = select %neg, %m, %d
        \\    %t1 = add %t, %abs
        \\    %x1 = add %x, 1
        \\    jump cols(%t1, %x1)
        \\next:
        \\    %y1 = add %y, 1
        \\    jump rows(%t, %y1)
        \\done:
        \\    ret %s
        \\}
    ;
    for ([_]target_mod.Target{ .x86_64_linux, .aarch64_macos }) |t| for ([_]OptLevel{ .o2, .o3 }) |level| {
        var ctx = context.Context.init(al, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(al, 4);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        _ = try runWithFeatures(al, &mod, t, features_mod.TargetFeatures.baselineFor(t), level, null);
        try verifier.verify(&mod, &diags, .{});
        var folds: u32 = 0;
        for (mod.functions.items[0].insts.items) |inst| folds += @intFromBool(inst.alive and @import("../hir/opcodes.zig").fromId(inst.opcode) == .reduce_add);
        try std.testing.expectEqual(1, folds);
    };
}
