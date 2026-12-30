//! P6.W2: x86-64 tests two floating-point results for NaN with one compare, where both are known
//! before either has to be. A store needs its value tested, so of
//!
//!   %a = fadd ..;  store %p, %a;  %b = fsub ..;  store %q, %b
//!
//! the first store moves down to the second one. It passes only instructions without effects, and
//! accesses to memory that is known to be apart from its own; nothing it passes looks at the bits
//! of its value.

const std = @import("std");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const layout_mod = @import("../target/layout.zig");
const target_mod = @import("../target/target.zig");
const fp_canon = @import("../target/fp_canon.zig");
const wide_mask = @import("../target/wide_mask.zig");
const alias_mod = @import("alias.zig");
const effects_mod = @import("effects.zig");
const use_def_mod = @import("use_def.zig");

/// Returns the number of stores that moved.
pub fn run(allocator: std.mem.Allocator, mod: *module_mod.Module, f_idx: usize, target: target_mod.Target) !u32 {
    const func = &mod.functions.items[f_idx];
    var plan: ?fp_canon.Plan = null;
    defer if (plan) |p| {
        allocator.free(p.need);
        allocator.free(p.observed);
    };
    var aa: ?alias_mod.AliasAnalysis = null;
    defer if (aa) |*a| a.deinit(allocator);

    var moved: u32 = 0;
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        var stores: u32 = 0;
        for (blk.insts.items) |iid| stores += @intFromBool(storedFloat(mod, func, iid) != null);
        if (stores < 2) continue;
        if (plan == null) plan = try fp_canon.planUses(allocator, mod, func, .{ .lanes = true });

        // The waiting store, and whether its value was the last one tested for.
        var wait: ?usize = null;
        var k: usize = 0;
        while (k < blk.insts.items.len) : (k += 1) {
            const iid = blk.insts.items[k];
            if (!func.insts.items[iid.toIndex().?].alive) continue;
            const v = testedStore(mod, func, plan.?.need, iid);
            if (wait) |w| {
                const first = blk.insts.items[w];
                const x = storedFloat(mod, func, first).?;
                if (v != null and !ids.ValueId.eql(v.?, x) and definedIn(func, blk.insts.items[w + 1 .. k], v.?)) {
                    if (!try passes(allocator, mod, func, f_idx, target, &aa, first, x, iid, true)) {
                        wait = k;
                        continue;
                    }
                    std.mem.copyForwards(ids.InstId, blk.insts.items[w .. k - 1], blk.insts.items[w + 1 .. k]);
                    blk.insts.items[k - 1] = first;
                    moved += 1;
                    wait = null; // a pair is complete
                    continue;
                }
                if (v == null and try passes(allocator, mod, func, f_idx, target, &aa, first, x, iid, false)) continue;
            }
            wait = if (v != null and definedIn(func, blk.insts.items[0..k], v.?)) k else null;
        }
    }
    return moved;
}

/// The floating-point value `iid` stores, for plain stores.
fn storedFloat(mod: *const module_mod.Module, func: *const module_mod.Function, iid: ids.InstId) ?ids.ValueId {
    const inst = &func.insts.items[iid.toIndex().?];
    if (!inst.alive or opcodes.fromId(inst.opcode) != .store or effects_mod.classifyInst(func, iid).is_volatile) return null;
    const v = alias_mod.AliasAnalysis.instPtrOperand(func, iid, 1) orelse return null;
    return if (fp_canon.fpFormat(&mod.types, func.values.items[v.toIndex().?].ty) != null) v else null;
}

fn testedStore(mod: *const module_mod.Module, func: *const module_mod.Function, need: []const bool, iid: ids.InstId) ?ids.ValueId {
    const v = storedFloat(mod, func, iid) orelse return null;
    const i = v.toIndex().?;
    return if (i < need.len and need[i]) v else null;
}

fn definedIn(func: *const module_mod.Function, insts: []const ids.InstId, v: ids.ValueId) bool {
    for (insts) |iid| for (func.instResults(iid) orelse &.{}) |r| if (ids.ValueId.eql(r, v)) return true;
    return false;
}

