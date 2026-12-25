//! M05P/P6.R4: after register allocation, blocks that only jump are skipped.
//!
//! Splitting a critical edge gives its copies a block of their own. When allocation turned all of
//! them into no-ops only the jump is left; branches then go straight to its target and the block
//! leaves the layout.
const std = @import("std");
const mir = @import("mir.zig");
const module_mod = @import("../hir/module.zig");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");

/// Target of a block without any effect but a jump; null for every other block.
fn onlyJumpsTo(mf: *const mir.MFunction, b: u32) ?u32 {
    var target: ?u32 = null;
    for (mf.blocks.items[b].insts.items) |iid| {
        const inst = mf.insts.items[iid.toIndex().?];
        switch (inst.op) {
            .nop => {},
            .copy => {
                const ops = mf.instOperands(iid);
                if (ops.len != 2 or ops[0].kind != .reg or ops[1].kind != .reg or !mir.Reg.eql(ops[0].kind.reg, ops[1].kind.reg)) return null;
            },
            .jump => target = @intCast(mf.instOperands(iid)[0].kind.block.toIndex().?),
            else => return null,
        }
    }
    return target;
}

const max_hoisted = 3;

fn regBit(r: mir.Reg) u64 {
    return @as(u64, if (r.preg.bank == .gpr) 1 else 1 << 32) << @intCast(r.preg.index & 31);
}

/// The copies of a block that only copies between registers and jumps; null for every other block.
fn copiesOf(mf: *const mir.MFunction, b: u32, out: *[max_hoisted]mir.MInstId) ?[]mir.MInstId {
    var n: usize = 0;
    for (mf.blocks.items[b].insts.items) |iid| switch (mf.insts.items[iid.toIndex().?].op) {
        .nop, .jump => {},
        .copy => {
            const ops = mf.instOperands(iid);
            if (n == max_hoisted or ops.len != 2) return null;
            for (ops) |o| if (o.kind != .reg or o.kind.reg != .preg) return null;
            if (mir.Reg.eql(ops[0].kind.reg, ops[1].kind.reg)) continue;
            out[n] = iid;
            n += 1;
        },
        else => return null,
    };
    return out[0..n];
}

/// P6.R11: a loop whose back edge has copies left runs them in a block of its own, one more jump
/// per trip. They move in front of the branch that ends the loop body when the way out of the loop
/// reads none of the registers they write.
fn hoistBackEdgeCopies(allocator: std.mem.Allocator, mf: *mir.MFunction) error{OutOfMemory}!void {
    const n = mf.blocks.items.len;
    const pos = try allocator.alloc(u32, n);
    defer allocator.free(pos);
    const preds = try allocator.alloc(u32, n);
    defer allocator.free(preds);
    @memset(preds, 0);
    @memset(pos, std.math.maxInt(u32));
    for (mf.block_order.items, 0..) |bid, i| {
        pos[bid.toIndex().?] = @intCast(i);
        for (mf.blocks.items[bid.toIndex().?].succ_edges.items) |e| preds[e.target.toIndex().?] += 1;
    }
    var live_in: []u64 = &.{};
    defer allocator.free(live_in);
    for (mf.block_order.items, 0..) |bid, i| {
        const blk = &mf.blocks.items[bid.toIndex().?];
        const succs = blk.succ_edges.items;
        if (succs.len != 2) continue;
        for (0..2) |k| {
            const e: u32 = @intCast(succs[k].target.toIndex().?);
            const other: u32 = @intCast(succs[1 - k].target.toIndex().?);
            const es = mf.blocks.items[e].succ_edges.items;
            if (e == other or preds[e] != 1 or es.len != 1 or pos[es[0].target.toIndex().?] > i) continue;
            var buf: [max_hoisted]mir.MInstId = undefined;
            const copies = copiesOf(mf, e, &buf) orelse continue;
            if (copies.len == 0) continue;
            if (live_in.len == 0) live_in = try liveIn(allocator, mf);
            const term = blk.insts.items[blk.insts.items.len - 1];
            var busy = live_in[other];
            for (mf.instOperands(term)) |o| if (o.kind == .reg) {
                busy |= regBit(o.kind.reg);
            };
            var writes: u64 = 0;
            for (copies) |c| writes |= regBit(mf.instOperands(c)[0].kind.reg);
            if (writes & busy != 0) continue;
            blk.insts.items.len -= 1;
            try blk.insts.appendSlice(mf.allocator, copies);
            try blk.insts.append(mf.allocator, term);
            const eb = &mf.blocks.items[e];
            const jump = eb.insts.items[eb.insts.items.len - 1];
            eb.insts.clearRetainingCapacity();
            eb.insts.appendAssumeCapacity(jump);
            break;
        }
    }
}

