const std = @import("std");
const ids = @import("../core/ids.zig");
const mir = @import("mir.zig");
const aarch64_abi = @import("../targets/aarch64/abi.zig");

pub const MoveLoc = union(enum) {
    reg: mir.Reg,
    stack: u32,
    imm: u64,

    pub fn eql(a: MoveLoc, b: MoveLoc) bool {
        const Tag = std.meta.Tag(MoveLoc);
        if (@as(Tag, a) != @as(Tag, b)) return false;
        return switch (a) {
            .reg => |ra| mir.Reg.eql(ra, b.reg),
            .stack => |sa| sa == b.stack,
            .imm => |ia| ia == b.imm,
        };
    }
};

pub const ParallelMove = struct {
    dst: MoveLoc,
    src: MoveLoc,
    class: mir.RegClass,
};

pub const SeqMove = struct {
    dst: MoveLoc,
    src: MoveLoc,
    class: mir.RegClass,
};

/// Resolves simultaneous parallel moves into a cycle-safe sequential move sequence,
/// breaking cycles via `scratch` without clobbering any live source before it is read.
pub fn resolveParallelMoves(
    allocator: std.mem.Allocator,
    moves: []const ParallelMove,
    scratch: MoveLoc,
) ![]SeqMove {
    var pending: std.ArrayList(ParallelMove) = .empty;
    defer pending.deinit(allocator);

    for (moves) |m| {
        if (!MoveLoc.eql(m.dst, m.src)) {
            try pending.append(allocator, m);
        }
    }

    var emitted: std.ArrayList(SeqMove) = .empty;
    errdefer emitted.deinit(allocator);

    while (pending.items.len > 0) {
        var emitted_any = false;
        var i: usize = 0;
        while (i < pending.items.len) : (i += 1) {
            const candidate = pending.items[i];
            var dst_is_read = false;
            for (pending.items, 0..) |other, j| {
                if (i == j) continue;
                if (MoveLoc.eql(candidate.dst, other.src)) {
                    dst_is_read = true;
                    break;
                }
            }
            if (!dst_is_read) {
                try emitted.append(allocator, .{
                    .dst = candidate.dst,
                    .src = candidate.src,
                    .class = candidate.class,
                });
                // P6.R3: keep the given order. Arguments are mostly computed in order, so the value that
                // lived longest is read first and its register is free for the parameters written next.
                _ = pending.orderedRemove(i);
                emitted_any = true;
                break;
            }
        }

        if (!emitted_any) {
            // Every remaining destination is read by another pending move (cycle).
            // Save pending[0].dst into scratch, then rewrite pending sources reading it to scratch.
            const cycle_loc = pending.items[0].dst;
            // As wide as its widest reader: the move into `cycle_loc` may be a narrower one.
            var cycle_class: ?mir.RegClass = null;
            for (pending.items) |m| if (MoveLoc.eql(m.src, cycle_loc)) {
                if (cycle_class == null or width(m.class) > width(cycle_class.?)) cycle_class = m.class;
            };
            try emitted.append(allocator, .{
                .dst = scratch,
                .src = cycle_loc,
                .class = cycle_class.?,
            });
            for (pending.items) |*m| {
                if (MoveLoc.eql(m.src, cycle_loc)) {
                    m.src = scratch;
                }
            }
        }
    }

    return emitted.toOwnedSlice(allocator);
}

fn width(class: mir.RegClass) u16 {
    return switch (class) {
        .flags => 0,
        .gpr32, .fp32 => 32,
        .gpr64, .fp64 => 64,
        .vec128 => 128,
        .vec256 => 256,
    };
}

