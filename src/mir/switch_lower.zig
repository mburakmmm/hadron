//! P6.R9: lowering of `switch`, shared by the back ends.
//!
//! Up to three cases become compares in source order. Eight or more become a jump table when their
//! values lie close together; the others are a binary search whose leaves are such short chains. The
//! table is a list of 32-bit block offsets right behind the indirect jump, relative to its own
//! start, so it needs neither a relocation nor a data section.
//!
//! The back end supplies the instructions through `ctx`:
//! - `target(edge) MBlockId`, `args(blk, edge, *ArrayList(VReg))`, `hasLiteralArgs(edge) bool`;
//! - `test_(blk, below: bool, value) VReg`: scrutinee == value, or unsigned scrutinee < value;
//! - `index(blk, min) ?VReg`: scrutinee - min, zero-extended to 64 bits (null: not encodable);
//! - `above(blk, idx, max) VReg`: unsigned idx > max; `tableTarget(blk, idx) VReg`: the code address.

const std = @import("std");
const mir = @import("mir.zig");

/// `value` is the bit pattern, zero-extended from the scrutinee's width.
pub const Case = struct { value: u64, edge: u32 };
/// The edge number of the default case.
pub const default_edge = std.math.maxInt(u32);

const chain_max = 3;
/// Below this, a search takes at most four compares and is as fast. It is much faster where the
/// processor learns the outcomes of compares but not the targets of an indirect jump (`switch`, six
/// cases of random data: 5.7 against 21 us on an i5-12450H, 5.5 against 12.6 us on an M4).
pub const table_min_cases = 8;
/// A table entry has 4 bytes and a compare with its branch 12 to 14: a table with this many entries
/// per case is still no larger.
const table_max_sparsity = 3;
const table_max_entries = 4096;

/// The bits of a case value of a `bits` wide scrutinee.
pub fn pattern(lit: anytype, bits: u32) ?u64 {
    return switch (lit) {
        .boolean => |b| @intFromBool(b),
        .int => |v| @as(u64, @truncate(@as(u128, @bitCast(v)))) & (@as(u64, std.math.maxInt(u64)) >> @intCast(64 - bits)),
        else => null,
    };
}

fn blockOp(b: mir.MBlockId) mir.MOperand {
    return .{ .kind = .{ .block = b }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
}

fn regUse(v: mir.VReg, class: mir.RegClass) mir.MOperand {
    return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .use, .constraint = .{ .any_in_class = class } };
}

fn less(_: void, a: Case, b: Case) bool {
    return a.value < b.value;
}

/// Ends `blk` with the branches of a switch. Blocks made here follow `blk` in the layout. `cases` is
/// reordered.
/// `min_table`: fewest cases of a jump table.
pub fn lower(ctx: anytype, allocator: std.mem.Allocator, mf: *mir.MFunction, blk: mir.MBlockId, cases: []Case, min_table: u32) !void {
    const old_len = mf.block_order.items.len;
    var l: Lower(@TypeOf(ctx)) = .{ .ctx = ctx, .allocator = allocator, .mf = mf, .min_table = min_table };
    defer l.args_a.deinit(allocator);
    defer l.args_b.deinit(allocator);
    if (cases.len == 0) {
        try l.jump(blk, default_edge);
    } else if (cases.len <= chain_max) {
        try l.chain(blk, cases);
    } else {
        std.mem.sort(Case, cases, {}, less);
        if (!try l.table(blk, cases)) try l.search(blk, cases);
    }
    const order = mf.block_order.items;
    if (order.len == old_len) return;
    const at = for (order[0..old_len], 0..) |b, i| {
        if (mir.MBlockId.eql(b, blk)) break i + 1;
    } else return;
    std.mem.rotate(mir.MBlockId, order[at..], old_len - at);
}