/// Registers live at the start of each block, by `regBit`. A return reads every register here.
fn liveIn(allocator: std.mem.Allocator, mf: *const mir.MFunction) error{OutOfMemory}![]u64 {
    const live = try allocator.alloc(u64, mf.blocks.items.len);
    @memset(live, 0);
    var changed = true;
    while (changed) {
        changed = false;
        var i = mf.block_order.items.len;
        while (i > 0) {
            i -= 1;
            const b = mf.block_order.items[i].toIndex().?;
            const blk = &mf.blocks.items[b];
            var cur: u64 = 0;
            for (blk.succ_edges.items) |e| cur |= live[e.target.toIndex().?];
            var k = blk.insts.items.len;
            while (k > 0) {
                k -= 1;
                const iid = blk.insts.items[k];
                if (mf.insts.items[iid.toIndex().?].op == .ret) cur = std.math.maxInt(u64);
                const ops = mf.instOperands(iid);
                for (ops) |o| if (o.kind == .reg and (o.role == .def or o.role == .early_clobber_def)) {
                    cur &= ~regBit(o.kind.reg);
                };
                for (ops) |o| if (o.kind == .reg and (o.role == .use or o.role == .tied_def_use)) {
                    cur |= regBit(o.kind.reg);
                };
            }
            if (cur != live[b]) {
                live[b] = cur;
                changed = true;
            }
        }
    }
    return live;
}

/// P6.S3: a loop with its test at the top runs two branches per trip, the test and the jump back.
///
///     P: ..; jump H                      P: ..; jump H
///     H: test; branch B, X         =>    B: ..
///     B: .. L: ..; jump H                L: ..; (falls into H)
///     X:                                 H: test; branch B, (falls into X)
///
/// Only the layout changes: P pays the jump that L saves, once. Done where H came right after P and
/// X right after the last jump back, so that no other jump appears.
///
/// Only for counted loops whose body branches on nothing but the tests of such loops. Where the
/// data decides, the taken exits tell the branch predictors more (measured on M4 and Golden Cove, the
/// same code in the other order: `gcd` x0.67, `parity` x0.45, `tokens` x0.87).
fn testsLast(allocator: std.mem.Allocator, mf: *mir.MFunction) error{OutOfMemory}!u32 {
    const order = mf.block_order.items;
    if (order.len < 4) return 0;
    const pos = try allocator.alloc(u32, mf.blocks.items.len);
    defer allocator.free(pos);
    @memset(pos, 0);
    for (order, 0..) |bid, i| pos[bid.toIndex().?] = @intCast(i);
    var moved: u32 = 0;
    // Inner loops start behind the headers of the loops around them.
    var i: usize = order.len;
    while (i > 1) {
        i -= 1;
        const h = order[i];
        if (mf.prologue_at) |p| if (p == h) continue;
        if (!mf.blocks.items[h.toIndex().?].counted_loop) continue;
        const succs = mf.blocks.items[h.toIndex().?].succ_edges.items;
        if (succs.len != 2 or i + 2 >= order.len) continue;
        if (jumpsTo(mf, order[i - 1]) != h) continue;
        // The last block of the loop is the one in front of the exit.
        const exit = if (succs[0].target == order[i + 1]) succs[1].target else if (succs[1].target == order[i + 1]) succs[0].target else continue;
        const x = pos[exit.toIndex().?];
        if (x < i + 2 or jumpsTo(mf, order[x - 1]) != h) continue;
        const other = for (order[i + 1 .. x]) |b| {
            const blk = &mf.blocks.items[b.toIndex().?];
            if (blk.succ_edges.items.len > 1 and !blk.counted_loop) break true;
        } else for (order[x..]) |b| {
            if (jumpsTo(mf, b) == h) break true;
        } else false;
        if (other) continue;
        std.mem.copyForwards(mir.MBlockId, order[i .. x - 1], order[i + 1 .. x]);
        order[x - 1] = h;
        for (order[i..x], i..) |b, k| pos[b.toIndex().?] = @intCast(k);
        moved += 1;
    }
    return moved;
}

