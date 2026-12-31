const std = @import("std");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const cfg_mod = @import("cfg.zig");
const effects_mod = @import("effects.zig");

pub const FuncEffectSummary = struct {
    reads_memory: bool = false,
    writes_memory: bool = false,
    is_volatile: bool = false,
    may_trap: bool = false,
    may_not_terminate: bool = false,
    has_indirect_call: bool = false,
    has_extern_call: bool = false,
    has_stackalloc: bool = false,
    has_tail_call: bool = false,
    /// Some call has `roots`.
    has_safepoint: bool = false,
    is_recursive: bool = false,
    inst_count: u32 = 0,
    block_count: u32 = 0,
    direct_call_sites: u32 = 0,

    pub fn isPureTerminating(self: FuncEffectSummary) bool {
        return !self.reads_memory and
            !self.writes_memory and
            !self.is_volatile and
            !self.may_trap and
            !self.may_not_terminate;
    }

    pub fn mergeCallee(self: *FuncEffectSummary, callee: FuncEffectSummary) void {
        if (callee.reads_memory) self.reads_memory = true;
        if (callee.writes_memory) self.writes_memory = true;
        if (callee.is_volatile) self.is_volatile = true;
        if (callee.may_trap) self.may_trap = true;
        if (callee.may_not_terminate) self.may_not_terminate = true;
        if (callee.has_indirect_call) self.has_indirect_call = true;
        if (callee.has_extern_call) self.has_extern_call = true;
    }
};