fn emitSequentialMovesBeforeTerminator(
    mfunc: *mir.MFunction,
    blk_idx: usize,
    seq: []const SeqMove,
) !void {
    if (seq.len == 0) return;

    const blk = &mfunc.blocks.items[blk_idx];
    const term_id = blk.insts.pop().?;

    for (seq) |mv| {
        const dst_reg = mv.dst.reg;
        const src_reg = mv.src.reg;
        _ = try mfunc.appendInst(@fromBackingInt(@intCast(blk_idx)), .{ .op = .copy }, &.{
            .{ .kind = .{ .reg = dst_reg }, .role = .def, .constraint = .{ .any_in_class = mv.class } },
            .{ .kind = .{ .reg = src_reg }, .role = .use, .constraint = .{ .any_in_class = mv.class } },
        });
    }
    try blk.insts.append(mfunc.allocator, term_id);
}

fn emitMovesAtStart(mfunc: *mir.MFunction, blk_idx: usize, gpr_seq: []const SeqMove, fp_seq: []const SeqMove) !void {
    const n = gpr_seq.len + fp_seq.len;
    if (n == 0) return;
    const old_len = mfunc.blocks.items[blk_idx].insts.items.len;
    for ([_][]const SeqMove{ gpr_seq, fp_seq }) |seq| for (seq) |mv| {
        _ = try mfunc.appendInst(@fromBackingInt(@intCast(blk_idx)), .{ .op = .copy }, &.{
            .{ .kind = .{ .reg = mv.dst.reg }, .role = .def, .constraint = .{ .any_in_class = mv.class } },
            .{ .kind = .{ .reg = mv.src.reg }, .role = .use, .constraint = .{ .any_in_class = mv.class } },
        });
    };
    std.mem.rotate(mir.MInstId, mfunc.blocks.items[blk_idx].insts.items, old_len);
}

/// Redirects the terminator's first block operand still naming `old_target` to `new_target`.
/// Only one operand: a terminator may name the same block on several edges with different
/// arguments (`branch %c, j(%x), j(%y)`), and each such edge gets its own split block. Selectors add
/// `succ_edges` in terminator operand order, so the k-th edge to a block is its k-th operand.
fn updateTerminatorTarget(mfunc: *mir.MFunction, blk_idx: usize, old_target: mir.MBlockId, new_target: mir.MBlockId) void {
    const blk = &mfunc.blocks.items[blk_idx];
    if (blk.insts.items.len == 0) return;
    const term_id = blk.insts.items[blk.insts.items.len - 1];
    const inst = mfunc.insts.items[term_id.toIndex().?];
    const start: usize = @intCast(inst.operands.start);
    const len: usize = @intCast(inst.operands.len);
    for (mfunc.operand_pool.items[start .. start + len]) |*op| {
        if (op.kind == .block and mir.MBlockId.eql(op.kind.block, old_target)) {
            op.kind = .{ .block = new_target };
            return;
        }
    }
}

/// `resolveParallelMoves` between virtual registers. The value saved to break a cycle gets a virtual
/// register of its own. It must not sit in a spill scratch register: allocation may turn a copy in
/// between into a memory-to-memory move, which goes through that very register.
fn resolveWithTemps(mfunc: *mir.MFunction, moves: []const ParallelMove) ![]SeqMove {
    const marker: MoveLoc = .{ .imm = 0 }; // no operand of an edge copy is an immediate
    const seq = try resolveParallelMoves(mfunc.allocator, moves, marker);
    errdefer mfunc.allocator.free(seq);
    var temp: MoveLoc = marker;
    for (seq) |*mv| {
        if (MoveLoc.eql(mv.src, marker)) mv.src = temp;
        if (MoveLoc.eql(mv.dst, marker)) {
            temp = .{ .reg = .{ .vreg = try mfunc.newVReg(mv.class) } };
            mv.dst = temp;
        }
    }
    return seq;
}

