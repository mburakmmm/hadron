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
                _ = pending.swapRemove(i);
                emitted_any = true;
                break;
            }
        }

        if (!emitted_any) {
            // Every remaining destination is read by another pending move (cycle).
            // Save pending[0].dst into scratch, then rewrite pending sources reading it to scratch.
            const cycle_loc = pending.items[0].dst;
            const cycle_class = pending.items[0].class;
            try emitted.append(allocator, .{
                .dst = scratch,
                .src = cycle_loc,
                .class = cycle_class,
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

/// Lowers all MIR block parameters into sequential parallel-copy sequences on edges,
/// splitting critical edges automatically when needed.
pub fn lowerBlockParams(
    mfunc: *mir.MFunction,
    scratch_gpr: mir.Reg,
    scratch_fp: mir.Reg,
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

    var b_idx: usize = 0;
    while (b_idx < orig_block_count) : (b_idx += 1) {
        const num_succs = mfunc.blocks.items[b_idx].succ_edges.items.len;
        var e_idx: usize = 0;
        while (e_idx < num_succs) : (e_idx += 1) {
            const edge = mfunc.blocks.items[b_idx].succ_edges.items[e_idx];
            const dst_idx = edge.target.toIndex().?;
            const args = mfunc.edgeArgs(edge);
            if (args.len == 0) continue;

            // Partition moves into GPR vs FP banks so each bank uses its own scratch register cleanly.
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

            const gpr_seq = try resolveParallelMoves(mfunc.allocator, gpr_moves.items, .{ .reg = scratch_gpr });
            defer mfunc.allocator.free(gpr_seq);
            const fp_seq = try resolveParallelMoves(mfunc.allocator, fp_moves.items, .{ .reg = scratch_fp });
            defer mfunc.allocator.free(fp_seq);

            const is_critical = (num_succs > 1) and (pred_counts[dst_idx] > 1);
            if (is_critical) {
                const split_id = try mfunc.createBlock();
                const split_idx = split_id.toIndex().?;

                _ = try mfunc.appendInst(split_id, .{ .op = .jump, .is_terminator = true }, &.{
                    .{ .kind = .{ .block = edge.target }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                });
                try emitSequentialMovesBeforeTerminator(mfunc, split_idx, gpr_seq);
                try emitSequentialMovesBeforeTerminator(mfunc, split_idx, fp_seq);
                try mfunc.addEdge(split_id, edge.target, &.{});

                // Redirect predecessor edge and terminator operand to the split trampoline block.
                mfunc.blocks.items[b_idx].succ_edges.items[e_idx] = .{ .target = split_id, .args = .empty };
                updateTerminatorTarget(mfunc, b_idx, edge.target, split_id);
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

    try lowerBlockParams(&mf, .{ .preg = aarch64_abi.PReg.ip0 }, .{ .preg = aarch64_abi.PReg.fp(31) });
    try mir.verifyMir(&mf, .{ .require_no_block_params = true });
    try std.testing.expectEqual(@as(usize, 7), mf.blocks.items.len); // 3 original + 4 split critical edges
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

    try lowerBlockParams(&mf, .{ .preg = aarch64_abi.PReg.ip0 }, .{ .preg = aarch64_abi.PReg.fp(31) });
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
