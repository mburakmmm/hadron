//! P6.U1: constant integer vectors that the program builds lane by lane or by shuffles of splats.
//!
//! HIR has no vector literal, so `{0, 1, 2, 3}` is a chain of `insertlane` or `shuffle`. A selector
//! that knows the value can make it with a few instructions and move it out of loops.
const std = @import("std");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const addr_fold = @import("addr_fold.zig");

pub const max_bytes = 32;
/// Longer chains than one insertion per byte are no constants of this kind.
const max_depth = 40;

pub const Bytes = struct { b: [max_bytes]u8 = @splat(0), len: u8 };

/// `n` lanes of `eb` bytes that each extend one byte of `lanes`, the first lane lowest.
pub const Packed = struct { lanes: u64, eb: u8, n: u8, signed: bool };

fn shape(pool: *const types.TypePool, ty: ids.TypeId) ?struct { eb: u8, lanes: u32 } {
    const d = pool.get(ty) orelse return null;
    if (d != .vec) return null;
    const e = pool.get(d.vec.elem) orelse return null;
    const eb: u8 = switch (e) {
        .i8 => 1,
        .i16 => 2,
        .i32 => 4,
        .i64 => 8,
        else => return null,
    };
    if (d.vec.lanes * @as(u32, eb) > max_bytes) return null;
    return .{ .eb = eb, .lanes = d.vec.lanes };
}

/// The bytes of `v` in memory order, when they are known.
pub fn valueOf(mod: *const module_mod.Module, func: *const module_mod.Function, v: ids.ValueId) ?Bytes {
    return eval(mod, func, v, 0);
}

fn eval(mod: *const module_mod.Module, func: *const module_mod.Function, v: ids.ValueId, depth: u32) ?Bytes {
    if (depth > max_depth) return null;
    const val = func.values.items[v.toIndex() orelse return null];
    if (val.def != .inst_result) return null;
    const s = shape(&mod.types, val.ty) orelse return null;
    const iid = val.def.inst_result.inst;
    const inst = func.insts.items[iid.toIndex() orelse return null];
    if (!inst.alive) return null;
    var buf: [2]module_mod.Operand = undefined;
    const ops = addr_fold.instOps(func, iid, &buf) orelse return null;
    var out: Bytes = .{ .len = @intCast(s.lanes * s.eb) };
    switch (opcodes.fromId(inst.opcode) orelse return null) {
        .splat => {
            const c = addr_fold.intConstOf(func, ops[0]) orelse return null;
            for (0..s.lanes) |l| put(&out, s.eb, l, c);
        },
        .insertlane => {
            if (ops.len != 3 or ops[0] != .value or ops[2] != .literal or ops[2].literal != .int) return null;
            const lane = ops[2].literal.int;
            if (lane < 0 or lane >= s.lanes) return null;
            const c = addr_fold.intConstOf(func, ops[1]) orelse return null;
            out = eval(mod, func, ops[0].value, depth + 1) orelse return null;
            put(&out, s.eb, @intCast(lane), c);
        },
        .shuffle => {
            const extra = func.instExtra(iid) orelse return null;
            if (ops.len != 2 or ops[0] != .value or ops[1] != .value or extra != .shuffle_mask) return null;
            const from = [2]Bytes{ eval(mod, func, ops[0].value, depth + 1) orelse return null, eval(mod, func, ops[1].value, depth + 1) orelse return null };
            const per: u32 = from[0].len / s.eb;
            for (extra.shuffle_mask.slice(u32, func.shuffle_indices.items), 0..) |m, l| {
                if (m >= 2 * per or l >= s.lanes) return null;
                const at = (m % per) * s.eb;
                @memcpy(out.b[l * s.eb ..][0..s.eb], from[m / per].b[at..][0..s.eb]);
            }
        },
        .bitcast => {
            if (ops.len != 1 or ops[0] != .value) return null;
            const x = eval(mod, func, ops[0].value, depth + 1) orelse return null;
            if (x.len != out.len) return null;
            out = x;
        },
        else => return null,
    }
    return out;
}

fn put(out: *Bytes, eb: u8, lane: usize, c: i128) void {
    const bits: u64 = @truncate(@as(u128, @bitCast(c)));
    for (0..eb) |i| out.b[lane * eb + i] = @truncate(bits >> @intCast(8 * i));
}