/// Module-wide direct call graph, bottom-up Tarjan SCC decomposition, and propagated effect summaries.
pub const CallGraph = struct {
    num_funcs: u32,
    callee_offsets: []u32,
    callee_targets: []u32,
    scc_id: []u32,
    scc_order: []u32, // bottom-up function indices: callees appear before callers
    summaries: []FuncEffectSummary,

    pub fn deinit(self: *CallGraph, allocator: std.mem.Allocator) void {
        allocator.free(self.callee_offsets);
        allocator.free(self.callee_targets);
        allocator.free(self.scc_id);
        allocator.free(self.scc_order);
        allocator.free(self.summaries);
    }

    pub fn directCallees(self: *const CallGraph, func_id: ids.FuncId) []const u32 {
        const idx = func_id.toIndex() orelse return &.{};
        if (idx >= self.num_funcs) return &.{};
        return self.callee_targets[self.callee_offsets[idx]..self.callee_offsets[idx + 1]];
    }

    pub fn summary(self: *const CallGraph, func_id: ids.FuncId) FuncEffectSummary {
        const idx = func_id.toIndex() orelse return .{};
        if (idx >= self.num_funcs) return .{};
        return self.summaries[idx];
    }

    pub fn compute(allocator: std.mem.Allocator, mod: *const module_mod.Module) error{OutOfMemory}!CallGraph {
        const num_funcs: u32 = @intCast(mod.functions.items.len);

        const callee_offsets = try allocator.alloc(u32, num_funcs + 1);
        errdefer allocator.free(callee_offsets);
        @memset(callee_offsets, 0);

        const scc_id = try allocator.alloc(u32, num_funcs);
        errdefer allocator.free(scc_id);
        @memset(scc_id, 0);

        const scc_order = try allocator.alloc(u32, num_funcs);
        errdefer allocator.free(scc_order);

        const summaries = try allocator.alloc(FuncEffectSummary, num_funcs);
        errdefer allocator.free(summaries);
        @memset(summaries, .{});

        if (num_funcs == 0) {
            return .{
                .num_funcs = 0,
                .callee_offsets = callee_offsets,
                .callee_targets = try allocator.alloc(u32, 0),
                .scc_id = scc_id,
                .scc_order = scc_order,
                .summaries = summaries,
            };
        }

        // Map SymbolId.raw -> function index for O(1) callee lookup.
        var sym_to_func = std.AutoHashMap(u32, u32).init(allocator);
        defer sym_to_func.deinit();
        try sym_to_func.ensureTotalCapacity(num_funcs);
        for (mod.functions.items, 0..) |f, fi| {
            try sym_to_func.put(f.name.raw(), @intCast(fi));
        }

        // 1. Scan each function for local effects, call edges, and sizes.
        const tmp_edges = try allocator.alloc(std.ArrayList(u32), num_funcs);
        defer {
            for (tmp_edges) |*l| l.deinit(allocator);
            allocator.free(tmp_edges);
        }
        for (tmp_edges) |*l| l.* = .empty;

        for (mod.functions.items, 0..) |*f, fi| {
            const sum = &summaries[fi];
            if (f.is_declaration) {
                sum.* = .{
                    .reads_memory = true,
                    .writes_memory = true,
                    .may_trap = true,
                    .may_not_terminate = true,
                    .has_extern_call = true,
                };
                continue;
            }

            var cfg = try cfg_mod.CfgAnalysis.compute(allocator, f);
            defer cfg.deinit(allocator);
            if (cfg.has_cycle) {
                sum.may_not_terminate = true;
            }

            for (f.block_order.items) |bid| {
                const b_idx = bid.toIndex().?;
                const blk = &f.blocks.items[b_idx];
                if (!blk.alive or !cfg.isReachable(bid)) continue;
                sum.block_count += 1;
                for (blk.insts.items) |iid| {
                    const inst = f.insts.items[iid.toIndex().?];
                    if (!inst.alive) continue;
                    sum.inst_count += 1;

                    const hop = opcodes.fromId(inst.opcode);
                    if ((hop == .call or hop == .call_indirect) and mod.types.isTailCall(inst.ty)) sum.has_tail_call = true;
                    if ((hop == .call or hop == .call_indirect) and mod.types.safepointRoots(inst.ty) != null) sum.has_safepoint = true;
                    if (hop == .call) {
                        const extra = f.instExtra(iid) orelse .none;
                        if (extra == .symbol) {
                            if (sym_to_func.get(extra.symbol.raw())) |callee_idx| {
                                summaries[callee_idx].direct_call_sites += 1;
                                try tmp_edges[fi].append(allocator, callee_idx);
                                if (callee_idx == fi) sum.is_recursive = true;
                                if (mod.functions.items[callee_idx].is_declaration) {
                                    sum.has_extern_call = true;
                                }
                                continue;
                            }
                        }
                        // Unresolved callee symbol -> conservative unknown call.
                        sum.reads_memory = true;
                        sum.writes_memory = true;
                        sum.may_trap = true;
                        sum.may_not_terminate = true;
                        sum.has_extern_call = true;
                        continue;
                    }

                    const eff = effects_mod.classifyInst(f, iid);
                    if (eff.reads_memory) sum.reads_memory = true;
                    if (eff.writes_memory) sum.writes_memory = true;
                    if (eff.is_volatile or eff.is_atomic) sum.is_volatile = true;
                    if (eff.may_trap) sum.may_trap = true;
                    if (eff.may_not_terminate) sum.may_not_terminate = true;
                    if (eff.is_allocation) sum.has_stackalloc = true;
                    if (hop == .call_indirect) sum.has_indirect_call = true;
                }
            }
        }

        // Flatten CSR callee edges (deduplicated per caller, preserving deterministic order).
        var edge_list: std.ArrayList(u32) = .empty;
        errdefer edge_list.deinit(allocator);
        for (0..num_funcs) |fi| {
            callee_offsets[fi] = @intCast(edge_list.items.len);
            for (tmp_edges[fi].items) |tgt| {
                var dup = false;
                for (edge_list.items[callee_offsets[fi]..]) |prev| {
                    if (prev == tgt) {
                        dup = true;
                        break;
                    }
                }
                if (!dup) try edge_list.append(allocator, tgt);
            }
        }
        callee_offsets[num_funcs] = @intCast(edge_list.items.len);
        const callee_targets = try edge_list.toOwnedSlice(allocator);
        errdefer allocator.free(callee_targets);

        // 2. Iterative Tarjan SCC over call graph (produces topological bottom-up SCC order).
        const invalid_u32 = std.math.maxInt(u32);
        const index_arr = try allocator.alloc(u32, num_funcs);
        defer allocator.free(index_arr);
        @memset(index_arr, invalid_u32);

        const low_arr = try allocator.alloc(u32, num_funcs);
        defer allocator.free(low_arr);
        @memset(low_arr, 0);

        const on_stack = try allocator.alloc(bool, num_funcs);
        defer allocator.free(on_stack);
        @memset(on_stack, false);

        var tarjan_stack: std.ArrayList(u32) = .empty;
        defer tarjan_stack.deinit(allocator);

        const DfsFrame = struct {
            u: u32,
            edge_cursor: u32,
            edge_end: u32,
        };
        var dfs: std.ArrayList(DfsFrame) = .empty;
        defer dfs.deinit(allocator);

        var scc_members: std.ArrayList(u32) = .empty;
        defer scc_members.deinit(allocator);

        var next_index: u32 = 0;
        var next_scc: u32 = 0;
        var order_cursor: u32 = 0;

        for (0..num_funcs) |root| {
            const r: u32 = @intCast(root);
            if (index_arr[r] != invalid_u32) continue;

            index_arr[r] = next_index;
            low_arr[r] = next_index;
            next_index += 1;
            on_stack[r] = true;
            try tarjan_stack.append(allocator, r);
            try dfs.append(allocator, .{ .u = r, .edge_cursor = callee_offsets[r], .edge_end = callee_offsets[r + 1] });

            while (dfs.items.len > 0) {
                const top = &dfs.items[dfs.items.len - 1];
                const u = top.u;
                if (top.edge_cursor < top.edge_end) {
                    const v = callee_targets[top.edge_cursor];
                    top.edge_cursor += 1;
                    if (index_arr[v] == invalid_u32) {
                        index_arr[v] = next_index;
                        low_arr[v] = next_index;
                        next_index += 1;
                        on_stack[v] = true;
                        try tarjan_stack.append(allocator, v);
                        try dfs.append(allocator, .{ .u = v, .edge_cursor = callee_offsets[v], .edge_end = callee_offsets[v + 1] });
                    } else if (on_stack[v]) {
                        if (index_arr[v] < low_arr[u]) low_arr[u] = index_arr[v];
                    }
                } else {
                    if (low_arr[u] == index_arr[u]) {
                        scc_members.clearRetainingCapacity();
                        while (true) {
                            const w = tarjan_stack.pop().?;
                            on_stack[w] = false;
                            scc_id[w] = next_scc;
                            scc_order[order_cursor] = w;
                            order_cursor += 1;
                            try scc_members.append(allocator, w);
                            if (w == u) break;
                        }

                        // Propagate callee effects + SCC mutual recursion bottom-up.
                        const multi_scc = scc_members.items.len > 1;
                        var combined: FuncEffectSummary = .{};
                        for (scc_members.items) |m| {
                            if (multi_scc) {
                                summaries[m].is_recursive = true;
                                summaries[m].may_not_terminate = true;
                            } else if (summaries[m].is_recursive) {
                                summaries[m].may_not_terminate = true;
                            }
                            combined.mergeCallee(summaries[m]);
                            for (callee_targets[callee_offsets[m]..callee_offsets[m + 1]]) |callee| {
                                if (scc_id[callee] != next_scc) {
                                    combined.mergeCallee(summaries[callee]);
                                }
                            }
                        }
                        for (scc_members.items) |m| {
                            summaries[m].mergeCallee(combined);
                        }
                        next_scc += 1;
                    }
                    _ = dfs.pop();
                    if (dfs.items.len > 0) {
                        const parent = dfs.items[dfs.items.len - 1].u;
                        if (low_arr[u] < low_arr[parent]) low_arr[parent] = low_arr[u];
                    }
                }
            }
        }

        return .{
            .num_funcs = num_funcs,
            .callee_offsets = callee_offsets,
            .callee_targets = callee_targets,
            .scc_id = scc_id,
            .scc_order = scc_order,
            .summaries = summaries,
        };
    }
};