/// Whether `edge` goes around a loop whose test compares a block parameter that this edge changes by
/// a constant. The test must be in the target of the edge.
pub fn isCounted(func: *const module_mod.Function, edge: module_mod.Edge) bool {
    const blk = &func.blocks.items[edge.target.toIndex().?];
    if (blk.params.items.len == 0 or blk.insts.items.len < 2) return false;
    const term = blk.insts.items[blk.insts.items.len - 1];
    if (opcodes.fromId(func.insts.items[term.toIndex().?].opcode) != .branch) return false;
    const cond = firstValue(func, term) orelse return false;
    const cdef = func.values.items[cond.toIndex().?].def;
    if (cdef != .inst_result) return false;
    const cmp = cdef.inst_result.inst;
    switch (opcodes.fromId(func.insts.items[cmp.toIndex().?].opcode) orelse return false) {
        .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => {},
        else => return false,
    }
    const tested = firstValue(func, cmp) orelse return false;
    const args = edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);
    for (blk.params.items, 0..) |p, k| {
        if (p != tested or k >= args.len or args[k] != .value) continue;
        const def = func.values.items[args[k].value.toIndex().?].def;
        if (def != .inst_result) return false;
        const step = def.inst_result.inst;
        const op = opcodes.fromId(func.insts.items[step.toIndex().?].opcode) orelse return false;
        if (op != .add and op != .sub or firstValue(func, step) != p) return false;
        return isConstant(func, step);
    }
    return false;
}

fn firstValue(func: *const module_mod.Function, iid: ids.InstId) ?ids.ValueId {
    if (func.instRichOperands(iid)) |ops| return if (ops.len > 0 and ops[0] == .value) ops[0].value else null;
    const ops = func.instOperands(iid) orelse return null;
    return if (ops.len > 0) ops[0] else null;
}

/// Whether the second operand is a constant.
fn isConstant(func: *const module_mod.Function, iid: ids.InstId) bool {
    var v: ids.ValueId = undefined;
    if (func.instRichOperands(iid)) |ops| {
        if (ops.len != 2) return false;
        if (ops[1] == .literal) return true;
        v = ops[1].value;
    } else {
        const ops = func.instOperands(iid) orelse return false;
        if (ops.len != 2) return false;
        v = ops[1];
    }
    const def = func.values.items[v.toIndex().?].def;
    return def == .inst_result and opcodes.fromId(func.insts.items[def.inst_result.inst.toIndex().?].opcode) == .const_op;
}

/// Target of the jump that ends `b`; null when it ends otherwise.
fn jumpsTo(mf: *const mir.MFunction, b: mir.MBlockId) ?mir.MBlockId {
    const insts = mf.blocks.items[b.toIndex().?].insts.items;
    if (insts.len == 0) return null;
    const last = insts[insts.len - 1];
    if (mf.insts.items[last.toIndex().?].op != .jump) return null;
    return mf.instOperands(last)[0].kind.block;
}