/// Lowers all MIR block parameters into sequential parallel-copy sequences on edges,
/// splitting critical edges automatically when needed.
pub fn lowerBlockParams(
    mfunc: *mir.MFunction,
) !void {
    const orig_block_count = mfunc.blocks.items.len;
    const pred_counts = try mfunc.allocator.alloc(u32, orig_block_count);
    defer mfunc.allocator.free(pred_counts);
    @memset(pred_counts, 0);

    for (mfunc.blocks.items) |*blk| {
        for (blk.succ_edges.items) |edge| {
            pred_counts[edge.target.toIndex().?] += 1;
        }
    }

    // P6.R4: the block of a split back edge follows the block it leaves, so that the loop falls into
    // its copies and stays contiguous. So does that of a forward edge, unless this would separate
    // the block from a successor it falls into; then the copies go to the end, off that path.
    var after: std.ArrayList(struct { from: u32, block: mir.MBlockId }) = .empty;
    defer after.deinit(mfunc.allocator);
    const orig_order = mfunc.block_order.items.len;
    const layout = try mfunc.allocator.alloc(u32, orig_block_count);
    defer mfunc.allocator.free(layout);
    @memset(layout, std.math.maxInt(u32));
    for (mfunc.block_order.items, 0..) |bid, i| layout[bid.toIndex().?] = @intCast(i);

    var b_idx: usize = 0;
    while (b_idx < orig_block_count) : (b_idx += 1) {
        const num_succs = mfunc.blocks.items[b_idx].succ_edges.items.len;
        // The edge to the next block in the layout, if any (targets change while edges are split).
        const falls_into: ?usize = for (mfunc.blocks.items[b_idx].succ_edges.items, 0..) |edge, k| {
            if (layout[b_idx] != std.math.maxInt(u32) and layout[edge.target.toIndex().?] == layout[b_idx] + 1) break k;
        } else null;
        var e_idx: usize = 0;
        while (e_idx < num_succs) : (e_idx += 1) {
            const edge = mfunc.blocks.items[b_idx].succ_edges.items[e_idx];
            const dst_idx = edge.target.toIndex().?;
            const args = mfunc.edgeArgs(edge);
            if (args.len == 0) continue;

            // GPR and FP moves never share a register: two independent sequences.
            var gpr_moves: std.ArrayList(ParallelMove) = .empty;
            defer gpr_moves.deinit(mfunc.allocator);
            var fp_moves: std.ArrayList(ParallelMove) = .empty;
            defer fp_moves.deinit(mfunc.allocator);

            const dst_params = mfunc.blocks.items[dst_idx].params.items;
            for (dst_params, args) |dst_v, src_v| {
                const class = mfunc.vregs.items[dst_v.toIndex().?];
                const mv: ParallelMove = .{
                    .dst = .{ .reg = .{ .vreg = dst_v } },
                    .src = .{ .reg = .{ .vreg = src_v } },
                    .class = class,
                };
                switch (class) {
                    .fp32, .fp64, .vec128, .vec256 => try fp_moves.append(mfunc.allocator, mv),
                    else => try gpr_moves.append(mfunc.allocator, mv),
                }
            }

            mfunc.madeFor(mfunc.blocks.items[b_idx].insts.items[mfunc.blocks.items[b_idx].insts.items.len - 1]);
            const gpr_seq = try resolveWithTemps(mfunc, gpr_moves.items);
            defer mfunc.allocator.free(gpr_seq);
            const fp_seq = try resolveWithTemps(mfunc, fp_moves.items);
            defer mfunc.allocator.free(fp_seq);

            const is_critical = (num_succs > 1) and (pred_counts[dst_idx] > 1);
            if (is_critical) {
                const split_id = try mfunc.createBlock();
                const split_idx = split_id.toIndex().?;
                if (layout[dst_idx] > layout[b_idx]) mfunc.blocks.items[split_idx].forward_split = true;
                if (layout[dst_idx] <= layout[b_idx] or falls_into == null or falls_into.? == e_idx) {
                    try after.append(mfunc.allocator, .{ .from = @intCast(b_idx), .block = split_id });
                }

                _ = try mfunc.appendInst(split_id, .{ .op = .jump, .is_terminator = true }, &.{
                    .{ .kind = .{ .block = edge.target }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                });
                try emitSequentialMovesBeforeTerminator(mfunc, split_idx, gpr_seq);
                try emitSequentialMovesBeforeTerminator(mfunc, split_idx, fp_seq);
                try mfunc.addEdge(split_id, edge.target, &.{});

                // Redirect predecessor edge and terminator operand to the split trampoline block.
                mfunc.blocks.items[b_idx].succ_edges.items[e_idx] = .{ .target = split_id, .args = .empty };
                updateTerminatorTarget(mfunc, b_idx, edge.target, split_id);
            } else if (num_succs > 1) {
                // The target has no other predecessor: its copies run there, not on every path that
                // leaves this block (P6.R4: a loop's exit values are copied once, not per trip).
                try emitMovesAtStart(mfunc, dst_idx, gpr_seq, fp_seq);
                mfunc.blocks.items[b_idx].succ_edges.items[e_idx].args = .empty;
            } else {
                try emitSequentialMovesBeforeTerminator(mfunc, b_idx, gpr_seq);
                try emitSequentialMovesBeforeTerminator(mfunc, b_idx, fp_seq);
                mfunc.blocks.items[b_idx].succ_edges.items[e_idx].args = .empty;
            }
        }
    }

    for (mfunc.blocks.items) |*blk| {
        blk.params.clearRetainingCapacity();
    }

    if (after.items.len > 0) {
        // `after` is grouped by source block; emit each group behind its block.
        const first = try mfunc.allocator.alloc(u32, orig_block_count);
        defer mfunc.allocator.free(first);
        @memset(first, std.math.maxInt(u32));
        var k = after.items.len;
        while (k > 0) {
            k -= 1;
            first[after.items[k].from] = @intCast(k);
        }
        const placed = try mfunc.allocator.alloc(bool, mfunc.blocks.items.len);
        defer mfunc.allocator.free(placed);
        @memset(placed, false);
        for (after.items) |a| placed[a.block.toIndex().?] = true;
        const old = try mfunc.allocator.dupe(mir.MBlockId, mfunc.block_order.items);
        defer mfunc.allocator.free(old);
        mfunc.block_order.clearRetainingCapacity();
        for (old, 0..) |bid, pos| {
            const from: u32 = @intCast(bid.toIndex().?);
            if (placed[from]) continue;
            mfunc.block_order.appendAssumeCapacity(bid);
            if (pos >= orig_order) continue;
            var i: usize = first[from];
            while (i < after.items.len and after.items[i].from == from) : (i += 1) mfunc.block_order.appendAssumeCapacity(after.items[i].block);
        }
    }
}

test "parallel move cycle breaking, fan-out, and 500-case property simulation" {
    const scratch: MoveLoc = .{ .reg = .{ .preg = aarch64_abi.PReg.ip0 } };

    // 2-cycle swap: r0 <- r1, r1 <- r0
    {
        const moves = [_]ParallelMove{
            .{ .dst = .{ .reg = .{ .preg = aarch64_abi.PReg.gpr(0) } }, .src = .{ .reg = .{ .preg = aarch64_abi.PReg.gpr(1) } }, .class = .gpr64 },
            .{ .dst = .{ .reg = .{ .preg = aarch64_abi.PReg.gpr(1) } }, .src = .{ .reg = .{ .preg = aarch64_abi.PReg.gpr(0) } }, .class = .gpr64 },
        };
        const seq = try resolveParallelMoves(std.testing.allocator, &moves, scratch);
        defer std.testing.allocator.free(seq);
        try std.testing.expectEqual(@as(usize, 3), seq.len);
    }

    // M06/R01: w0 <- w1, x1 <- x0. The saved value is the 64-bit one, in either order.
    for ([_]bool{ false, true }) |swap| {
        const narrow: ParallelMove = .{ .dst = .{ .reg = .{ .preg = aarch64_abi.PReg.gpr(0) } }, .src = .{ .reg = .{ .preg = aarch64_abi.PReg.gpr(1) } }, .class = .gpr32 };
        const wide: ParallelMove = .{ .dst = narrow.src, .src = narrow.dst, .class = .gpr64 };
        const seq = try resolveParallelMoves(std.testing.allocator, if (swap) &.{ wide, narrow } else &.{ narrow, wide }, scratch);
        defer std.testing.allocator.free(seq);
        for (seq) |mv| {
            const holds_wide = MoveLoc.eql(mv.src, narrow.dst) or (!swap and MoveLoc.eql(mv.src, scratch));
            if (holds_wide) try std.testing.expectEqual(mir.RegClass.gpr64, mv.class);
        }
    }

    // 500 seeded random permutations/fan-outs over 8 locations (regs + stack).
    var prng = std.Random.DefaultPrng.init(0x5041_5241_4c4c_0001);
    const rng = prng.random();

    var case_idx: usize = 0;
    while (case_idx < 500) : (case_idx += 1) {
        var initial: [9]u64 = undefined; // 0..7 = locs, 8 = scratch
        for (0..8) |k| initial[k] = 1000 + k + case_idx * 10;
        initial[8] = 0xdeadbeef;

        var used_dst: [8]bool = @splat(false);
        var moves: std.ArrayList(ParallelMove) = .empty;
        defer moves.deinit(std.testing.allocator);

        const n_moves = rng.intRangeAtMost(usize, 1, 8);
        while (moves.items.len < n_moves) {
            const d = rng.intRangeAtMost(u32, 0, 7);
            if (used_dst[d]) continue;
            used_dst[d] = true;
            const s = rng.intRangeAtMost(u32, 0, 7);
            const d_loc: MoveLoc = if (d < 5) .{ .reg = .{ .preg = aarch64_abi.PReg.gpr(@intCast(d)) } } else .{ .stack = d };
            const s_loc: MoveLoc = if (s < 5) .{ .reg = .{ .preg = aarch64_abi.PReg.gpr(@intCast(s)) } } else .{ .stack = s };
            try moves.append(std.testing.allocator, .{ .dst = d_loc, .src = s_loc, .class = .gpr64 });
        }

        // Simultaneous specification state.
        var expected = initial;
        for (moves.items) |m| {
            const d_idx: usize = switch (m.dst) {
                .reg => |r| r.preg.index,
                .stack => |st| st,
                else => unreachable,
            };
            const s_idx: usize = switch (m.src) {
                .reg => |r| r.preg.index,
                .stack => |st| st,
                else => unreachable,
            };
            expected[d_idx] = initial[s_idx];
        }

        // Sequential resolved state.
        const seq = try resolveParallelMoves(std.testing.allocator, moves.items, scratch);
        defer std.testing.allocator.free(seq);

        var actual = initial;
        for (seq) |mv| {
            const d_idx: usize = switch (mv.dst) {
                .reg => |r| if (aarch64_abi.PReg.eql(r.preg, aarch64_abi.PReg.ip0)) 8 else r.preg.index,
                .stack => |st| st,
                else => unreachable,
            };
            const s_idx: usize = switch (mv.src) {
                .reg => |r| if (aarch64_abi.PReg.eql(r.preg, aarch64_abi.PReg.ip0)) 8 else r.preg.index,
                .stack => |st| st,
                else => unreachable,
            };
            actual[d_idx] = actual[s_idx];
        }

        try std.testing.expectEqualSlices(u64, expected[0..8], actual[0..8]);
    }
}

test "block parameter lowering with critical edge splitting and swap" {
    var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
    defer mf.deinit();

    const b_entry = try mf.createBlock();
    const b_loop = try mf.createBlock();
    const b_exit = try mf.createBlock();

    const cond = try mf.newVReg(.gpr32);
    const init_a = try mf.newVReg(.gpr64);
    const init_b = try mf.newVReg(.gpr64);

    const p_a = try mf.addBlockParam(b_loop, .gpr64);
    const p_b = try mf.addBlockParam(b_loop, .gpr64);
    const p_out = try mf.addBlockParam(b_exit, .gpr64);

    // Critical edges: b_entry branches to b_loop OR b_exit; b_loop also branches to b_loop OR b_exit.
    _ = try mf.appendInst(b_entry, .{ .op = .branch_cond, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = cond } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        .{ .kind = .{ .block = b_loop }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .block = b_exit }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    try mf.addEdge(b_entry, b_loop, &.{ init_a, init_b });
    try mf.addEdge(b_entry, b_exit, &.{init_a});

    _ = try mf.appendInst(b_loop, .{ .op = .branch_cond, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = cond } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        .{ .kind = .{ .block = b_loop }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .block = b_exit }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    // Simultaneous swap on backedge: (p_b, p_a)
    try mf.addEdge(b_loop, b_loop, &.{ p_b, p_a });
    try mf.addEdge(b_loop, b_exit, &.{p_a});

    _ = try mf.appendInst(b_exit, .{ .op = .ret, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = p_out } }, .role = .use, .constraint = .{ .fixed = aarch64_abi.PReg.gpr(0) } },
    });

    try mir.verifyMir(&mf, .{});

    try lowerBlockParams(&mf);
    try mir.verifyMir(&mf, .{ .require_no_block_params = true });
    try std.testing.expectEqual(@as(usize, 7), mf.blocks.items.len); // 3 original + 4 split critical edges
    // P6.R4: the swap saves a value in a virtual register, never in a spill scratch register.
    var saved: u32 = 0;
    for (mf.insts.items, 0..) |inst, i| {
        if (inst.op != .copy) continue;
        const ops = mf.instOperands(@fromBackingInt(@intCast(i)));
        for (ops) |op| try std.testing.expect(op.kind.reg == .vreg);
        if (ops[0].kind.reg.vreg.toIndex().? > p_out.toIndex().?) saved += 1;
    }
    try std.testing.expectEqual(@as(u32, 1), saved);
}