fn Lower(comptime Ctx: type) type {
    return struct {
        const Self = @This();
        ctx: Ctx,
        allocator: std.mem.Allocator,
        mf: *mir.MFunction,
        min_table: u32,
        args_a: std.ArrayList(mir.VReg) = .empty,
        args_b: std.ArrayList(mir.VReg) = .empty,

        fn jump(l: *Self, b: mir.MBlockId, edge: u32) !void {
            try l.ctx.args(b, edge, &l.args_a);
            const t = l.ctx.target(edge);
            _ = try l.mf.appendInst(b, .{ .op = .jump, .is_terminator = true }, &.{blockOp(t)});
            try l.mf.addEdge(b, t, l.args_a.items);
        }

        fn branch(l: *Self, b: mir.MBlockId, cond: mir.VReg, t: mir.MBlockId, e: mir.MBlockId, t_args: []const mir.VReg, e_args: []const mir.VReg) !void {
            _ = try l.mf.appendInst(b, .{ .op = .branch_cond, .is_terminator = true }, &.{ regUse(cond, .gpr32), blockOp(t), blockOp(e) });
            try l.mf.addEdge(b, t, t_args);
            try l.mf.addEdge(b, e, e_args);
        }

        fn chain(l: *Self, start: mir.MBlockId, cases: []const Case) !void {
            var b = start;
            for (cases, 0..) |c, i| {
                const last = i + 1 == cases.len;
                try l.ctx.args(b, c.edge, &l.args_a);
                if (last) try l.ctx.args(b, default_edge, &l.args_b) else l.args_b.clearRetainingCapacity();
                const eq = try l.ctx.test_(b, false, c.value);
                const next = if (last) l.ctx.target(default_edge) else try l.mf.createBlock();
                try l.branch(b, eq, l.ctx.target(c.edge), next, l.args_a.items, l.args_b.items);
                b = next;
            }
        }

        fn search(l: *Self, b: mir.MBlockId, cases: []const Case) !void {
            if (cases.len <= chain_max) return l.chain(b, cases);
            const mid = cases.len / 2;
            const low = try l.ctx.test_(b, true, cases[mid].value);
            const lo = try l.mf.createBlock();
            // The subtree of `lo` is laid out before `hi`.
            const at = l.mf.block_order.items.len;
            const hi = try l.mf.createBlock();
            try l.branch(b, low, lo, hi, &.{}, &.{});
            try l.search(lo, cases[0..mid]);
            const order = l.mf.block_order.items;
            std.mem.rotate(mir.MBlockId, order[at..], 1);
            try l.search(hi, cases[mid..]);
        }

        fn table(l: *Self, b: mir.MBlockId, cases: []const Case) !bool {
            if (cases.len < l.min_table) return false;
            var min = cases[0].value;
            const top = cases[cases.len - 1].value;
            // A few unused entries at the start save the subtraction.
            if (min <= 3) min = 0;
            const last = top - min;
            if (last >= table_max_entries or last + 1 > cases.len * table_max_sparsity) return false;
            const idx = try l.ctx.index(b, min) orelse return false;

            const jump_blk = try l.mf.createBlock();
            try l.ctx.args(b, default_edge, &l.args_a);
            const above = try l.ctx.above(b, idx, last);
            try l.branch(b, above, l.ctx.target(default_edge), jump_blk, l.args_a.items, &.{});

            // [use address, imm number of targets, block..., imm target number per entry...]
            var ops: std.ArrayList(mir.MOperand) = .empty;
            defer ops.deinit(l.allocator);
            const holes = last + 1 != cases.len;
            const n_targets = cases.len + @intFromBool(holes);
            const addr = try l.ctx.tableTarget(jump_blk, idx);
            try ops.append(l.allocator, regUse(addr, .gpr64));
            try ops.append(l.allocator, imm(n_targets));
            for (0..n_targets) |k| {
                const edge = if (k < cases.len) cases[k].edge else default_edge;
                var t = l.ctx.target(edge);
                if (l.ctx.hasLiteralArgs(edge)) {
                    // The constants of one case would otherwise be live across the jump for all.
                    const own = try l.mf.createBlock();
                    try l.jump(own, edge);
                    t = own;
                    l.args_a.clearRetainingCapacity();
                } else {
                    try l.ctx.args(jump_blk, edge, &l.args_a);
                }
                try ops.append(l.allocator, blockOp(t));
                try l.mf.addEdge(jump_blk, t, l.args_a.items);
            }
            var k: usize = 0;
            for (0..@as(usize, @intCast(last)) + 1) |v| {
                const hit = cases[k].value == min + v;
                try ops.append(l.allocator, imm(if (hit) k else cases.len));
                if (hit) k += 1;
            }
            _ = try l.mf.appendInst(jump_blk, .{ .op = .jump_table, .is_terminator = true }, ops.items);
            return true;
        }
    };
}

