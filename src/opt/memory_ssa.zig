const std = @import("std");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const cfg_mod = @import("cfg.zig");
const effects_mod = @import("effects.zig");
const budget_mod = @import("budget.zig");
const alias_mod = @import("alias.zig");

pub const MemNodeId = u32;
pub const live_on_entry: MemNodeId = 0;

pub const MemNodeKind = enum {
    live_on_entry,
    def,
    use,
    phi,
};

pub const PhiIncoming = struct {
    pred: ids.BlockId,
    access: MemNodeId,
};

pub const MemNode = struct {
    kind: MemNodeKind,
    block: ids.BlockId,
    inst: ?ids.InstId = null,
    defining_access: MemNodeId = live_on_entry,
    phi_start: u32 = 0,
    phi_len: u32 = 0,
    is_barrier: bool = false,
};

/// Internal Memory SSA graph (never part of public HIR syntax).
/// Models memory definitions, uses, and CFG merge `MemPhi` nodes for O(1) clobber queries.
pub const MemorySSA = struct {
    nodes: []MemNode,
    phi_incomings: []PhiIncoming,
    inst_to_node: []?MemNodeId,
    block_phi: []?MemNodeId,
    cfg: *const cfg_mod.CfgAnalysis,

    pub fn deinit(self: *MemorySSA, allocator: std.mem.Allocator) void {
        allocator.free(self.nodes);
        allocator.free(self.phi_incomings);
        allocator.free(self.inst_to_node);
        allocator.free(self.block_phi);
    }

    pub fn nodeForInst(self: *const MemorySSA, inst_id: ids.InstId) ?MemNodeId {
        const idx = inst_id.toIndex() orelse return null;
        if (idx >= self.inst_to_node.len) return null;
        return self.inst_to_node[idx];
    }

    pub fn phiForBlock(self: *const MemorySSA, block_id: ids.BlockId) ?MemNodeId {
        const idx = block_id.toIndex() orelse return null;
        if (idx >= self.block_phi.len) return null;
        return self.block_phi[idx];
    }

    pub fn phiIncomingSlice(self: *const MemorySSA, phi_id: MemNodeId) []const PhiIncoming {
        if (phi_id >= self.nodes.len) return &.{};
        const n = self.nodes[phi_id];
        if (n.kind != .phi) return &.{};
        return self.phi_incomings[n.phi_start .. n.phi_start + n.phi_len];
    }

    pub fn compute(
        allocator: std.mem.Allocator,
        mod: *const module_mod.Module,
        func_id: ids.FuncId,
        cfg: *const cfg_mod.CfgAnalysis,
        budget: *budget_mod.WorkBudget,
    ) error{ InvalidFunction, OutOfMemory }!MemorySSA {
        const f_idx = func_id.toIndex() orelse return error.InvalidFunction;
        const func = &mod.functions.items[f_idx];
        const num_blocks = cfg.num_blocks;
        const num_insts = func.insts.items.len;

        var nodes: std.ArrayList(MemNode) = .empty;
        errdefer nodes.deinit(allocator);

        const inst_to_node = try allocator.alloc(?MemNodeId, num_insts);
        errdefer allocator.free(inst_to_node);
        @memset(inst_to_node, null);

        const block_phi = try allocator.alloc(?MemNodeId, num_blocks);
        errdefer allocator.free(block_phi);
        @memset(block_phi, null);

        // Node 0 is always LiveOnEntry at entry block.
        try nodes.append(allocator, .{
            .kind = .live_on_entry,
            .block = @fromBackingInt(cfg.entry_block),
        });

        // 1. Identify blocks that contain at least one memory-defining or volatile instruction.
        var def_blocks: std.ArrayList(u32) = .empty;
        defer def_blocks.deinit(allocator);
        const has_def = try allocator.alloc(bool, num_blocks);
        defer allocator.free(has_def);
        @memset(has_def, false);

        for (cfg.rpo) |b_idx| {
            const blk = &func.blocks.items[b_idx];
            if (!blk.alive) continue;
            for (blk.insts.items) |iid| {
                const inst = func.insts.items[iid.toIndex().?];
                if (!inst.alive) continue;
                const eff = effects_mod.classifyInst(func, iid);
                if (eff.writes_memory or eff.is_volatile or eff.is_atomic) {
                    if (!has_def[b_idx]) {
                        has_def[b_idx] = true;
                        try def_blocks.append(allocator, b_idx);
                    }
                    break;
                }
            }
        }

        // 2. Compute dominance frontiers for reachable blocks (Cytron/CHK).
        const df = try allocator.alloc(std.ArrayList(u32), num_blocks);
        defer {
            for (df) |*list| list.deinit(allocator);
            allocator.free(df);
        }
        for (df) |*list| list.* = .empty;

        const invalid_u32 = std.math.maxInt(u32);
        for (cfg.rpo) |b_idx| {
            const preds = cfg.preds(@fromBackingInt(b_idx));
            if (preds.len < 2) continue;
            const b_idom = cfg.idom[b_idx];
            for (preds) |p| {
                if (!cfg.reachable[p]) continue;
                var runner = p;
                var guard: u32 = 0;
                while (runner != invalid_u32 and runner != b_idom and guard < num_blocks) : (guard += 1) {
                    var seen = false;
                    for (df[runner].items) |x| {
                        if (x == b_idx) {
                            seen = true;
                            break;
                        }
                    }
                    if (!seen) try df[runner].append(allocator, b_idx);
                    if (runner == cfg.entry_block) break;
                    runner = cfg.idom[runner];
                }
            }
        }

        // 3. Iterated Dominance Frontier worklist for MemPhi placement.
        const has_phi = try allocator.alloc(bool, num_blocks);
        defer allocator.free(has_phi);
        @memset(has_phi, false);

        const in_work = try allocator.alloc(bool, num_blocks);
        defer allocator.free(in_work);
        @memset(in_work, false);

        var work: std.ArrayList(u32) = .empty;
        defer work.deinit(allocator);
        for (def_blocks.items) |db| {
            in_work[db] = true;
            try work.append(allocator, db);
        }

        var w_head: usize = 0;
        while (w_head < work.items.len) : (w_head += 1) {
            const x = work.items[w_head];
            for (df[x].items) |y| {
                if (!budget.consumeAnalysisStep(1)) break;
                if (!has_phi[y]) {
                    has_phi[y] = true;
                    const phi_id: MemNodeId = @intCast(nodes.items.len);
                    block_phi[y] = phi_id;
                    try nodes.append(allocator, .{
                        .kind = .phi,
                        .block = @fromBackingInt(y),
                        .defining_access = live_on_entry,
                    });
                    if (!in_work[y]) {
                        in_work[y] = true;
                        try work.append(allocator, y);
                    }
                }
            }
        }

        // 4. Build dominator tree CSR children to rename in deterministic preorder DFS.
        const dom_child_offsets = try allocator.alloc(u32, num_blocks + 1);
        defer allocator.free(dom_child_offsets);
        @memset(dom_child_offsets, 0);

        for (cfg.rpo) |b_idx| {
            if (b_idx == cfg.entry_block) continue;
            const p = cfg.idom[b_idx];
            if (p != invalid_u32 and p < num_blocks) {
                dom_child_offsets[p + 1] += 1;
            }
        }
        for (1..dom_child_offsets.len) |i| {
            dom_child_offsets[i] += dom_child_offsets[i - 1];
        }
        const total_dom_children = dom_child_offsets[num_blocks];
        const dom_children = try allocator.alloc(u32, total_dom_children);
        defer allocator.free(dom_children);
        const child_cursor = try allocator.alloc(u32, num_blocks);
        defer allocator.free(child_cursor);
        @memcpy(child_cursor, dom_child_offsets[0..num_blocks]);

        for (cfg.rpo) |b_idx| {
            if (b_idx == cfg.entry_block) continue;
            const p = cfg.idom[b_idx];
            if (p != invalid_u32 and p < num_blocks) {
                dom_children[child_cursor[p]] = b_idx;
                child_cursor[p] += 1;
            }
        }

        // Temporary incoming lists per phi block
        const phi_edges = try allocator.alloc(std.ArrayList(PhiIncoming), num_blocks);
        defer {
            for (phi_edges) |*l| l.deinit(allocator);
            allocator.free(phi_edges);
        }
        for (phi_edges) |*l| l.* = .empty;

        const Frame = struct {
            block: u32,
            next_child: u32,
            end_child: u32,
            saved_def: MemNodeId,
        };
        var dfs: std.ArrayList(Frame) = .empty;
        defer dfs.deinit(allocator);

        var cur_def: MemNodeId = live_on_entry;

        const pushBlock = struct {
            fn enter(
                alloc: std.mem.Allocator,
                f: *const module_mod.Function,
                c: *const cfg_mod.CfgAnalysis,
                b: u32,
                c_def: *MemNodeId,
                node_list: *std.ArrayList(MemNode),
                i_map: []?MemNodeId,
                b_phi: []const ?MemNodeId,
                p_edges: []std.ArrayList(PhiIncoming),
                d_offsets: []const u32,
                stack: *std.ArrayList(Frame),
            ) error{OutOfMemory}!void {
                const saved = c_def.*;
                if (b_phi[b]) |pid| {
                    c_def.* = pid;
                }

                const bid: ids.BlockId = @fromBackingInt(b);
                const blk = &f.blocks.items[b];
                if (blk.alive) {
                    for (blk.insts.items) |iid| {
                        const i_idx = iid.toIndex().?;
                        const inst = f.insts.items[i_idx];
                        if (!inst.alive) continue;
                        const eff = effects_mod.classifyInst(f, iid);
                        if (!eff.reads_memory and !eff.writes_memory and !eff.is_volatile and !eff.is_atomic) continue;

                        if (eff.writes_memory or eff.is_volatile or eff.is_atomic) {
                            const hop = opcodes.fromId(inst.opcode);
                            const nid: MemNodeId = @intCast(node_list.items.len);
                            try node_list.append(alloc, .{
                                .kind = .def,
                                .block = bid,
                                .inst = iid,
                                .defining_access = c_def.*,
                                .is_barrier = eff.is_volatile or eff.is_atomic or hop == .call or hop == .call_indirect,
                            });
                            i_map[i_idx] = nid;
                            c_def.* = nid;
                        } else if (eff.reads_memory) {
                            const nid: MemNodeId = @intCast(node_list.items.len);
                            try node_list.append(alloc, .{
                                .kind = .use,
                                .block = bid,
                                .inst = iid,
                                .defining_access = c_def.*,
                            });
                            i_map[i_idx] = nid;
                        }
                    }
                }

                for (c.succs(bid)) |succ| {
                    if (b_phi[succ] != null) {
                        try p_edges[succ].append(alloc, .{ .pred = bid, .access = c_def.* });
                    }
                }

                try stack.append(alloc, .{
                    .block = b,
                    .next_child = d_offsets[b],
                    .end_child = d_offsets[b + 1],
                    .saved_def = saved,
                });
            }
        }.enter;

        if (num_blocks > 0 and cfg.reachable[cfg.entry_block]) {
            try pushBlock(allocator, func, cfg, cfg.entry_block, &cur_def, &nodes, inst_to_node, block_phi, phi_edges, dom_child_offsets, &dfs);
            while (dfs.items.len > 0) {
                if (!budget.consumeAnalysisStep(1)) break;
                const top = &dfs.items[dfs.items.len - 1];
                if (top.next_child < top.end_child) {
                    const ch = dom_children[top.next_child];
                    top.next_child += 1;
                    try pushBlock(allocator, func, cfg, ch, &cur_def, &nodes, inst_to_node, block_phi, phi_edges, dom_child_offsets, &dfs);
                } else {
                    cur_def = top.saved_def;
                    _ = dfs.pop();
                }
            }
        }

        // 5. Flatten PhiIncoming slices into contiguous buffer.
        var total_phi_in: usize = 0;
        for (phi_edges) |pe| total_phi_in += pe.items.len;
        const flat_incomings = try allocator.alloc(PhiIncoming, total_phi_in);
        errdefer allocator.free(flat_incomings);

        var phi_cursor: u32 = 0;
        for (block_phi, 0..) |maybe_pid, b_idx| {
            const pid = maybe_pid orelse continue;
            const list = phi_edges[b_idx].items;
            const len: u32 = @intCast(list.len);
            @memcpy(flat_incomings[phi_cursor .. phi_cursor + len], list);
            nodes.items[pid].phi_start = phi_cursor;
            nodes.items[pid].phi_len = len;
            phi_cursor += len;
        }

        return .{
            .nodes = try nodes.toOwnedSlice(allocator),
            .cfg = cfg,
            .phi_incomings = flat_incomings,
            .inst_to_node = inst_to_node,
            .block_phi = block_phi,
        };
    }

    /// Walks upward along `defining_access` from `start_node` using `AliasAnalysis` to find the nearest
    /// reaching clobber (`live_on_entry`, `phi`, or clobbering `def`). Returns `null` if `max_steps` is hit.
    pub fn getClobberingAccess(
        self: *const MemorySSA,
        aa: *const alias_mod.AliasAnalysis,
        mod: *const module_mod.Module,
        func: *const module_mod.Function,
        start_node: MemNodeId,
        loc: alias_mod.MemoryLocation,
        max_steps: u32,
    ) ?MemNodeId {
        if (start_node >= self.nodes.len) return null;
        var cur: MemNodeId = switch (self.nodes[start_node].kind) {
            .use, .def => self.nodes[start_node].defining_access,
            .live_on_entry, .phi => return start_node,
        };

        var steps: u32 = 0;
        while (steps < max_steps) : (steps += 1) {
            const n = self.nodes[cur];
            switch (n.kind) {
                .live_on_entry => return cur,
                .phi => return self.throughPhi(aa, mod, func, cur, loc, max_steps - steps) orelse cur,
                .use => cur = n.defining_access,
                .def => {
                    const def_iid = n.inst orelse return cur;
                    const eff = effects_mod.classifyInst(func, def_iid);
                    if (eff.is_volatile or eff.is_atomic) return cur;
                    const mr = aa.instModRef(mod, func, def_iid, loc);
                    if (mr.writes()) return cur;
                    cur = n.defining_access;
                },
            }
        }
        return null;
    }

    /// The one access that decides `loc` at a phi when nothing on the paths into it writes there (a loop
    /// that leaves `loc` alone, for example). `loc` must be the same address on every trip.
    fn throughPhi(
        self: *const MemorySSA,
        aa: *const alias_mod.AliasAnalysis,
        mod: *const module_mod.Module,
        func: *const module_mod.Function,
        phi: MemNodeId,
        loc: alias_mod.MemoryLocation,
        max_steps: u32,
    ) ?MemNodeId {
        if (!fixedAddress(self, func, phi, loc)) return null;
        var phis: [8]MemNodeId = undefined;
        phis[0] = phi;
        var n: usize = 1;
        var k: usize = 0;
        var found: ?MemNodeId = null;
        var steps: u32 = 0;
        while (k < n) : (k += 1) {
            incoming: for (self.phiIncomingSlice(phis[k])) |in| {
                var cur = in.access;
                while (true) : (steps += 1) {
                    if (steps >= max_steps) return null;
                    const node = self.nodes[cur];
                    switch (node.kind) {
                        .use => {
                            cur = node.defining_access;
                            continue;
                        },
                        .phi => {
                            if (std.mem.indexOfScalar(MemNodeId, phis[0..n], cur) != null) continue :incoming;
                            if (n == phis.len or !fixedAddress(self, func, cur, loc)) return null;
                            phis[n] = cur;
                            n += 1;
                            continue :incoming;
                        },
                        .def => {
                            const iid = node.inst orelse return null;
                            const eff = effects_mod.classifyInst(func, iid);
                            if (!eff.is_volatile and !eff.is_atomic and !aa.instModRef(mod, func, iid, loc).writes()) {
                                cur = node.defining_access;
                                continue;
                            }
                        },
                        .live_on_entry => {},
                    }
                    if (found != null and found.? != cur) return null;
                    found = cur;
                    continue :incoming;
                }
            }
        }
        return found;
    }

    /// Whether the address of `loc` is computed before `phi`'s block, or is a fixed offset into an object
    /// made before it.
    fn fixedAddress(self: *const MemorySSA, func: *const module_mod.Function, phi: MemNodeId, loc: alias_mod.MemoryLocation) bool {
        if (loc.offset != null and (loc.base == .func_param or loc.base == .global_sym)) return true;
        const v = loc.ptr_val orelse return false;
        const home = switch (func.values.items[v.toIndex() orelse return false].def) {
            .func_param => return true,
            .block_param => |b| b.block,
            .inst_result => |r| func.insts.items[r.inst.toIndex().?].block,
        };
        return self.cfg.strictlyDominates(home, self.nodes[phi].block);
    }
};

