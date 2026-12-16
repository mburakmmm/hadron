//! HIR §5.2 NaN canonicalization planning shared by native backends.
//!
//! Every FP operation that can produce a NaN must observably return the format's canonical
//! positive quiet NaN. Hardware does not: x86 SSE generates a negative default NaN and both x86 and
//! AArch64 (FPCR.DN = 0, the OS default) propagate input NaN payloads and signs. Backends therefore
//! canonicalize such results with an explicit `isnan ? canonical : x` sequence.
//!
//! A NaN's payload/sign is only observable through bit-preserving uses (stores, returns, calls,
//! block arguments, bitcasts, sign operations, lane moves, selects, ...). A use that only depends on
//! whether the operand is NaN — arithmetic that itself canonicalizes, comparisons, classification,
//! FP-to-int conversions — yields identical results for every NaN encoding, so a value whose uses
//! are all of that kind may skip canonicalization. Anything unknown counts as observing.
const std = @import("std");
const module_mod = @import("../hir/module.zig");
const opcodes = @import("../hir/opcodes.zig");
const types_mod = @import("../hir/types.zig");

pub const canonical_f32: u32 = 0x7fc0_0000;
pub const canonical_f64: u64 = 0x7ff8_0000_0000_0000;

/// Operations whose result may be a hardware NaN with a non-canonical encoding.
pub fn producesArithNan(op: opcodes.Opcode) bool {
    return switch (op) {
        .fadd, .fsub, .fmul, .fdiv, .fsqrt, .fma, .fmin, .fmax, .fminnum, .fmaxnum => true,
        .ffloor, .fceil, .ftrunc, .froundeven => true,
        .fpext, .fptrunc, .fpconvert => true,
        .reduce_fadd, .reduce_fmul, .reduce_fmin, .reduce_fmax => true,
        else => false,
    };
}

/// Uses whose observable result is identical for every NaN encoding of the operand.
fn nanInsensitiveUse(op: opcodes.Opcode) bool {
    if (producesArithNan(op)) return true;
    return switch (op) {
        .fcmp_oeq, .fcmp_one, .fcmp_olt, .fcmp_ole, .fcmp_ogt, .fcmp_oge, .fcmp_ord => true,
        .fcmp_ueq, .fcmp_une, .fcmp_ult, .fcmp_ule, .fcmp_ugt, .fcmp_uge, .fcmp_uno => true,
        .fisnan, .fisinf, .fisfinite => true,
        .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating => true,
        else => false,
    };
}

/// Element format of an FP scalar or FP vector type that native backends compute in f32/f64
/// registers; null for everything else (f16/bf16 results are canonicalized by their helpers).
pub fn fpFormat(pool: *const types_mod.TypePool, ty: anytype) ?enum { f32, f64 } {
    const td = pool.get(ty) orelse return null;
    const elem = switch (td) {
        .vec => |v| pool.get(v.elem) orelse return null,
        else => td,
    };
    return switch (elem) {
        .f32 => .f32,
        .f64 => .f64,
        else => null,
    };
}

/// Returns, per HIR value index, whether the backend must canonicalize the value right after the
/// instruction that defines it. Caller owns the returned slice.
pub fn plan(allocator: std.mem.Allocator, mod: *const module_mod.Module, func: *const module_mod.Function) ![]bool {
    const n = func.values.items.len;
    const observed = try allocator.alloc(bool, n);
    defer allocator.free(observed);
    @memset(observed, false);

    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            const inst = func.insts.items[iid.toIndex().?];
            if (!inst.alive) continue;
            const op = opcodes.fromId(inst.opcode) orelse return error.InvalidOpcode;
            const insensitive = nanInsensitiveUse(op);
            if (func.instRichOperands(iid)) |rich| {
                for (rich) |o| {
                    if (o == .value and !insensitive) markValue(observed, o.value);
                }
            } else if (func.instOperands(iid)) |vals| {
                if (!insensitive) for (vals) |v| markValue(observed, v);
            }
            // Block arguments transfer bits unchanged: always observing.
            const extra = func.instExtra(iid) orelse .none;
            switch (extra) {
                .jump => |edge| markEdge(func, edge, observed),
                .branch => |br| {
                    markEdge(func, br.then_edge, observed);
                    markEdge(func, br.else_edge, observed);
                },
                .switch_data => |sw| {
                    markEdge(func, sw.default_edge, observed);
                    for (sw.cases.slice(module_mod.SwitchCase, func.switch_cases.items)) |c| markEdge(func, c.edge, observed);
                },
                else => {},
            }
        }
    }

    const need = try allocator.alloc(bool, n);
    errdefer allocator.free(need);
    @memset(need, false);
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            const inst = func.insts.items[iid.toIndex().?];
            if (!inst.alive) continue;
            const op = opcodes.fromId(inst.opcode) orelse return error.InvalidOpcode;
            if (!producesArithNan(op)) continue;
            for (func.instResults(iid) orelse &.{}) |r| {
                const ri = r.toIndex() orelse continue;
                if (ri >= n) continue;
                if (observed[ri] and fpFormat(&mod.types, func.values.items[ri].ty) != null) need[ri] = true;
            }
        }
    }
    return need;
}

fn markValue(observed: []bool, v: anytype) void {
    const vi = v.toIndex() orelse return;
    if (vi < observed.len) observed[vi] = true;
}

fn markEdge(func: *const module_mod.Function, edge: module_mod.Edge, observed: []bool) void {
    for (edge.args.slice(module_mod.Operand, func.edge_arg_pool.items)) |arg| {
        if (arg == .value) markValue(observed, arg.value);
    }
}

test "plan canonicalizes only NaN-producing FP values with bit-observing uses" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const diag = @import("../core/diag.zig");
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx,
        \\hir 0.1
        \\module @canon
        \\func @f(%a: f64, %b: f64, %p: ptr<host>) -> f64 {
        \\entry:
        \\    %m = fmul %a, %b
        \\    %s = fadd %m, %a
        \\    %c = fcmp.olt %s, %b
        \\    %q = fdiv %a, %b
        \\    store %p, %q [align(8)]
        \\    %n = fneg %a
        \\    %r = fsub %a, %b
        \\    %k = fneg %r
        \\    %t = fsqrt %a
        \\    branch %c, x(%t), x(%s)
        \\x(%v: f64):
        \\    %w = fadd %v, %k
        \\    ret %w
        \\}
    , &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    const func = &mod.functions.items[0];
    const need = try plan(std.testing.allocator, &mod, func);
    defer std.testing.allocator.free(need);
    // Results in definition order: m s c q n r k t (entry), w (x).
    const expected = [_]bool{ false, true, false, true, false, true, false, true, true };
    var got: [expected.len]bool = undefined;
    var k: usize = 0;
    for (func.block_order.items) |bid| {
        for (func.blocks.items[bid.toIndex().?].insts.items) |iid| {
            for (func.instResults(iid) orelse &.{}) |r| {
                got[k] = need[r.toIndex().?];
                k += 1;
            }
        }
    }
    try std.testing.expectEqual(expected.len, k);
    try std.testing.expectEqualSlices(bool, &expected, &got);
}