test "P3.5 regression: both branch edges to one block with different arguments keep their own copies" {
    // `branch %c, j(%x), j(%y)`: each edge is split separately, and the terminator's then/else
    // operands must name two different split blocks whose copies are x and y respectively.
    var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
    defer mf.deinit();
    const b_entry = try mf.createBlock();
    const b_j = try mf.createBlock();
    const cond = try mf.newVReg(.gpr32);
    const x = try mf.newVReg(.gpr64);
    const y = try mf.newVReg(.gpr64);
    const p = try mf.addBlockParam(b_j, .gpr64);
    const term = try mf.appendInst(b_entry, .{ .op = .branch_cond, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = cond } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        .{ .kind = .{ .block = b_j }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .block = b_j }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    try mf.addEdge(b_entry, b_j, &.{x});
    try mf.addEdge(b_entry, b_j, &.{y});
    _ = try mf.appendInst(b_j, .{ .op = .ret, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = p } }, .role = .use, .constraint = .{ .fixed = aarch64_abi.PReg.gpr(0) } },
    });
    try mir.verifyMir(&mf, .{});

    try lowerBlockParams(&mf);
    try mir.verifyMir(&mf, .{ .require_no_block_params = true });

    const ops = mf.instOperands(term);
    const then_blk = ops[1].kind.block;
    const else_blk = ops[2].kind.block;
    try std.testing.expect(!mir.MBlockId.eql(then_blk, else_blk));
    // Each split block copies its own edge's argument into the parameter, then jumps to j.
    for ([_]mir.MBlockId{ then_blk, else_blk }, [_]mir.VReg{ x, y }) |sb, want| {
        try std.testing.expect(!mir.MBlockId.eql(sb, b_j));
        var found = false;
        for (mf.blocks.items[sb.toIndex().?].insts.items) |iid| {
            for (mf.instOperands(iid)) |o| {
                if (o.role == .use and o.kind == .reg and o.kind.reg == .vreg and mir.VReg.eql(o.kind.reg.vreg, want)) found = true;
            }
        }
        try std.testing.expect(found);
    }
}

