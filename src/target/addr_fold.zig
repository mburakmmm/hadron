//! M05P/P3.2 target-independent support for immediate operands and addressing-mode folding in
//! the native selectors: integer constants behind HIR operands, and the per-value decision whether
//! an address computation (`ptrindex`/`ptradd`/`fieldaddr`) is absorbed by every load/store using
//! it. Which addresses a target can absorb is the target's decision (`foldable` below).
const std = @import("std");
const ids = @import("../core/ids.zig");
const module_mod = @import("../hir/module.zig");
const opcodes = @import("../hir/opcodes.zig");

/// Operands of an instruction in either storage form; plain value lists are copied into `buf`
/// (null when they do not fit).
pub fn instOps(func: *const module_mod.Function, iid: ids.InstId, buf: []module_mod.Operand) ?[]const module_mod.Operand {
    if (func.instRichOperands(iid)) |r| return r;
    const vals = func.instOperands(iid) orelse return buf[0..0];
    if (vals.len > buf.len) return null;
    for (vals, 0..) |v, i| buf[i] = .{ .value = v };
    return buf[0..vals.len];
}

/// A shift amount that is below `bits` by construction: `and y, c` with `c < bits`.
/// `y` is the amount to shift by when the machine takes it modulo `bits` (`c == bits - 1`).
pub const MaskedAmount = struct { amount: ids.ValueId, y: ?ids.ValueId };

pub fn maskedAmount(func: *const module_mod.Function, op: module_mod.Operand, bits: u16) ?MaskedAmount {
    if (op != .value) return null;
    const d = func.values.items[op.value.toIndex() orelse return null].def;
    if (d != .inst_result) return null;
    const inst = func.insts.items[d.inst_result.inst.toIndex().?];
    if (!inst.alive or opcodes.fromId(inst.opcode) != .bit_and) return null;
    var buf: [2]module_mod.Operand = undefined;
    const ops = instOps(func, d.inst_result.inst, &buf) orelse return null;
    if (ops.len != 2) return null;
    for (0..2) |i| {
        const c = intConstOf(func, ops[i]) orelse continue;
        if (c < 0 or c >= bits) continue;
        return .{ .amount = op.value, .y = if (c == bits - 1 and ops[1 - i] == .value) ops[1 - i].value else null };
    }
    return null;
}

/// Integer constant behind an operand: an integer literal, or a value defined by a live `const`
/// with an integer literal.
pub fn intConstOf(func: *const module_mod.Function, op: module_mod.Operand) ?i128 {
    switch (op) {
        .literal => |l| return if (l == .int) l.int else null,
        .value => |v| {
            const vi = v.toIndex() orelse return null;
            if (vi >= func.values.items.len) return null;
            const def = func.values.items[vi].def;
            if (def != .inst_result) return null;
            const iid = def.inst_result.inst;
            const ii = iid.toIndex() orelse return null;
            if (ii >= func.insts.items.len) return null;
            const inst = func.insts.items[ii];
            if (!inst.alive or opcodes.fromId(inst.opcode) != .const_op) return null;
            var buf: [2]module_mod.Operand = undefined;
            const ops = instOps(func, iid, &buf) orelse return null;
            if (ops.len != 1 or ops[0] != .literal or ops[0].literal != .int) return null;
            return ops[0].literal.int;
        },
    }
}

/// Integer constant broadcast by a live `splat` (vector shift amounts, M05P/P4.4).
pub fn splatIntConstOf(func: *const module_mod.Function, op: module_mod.Operand) ?i128 {
    if (op != .value) return null;
    const vi = op.value.toIndex() orelse return null;
    if (vi >= func.values.items.len) return null;
    const def = func.values.items[vi].def;
    if (def != .inst_result) return null;
    const iid = def.inst_result.inst;
    const ii = iid.toIndex() orelse return null;
    if (ii >= func.insts.items.len) return null;
    const inst = func.insts.items[ii];
    if (!inst.alive or opcodes.fromId(inst.opcode) != .splat) return null;
    var buf: [2]module_mod.Operand = undefined;
    const ops = instOps(func, iid, &buf) orelse return null;
    if (ops.len != 1) return null;
    return intConstOf(func, ops[0]);
}

