//! P6.Z3: `c ? a op b : a` becomes `a op (c ? b : 0)` for a value `a` that a loop carries.
//!
//! The same number of operations, but the choice no longer waits for `a`: only the operation itself
//! is left on the chain from one iteration to the next. Integer `add`, `sub`, `or` and `xor` keep `a`
//! when the other operand is zero, so the value is the same.

const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const dce_mod = @import("dce.zig");
const use_def_mod = @import("use_def.zig");
const va = @import("vec_analysis.zig");

/// Returns the number of selects changed.
pub fn run(allocator: std.mem.Allocator, mod: *module_mod.Module, f_idx: usize) module_mod.ModuleError!u32 {
    const func = &mod.functions.items[f_idx];
    var ud: ?use_def_mod.UseDefAnalysis = null;
    defer if (ud) |*u| u.deinit(allocator);
    // Results made here: the next link of an unrolled chain.
    var made: std.AutoHashMapUnmanaged(ids.ValueId, void) = .empty;
    defer made.deinit(allocator);
    var n: u32 = 0;
    for (func.block_order.items) |bid| {
        if (!func.blocks.items[bid.toIndex().?].alive) continue;
        var pos: usize = 0;
        while (pos < func.blocks.items[bid.toIndex().?].insts.items.len) : (pos += 1) {
            const sel = func.blocks.items[bid.toIndex().?].insts.items[pos];
            if (!func.insts.items[sel.toIndex().?].alive or va.opcodeOf(func, sel) != .select) continue;
            var ss: [4]Operand = undefined;
            const s: [3]Operand = (va.instOps(func, sel, &ss) orelse continue)[0..3].*;
            const old = func.instResults(sel).?[0];
            const ty = va.valueType(func, old);
            if (!va.isIntType(&mod.types, ty) or s[0] != .value) continue;
            for ([2]usize{ 1, 2 }) |side| {
                const a = s[3 - side];
                if (a != .value or s[side] != .value) continue;
                switch (func.values.items[a.value.toIndex().?].def) {
                    .block_param => |bp| if (ids.BlockId.eql(bp.block, func.block_order.items[0])) continue,
                    .inst_result => if (!made.contains(a.value)) continue,
                    .func_param => continue,
                }
                const d = va.defInst(func, s[side].value) orelse continue;
                const op = va.opcodeOf(func, d) orelse continue;
                if (op != .add and op != .sub and op != .bit_or and op != .bit_xor) continue;
                var ds: [4]Operand = undefined;
                const o = va.instOps(func, d, &ds) orelse continue;
                const first = same(o[0], a.value);
                if (!first and (op == .sub or !same(o[1], a.value))) continue;
                const b = if (first) o[1] else o[0];
                // A constant is as good inside: AArch64 increments under a condition.
                if (b != .value or same(b, a.value) or va.constIntOperand(func, b) != null) continue;
                // The choice waits for `a` anyway.
                if (reads(func, s[0].value, a.value) or reads(func, b.value, a.value)) continue;
                if (ud == null) ud = try use_def_mod.UseDefAnalysis.compute(allocator, func);
                if (ud.?.useCount(s[side].value) != 1) continue;
                var bu: va.Builder = .{ .allocator = mod.ctx.allocator, .mod = mod, .func = func, .block = bid, .cursor = pos };
                const zero: Operand = .{ .value = try bu.constant(ty, .{ .int = 0 }) };
                const pick = try bu.value(.select, func.insts.items[sel.toIndex().?].ty, &.{ s[0], if (side == 1) b else zero, if (side == 1) zero else b }, ty, .none);
                const new = try bu.binop(op, a, .{ .value = pick }, ty);
                _ = use_def_mod.replaceAllUses(func, old, new);
                func.insts.items[sel.toIndex().?].alive = false;
                func.insts.items[d.toIndex().?].alive = false;
                try made.put(allocator, new, {});
                pos = bu.cursor.?;
                n += 1;
                break;
            }
        }
    }
    if (n > 0) dce_mod.dropDead(func);
    return n;
}