test "P6.R4 edge copies: loop values on the back edge, exit values only where the loop ends" {
    const alloc = std.testing.allocator;
    const Op = struct {
        fn blk(t: mir.MBlockId) mir.MOperand {
            return .{ .kind = .{ .block = t }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
        }
        fn use(v: mir.VReg) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
        }
    };
    const branch: mir.MInst = .{ .op = .branch_cond, .is_terminator = true };
    const ret: mir.MInst = .{ .op = .ret, .is_terminator = true };
    // Guard b0 -> loop b1 | exit b2; latch b1 -> b1 | b2: all four edges are critical.
    {
        var mf = mir.MFunction.init(alloc, .invalid);
        defer mf.deinit();
        var b: [3]mir.MBlockId = undefined;
        for (&b) |*x| x.* = try mf.createBlock();
        const v = try mf.newVReg(.gpr64);
        const p1 = try mf.newVReg(.gpr64);
        const p2 = try mf.newVReg(.gpr64);
        try mf.blocks.items[1].params.append(alloc, p1);
        try mf.blocks.items[2].params.append(alloc, p2);
        _ = try mf.appendInst(b[0], branch, &.{ Op.use(v), Op.blk(b[1]), Op.blk(b[2]) });
        _ = try mf.appendInst(b[1], branch, &.{ Op.use(v), Op.blk(b[1]), Op.blk(b[2]) });
        _ = try mf.appendInst(b[2], ret, &.{});
        for ([_]usize{ 0, 1 }) |from| for ([_]usize{ 1, 2 }) |to| try mf.addEdge(b[from], b[to], &.{v});
        try lowerBlockParams(&mf);
        // Split blocks in creation order: b3 = b0->b1, b4 = b0->b2, b5 = b1->b1, b6 = b1->b2.
        // b0 falls into the loop, so its exit copies (b4) go to the end.
        const want = [_]u32{ 0, 3, 1, 5, 6, 2, 4 };
        try std.testing.expectEqual(want.len, mf.block_order.items.len);
        for (want, mf.block_order.items) |w, g| try std.testing.expectEqual(w, @as(u32, @intCast(g.toIndex().?)));
        try mir.verifyMir(&mf, .{ .require_no_block_params = true });
    }
    // b1 -> b1 | b2 where only b1 enters b2: the exit copy is the first instruction of b2.
    {
        var mf = mir.MFunction.init(alloc, .invalid);
        defer mf.deinit();
        var b: [2]mir.MBlockId = undefined;
        for (&b) |*x| x.* = try mf.createBlock();
        const v = try mf.newVReg(.gpr64);
        const p = try mf.newVReg(.gpr64);
        try mf.blocks.items[1].params.append(alloc, p);
        const c = try mf.createBlock();
        _ = try mf.appendInst(b[0], branch, &.{ Op.use(v), Op.blk(c), Op.blk(b[1]) });
        _ = try mf.appendInst(b[1], ret, &.{Op.use(p)});
        _ = try mf.appendInst(c, ret, &.{});
        try mf.addEdge(b[0], c, &.{});
        try mf.addEdge(b[0], b[1], &.{v});
        try lowerBlockParams(&mf);
        try std.testing.expectEqual(@as(usize, 1), mf.blocks.items[0].insts.items.len);
        const first = mf.blocks.items[1].insts.items[0];
        try std.testing.expectEqual(mir.MOp.copy, mf.insts.items[first.toIndex().?].op);
        try std.testing.expect(mir.VReg.eql(mf.instOperands(first)[0].kind.reg.vreg, p));
        try std.testing.expectEqual(@as(usize, 3), mf.block_order.items.len);
    }
}