/// `c` modulo 2^bits (bits <= 64) as 2^amount + adjust with adjust 0, 1 or -1 (`x * c` is then
/// `x << amount` plus or minus `x`); null for every other constant.
pub fn shiftAddConst(c: i128, bits: u32) ?struct { amount: u8, adjust: i2 } {
    const u: u128 = @as(u128, @bitCast(c)) & ((@as(u128, 1) << @intCast(bits)) - 1);
    if (@popCount(u) == 1) return .{ .amount = @ctz(u), .adjust = 0 };
    if (u > 1 and @popCount(u - 1) == 1) return .{ .amount = @ctz(u - 1), .adjust = 1 };
    if (u != 0 and @popCount(u + 1) == 1 and @ctz(u + 1) < bits) return .{ .amount = @ctz(u + 1), .adjust = -1 };
    return null;
}

test "shiftAddConst splits constants next to a power of two" {
    const T = struct { c: i128, bits: u32, want: ?[2]i32 };
    for ([_]T{
        .{ .c = 0, .bits = 32, .want = null },                 .{ .c = 1, .bits = 32, .want = .{ 0, 0 } },        .{ .c = 5, .bits = 32, .want = .{ 2, 1 } },
        .{ .c = 7, .bits = 32, .want = .{ 3, -1 } },           .{ .c = -1, .bits = 32, .want = null },            .{ .c = 11, .bits = 32, .want = null },
        .{ .c = -2147483648, .bits = 32, .want = .{ 31, 0 } }, .{ .c = 0x7fff, .bits = 16, .want = .{ 15, -1 } }, .{ .c = 0x10000, .bits = 16, .want = null },
    }) |t| {
        const got = shiftAddConst(t.c, t.bits);
        if (t.want) |w| {
            try std.testing.expectEqual(w[0], got.?.amount);
            try std.testing.expectEqual(w[1], got.?.adjust);
        } else try std.testing.expect(got == null);
    }
}

/// `c` truncated to `bits` (1..64) and read as a signed value.
pub fn signedAt(c: i128, bits: u16) i64 {
    std.debug.assert(bits >= 1 and bits <= 64);
    const u: u64 = @truncate(@as(u128, @bitCast(c)));
    const sh: u6 = @intCast(64 - bits);
    return @as(i64, @bitCast(u << sh)) >> sh;
}

/// Defining instruction of an address value when it is a live `ptrindex`/`ptradd`/`fieldaddr`.
pub const AddrDef = struct {
    op: opcodes.Opcode,
    inst: ids.InstId,
    ops: []const module_mod.Operand,
};

pub fn addrDef(func: *const module_mod.Function, ptr: ids.ValueId, buf: *[2]module_mod.Operand) ?AddrDef {
    const pi = ptr.toIndex() orelse return null;
    if (pi >= func.values.items.len) return null;
    const def = func.values.items[pi].def;
    if (def != .inst_result) return null;
    const iid = def.inst_result.inst;
    const inst = func.insts.items[iid.toIndex() orelse return null];
    if (!inst.alive) return null;
    const op = opcodes.fromId(inst.opcode) orelse return null;
    switch (op) {
        .ptrindex, .ptradd, .fieldaddr => {},
        else => return null,
    }
    const ops = instOps(func, iid, buf) orelse return null;
    if (ops.len == 0 or ops[0] != .value) return null;
    return .{ .op = op, .inst = iid, .ops = ops };
}

/// Number of operand and edge-argument uses of every value in live blocks. Caller owns the slice.
pub fn countUses(allocator: std.mem.Allocator, func: *const module_mod.Function) error{OutOfMemory}![]u32 {
    const total = try allocator.alloc(u32, func.values.items.len);
    @memset(total, 0);
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            if (!func.insts.items[iid.toIndex().?].alive) continue;
            var buf: [2]module_mod.Operand = undefined;
            const ops: []const module_mod.Operand = instOps(func, iid, &buf) orelse blk: {
                // Long plain operand lists: count them directly.
                for (func.instOperands(iid).?) |v| count(total, v);
                break :blk &.{};
            };
            for (ops) |o| {
                if (o == .value) count(total, o.value);
            }
            switch (func.instExtra(iid) orelse .none) {
                .jump => |e| countEdge(func, total, e),
                .branch => |br| {
                    countEdge(func, total, br.then_edge);
                    countEdge(func, total, br.else_edge);
                },
                .switch_data => |sw| {
                    countEdge(func, total, sw.default_edge);
                    for (sw.cases.slice(module_mod.SwitchCase, func.switch_cases.items)) |c| countEdge(func, total, c.edge);
                },
                else => {},
            }
        }
    }
    return total;
}