const Operand = module_mod.Operand;

fn same(o: Operand, v: ids.ValueId) bool {
    return o == .value and ids.ValueId.eql(o.value, v);
}

/// Whether `v` is computed from `a` directly.
fn reads(func: *const module_mod.Function, v: ids.ValueId, a: ids.ValueId) bool {
    const d = va.defInst(func, v) orelse return ids.ValueId.eql(v, a);
    var os: [4]Operand = undefined;
    for (va.instOps(func, d, &os) orelse return true) |o| if (same(o, a)) return true;
    return false;
}

fn expectSame(src: []const u8, want: u32, comptime pass: anytype, inputs: []const [2]i64) !void {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    const target_mod = @import("../target/target.zig");
    const alloc = std.testing.allocator;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var base = try parser.parse(&ctx, src, &diags);
    defer base.deinit();
    try verifier.verify(&base, &diags, .{});
    var m = try parser.parse(&ctx, src, &diags);
    defer m.deinit();
    try verifier.verify(&m, &diags, .{});
    try std.testing.expectEqual(want, try pass(alloc, &m));
    try verifier.verify(&m, &diags, .{});
    for (inputs) |in| {
        const args = [_]interp.RuntimeValue{ .{ .i64_val = @bitCast(in[0]) }, .{ .i64_val = @bitCast(in[1]) } };
        var a = try interp.runFunction(alloc, &base, "f", &args, .{ .target = target_mod.Target.x86_64_linux });
        defer a.deinit();
        var b = try interp.runFunction(alloc, &m, "f", &args, .{ .target = target_mod.Target.x86_64_linux });
        defer b.deinit();
        try std.testing.expectEqual(a.status.returned[0].i64_val, b.status.returned[0].i64_val);
    }
}

test "P6.Z3 a loop-carried value is updated by a chosen operand" {
    const alloc = std.testing.allocator;
    const Case = struct { op: []const u8 = "xor %s, %x", sel: []const u8 = "select %c, %y, %s", more: []const u8 = "%s", n: u32 };
    for ([_]Case{
        .{ .n = 1 },
        .{ .op = "add %x, %s", .n = 1 },
        .{ .op = "sub %s, %x", .n = 1 },
        .{ .op = "or %s, %x", .sel = "select %c, %s, %y", .n = 1 },
        // Zero does not keep the value.
        .{ .op = "sub %x, %s", .n = 0 },
        .{ .op = "and %s, %x", .n = 0 },
        .{ .op = "mul %s, %x", .n = 0 },
        .{ .op = "add %s, 3", .n = 0 },
        .{ .op = "add %s, %s", .n = 0 },
        // Another choice, or a result that something else reads.
        .{ .sel = "select %c, %y, %x", .n = 0 },
        .{ .more = "%y", .n = 0 },
    }, 0..) |c, ci| {
        errdefer std.debug.print("case {d}\n", .{ci});
        const src = try std.fmt.allocPrint(alloc,
            \\hir 0.1
            \\module @m
            \\func @f(%a: i64, %b: i64) -> i64 {{
            \\entry:
            \\    jump h(0, %b, 0)
            \\h(%i: i64, %s: i64, %q: i64):
            \\    %go = icmp.slt %i, 9
            \\    branch %go, body, done
            \\body:
            \\    %x = mul %i, %a
            \\    %t = and %x, 4
            \\    %c = icmp.ne %t, 0
            \\    %y = {s}
            \\    %w = {s}
            \\    %q1 = add %q, {s}
            \\    %i1 = add %i, 1
            \\    jump h(%i1, %w, %q1)
            \\done:
            \\    %u = xor %q, %s
            \\    ret %u
            \\}}
        , .{ c.op, c.sel, c.more });
        defer alloc.free(src);
        try expectSame(src, c.n, struct {
            fn pass(a: std.mem.Allocator, m: *module_mod.Module) !u32 {
                return run(a, m, 0);
            }
        }.pass, &.{ .{ 3, 5 }, .{ 7, 0 }, .{ -1, -9 } });
    }
}