fn imm(v: usize) mir.MOperand {
    return .{ .kind = .{ .imm_u64 = v }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
}

/// The operands of a `jump_table`: target blocks, and the target number of every entry.
pub fn tableOf(ops: []const mir.MOperand) struct { targets: []const mir.MOperand, entries: []const mir.MOperand } {
    const n: usize = @intCast(ops[1].kind.imm_u64);
    return .{ .targets = ops[2..][0..n], .entries = ops[2 + n ..] };
}

test "P6.R9 switch lowering: every value reaches its case, by table, search or chain" {
    const alloc = std.testing.allocator;
    const Fake = struct {
        const Self = @This();
        mf: *mir.MFunction,
        blocks: []const mir.MBlockId,
        scr: mir.VReg,
        fn target(s: *Self, e: u32) mir.MBlockId {
            return if (e == default_edge) s.blocks[s.blocks.len - 1] else s.blocks[e];
        }
        fn args(_: *Self, _: mir.MBlockId, _: u32, out: *std.ArrayList(mir.VReg)) !void {
            out.clearRetainingCapacity();
        }
        fn hasLiteralArgs(_: *Self, _: u32) bool {
            return false;
        }
        fn emit(s: *Self, b: mir.MBlockId, code: u16, v: u64) !mir.VReg {
            const d = try s.mf.newVReg(.gpr64);
            _ = try s.mf.appendInst(b, .{ .op = .target_op, .target_opcode = code }, &.{imm(@intCast(v))});
            return d;
        }
        fn test_(s: *Self, b: mir.MBlockId, below: bool, v: u64) !mir.VReg {
            return s.emit(b, if (below) 1 else 0, v);
        }
        fn index(s: *Self, b: mir.MBlockId, min: u64) !?mir.VReg {
            return try s.emit(b, 2, min);
        }
        fn above(s: *Self, b: mir.MBlockId, _: mir.VReg, max: u64) !mir.VReg {
            return s.emit(b, 3, max);
        }
        fn tableTarget(s: *Self, b: mir.MBlockId, _: mir.VReg) !mir.VReg {
            return s.emit(b, 4, 0);
        }
        /// Runs the machine blocks for one scrutinee; returns the block of the case it reaches.
        fn run(s: *Self, x: u64) usize {
            var b: usize = 0;
            var i: u64 = 0;
            while (true) {
                if (b >= 1 and b <= s.blocks.len) return b - 1;
                const insts = s.mf.blocks.items[b].insts.items;
                var cond = false;
                b = for (insts) |iid| {
                    const inst = s.mf.insts.items[iid.toIndex().?];
                    const ops = s.mf.instOperands(iid);
                    switch (inst.op) {
                        .target_op => switch (inst.target_opcode) {
                            0 => cond = x == ops[0].kind.imm_u64,
                            1 => cond = x < ops[0].kind.imm_u64,
                            2 => i = x -% ops[0].kind.imm_u64,
                            3 => cond = i > ops[0].kind.imm_u64,
                            else => {},
                        },
                        .branch_cond => break ops[if (cond) 1 else 2].kind.block.toIndex().?,
                        .jump => break ops[0].kind.block.toIndex().?,
                        .jump_table => {
                            const t = tableOf(ops);
                            break t.targets[@intCast(t.entries[@intCast(i)].kind.imm_u64)].kind.block.toIndex().?;
                        },
                        else => unreachable,
                    }
                } else unreachable;
            }
        }
    };
    const top = std.math.maxInt(u64);
    const Set = struct { v: []const u64, table: bool };
    for ([_]Set{
        .{ .v = &.{}, .table = false },
        .{ .v = &.{ 7, 5, 6 }, .table = false },
        .{ .v = &.{ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }, .table = true },
        .{ .v = &.{ 0, 1, 2, 3, 4, 5, 6 }, .table = false },
        .{ .v = &.{ 'x', 'a', 'f', 'q', 'c', 'z', 'g', 'b', 'h' }, .table = true },
        .{ .v = &.{ 100, 1, 9000, 77, 12, top, 5000 }, .table = false },
        .{ .v = &.{ top, top - 1, top - 2, top - 5, top - 6, top - 9, top - 20, top - 23 }, .table = true },
        .{ .v = &.{ 0, 1, 2, 3, 4, 5, 6, 24 }, .table = false }, // 25 entries for 8 cases
        .{ .v = &.{ 0, 1, 2, 3, 4, 5, 6, 23 }, .table = true },
        .{ .v = &.{ 0, 1, top - 1, top }, .table = false },
    }) |set| {
        var mf = mir.MFunction.init(alloc, .invalid);
        defer mf.deinit();
        const entry = try mf.createBlock();
        var blocks: [12]mir.MBlockId = undefined;
        for (blocks[0 .. set.v.len + 1]) |*b| b.* = try mf.createBlock();
        var fake: Fake = .{ .mf = &mf, .blocks = blocks[0 .. set.v.len + 1], .scr = try mf.newVReg(.gpr64) };
        var cases: [12]Case = undefined;
        for (set.v, 0..) |v, i| cases[i] = .{ .value = v, .edge = @intCast(i) };
        try lower(&fake, alloc, &mf, entry, cases[0..set.v.len], table_min_cases);
        var tables: usize = 0;
        for (mf.insts.items) |inst| tables += @intFromBool(inst.op == .jump_table);
        try std.testing.expectEqual(@as(usize, @intFromBool(set.table)), tables);
        // Every block is laid out once, new ones right behind the entry.
        try std.testing.expectEqual(mf.blocks.items.len, mf.block_order.items.len);
        try std.testing.expect(mir.MBlockId.eql(mf.block_order.items[mf.block_order.items.len - 1], blocks[set.v.len]));
        for (set.v, 0..) |v, i| {
            try std.testing.expectEqual(i, fake.run(v));
            for ([_]u64{ v -% 1, v +% 1 }) |near| {
                const want = std.mem.indexOfScalar(u64, set.v, near) orelse set.v.len;
                try std.testing.expectEqual(want, fake.run(near));
            }
        }
        for ([_]u64{ 0, 1 << 32, 1 << 63, top }) |x| {
            try std.testing.expectEqual(std.mem.indexOfScalar(u64, set.v, x) orelse set.v.len, fake.run(x));
        }
    }
}
