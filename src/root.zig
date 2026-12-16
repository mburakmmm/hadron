const std = @import("std");

/// Core foundation modules (no compiler-layer dependencies).
pub const version = @import("core/version.zig");
pub const ids = @import("core/ids.zig");
pub const limits = @import("core/limits.zig");
pub const arena = @import("core/arena.zig");
pub const context = @import("core/context.zig");
pub const diag = @import("core/diag.zig");

/// Target descriptors, target-driven layout, and feature/legalization tables.
pub const target = struct {
    pub const descriptor = @import("target/target.zig");
    pub const layout = @import("target/layout.zig");
    pub const features = @import("target/features.zig");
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
        pub const frame = @import("targets/aarch64/frame.zig");
        pub const emit = @import("targets/aarch64/emit.zig");
    };
    pub const x86_64 = struct {
        pub const abi = @import("targets/x86_64/abi.zig");
        pub const encoder = @import("targets/x86_64/encoder.zig");
        pub const codegen = @import("targets/x86_64/codegen.zig");
    };
};

/// AOT code generation orchestration.
pub const codegen = struct {
    pub const aot = @import("codegen/aot.zig");
};

/// Machine IR representation and lowering helpers.
pub const mir = struct {
    pub const ir = @import("mir/mir.zig");
    pub const parallel_copy = @import("mir/parallel_copy.zig");
    pub const regalloc = @import("mir/regalloc.zig");
};

/// Optimizer analysis manager, CFG/dominance, use-def, effects, and work budgets.
pub const opt = struct {
    pub const effects = @import("opt/effects.zig");
    pub const cfg = @import("opt/cfg.zig");
    pub const use_def = @import("opt/use_def.zig");
    pub const budget = @import("opt/budget.zig");
    pub const analysis_manager = @import("opt/analysis_manager.zig");
};

/// Object image representation and direct binary object writers.
pub const object = struct {
    pub const image = @import("object/image.zig");
    pub const macho = @import("object/macho.zig");
    pub const elf = @import("object/elf.zig");
    pub const coff = @import("object/coff.zig");
};

/// Linker adapters.
pub const link = struct {
    pub const platform = @import("link/platform_link.zig");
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