/// Whether the store `first` of `x` may go behind `iid`.
fn passes(allocator: std.mem.Allocator, mod: *const module_mod.Module, func: *const module_mod.Function, f_idx: usize, target: target_mod.Target, aa: *?alias_mod.AliasAnalysis, first: ids.InstId, x: ids.ValueId, iid: ids.InstId, second: bool) !bool {
    const op = opcodes.fromId(func.insts.items[iid.toIndex().?].opcode) orelse return false;
    if (opcodes.info(op).is_terminator) return false;
    if (!second and (!fp_canon.nanInsensitiveUse(op) or wide_mask.isCompare(op))) {
        if (func.instRichOperands(iid)) |ops| {
            for (ops) |o| if (o == .value and ids.ValueId.eql(o.value, x)) return false;
        } else if (func.instOperands(iid)) |vals| {
            for (vals) |o| if (ids.ValueId.eql(o, x)) return false;
        }
    }
    const eff = effects_mod.classifyInst(func, iid);
    if (op != .load and op != .store) return eff.isSafeToSpeculate();
    if (eff.is_volatile or eff.is_atomic) return false;
    if (aa.* == null) {
        const fid: ids.FuncId = @fromBackingInt(@intCast(f_idx));
        var ud = try use_def_mod.UseDefAnalysis.compute(allocator, func);
        defer ud.deinit(allocator);
        aa.* = try alias_mod.AliasAnalysis.compute(allocator, mod, fid, &ud, target);
    }
    const p = alias_mod.AliasAnalysis.instPtrOperand(func, first, 0) orelse return false;
    const size = (layout_mod.layoutOf(target, &mod.types, func.values.items[x.toIndex().?].ty) catch return false).size;
    return aa.*.?.instModRef(mod, func, iid, aa.*.?.resolveLocation(mod, func, p, size)) == .none;
}

test "P6.W2 nan_pair: a store waits for the next tested one only past what cannot see it" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const diag = @import("../core/diag.zig");
    const alloc = std.testing.allocator;
    const Case = struct { between: []const u8, moved: u32 };
    const cases = [_]Case{
        .{ .between = "    %b = fmul %a, %y\n", .moved = 1 },
        // Memory apart from `%p`, and memory that may be the same.
        .{ .between = "    %l = load.f64 %p1 [align(8)]\n    %b = fmul %l, %y\n", .moved = 1 },
        .{ .between = "    %l = load.f64 %q [align(8)]\n    %b = fmul %l, %y\n", .moved = 0 },
        .{ .between = "    %l = load.f64 %p [align(8)]\n    %b = fmul %l, %y\n", .moved = 0 },
        .{ .between = "    store %q, %x [align(8)]\n    %b = fmul %x, %y\n", .moved = 0 },
        // Something sees the bits of the first value, reads its flags, or may trap.
        .{ .between = "    %n = bitcast.i64 %a\n    store %p1, %n [align(8)]\n    %b = fmul %x, %y\n", .moved = 0 },
        .{ .between = "    %c = fcmp.olt %a, %y\n    %b = fmul %x, %y\n", .moved = 0 },
        .{ .between = "    %t = sdiv %i, %j\n    %b = fmul %x, %y\n", .moved = 0 },
        .{ .between = "    call @g()\n    %b = fmul %x, %y\n", .moved = 0 },
        // The second value needs no test, or is known before the first store.
        .{ .between = "    %b = fneg %x\n", .moved = 0 },
        .{ .between = "", .moved = 0 },
    };
    for (cases, 0..) |c, k| {
        errdefer std.debug.print("case {d}\n", .{k});
        const early = c.between.len == 0;
        const text = try std.fmt.allocPrint(alloc, "hir 0.1\nmodule @t\nextern func @g() -> void [cc(c)]\nfunc @f(%p: ptr, %q: ptr, %x: f64, %y: f64, %i: i64, %j: i64) -> void {{\nentry:\n    %p1 = ptrindex.f64 %p, 1\n    %p2 = ptrindex.f64 %p, 2\n    %a = fadd %x, %y\n{s}    store %p, %a [align(8)]\n{s}    store %p2, %b [align(8)]\n    ret\n}}\n", .{ if (early) "    %b = fmul %x, %y\n" else "", c.between });
        defer alloc.free(text);
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, text, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        const f: usize = for (mod.functions.items, 0..) |fun, i| {
            if (!fun.is_declaration) break i;
        } else unreachable;
        const func = &mod.functions.items[f];
        const insts = func.blocks.items[func.block_order.items[0].toIndex().?].insts.items;
        const first = for (insts) |iid| {
            if (storedFloat(&mod, func, iid) != null) break iid;
        } else unreachable;
        try std.testing.expectEqual(c.moved, try run(alloc, &mod, f, .x86_64_linux));
        _ = mod.bumpRevision();
        try verifier.verify(&mod, &diags, .{});
        if (c.moved == 1) try std.testing.expect(ids.InstId.eql(first, insts[insts.len - 3]));
        try std.testing.expectEqual(@as(u32, 0), try run(alloc, &mod, f, .x86_64_linux)); // nothing is left to do
    }
}