/// Returns the number of blocks removed from the layout. Requires lowered block parameters.
/// `tests_last`: also move the tests of counted loops behind their bodies.
pub fn run(allocator: std.mem.Allocator, mf: *mir.MFunction, tests_last: bool) error{OutOfMemory}!u32 {
    if (mf.block_order.items.len < 2) return 0;
    const removed = try skipJumps(allocator, mf);
    if (tests_last) _ = try testsLast(allocator, mf);
    return removed;
}

fn skipJumps(allocator: std.mem.Allocator, mf: *mir.MFunction) error{OutOfMemory}!u32 {
    try hoistBackEdgeCopies(allocator, mf);
    const none = std.math.maxInt(u32);
    const to = try allocator.alloc(u32, mf.blocks.items.len);
    defer allocator.free(to);
    @memset(to, none);
    var any = false;
    for (mf.block_order.items[1..]) |bid| { // the entry block stays: nothing branches to it
        const b: u32 = @intCast(bid.toIndex().?);
        const t = onlyJumpsTo(mf, b) orelse continue;
        if (t == b) continue;
        to[b] = t;
        any = true;
    }
    if (!any) return 0;
    // Follow chains; a cycle of empty blocks is an endless loop and shrinks to one block.
    for (to, 0..) |first, b| {
        if (first == none) continue;
        var t = first;
        var steps: usize = 0;
        while (to[t] != none and steps <= to.len) : (steps += 1) t = to[t];
        to[b] = if (steps > to.len) none else t;
    }

    for (mf.block_order.items) |bid| {
        const blk = &mf.blocks.items[bid.toIndex().?];
        for (blk.succ_edges.items) |*e| {
            const t = to[e.target.toIndex().?];
            if (t != none) e.target = @fromBackingInt(t);
        }
        for (blk.insts.items) |iid| {
            const span = mf.insts.items[iid.toIndex().?].operands;
            for (mf.operand_pool.items[span.start..][0..span.len]) |*op| {
                if (op.kind != .block) continue;
                const t = to[op.kind.block.toIndex().?];
                if (t != none) op.kind = .{ .block = @fromBackingInt(t) };
            }
        }
    }
    var keep: usize = 0;
    var removed: u32 = 0;
    for (mf.block_order.items, 0..) |bid, k| {
        if (k > 0 and to[bid.toIndex().?] != none) {
            removed += 1;
            continue;
        }
        mf.block_order.items[keep] = bid;
        keep += 1;
    }
    mf.block_order.shrinkRetainingCapacity(keep);
    return removed;
}