/// `b` as at most eight lanes that extend a byte each. Null as well when all lanes are equal: a
/// splat is as short.
pub fn pack(b: []const u8, allow_signed: bool) ?Packed {
    for ([_]u8{ 8, 4, 2 }) |eb| {
        const n = b.len / eb;
        if (n < 2 or n > 8) continue;
        for ([_]bool{ false, true }) |signed| {
            if (signed and !allow_signed) continue;
            var lanes: u64 = 0;
            var equal = true;
            const fits = for (0..n) |l| {
                const lane = b[l * eb ..][0..eb];
                const fill: u8 = if (signed and lane[0] >= 0x80) 0xff else 0;
                if (std.mem.indexOfNone(u8, lane[1..], &.{fill}) != null) break false;
                if (!std.mem.eql(u8, lane, b[0..eb])) equal = false;
                lanes |= @as(u64, lane[0]) << @intCast(8 * l);
            } else true;
            if (fits) return if (equal) null else .{ .lanes = lanes, .eb = eb, .n = @intCast(n), .signed = signed };
        }
    }
    return null;
}

/// What the selector does with the constant vectors of a function, by value.
pub const Plan = struct {
    /// Made from its known bytes; the operands are not read.
    made: std.DynamicBitSetUnmanaged = .{},
    /// Only read by values in `made`: needs no code.
    dead: std.DynamicBitSetUnmanaged = .{},

    pub fn deinit(p: *Plan, allocator: std.mem.Allocator) void {
        p.made.deinit(allocator);
        p.dead.deinit(allocator);
    }
    pub fn has(set: *const std.DynamicBitSetUnmanaged, v: ids.ValueId) bool {
        const i = v.toIndex() orelse return false;
        return i < set.bit_length and set.isSet(i);
    }
};

/// `allow_signed`: the target can extend bytes with their sign.
pub fn plan(allocator: std.mem.Allocator, mod: *const module_mod.Module, func: *const module_mod.Function, allow_signed: bool) error{OutOfMemory}!Plan {
    var out: Plan = .{};
    errdefer out.deinit(allocator);
    for (func.insts.items) |inst| {
        if (!inst.alive) continue;
        const op = opcodes.fromId(inst.opcode) orelse continue;
        if (op == .insertlane or op == .shuffle) break;
    } else return out;
    const uses = try addr_fold.countUses(allocator, func);
    defer allocator.free(uses);
    try out.made.resize(allocator, func.values.items.len, false);
    try out.dead.resize(allocator, func.values.items.len, false);
    var bi = func.block_order.items.len;
    while (bi > 0) {
        bi -= 1;
        const blk = &func.blocks.items[func.block_order.items[bi].toIndex().?];
        if (!blk.alive) continue;
        var i = blk.insts.items.len;
        while (i > 0) {
            i -= 1;
            const iid = blk.insts.items[i];
            const inst = func.insts.items[iid.toIndex().?];
            if (!inst.alive) continue;
            const op = opcodes.fromId(inst.opcode) orelse continue;
            if (op != .insertlane and op != .shuffle and op != .bitcast and op != .splat) continue;
            const r = (func.instResults(iid) orelse continue)[0];
            const bytes = valueOf(mod, func, r) orelse continue;
            const ri = r.toIndex().?;
            if (uses[ri] == 0) {
                out.dead.set(ri);
            } else {
                if (op == .splat or bytes.len < 16 or pack(bytes.b[0..bytes.len], allow_signed) == null) continue;
                out.made.set(ri);
            }
            var buf: [2]module_mod.Operand = undefined;
            for (addr_fold.instOps(func, iid, &buf).?) |o| if (o == .value) {
                uses[o.value.toIndex().?] -= 1;
            };
        }
    }
    return out;
}

test "P6.U1 constant vectors as extended bytes" {
    const T = std.testing;
    const q = [_]u8{ 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0 };
    try T.expectEqual(Packed{ .lanes = 0x0100, .eb = 8, .n = 2, .signed = false }, pack(&q, false).?);
    const d = [_]u8{ 0, 0, 0, 0, 1, 0, 0, 0, 2, 0, 0, 0, 3, 0, 0, 0 };
    try T.expectEqual(Packed{ .lanes = 0x03020100, .eb = 4, .n = 4, .signed = false }, pack(&d, false).?);
    const neg = [_]u8{ 0, 0, 0, 0, 0xff, 0xff, 0xff, 0xff, 0xfe, 0xff, 0xff, 0xff, 0x80, 0xff, 0xff, 0xff };
    try T.expectEqual(null, pack(&neg, false));
    try T.expectEqual(Packed{ .lanes = 0x80feff00, .eb = 4, .n = 4, .signed = true }, pack(&neg, true).?);
    const same: [32]u8 = @splat(0);
    try T.expectEqual(null, pack(&same, true));
    const wide = [_]u8{ 0, 1, 0, 0, 1, 1, 0, 0, 2, 0, 0, 0, 3, 0, 0, 0 };
    try T.expectEqual(null, pack(&wide, true)); // 256 and 257 need two bytes; as words, 1 and 1 at the odd bytes
}
