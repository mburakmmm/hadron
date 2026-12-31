const std = @import("std");

/// Core foundation modules (no compiler-layer dependencies).
pub const version = @import("core/version.zig");
pub const ids = @import("core/ids.zig");
pub const limits = @import("core/limits.zig");
pub const arena = @import("core/arena.zig");
pub const hash = @import("core/hash.zig");
pub const pool = @import("core/pool.zig");
pub const context = @import("core/context.zig");
pub const diag = @import("core/diag.zig");
pub const profile = @import("core/profile.zig");

/// Target descriptors, target-driven layout, and feature/legalization tables.
pub const target = struct {
    pub const descriptor = @import("target/target.zig");
    pub const layout = @import("target/layout.zig");
    pub const features = @import("target/features.zig");
    pub const cost = @import("target/cost.zig");
    pub const vec_legalize = @import("target/vec_legalize.zig");
    pub const math_helpers = @import("target/math_helpers.zig");
    pub const fp_canon = @import("target/fp_canon.zig");
    pub const addr_fold = @import("target/addr_fold.zig");
    pub const vec_const = @import("target/vec_const.zig");
    pub const wide_int = @import("target/wide_int.zig");
    pub const pair_fold = @import("target/pair_fold.zig");
    pub const code_align = @import("target/code_align.zig");
};

/// HIR representation, schema, lexer, parser, printer, verifier, and ownership modules.
pub const hir = struct {
    pub const types = @import("hir/types.zig");
    pub const opcodes = @import("hir/opcodes.zig");
    pub const module = @import("hir/module.zig");
    pub const lexer = @import("hir/lexer.zig");
    pub const parser = @import("hir/parser.zig");
    pub const printer = @import("hir/printer.zig");
    pub const verifier = @import("hir/verifier.zig");
};

/// Reference interpreter and checked abstract memory modules.
pub const interp = struct {
    pub const value = @import("interp/value.zig");
    pub const memory = @import("interp/memory.zig");
    pub const engine = @import("interp/interp.zig");
};

/// Target-specific ABI, instruction selection, and encoding backends.
pub const targets = struct {
    pub const aarch64 = struct {
        pub const abi = @import("targets/aarch64/abi.zig");
        pub const encoder = @import("targets/aarch64/encoder.zig");
        pub const selector = @import("targets/aarch64/selector.zig");
        pub const combines = @import("targets/aarch64/combines.zig");
        pub const frame = @import("targets/aarch64/frame.zig");
        pub const emit = @import("targets/aarch64/emit.zig");
    };
    pub const x86_64 = struct {
        pub const abi = @import("targets/x86_64/abi.zig");
        pub const encoder = @import("targets/x86_64/encoder.zig");
        pub const isel = @import("targets/x86_64/isel.zig");
        pub const relax = @import("targets/x86_64/relax.zig");
        pub const codegen = @import("targets/x86_64/codegen.zig");
        pub const vec_combines = @import("targets/x86_64/vec_combines.zig");
        pub const narrow = @import("targets/x86_64/narrow.zig");
        pub const mem_fold = @import("targets/x86_64/mem_fold.zig");
    };
};

/// AOT code generation orchestration.
pub const codegen = struct {
    pub const aot = @import("codegen/aot.zig");
    pub const unwind = @import("codegen/unwind.zig");
    pub const lines = @import("codegen/lines.zig");
    pub const stack_map = @import("codegen/stack_map.zig");
    pub const xcheck = @import("codegen/xcheck.zig");
    pub const fuzz_gen = @import("codegen/fuzz_gen.zig");
    pub const type_matrix = @import("codegen/type_matrix.zig");
};

/// Machine IR representation and lowering helpers.
pub const mir = struct {
    pub const ir = @import("mir/mir.zig");
    pub const parallel_copy = @import("mir/parallel_copy.zig");
    pub const dce = @import("mir/dce.zig");
    pub const copy_prop = @import("mir/copy_prop.zig");
    pub const branch_fuse = @import("mir/branch_fuse.zig");
    pub const peephole = @import("mir/peephole.zig");
    pub const jump_thread = @import("mir/jump_thread.zig");
    pub const tail_merge = @import("mir/tail_merge.zig");
    pub const switch_lower = @import("mir/switch_lower.zig");
    pub const tail_call = @import("mir/tail_call.zig");
    pub const carry_link = @import("mir/carry_link.zig");
    pub const shrink_wrap = @import("mir/shrink_wrap.zig");
    pub const const_hoist = @import("mir/const_hoist.zig");
    pub const sched = @import("mir/sched.zig");
    pub const regalloc = @import("mir/regalloc.zig");
    pub const reginfo = @import("mir/reginfo.zig");
    pub const split = @import("mir/split.zig");
    pub const remat = @import("mir/remat.zig");
};

