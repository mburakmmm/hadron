const std = @import("std");
const ids = @import("../core/ids.zig");
const module_mod = @import("../hir/module.zig");

const invalid_u32: u32 = std.math.maxInt(u32);

/// Dense CFG, dominance (O(1) Euler intervals), RPO, cycle, and irreducibility analysis for one function.
pub const CfgAnalysis = struct {
    num_blocks: u32,
    entry_block: u32,
    reachable: []bool,
    rpo: []u32,
    rpo_index: []u32,
    idom: []u32,
    dom_in: []u32,
    dom_out: []u32,
    succ_offsets: []u32,
    succ_targets: []u32,
    pred_offsets: []u32,
    pred_sources: []u32,
    has_cycle: bool,
    is_irreducible: bool,

    pub fn deinit(self: *CfgAnalysis, allocator: std.mem.Allocator) void {
        allocator.free(self.reachable);
        allocator.free(self.rpo);
        allocator.free(self.rpo_index);
        allocator.free(self.idom);
        allocator.free(self.dom_in);
        allocator.free(self.dom_out);
        allocator.free(self.succ_offsets);
        allocator.free(self.succ_targets);
        allocator.free(self.pred_offsets);
        allocator.free(self.pred_sources);
    }

    pub fn succs(self: *const CfgAnalysis, block_id: ids.BlockId) []const u32 {
        const idx = block_id.toIndex() orelse return &.{};
        if (idx >= self.num_blocks) return &.{};
        return self.succ_targets[self.succ_offsets[idx]..self.succ_offsets[idx + 1]];
    }

    pub fn preds(self: *const CfgAnalysis, block_id: ids.BlockId) []const u32 {
        const idx = block_id.toIndex() orelse return &.{};
        if (idx >= self.num_blocks) return &.{};
        return self.pred_sources[self.pred_offsets[idx]..self.pred_offsets[idx + 1]];
    }

    pub fn isReachable(self: *const CfgAnalysis, block_id: ids.BlockId) bool {
        const idx = block_id.toIndex() orelse return false;
        if (idx >= self.num_blocks) return false;
        return self.reachable[idx];
    }

    /// Returns `true` iff reachable block `a` dominates reachable block `b` in O(1) time.
    pub fn dominates(self: *const CfgAnalysis, a: ids.BlockId, b: ids.BlockId) bool {
        const ai = a.toIndex() orelse return false;
        const bi = b.toIndex() orelse return false;
        if (ai >= self.num_blocks or bi >= self.num_blocks) return false;
        if (!self.reachable[ai] or !self.reachable[bi]) return false;
        return self.dom_in[ai] <= self.dom_in[bi] and self.dom_out[bi] <= self.dom_out[ai];
    }

    pub fn strictlyDominates(self: *const CfgAnalysis, a: ids.BlockId, b: ids.BlockId) bool {
        const ai = a.toIndex() orelse return false;
        const bi = b.toIndex() orelse return false;
        if (ai == bi) return false;
        return self.dominates(a, b);
    }

    pub fn compute(allocator: std.mem.Allocator, func: *const module_mod.Function) error{OutOfMemory}!CfgAnalysis {
        const num_blocks: u32 = @intCast(func.blocks.items.len);
        const reachable = try allocator.alloc(bool, num_blocks);
        errdefer allocator.free(reachable);
        @memset(reachable, false);

        const rpo_index = try allocator.alloc(u32, num_blocks);
        errdefer allocator.free(rpo_index);
        @memset(rpo_index, invalid_u32);

        const idom = try allocator.alloc(u32, num_blocks);
        errdefer allocator.free(idom);
        @memset(idom, invalid_u32);

        const dom_in = try allocator.alloc(u32, num_blocks);
        errdefer allocator.free(dom_in);
        @memset(dom_in, 0);

        const dom_out = try allocator.alloc(u32, num_blocks);
        errdefer allocator.free(dom_out);
        @memset(dom_out, 0);

        const succ_offsets = try allocator.alloc(u32, num_blocks + 1);
        errdefer allocator.free(succ_offsets);
        @memset(succ_offsets, 0);

        const pred_offsets = try allocator.alloc(u32, num_blocks + 1);
        errdefer allocator.free(pred_offsets);
        @memset(pred_offsets, 0);

        if (num_blocks == 0 or func.block_order.items.len == 0) {
            const empty_rpo = try allocator.alloc(u32, 0);
            errdefer allocator.free(empty_rpo);
            const empty_st = try allocator.alloc(u32, 0);
            errdefer allocator.free(empty_st);
            const empty_ps = try allocator.alloc(u32, 0);
            return .{
                .num_blocks = num_blocks,
                .entry_block = 0,
                .reachable = reachable,
                .rpo = empty_rpo,
                .rpo_index = rpo_index,
                .idom = idom,
                .dom_in = dom_in,
                .dom_out = dom_out,
                .succ_offsets = succ_offsets,
                .succ_targets = empty_st,
                .pred_offsets = pred_offsets,
                .pred_sources = empty_ps,
                .has_cycle = false,
                .is_irreducible = false,
            };
        }

        // 1. Collect per-block successor lists (preserving parallel edges) from terminator extras.
        const tmp_succs = try allocator.alloc(std.ArrayList(u32), num_blocks);
        defer {
            for (tmp_succs) |*s| s.deinit(allocator);
            allocator.free(tmp_succs);
        }
        @memset(tmp_succs, .empty);

        var total_edges: u32 = 0;
        for (func.blocks.items, 0..) |blk, b_idx| {
            if (!blk.alive) continue;
            // Inspect last alive instruction (terminator).
            var term_id: ?ids.InstId = null;
            var k = blk.insts.items.len;
            while (k > 0) {
                k -= 1;
                const iid = blk.insts.items[k];
                if (func.insts.items[iid.toIndex().?].alive) {
                    term_id = iid;
                    break;
                }
            }
            if (term_id) |tid| {
                const extra = func.instExtra(tid) orelse .none;
                switch (extra) {
                    .jump => |edge| {
                        if (edge.target.toIndex()) |ti| {
                            if (ti < num_blocks and func.blocks.items[ti].alive) {
                                try tmp_succs[b_idx].append(allocator, @intCast(ti));
                                total_edges += 1;
                            }
                        }
                    },
                    .branch => |br| {
                        for ([_]ids.BlockId{ br.then_edge.target, br.else_edge.target }) |tb| {
                            if (tb.toIndex()) |ti| {
                                if (ti < num_blocks and func.blocks.items[ti].alive) {
                                    try tmp_succs[b_idx].append(allocator, @intCast(ti));
                                    total_edges += 1;
                                }
                            }
                        }
                    },
                    .switch_data => |sw| {
                        if (sw.default_edge.target.toIndex()) |ti| {
                            if (ti < num_blocks and func.blocks.items[ti].alive) {
                                try tmp_succs[b_idx].append(allocator, @intCast(ti));
                                total_edges += 1;
                            }
                        }
                        const cases = sw.cases.slice(module_mod.SwitchCase, func.switch_cases.items);
                        for (cases) |c| {
                            if (c.edge.target.toIndex()) |ti| {
                                if (ti < num_blocks and func.blocks.items[ti].alive) {
                                    try tmp_succs[b_idx].append(allocator, @intCast(ti));
                                    total_edges += 1;
                                }
                            }
                        }
                    },
                    else => {},
                }
            }
        }

        // Build CSR successor & predecessor arrays deterministically.
        const succ_targets = try allocator.alloc(u32, total_edges);
        errdefer allocator.free(succ_targets);
        const pred_sources = try allocator.alloc(u32, total_edges);
        errdefer allocator.free(pred_sources);

        const pred_counts = try allocator.alloc(u32, num_blocks);
        defer allocator.free(pred_counts);
        @memset(pred_counts, 0);

        var edge_cursor: u32 = 0;
        for (0..num_blocks) |bi| {
            succ_offsets[bi] = edge_cursor;
            for (tmp_succs[bi].items) |t| {
                succ_targets[edge_cursor] = t;
                edge_cursor += 1;
                pred_counts[t] += 1;
            }
        }
        succ_offsets[num_blocks] = edge_cursor;

        var pred_cursor: u32 = 0;
        for (0..num_blocks) |bi| {
            pred_offsets[bi] = pred_cursor;
            pred_cursor += pred_counts[bi];
            pred_counts[bi] = pred_offsets[bi]; // reuse as write cursor
        }
        pred_offsets[num_blocks] = pred_cursor;

        for (0..num_blocks) |bi| {
            for (succ_targets[succ_offsets[bi]..succ_offsets[bi + 1]]) |t| {
                pred_sources[pred_counts[t]] = @intCast(bi);
                pred_counts[t] += 1;
            }
        }

        // 2. Reachable DFS + RPO starting from first alive block in `block_order` (entry).
        var entry_block: u32 = 0;
        for (func.block_order.items) |bid| {
            const bi = bid.toIndex().?;
            if (func.blocks.items[bi].alive) {
                entry_block = @intCast(bi);
                break;
            }
        }

        const DfsFrame = struct { block: u32, next_succ: u32 };
        var dfs_stack: std.ArrayList(DfsFrame) = .empty;
        defer dfs_stack.deinit(allocator);
        var postorder: std.ArrayList(u32) = .empty;
        defer postorder.deinit(allocator);

        if (func.blocks.items[entry_block].alive) {
            reachable[entry_block] = true;
            try dfs_stack.append(allocator, .{ .block = entry_block, .next_succ = 0 });
            while (dfs_stack.items.len > 0) {
                const top = &dfs_stack.items[dfs_stack.items.len - 1];
                const b_succs = succ_targets[succ_offsets[top.block]..succ_offsets[top.block + 1]];
                if (top.next_succ < b_succs.len) {
                    const s = b_succs[top.next_succ];
                    top.next_succ += 1;
                    if (!reachable[s]) {
                        reachable[s] = true;
                        try dfs_stack.append(allocator, .{ .block = s, .next_succ = 0 });
                    }
                } else {
                    try postorder.append(allocator, top.block);
                    _ = dfs_stack.pop();
                }
            }
        }

        const rpo = try allocator.alloc(u32, postorder.items.len);
        errdefer allocator.free(rpo);
        for (postorder.items, 0..) |b_idx, i| {
            const r_idx = postorder.items.len - 1 - i;
            rpo[r_idx] = b_idx;
            rpo_index[b_idx] = @intCast(r_idx);
        }

        // 3. Cooper-Harvey-Kennedy iterative immediate dominators over RPO indices.
        if (rpo.len > 0) {
            const rpo_idom = try allocator.alloc(u32, rpo.len);
            defer allocator.free(rpo_idom);
            @memset(rpo_idom, invalid_u32);
            rpo_idom[0] = 0;

            var changed = true;
            while (changed) {
                changed = false;
                var r: usize = 1;
                while (r < rpo.len) : (r += 1) {
                    const b_idx = rpo[r];
                    const b_preds = pred_sources[pred_offsets[b_idx]..pred_offsets[b_idx + 1]];
                    var new_idom: u32 = invalid_u32;
                    for (b_preds) |p| {
                        const pr = rpo_index[p];
                        if (pr != invalid_u32 and rpo_idom[pr] != invalid_u32) {
                            new_idom = pr;
                            break;
                        }
                    }
                    std.debug.assert(new_idom != invalid_u32);
                    for (b_preds) |p| {
                        const pr = rpo_index[p];
                        if (pr == invalid_u32 or pr == new_idom) continue;
                        if (rpo_idom[pr] != invalid_u32) {
                            new_idom = intersectIdom(rpo_idom, pr, new_idom);
                        }
                    }
                    if (rpo_idom[r] != new_idom) {
                        rpo_idom[r] = new_idom;
                        changed = true;
                    }
                }
            }

            for (rpo, 0..) |b_idx, r| {
                idom[b_idx] = if (r == 0) entry_block else rpo[rpo_idom[r]];
            }

            // Build dominator tree children CSR and compute Euler tour [dom_in, dom_out] intervals.
            const dom_children = try allocator.alloc(std.ArrayList(u32), num_blocks);
            defer {
                for (dom_children) |*dc| dc.deinit(allocator);
                allocator.free(dom_children);
            }
            @memset(dom_children, .empty);
            for (rpo[1..]) |b_idx| {
                try dom_children[idom[b_idx]].append(allocator, b_idx);
            }

            const EulerFrame = struct { node: u32, child_idx: u32 };
            var estack: std.ArrayList(EulerFrame) = .empty;
            defer estack.deinit(allocator);
            var timer: u32 = 1;
            dom_in[entry_block] = timer;
            timer += 1;
            try estack.append(allocator, .{ .node = entry_block, .child_idx = 0 });
            while (estack.items.len > 0) {
                const top = &estack.items[estack.items.len - 1];
                const children = dom_children[top.node].items;
                if (top.child_idx < children.len) {
                    const ch = children[top.child_idx];
                    top.child_idx += 1;
                    dom_in[ch] = timer;
                    timer += 1;
                    try estack.append(allocator, .{ .node = ch, .child_idx = 0 });
                } else {
                    dom_out[top.node] = timer;
                    timer += 1;
                    _ = estack.pop();
                }
            }
        }

        // 4. Cycle & irreducibility detection (Hecht-Ullman: reducible iff CFG minus dominator-back-edges is acyclic).
        var has_dom_backedge = false;
        var has_non_dom_cycle = false;
        if (rpo.len > 0) {
            const color = try allocator.alloc(u8, num_blocks); // 0=unvisited, 1=visiting, 2=done
            defer allocator.free(color);
            @memset(color, 0);

            const CycleFrame = struct { block: u32, next_succ: u32 };
            var cstack: std.ArrayList(CycleFrame) = .empty;
            defer cstack.deinit(allocator);

            color[entry_block] = 1;
            try cstack.append(allocator, .{ .block = entry_block, .next_succ = 0 });
            while (cstack.items.len > 0) {
                const top = &cstack.items[cstack.items.len - 1];
                const b_succs = succ_targets[succ_offsets[top.block]..succ_offsets[top.block + 1]];
                if (top.next_succ < b_succs.len) {
                    const s = b_succs[top.next_succ];
                    top.next_succ += 1;
                    const s_dom_top = reachable[s] and reachable[top.block] and dom_in[s] <= dom_in[top.block] and dom_out[top.block] <= dom_out[s];
                    if (s_dom_top) {
                        has_dom_backedge = true;
                        continue;
                    }
                    if (color[s] == 1) {
                        has_non_dom_cycle = true;
                    } else if (color[s] == 0) {
                        color[s] = 1;
                        try cstack.append(allocator, .{ .block = s, .next_succ = 0 });
                    }
                } else {
                    color[top.block] = 2;
                    _ = cstack.pop();
                }
            }
        }

        return .{
            .num_blocks = num_blocks,
            .entry_block = entry_block,
            .reachable = reachable,
            .rpo = rpo,
            .rpo_index = rpo_index,
            .idom = idom,
            .dom_in = dom_in,
            .dom_out = dom_out,
            .succ_offsets = succ_offsets,
            .succ_targets = succ_targets,
            .pred_offsets = pred_offsets,
            .pred_sources = pred_sources,
            .has_cycle = has_dom_backedge or has_non_dom_cycle,
            .is_irreducible = has_non_dom_cycle,
        };
    }

    fn intersectIdom(idom: []const u32, b1_in: u32, b2_in: u32) u32 {
        var f1 = b1_in;
        var f2 = b2_in;
        while (f1 != f2) {
            while (f1 > f2) f1 = idom[f1];
            while (f2 > f1) f2 = idom[f2];
        }
        return f1;
    }
};