test "P6.R4 jump_thread: empty edge blocks are skipped; copies, chains, cycles and the entry are respected" {
    const abi = @import("../targets/aarch64/abi.zig");
    const alloc = std.testing.allocator;
    var mf = mir.MFunction.init(alloc, .invalid);
    defer mf.deinit();
    var b: [8]mir.MBlockId = undefined;
    for (&b) |*x| x.* = try mf.createBlock();
    const Op = struct {
        fn blk(t: mir.MBlockId) mir.MOperand {
            return .{ .kind = .{ .block = t }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
        }
        fn reg(i: u8, role: mir.OperandRole) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(i) } }, .role = role, .constraint = .{ .any_in_class = .gpr64 } };
        }
    };
    // b0 (only a jump, but the entry) -> b1; b1 -> b2 | b3; b2 -> b4 (empty); b3 = copy, jump b5;
    // b4 = self copy, jump b5; b5 returns; b6 <-> b7 jump to each other.
    const jump: mir.MInst = .{ .op = .jump, .is_terminator = true };
    _ = try mf.appendInst(b[0], jump, &.{Op.blk(b[1])});
    _ = try mf.appendInst(b[1], .{ .op = .branch_cond, .is_terminator = true }, &.{ Op.reg(0, .use), Op.blk(b[2]), Op.blk(b[3]) });
    _ = try mf.appendInst(b[2], jump, &.{Op.blk(b[4])});
    _ = try mf.appendInst(b[3], .{ .op = .copy }, &.{ Op.reg(1, .def), Op.reg(2, .use) });
    _ = try mf.appendInst(b[3], jump, &.{Op.blk(b[5])});
    _ = try mf.appendInst(b[4], .{ .op = .copy }, &.{ Op.reg(1, .def), Op.reg(1, .use) });
    _ = try mf.appendInst(b[4], jump, &.{Op.blk(b[5])});
    _ = try mf.appendInst(b[5], .{ .op = .ret, .is_terminator = true }, &.{});
    _ = try mf.appendInst(b[6], jump, &.{Op.blk(b[7])});
    _ = try mf.appendInst(b[7], jump, &.{Op.blk(b[6])});
    for ([_][2]usize{ .{ 0, 1 }, .{ 1, 2 }, .{ 1, 3 }, .{ 2, 4 }, .{ 3, 5 }, .{ 4, 5 }, .{ 6, 7 }, .{ 7, 6 } }) |e| try mf.addEdge(b[e[0]], b[e[1]], &.{});

    try std.testing.expectEqual(@as(u32, 3), try run(alloc, &mf, true));
    try std.testing.expectEqualSlices(mir.MBlockId, &.{ b[0], b[1], b[3], b[5], b[6] }, mf.block_order.items);
    const br = mf.instOperands(mf.blocks.items[1].insts.items[0]);
    try std.testing.expect(mir.MBlockId.eql(br[1].kind.block, b[5]) and mir.MBlockId.eql(br[2].kind.block, b[3]));
    try std.testing.expect(mir.MBlockId.eql(mf.blocks.items[1].succ_edges.items[0].target, b[5]));
    try std.testing.expect(mir.MBlockId.eql(mf.instOperands(mf.blocks.items[6].insts.items[0])[0].kind.block, b[6])); // still endless
    try mir.verifyMir(&mf, .{});
    try std.testing.expectEqual(@as(u32, 0), try run(alloc, &mf, true));
}

test "P6.S3 the test of a counted loop moves behind the body, unless the data decides something in it" {
    const abi = @import("../targets/aarch64/abi.zig");
    const alloc = std.testing.allocator;
    const Op = struct {
        fn blk(t: mir.MBlockId) mir.MOperand {
            return .{ .kind = .{ .block = t }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
        }
        fn reg(i: u8, role: mir.OperandRole) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(i) } }, .role = role, .constraint = .{ .any_in_class = .gpr64 } };
        }
    };
    const jump: mir.MInst = .{ .op = .jump, .is_terminator = true };
    const branch: mir.MInst = .{ .op = .branch_cond, .is_terminator = true };
    // b0 -> b1; b1 (outer test) -> b2 | b6; b2 -> b3; b3 (inner test) -> b4 | b5; b4 -> b3; b5 -> b1; b6 returns.
    for ([_]struct { outer: bool, inner: bool, order: [7]u8 }{
        .{ .outer = true, .inner = true, .order = .{ 0, 2, 4, 3, 5, 1, 6 } },
        .{ .outer = false, .inner = true, .order = .{ 0, 1, 2, 4, 3, 5, 6 } },
        .{ .outer = true, .inner = false, .order = .{ 0, 1, 2, 3, 4, 5, 6 } },
    }) |c| {
        var mf = mir.MFunction.init(alloc, .invalid);
        defer mf.deinit();
        var b: [7]mir.MBlockId = undefined;
        for (&b) |*x| x.* = try mf.createBlock();
        mf.blocks.items[1].counted_loop = c.outer;
        mf.blocks.items[3].counted_loop = c.inner;
        for (b[0..6], 0..) |x, i| if (i != 1 and i != 3) {
            _ = try mf.appendInst(x, .{ .op = .const_int }, &.{ Op.reg(1, .def), .{ .kind = .{ .imm_i64 = 7 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } } });
        };
        for ([_][2]usize{ .{ 0, 1 }, .{ 2, 3 }, .{ 4, 3 }, .{ 5, 1 } }) |e| {
            _ = try mf.appendInst(b[e[0]], jump, &.{Op.blk(b[e[1]])});
            try mf.addEdge(b[e[0]], b[e[1]], &.{});
        }
        for ([_][3]usize{ .{ 1, 2, 6 }, .{ 3, 4, 5 } }) |e| {
            _ = try mf.appendInst(b[e[0]], branch, &.{ Op.reg(0, .use), Op.blk(b[e[1]]), Op.blk(b[e[2]]) });
            for (e[1..]) |t| try mf.addEdge(b[e[0]], b[t], &.{});
        }
        _ = try mf.appendInst(b[6], .{ .op = .ret, .is_terminator = true }, &.{});
        try std.testing.expectEqual(@as(u32, 0), try run(alloc, &mf, true));
        for (c.order, mf.block_order.items) |want, got| try std.testing.expect(got == b[want]);
        try mir.verifyMir(&mf, .{});
    }
}