/// Optimizer analysis manager, CFG/dominance, use-def, effects, work budgets, and optimization passes.
pub const opt = struct {
    pub const effects = @import("opt/effects.zig");
    pub const cfg = @import("opt/cfg.zig");
    pub const use_def = @import("opt/use_def.zig");
    pub const budget = @import("opt/budget.zig");
    pub const analysis_manager = @import("opt/analysis_manager.zig");
    pub const fold = @import("opt/fold.zig");
    pub const sccp = @import("opt/sccp.zig");
    pub const cfg_simplify = @import("opt/cfg_simplify.zig");
    pub const dce = @import("opt/dce.zig");
    pub const gvn = @import("opt/gvn.zig");
    pub const known_bits = @import("opt/known_bits.zig");
    pub const div_facts = @import("opt/div_facts.zig");
    pub const alias = @import("opt/alias.zig");
    pub const memory_ssa = @import("opt/memory_ssa.zig");
    pub const mem_opt = @import("opt/mem_opt.zig");
    pub const promote = @import("opt/promote.zig");
    pub const mem_expand = @import("opt/mem_expand.zig");
    pub const call_graph = @import("opt/call_graph.zig");
    pub const inliner = @import("opt/inliner.zig");
    pub const recursion = @import("opt/recursion.zig");
    pub const call_sink = @import("opt/call_sink.zig");
    pub const select_branch = @import("opt/select_branch.zig");
    pub const div_const = @import("opt/div_const.zig");
    pub const loops = @import("opt/loops.zig");
    pub const egraph = @import("opt/egraph.zig");
    pub const expand = @import("opt/expand.zig");
    pub const aggregates = @import("opt/aggregates.zig");
    pub const rewrite_validator = @import("opt/rewrite_validator.zig");
    pub const pipeline = @import("opt/pipeline.zig");
    pub const o1 = @import("opt/o1.zig");
    pub const vec_analysis = @import("opt/vec_analysis.zig");
    pub const loop_vectorize = @import("opt/loop_vectorize.zig");
    pub const vec_groups = @import("opt/vec_groups.zig");
    pub const slp_vectorize = @import("opt/slp_vectorize.zig");
    pub const loop_unroll = @import("opt/loop_unroll.zig");
    pub const lsr = @import("opt/lsr.zig");
    pub const lsr_stride = @import("opt/lsr_stride.zig");
    pub const loop_split = @import("opt/loop_split.zig");
    pub const select_operand = @import("opt/select_operand.zig");
    pub const cmp_sink = @import("opt/cmp_sink.zig");
    pub const cond_store = @import("opt/cond_store.zig");
    pub const reduce_sink = @import("opt/reduce_sink.zig");
    pub const nan_version = @import("opt/nan_version.zig");
    pub const loop_carry = @import("opt/loop_carry.zig");
    pub const loop_rotate = @import("opt/loop_rotate.zig");
    pub const branch_select = @import("opt/branch_select.zig");
    pub const vectorize = @import("opt/vectorize.zig");
};

/// Object image representation and direct binary object writers.
pub const object = struct {
    pub const image = @import("object/image.zig");
    pub const macho = @import("object/macho.zig");
    pub const elf = @import("object/elf.zig");
    pub const coff = @import("object/coff.zig");
    pub const elf_read = @import("object/elf_read.zig");
    pub const archive = @import("object/archive.zig");
};

/// Linker adapters.
pub const link = struct {
    pub const platform = @import("link/platform_link.zig");
    pub const elf_static = @import("link/elf_static.zig");
};

test {
    std.testing.refAllDecls(@This());
    std.testing.refAllDecls(target);
    std.testing.refAllDecls(hir);
    std.testing.refAllDecls(interp);
    std.testing.refAllDecls(targets);
    std.testing.refAllDecls(targets.aarch64);
    std.testing.refAllDecls(targets.x86_64);
    std.testing.refAllDecls(codegen);
    std.testing.refAllDecls(mir);
    std.testing.refAllDecls(opt);
    std.testing.refAllDecls(object);
    std.testing.refAllDecls(link);
}