/// Per value: true when it is an address computation whose every use is the address operand of a
/// `load` or `store` for which `folder.foldable(ptr, access_ty)` holds, so the selector can absorb
/// it into each access and never materialize it. Any other use (edge argument, stored as data,
/// call argument, ...) keeps it in a register. Caller owns the slice.
pub fn computeFolds(allocator: std.mem.Allocator, func: *const module_mod.Function, folder: anytype) ![]bool {
    const total = try countUses(allocator, func);
    defer allocator.free(total);
    const folded = try allocator.alloc(u32, total.len);
    defer allocator.free(folded);
    @memset(folded, 0);

    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            const inst = func.insts.items[iid.toIndex().?];
            if (!inst.alive) continue;
            const op = opcodes.fromId(inst.opcode) orelse continue;
            if (op != .load and op != .store) continue;
            var buf: [2]module_mod.Operand = undefined;
            const ops = instOps(func, iid, &buf) orelse continue;
            const access_ty: ?ids.TypeId = switch (op) {
                .load => if (ops.len == 1) inst.ty else null,
                else => if (ops.len == 2 and ops[1] == .value) func.values.items[ops[1].value.toIndex().?].ty else null,
            };
            const aty = access_ty orelse continue;
            if (ops[0] != .value) continue;
            // A pointer also stored as data keeps that value use counted above, so it stays unfolded.
            if (folder.foldable(ops[0].value, aty)) count(folded, ops[0].value);
        }
    }
    const out = try allocator.alloc(bool, total.len);
    for (out, total, folded) |*o, t, f| o.* = t > 0 and t == f;
    return out;
}

fn count(t: []u32, v: ids.ValueId) void {
    const vi = v.toIndex() orelse return;
    if (vi < t.len) t[vi] += 1;
}

fn countEdge(func: *const module_mod.Function, t: []u32, e: module_mod.Edge) void {
    for (e.args.slice(module_mod.Operand, func.edge_arg_pool.items)) |a| {
        if (a == .value) count(t, a.value);
    }
}

test "signedAt truncates and sign-extends" {
    try std.testing.expectEqual(@as(i64, -1), signedAt(0xffff_ffff, 32));
    try std.testing.expectEqual(@as(i64, 4095), signedAt(4095, 32));
    try std.testing.expectEqual(@as(i64, -1), signedAt(-1, 64));
    try std.testing.expectEqual(@as(i64, std.math.minInt(i64)), signedAt(@as(i128, 1) << 63, 64));
    try std.testing.expectEqual(@as(i64, -128), signedAt(0x80, 8));
    try std.testing.expectEqual(@as(i64, 0), signedAt(@as(i128, 1) << 32, 32));
}

test "computeFolds: only addresses whose every use is a foldable load/store address" {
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
        \\module @af
        \\func @f(%a: ptr<host>, %i: isize, %o: ptr<host>) -> ptr<host> {
        \\entry:
        \\    %p = ptrindex.i64 %a, %i
        \\    %x = load.i64 %p [align(8)]
        \\    %q = ptrindex.i64 %a, 3
        \\    store %q, %x [align(8)]
        \\    %r = ptrindex.i64 %o, %i
        \\    store %r, %r [align(8)]
        \\    %s = ptrindex.i64 %a, 1
        \\    %y = load.i64 %s [align(8)]
        \\    ret %s
        \\}
    , &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    const func = &mod.functions.items[0];
    const AllFoldable = struct {
        pub fn foldable(_: @This(), _: ids.ValueId, _: ids.TypeId) bool {
            return true;
        }
    };
    const folds = try computeFolds(std.testing.allocator, func, AllFoldable{});
    defer std.testing.allocator.free(folds);
    // Results in order: p x q r s y.
    var res: [6]bool = undefined;
    var k: usize = 0;
    for (func.blocks.items[func.block_order.items[0].toIndex().?].insts.items) |iid| {
        for (func.instResults(iid) orelse &.{}) |r| {
            res[k] = folds[r.toIndex().?];
            k += 1;
        }
    }
    // %p, %q fold; %r is also stored as data; %s is also returned; non-address values never fold.
    try std.testing.expectEqualSlices(bool, &.{ true, false, true, false, false, false }, res[0..k]);
}