test "CFG analysis computes dominance, reducible loop, irreducible cycle, and unreachable blocks" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    // 1. Reducible loop + diamond
    const src_red =
        \\hir 0.1
        \\module @cfg_red
        \\func @loop_fn(%n: i64) -> i64 {
        \\entry:
        \\    jump hdr(0, 0)
        \\hdr(%i: i64, %acc: i64):
        \\    %c = icmp.ult %i, %n
        \\    branch %c, body, exit(%acc)
        \\body:
        \\    %ni = add %i, 1
        \\    %na = add %acc, %i
        \\    jump hdr(%ni, %na)
        \\exit(%res: i64):
        \\    ret %res
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod_r = try parser.parse(&ctx, src_red, &diags);
    defer mod_r.deinit();
    try verifier.verify(&mod_r, &diags, .{});

    var cfg_r = try CfgAnalysis.compute(std.testing.allocator, &mod_r.functions.items[0]);
    defer cfg_r.deinit(std.testing.allocator);

    const b_entry: ids.BlockId = @fromBackingInt(0);
    const b_hdr: ids.BlockId = @fromBackingInt(1);
    const b_body: ids.BlockId = @fromBackingInt(2);
    const b_exit: ids.BlockId = @fromBackingInt(3);

    try std.testing.expect(cfg_r.has_cycle);
    try std.testing.expect(!cfg_r.is_irreducible);
    try std.testing.expect(cfg_r.dominates(b_entry, b_body));
    try std.testing.expect(cfg_r.strictlyDominates(b_hdr, b_body));
    try std.testing.expect(cfg_r.dominates(b_hdr, b_exit));
    try std.testing.expect(!cfg_r.dominates(b_body, b_exit));

    // 2. Irreducible two-entry loop + unreachable block
    const src_irr =
        \\hir 0.1
        \\module @cfg_irr
        \\func @irr(%flag: bool) -> i64 {
        \\entry:
        \\    branch %flag, left, right
        \\left:
        \\    branch %flag, right, out(1)
        \\right:
        \\    branch %flag, left, out(2)
        \\out(%r: i64):
        \\    ret %r
        \\dead_blk:
        \\    ret 99
        \\}
    ;

    var mod_i = try parser.parse(&ctx, src_irr, &diags);
    defer mod_i.deinit();
    try verifier.verify(&mod_i, &diags, .{ .allow_unreachable_blocks = true });

    var cfg_i = try CfgAnalysis.compute(std.testing.allocator, &mod_i.functions.items[0]);
    defer cfg_i.deinit(std.testing.allocator);

    const b_dead: ids.BlockId = @fromBackingInt(4);
    try std.testing.expect(cfg_i.has_cycle);
    try std.testing.expect(cfg_i.is_irreducible);
    try std.testing.expect(!cfg_i.isReachable(b_dead));
    try std.testing.expectEqual(@as(usize, 4), cfg_i.rpo.len);
}