test "P6.R11 back-edge copies move in front of the branch unless the exit or the branch needs the register" {
    const abi = @import("../targets/aarch64/abi.zig");
    const alloc = std.testing.allocator;
    const Op = struct {
        fn blk(t: mir.MBlockId) mir.MOperand {
            return .{ .kind = .{ .block = t }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
        }
        fn reg(i: u8, role: mir.OperandRole) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(i) } }, .role = role, .constraint = .{ .any_in_class = .gpr64 } };
        }
    };
    // b0 -> b1; b1: branch on `test_reg` to b2 (copy x1 <- x2, jump b1) or b3 (x4 <- `exit_reg`, return).
    for ([_]struct { test_reg: u8, exit_reg: u8, moved: bool }{
        .{ .test_reg = 2, .exit_reg = 3, .moved = true },
        .{ .test_reg = 2, .exit_reg = 1, .moved = false },
        .{ .test_reg = 1, .exit_reg = 3, .moved = false },
    }) |c| {
        var mf = mir.MFunction.init(alloc, .invalid);
        defer mf.deinit();
        var b: [4]mir.MBlockId = undefined;
        for (&b) |*x| x.* = try mf.createBlock();
        const jump: mir.MInst = .{ .op = .jump, .is_terminator = true };
        _ = try mf.appendInst(b[0], jump, &.{Op.blk(b[1])});
        _ = try mf.appendInst(b[1], .{ .op = .branch_cond, .is_terminator = true }, &.{ Op.reg(c.test_reg, .use), Op.blk(b[2]), Op.blk(b[3]) });
        _ = try mf.appendInst(b[2], .{ .op = .copy }, &.{ Op.reg(1, .def), Op.reg(2, .use) });
        _ = try mf.appendInst(b[2], jump, &.{Op.blk(b[1])});
        _ = try mf.appendInst(b[3], .{ .op = .copy }, &.{ Op.reg(4, .def), Op.reg(c.exit_reg, .use) });
        // Every other register is written before the return, which reads them all.
        for (0..29) |r| if (r != 4) {
            _ = try mf.appendInst(b[3], .{ .op = .const_int }, &.{ Op.reg(@intCast(r), .def), .{ .kind = .{ .imm_i64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } } });
        };
        _ = try mf.appendInst(b[3], .{ .op = .ret, .is_terminator = true }, &.{});
        for ([_][2]usize{ .{ 0, 1 }, .{ 1, 2 }, .{ 1, 3 }, .{ 2, 1 } }) |e| try mf.addEdge(b[e[0]], b[e[1]], &.{});
        try std.testing.expectEqual(@as(u32, if (c.moved) 1 else 0), try run(alloc, &mf, true));
        try std.testing.expectEqual(@as(usize, if (c.moved) 2 else 1), mf.blocks.items[b[1].toIndex().?].insts.items.len);
        try mir.verifyMir(&mf, .{});
    }
}
