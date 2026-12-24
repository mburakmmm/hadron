//! P6.R11: what is known about the two 64-bit halves of an `i128` value, from its definition alone.
//! Double-width code is mostly made of values with one empty half (`zext` of a 64-bit value, `x << 64`,
//! `x >> 64`): the selectors leave out the work on empty halves, and the optimizer reads a half
//! directly from the value it was built from.
const std = @import("std");
const ids = @import("../core/ids.zig");
const module_mod = @import("../hir/module.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const addr_fold = @import("addr_fold.zig");

/// Halves that are zero for every execution. Unknown means false.
pub const Zero = struct { lo: bool = false, hi: bool = false };

const max_depth = 4;

const Def = struct { op: opcodes.Opcode, ops: [2]module_mod.Operand, n: usize };

fn defOf(func: *const module_mod.Function, v: ids.ValueId) ?Def {
    const vi = v.toIndex() orelse return null;
    if (vi >= func.values.items.len or func.values.items[vi].def != .inst_result) return null;
    const iid = func.values.items[vi].def.inst_result.inst;
    const inst = func.insts.items[iid.toIndex().?];
    if (!inst.alive) return null;
    var d: Def = .{ .op = opcodes.fromId(inst.opcode) orelse return null, .ops = undefined, .n = 0 };
    const ops = addr_fold.instOps(func, iid, &d.ops) orelse return null;
    if (ops.len > 2) return null;
    if (ops.ptr != &d.ops) @memcpy(d.ops[0..ops.len], ops);
    d.n = ops.len;
    return d;
}

fn is64(func: *const module_mod.Function, pool: *const types.TypePool, o: module_mod.Operand) bool {
    return o == .value and pool.get(func.values.items[o.value.toIndex().?].ty).? == .i64;
}

/// `o` is an operand of type `i128`.
pub fn zeroHalves(func: *const module_mod.Function, o: module_mod.Operand) Zero {
    return zeroAt(func, o, 0);
}

fn zeroAt(func: *const module_mod.Function, o: module_mod.Operand, depth: u32) Zero {
    if (addr_fold.intConstOf(func, o)) |c| {
        const u: u128 = @bitCast(c);
        return .{ .lo = @as(u64, @truncate(u)) == 0, .hi = u >> 64 == 0 };
    }
    if (o != .value or depth == max_depth) return .{};
    const d = defOf(func, o.value) orelse return .{};
    switch (d.op) {
        .zext, .booltoint => return .{ .hi = true }, // every narrower integer has at most 64 bits
        .shl, .lshr => {
            const n = addr_fold.intConstOf(func, d.ops[1]) orelse return .{};
            if (n < 64 or n >= 128) return .{};
            return if (d.op == .shl) .{ .lo = true } else .{ .hi = true };
        },
        .bit_and, .bit_or, .bit_xor => {
            const a = zeroAt(func, d.ops[0], depth + 1);
            const b = zeroAt(func, d.ops[1], depth + 1);
            if (d.op == .bit_and) return .{ .lo = a.lo or b.lo, .hi = a.hi or b.hi };
            return .{ .lo = a.lo and b.lo, .hi = a.hi and b.hi };
        },
        else => return .{},
    }
}

/// The `i64` value equal to the low half of `o`, when one exists already.
pub fn lowHalf(func: *const module_mod.Function, pool: *const types.TypePool, o: module_mod.Operand) ?ids.ValueId {
    return lowAt(func, pool, o, 0);
}

fn lowAt(func: *const module_mod.Function, pool: *const types.TypePool, o: module_mod.Operand, depth: u32) ?ids.ValueId {
    if (o != .value or depth == max_depth) return null;
    const d = defOf(func, o.value) orelse return null;
    switch (d.op) {
        .zext, .sext => return if (is64(func, pool, d.ops[0])) d.ops[0].value else null,
        .bit_or, .bit_xor, .add => for (0..2) |i| {
            if (zeroAt(func, d.ops[i], depth + 1).lo) return lowAt(func, pool, d.ops[1 - i], depth + 1);
        },
        else => {},
    }
    return null;
}

/// The `i64` value equal to the high half of `o`, when one exists already.
pub fn highHalf(func: *const module_mod.Function, pool: *const types.TypePool, o: module_mod.Operand) ?ids.ValueId {
    return highAt(func, pool, o, 0);
}

fn highAt(func: *const module_mod.Function, pool: *const types.TypePool, o: module_mod.Operand, depth: u32) ?ids.ValueId {
    if (o != .value or depth == max_depth) return null;
    const d = defOf(func, o.value) orelse return null;
    switch (d.op) {
        .shl => {
            if ((addr_fold.intConstOf(func, d.ops[1]) orelse return null) != 64) return null;
            return lowAt(func, pool, d.ops[0], depth + 1);
        },
        .bit_or, .bit_xor, .add => for (0..2) |i| {
            if (!zeroAt(func, d.ops[i], depth + 1).hi) continue;
            // An addition carries into the high half unless one low half is zero.
            if (d.op == .add and !zeroAt(func, d.ops[0], depth + 1).lo and !zeroAt(func, d.ops[1], depth + 1).lo) return null;
            return highAt(func, pool, d.ops[1 - i], depth + 1);
        },
        else => {},
    }
    return null;
}

test "halves of double-width values: empty ones, and the 64-bit values they came from" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const src =
        \\hir 0.1
        \\module @m
        \\func @f(%a: i64, %b: i64, %w: i128, %c: i32) -> i128 {
        \\entry:
        \\    %za = zext.i128 %a
        \\    %zb = zext.i128 %b
        \\    %sb = sext.i128 %b
        \\    %zc = zext.i128 %c
        \\    %h = shl %za, 64
        \\    %j = or %h, %zb
        \\    %s = add %h, %zb
        \\    %t = add %h, %j
        \\    %p = shl %za, 65
        \\    %r = lshr %w, 70
        \\    %q = shl %za, 63
        \\    %m = and %w, %h
        \\    %n = or %h, %zc
        \\    ret %n
        \\}
    ;
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    const f = &mod.functions.items[0];
    const a: ids.ValueId = f.params.items[0];
    const b: ids.ValueId = f.params.items[1];
    const Row = struct { z: Zero, lo: ?ids.ValueId = null, hi: ?ids.ValueId = null };
    const rows = [_]Row{
        .{ .z = .{ .hi = true }, .lo = a }, .{ .z = .{ .hi = true }, .lo = b },
        .{ .z = .{}, .lo = b },             .{ .z = .{ .hi = true } },
        .{ .z = .{ .lo = true }, .hi = a }, .{ .z = .{}, .lo = b, .hi = a },
        .{ .z = .{}, .lo = b, .hi = a }, .{ .z = .{}, .lo = b }, // the high halves add up
        .{ .z = .{ .lo = true } },       .{ .z = .{ .hi = true } },
        .{ .z = .{} }, // 63: one bit of the low half
        .{ .z = .{ .lo = true } },
        .{ .z = .{}, .hi = a },
    };
    const insts = f.blocks.items[f.block_order.items[0].toIndex().?].insts.items;
    for (rows, insts[0..rows.len]) |row, iid| {
        const o: module_mod.Operand = .{ .value = f.instResults(iid).?[0] };
        try std.testing.expectEqual(row.z, zeroHalves(f, o));
        try std.testing.expectEqual(row.lo, lowHalf(f, &mod.types, o));
        try std.testing.expectEqual(row.hi, highHalf(f, &mod.types, o));
    }
}