test "MemorySSA skips non-aliasing stores/calls, inserts diamond MemPhis, and stops at volatile/escaping barriers" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const target_mod = @import("../target/target.zig");
    const use_def_mod = @import("use_def.zig");

    const src =
        \\hir 0.1
        \\module @mssa_test
        \\extern func @ext(%x: i64) -> i64 [cc(c)]
        \\func @f(%cond: bool, %arg_p: ptr<generic>) -> i64 {
        \\entry:
        \\    %a = stackalloc.i64 1 [align(8)]
        \\    %b = stackalloc.i64 1 [align(8)]
        \\    %c10 = const.i64 10
        \\    %c20 = const.i64 20
        \\    store %a, %c10 [align(8)]
        \\    store %b, %c20 [align(8)]
        \\    %ext_r = call @ext(%c10)
        \\    %ld_a = load.i64 %a [align(8)]
        \\    branch %cond, t_blk, f_blk
        \\t_blk:
        \\    store %a, %c20 [align(8)]
        \\    jump join
        \\f_blk:
        \\    jump join
        \\join:
        \\    %ld_a_join = load.i64 %a [align(8)]
        \\    %s0 = add %ld_a, %ld_a_join
        \\    %s1 = add %s0, %ext_r
        \\    ret %s1
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    const f_id: ids.FuncId = @fromBackingInt(1);
    const func = &mod.functions.items[1];
    var cfg = try cfg_mod.CfgAnalysis.compute(std.testing.allocator, func);
    defer cfg.deinit(std.testing.allocator);
    var ud = try use_def_mod.UseDefAnalysis.compute(std.testing.allocator, func);
    defer ud.deinit(std.testing.allocator);
    var aa = try alias_mod.AliasAnalysis.compute(std.testing.allocator, &mod, f_id, &ud, target_mod.Target.aarch64_macos);
    defer aa.deinit(std.testing.allocator);

    var budget = budget_mod.WorkBudget.forOptLevel(1);
    var mssa = try MemorySSA.compute(std.testing.allocator, &mod, f_id, &cfg, &budget);
    defer mssa.deinit(std.testing.allocator);

    // Block 0 insts:
    // 0: stackalloc %a, 1: stackalloc %b, 2: c10, 3: c20, 4: store %a, 5: store %b, 6: call @ext, 7: load %a
    const a_val = func.instResults(@fromBackingInt(0)).?[0];
    const loc_a = aa.resolveLocation(&mod, func, a_val, 8);
    const store_a_iid: ids.InstId = @fromBackingInt(4);
    const load_a_iid: ids.InstId = @fromBackingInt(7);

    const store_a_node = mssa.nodeForInst(store_a_iid).?;
    const load_a_node = mssa.nodeForInst(load_a_iid).?;
    // Clobber query on %ld_a skips store %b and non-escaping call @ext straight back to store %a!
    const clobber_a = mssa.getClobberingAccess(&aa, &mod, func, load_a_node, loc_a, 64).?;
    try std.testing.expectEqual(store_a_node, clobber_a);

    // Block 3 (`join`) must have a MemPhi with 2 incoming edges, and %ld_a_join stops at that MemPhi!
    const join_bid: ids.BlockId = @fromBackingInt(3);
    const join_phi = mssa.phiForBlock(join_bid).?;
    try std.testing.expectEqual(@as(usize, 2), mssa.phiIncomingSlice(join_phi).len);

    const join_load_iid = func.blocks.items[3].insts.items[0];
    const join_load_node = mssa.nodeForInst(join_load_iid).?;
    try std.testing.expectEqual(join_phi, mssa.getClobberingAccess(&aa, &mod, func, join_load_node, loc_a, 64).?);
}