test "CallGraph Tarjan SCC propagates bottom-up effects and detects mutual recursion" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @cg_test
        \\extern func @ext_io(%x: i64) -> i64 [cc(c)]
        \\func @pure_leaf(%x: i64) -> i64 {
        \\entry:
        \\    %r = add %x, 1
        \\    ret %r
        \\}
        \\func @caller_pure(%x: i64) -> i64 {
        \\entry:
        \\    %a = call @pure_leaf(%x)
        \\    ret %a
        \\}
        \\func @caller_ext(%x: i64) -> i64 {
        \\entry:
        \\    %a = call @ext_io(%x)
        \\    ret %a
        \\}
        \\func @mut_a(%n: i64) -> i64 {
        \\entry:
        \\    %c = icmp.sle %n, 0
        \\    branch %c, done, rec
        \\done:
        \\    ret 0
        \\rec:
        \\    %m = sub %n, 1
        \\    %r = call @mut_b(%m)
        \\    ret %r
        \\}
        \\func @mut_b(%n: i64) -> i64 {
        \\entry:
        \\    %r = call @mut_a(%n)
        \\    ret %r
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    var cg = try CallGraph.compute(std.testing.allocator, &mod);
    defer cg.deinit(std.testing.allocator);

    const s_leaf = cg.summary(@fromBackingInt(1));
    const s_caller_pure = cg.summary(@fromBackingInt(2));
    const s_caller_ext = cg.summary(@fromBackingInt(3));
    const s_mut_a = cg.summary(@fromBackingInt(4));
    const s_mut_b = cg.summary(@fromBackingInt(5));

    try std.testing.expect(s_leaf.isPureTerminating());
    try std.testing.expectEqual(@as(u32, 1), s_leaf.direct_call_sites);
    try std.testing.expect(s_caller_pure.isPureTerminating());

    try std.testing.expect(s_caller_ext.has_extern_call);
    try std.testing.expect(s_caller_ext.writes_memory);
    try std.testing.expect(s_caller_ext.may_not_terminate);

    try std.testing.expect(s_mut_a.is_recursive);
    try std.testing.expect(s_mut_b.is_recursive);
    try std.testing.expectEqual(cg.scc_id[4], cg.scc_id[5]);
    try std.testing.expect(s_mut_a.may_not_terminate);
}
