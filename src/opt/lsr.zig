//! M05P/P4.1 loop strength reduction: pointer induction variables instead of per-iteration index
//! scaling.
//!
//! For a natural loop with one latch and an integer header parameter `iv` advanced by a constant
//! (`iv' = iv + c`), every `ptrindex.T %base, %idx` in the loop whose base is loop-invariant and
//! whose index is affine in `iv` (`idx = m*iv + Σ k_j*v_j + d` over loop-invariant `v_j`, built from
//! `add`/`sub`/`mul`/`shl` by constants) becomes a pointer header parameter:
//!
//!   preheader: p0 = ptrindex.T %base, (m*start + Σ k_j*v_j + d_min)
//!   header:    p  (new block parameter)
//!   latch:     p' = ptradd p, m*c*sizeof(T)
//!   uses:      ptradd p, (d - d_min)*sizeof(T)   (or p itself)
//!
//! Accesses sharing base, element size, `m` and invariant part share one pointer; they differ only
//! by constant displacements, which instruction selection folds into addressing modes.
//!
//! Semantics. All integer arithmetic involved wraps modulo the index width, and the affine form is
//! evaluated with the same wrapping ring operations, so every rewritten address is bit-identical
//! to the original. Provenance (HIR §6.1): pointer arithmetic may not leave the allocation and come
//! back. A group is rewritten only when each of its addresses is dereferenced (load or store) in a
//! block that dominates the latch, i.e. in every iteration that reaches the latch; consecutive
//! pointer values are then in bounds of the same allocation whenever the next iteration runs, and
//! the only out-of-bounds values (the start value of a zero-trip loop, the value after the last
//! iteration) are never dereferenced. Only isize-width indices are handled; anything else
//! (narrow types, extensions, other block parameters, unknown opcodes) leaves the access alone.
//!
//! Profitability: a group is rewritten only when the per-iteration index instructions that become
//! dead (`mul` counted as 2, `add`/`sub`/`shl` as 1; on AArch64 also each address that does not fold
//! into its access; an address with an element size other than 1, 2, 4 or 8 as 2 more) outweigh the
//! one `ptradd` added to the latch.

const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const cfg_mod = @import("cfg.zig");
const use_def_mod = @import("use_def.zig");
const analysis_mod = @import("analysis_manager.zig");
const budget_mod = @import("budget.zig");
const loops_mod = @import("loops.zig");
const va = @import("vec_analysis.zig");
const layout_mod = @import("../target/layout.zig");

const Operand = module_mod.Operand;

const max_terms = 4;
const max_eval_nodes = 64;
const max_groups_per_loop = 8;

/// `iv*iv_coef + Σ coefs[j]*vals[j] + c`, all modulo 2^64 (the index width).
pub const Affine = struct {
    iv_coef: u64 = 0,
    c: u64 = 0,
    n: u8 = 0,
    vals: [max_terms]ids.ValueId = undefined,
    coefs: [max_terms]u64 = undefined,

    pub fn isConst(self: Affine) bool {
        return self.iv_coef == 0 and self.n == 0;
    }

    pub fn addTerm(self: *Affine, v: ids.ValueId, k: u64) bool {
        if (k == 0) return true;
        for (0..self.n) |j| {
            if (ids.ValueId.eql(self.vals[j], v)) {
                self.coefs[j] +%= k;
                if (self.coefs[j] == 0) {
                    // Drop the cancelled term, keeping the rest sorted.
                    var t = j;
                    while (t + 1 < self.n) : (t += 1) {
                        self.vals[t] = self.vals[t + 1];
                        self.coefs[t] = self.coefs[t + 1];
                    }
                    self.n -= 1;
                }
                return true;
            }
        }
        if (self.n == max_terms) return false;
        // Insert sorted by value index (canonical form for grouping).
        var pos: usize = self.n;
        const vi = v.toIndex().?;
        while (pos > 0 and self.vals[pos - 1].toIndex().? > vi) : (pos -= 1) {
            self.vals[pos] = self.vals[pos - 1];
            self.coefs[pos] = self.coefs[pos - 1];
        }
        self.vals[pos] = v;
        self.coefs[pos] = k;
        self.n += 1;
        return true;
    }

    pub fn combine(a: Affine, b: Affine, sign: u64) ?Affine {
        var r = a;
        r.iv_coef +%= b.iv_coef *% sign;
        r.c +%= b.c *% sign;
        for (0..b.n) |j| {
            if (!r.addTerm(b.vals[j], b.coefs[j] *% sign)) return null;
        }
        return r;
    }

    pub fn scale(a: Affine, k: u64) Affine {
        var r: Affine = .{ .iv_coef = a.iv_coef *% k, .c = a.c *% k };
        for (0..a.n) |j| _ = r.addTerm(a.vals[j], a.coefs[j] *% k);
        return r;
    }

    /// Same symbolic part (iv coefficient and invariant terms), constants may differ.
    pub fn sameShape(a: Affine, b: Affine) bool {
        if (a.iv_coef != b.iv_coef or a.n != b.n) return false;
        for (0..a.n) |j| {
            if (!ids.ValueId.eql(a.vals[j], b.vals[j]) or a.coefs[j] != b.coefs[j]) return false;
        }
        return true;
    }
};

const Eval = struct {
    func: *const module_mod.Function,
    in_loop: []const bool,
    iv: ids.ValueId,
    idx_ty: ids.TypeId,
    nodes: u32 = 0,
    /// In-loop instructions the evaluated expressions are built from.
    chain: *std.ArrayList(ids.InstId),
    allocator: std.mem.Allocator,

    fn operand(self: *Eval, op: Operand) error{OutOfMemory}!?Affine {
        return switch (op) {
            .literal => |lit| switch (lit) {
                .int => |x| .{ .c = @bitCast(std.math.cast(i64, x) orelse return null) },
                else => null,
            },
            .value => |v| self.value(v),
        };
    }

    fn value(self: *Eval, v: ids.ValueId) error{OutOfMemory}!?Affine {
        self.nodes += 1;
        if (self.nodes > max_eval_nodes) return null;
        if (ids.ValueId.eql(v, self.iv)) return .{ .iv_coef = 1 };
        if (va.constIntOperand(self.func, .{ .value = v })) |k| return .{ .c = @bitCast(k) };
        const vd = self.func.values.items[v.toIndex() orelse return null];
        const in_loop = switch (vd.def) {
            .func_param => false,
            .block_param => |bp| self.in_loop[bp.block.toIndex().?],
            .inst_result => |ir| self.in_loop[self.func.insts.items[ir.inst.toIndex().?].block.toIndex().?],
        };
        if (!in_loop) {
            var a: Affine = .{};
            _ = a.addTerm(v, 1);
            return a;
        }
        if (vd.def != .inst_result) return null; // another header parameter
        const iid = vd.def.inst_result.inst;
        if (!ids.TypeId.eql(vd.ty, self.idx_ty)) return null;
        const op = va.opcodeOf(self.func, iid) orelse return null;
        var scratch: [4]Operand = undefined;
        const ops = va.instOps(self.func, iid, &scratch) orelse return null;
        if (ops.len != 2) return null;
        const r: Affine = switch (op) {
            .add, .sub => blk: {
                const a = (try self.operand(ops[0])) orelse return null;
                const b = (try self.operand(ops[1])) orelse return null;
                break :blk Affine.combine(a, b, if (op == .add) 1 else @bitCast(@as(i64, -1))) orelse return null;
            },
            .mul => blk: {
                const a = (try self.operand(ops[0])) orelse return null;
                const b = (try self.operand(ops[1])) orelse return null;
                if (b.isConst()) break :blk a.scale(b.c);
                if (a.isConst()) break :blk b.scale(a.c);
                return null;
            },
            .shl => blk: {
                const a = (try self.operand(ops[0])) orelse return null;
                const b = (try self.operand(ops[1])) orelse return null;
                if (!b.isConst() or b.c >= 64) return null;
                break :blk a.scale(@as(u64, 1) << @intCast(b.c));
            },
            else => return null,
        };
        try self.chain.append(self.allocator, iid);
        return r;
    }
};

const Cand = struct {
    inst: ids.InstId,
    result: ids.ValueId,
    aff: Affine,
};

const Group = struct {
    iv_idx: usize,
    base: Operand,
    elem_ty: ids.TypeId,
    size: u64,
    ptr_ty: ids.TypeId,
    first: usize, // index into cands
    count: usize,
};

pub fn terminatorOf(func: *const module_mod.Function, b: ids.BlockId) ?ids.InstId {
    const blk = func.blocks.items[b.toIndex().?];
    if (!blk.alive or blk.insts.items.len == 0) return null;
    return blk.insts.items[blk.insts.items.len - 1];
}

/// Arguments of the edge from `pred`'s terminator to `header` (exactly one such edge), or null.
pub fn edgeArgs(func: *const module_mod.Function, pred: ids.BlockId, header: ids.BlockId) ?[]const Operand {
    const term = terminatorOf(func, pred) orelse return null;
    const extra = func.instExtra(term) orelse return null;
    const pool = func.edge_arg_pool.items;
    switch (extra) {
        .jump => |e| if (ids.BlockId.eql(e.target, header)) return e.args.slice(Operand, pool),
        .branch => |br| {
            const t = ids.BlockId.eql(br.then_edge.target, header);
            const e = ids.BlockId.eql(br.else_edge.target, header);
            if (t and !e) return br.then_edge.args.slice(Operand, pool);
            if (e and !t) return br.else_edge.args.slice(Operand, pool);
        },
        else => {},
    }
    return null;
}

/// Appends `extra_args` to the (single) edge from `pred` to `header`.
pub fn extendEdge(allocator: std.mem.Allocator, func: *module_mod.Function, pred: ids.BlockId, header: ids.BlockId, extra_args: []const Operand) module_mod.ModuleError!void {
    const old = edgeArgs(func, pred, header).?;
    var list: std.ArrayList(Operand) = .empty;
    defer list.deinit(allocator);
    try list.appendSlice(allocator, old);
    try list.appendSlice(allocator, extra_args);
    try setEdgeArgs(allocator, func, pred, header, list.items);
}

/// Replaces the arguments of the (single) edge from `pred` to `header`.
pub fn setEdgeArgs(allocator: std.mem.Allocator, func: *module_mod.Function, pred: ids.BlockId, header: ids.BlockId, args: []const Operand) module_mod.ModuleError!void {
    const term = terminatorOf(func, pred).?;
    const span = try func.appendEdgeArgs(allocator, args);
    const slot = &func.inst_extras.items[term.toIndex().?];
    switch (slot.*) {
        .jump => |*e| e.args = span,
        .branch => |*br| {
            if (ids.BlockId.eql(br.then_edge.target, header)) br.then_edge.args = span else br.else_edge.args = span;
        },
        else => unreachable,
    }
}

/// True when `v`, or a field of the struct at `v`, is dereferenced (address of a load or store) in a
/// block dominating `latch`. A field lies in the allocation of its struct, so this places `v` there too.
fn accessedEveryIteration(func: *const module_mod.Function, ud: *const use_def_mod.UseDefAnalysis, cfg: *const cfg_mod.CfgAnalysis, v: ids.ValueId, latch: ids.BlockId) bool {
    for (ud.usesOf(v)) |site| {
        if (site.kind != .inst_operand and site.kind != .rich_operand) continue;
        if (site.slot != 0) continue;
        const op = va.opcodeOf(func, site.inst) orelse continue;
        if (op == .fieldaddr) {
            const field = (func.instResults(site.inst) orelse continue)[0];
            if (accessedEveryIteration(func, ud, cfg, field, latch)) return true;
            continue;
        }
        if (op != .load and op != .store) continue;
        if (cfg.dominates(func.insts.items[site.inst.toIndex().?].block, latch)) return true;
    }
    return false;
}

fn opWeight(func: *const module_mod.Function, iid: ids.InstId) u32 {
    return if (va.opcodeOf(func, iid) == .mul) 2 else 1;
}

/// Weight of the chain instructions that die once the group's addresses no longer use them: those
/// whose every use is another dying chain instruction or a rewritten address.
pub fn deadChainWeight(
    allocator: std.mem.Allocator,
    func: *const module_mod.Function,
    ud: *const use_def_mod.UseDefAnalysis,
    chain: []const ids.InstId,
    rewritten: []const ids.InstId,
) error{OutOfMemory}!u32 {
    var dying: std.AutoHashMapUnmanaged(u32, void) = .empty;
    defer dying.deinit(allocator);
    for (chain) |c| try dying.put(allocator, @intCast(c.toIndex().?), {});
    for (rewritten) |r| try dying.put(allocator, @intCast(r.toIndex().?), {});
    // Remove chain instructions with a use outside the dying set until stable.
    var changed = true;
    while (changed) {
        changed = false;
        for (chain) |c| {
            const ci: u32 = @intCast(c.toIndex().?);
            if (!dying.contains(ci)) continue;
            const res = func.instResults(c) orelse continue;
            for (res) |rv| {
                for (ud.usesOf(rv)) |site| {
                    if (!dying.contains(@intCast(site.inst.toIndex().?)) or
                        (site.kind != .inst_operand and site.kind != .rich_operand))
                    {
                        _ = dying.remove(ci);
                        changed = true;
                        break;
                    }
                }
                if (!dying.contains(ci)) break;
            }
        }
    }
    var w: u32 = 0;
    var seen: std.AutoHashMapUnmanaged(u32, void) = .empty;
    defer seen.deinit(allocator);
    for (chain) |c| {
        const ci: u32 = @intCast(c.toIndex().?);
        if (!dying.contains(ci) or seen.contains(ci)) continue;
        try seen.put(allocator, ci, {});
        w += opWeight(func, c);
    }
    return w;
}

const LoopPlan = struct {
    cands: std.ArrayList(Cand) = .empty,
    groups: std.ArrayList(Group) = .empty,
    starts: std.ArrayList(Operand) = .empty, // per group: start operand of its iv
    steps: std.ArrayList(u64) = .empty, // per group: iv step

    fn deinit(self: *LoopPlan, allocator: std.mem.Allocator) void {
        self.cands.deinit(allocator);
        self.groups.deinit(allocator);
        self.starts.deinit(allocator);
        self.steps.deinit(allocator);
    }
};

/// Analyzes one loop; fills `plan` with the profitable groups (possibly none).
fn analyzeLoop(
    allocator: std.mem.Allocator,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    target: target_mod.Target,
    cfg: *const cfg_mod.CfgAnalysis,
    ud: *const use_def_mod.UseDefAnalysis,
    lp: loops_mod.NaturalLoop,
    in_loop: []const bool,
    plan: *LoopPlan,
) error{OutOfMemory}!void {
    if (lp.latches.len != 1) return;
    const latch = lp.latches[0];
    const outside = lp.preheader orelse (loops_mod.uniqueOutsidePred(cfg, lp, in_loop) orelse return);
    const start_args = edgeArgs(func, outside, lp.header) orelse return;
    const latch_args = edgeArgs(func, latch, lp.header) orelse return;
    const params = func.blocks.items[lp.header.toIndex().?].params.items;
    if (start_args.len != params.len or latch_args.len != params.len) return;

    var chain: std.ArrayList(ids.InstId) = .empty;
    defer chain.deinit(allocator);

    for (params, 0..) |iv, pi| {
        const idx_ty = va.valueType(func, iv);
        if (!ids.TypeId.eql(idx_ty, types.TypePool.isize_id)) continue;
        // The parameter must advance by a constant each iteration.
        chain.clearRetainingCapacity();
        var ev: Eval = .{ .func = func, .in_loop = in_loop, .iv = iv, .idx_ty = idx_ty, .chain = &chain, .allocator = allocator };
        const step_aff = (try ev.operand(latch_args[pi])) orelse continue;
        if (step_aff.iv_coef != 1 or step_aff.n != 0 or step_aff.c == 0) continue;

        const first_cand = plan.cands.items.len;
        for (lp.body_blocks) |bb| {
            if (!cfg.dominates(bb, latch)) continue;
            const blk = func.blocks.items[bb.toIndex().?];
            if (!blk.alive) continue;
            for (blk.insts.items) |iid| {
                if (va.opcodeOf(func, iid) != .ptrindex) continue;
                var scratch: [4]Operand = undefined;
                const ops = va.instOps(func, iid, &scratch) orelse continue;
                if (ops.len != 2 or ops[0] != .value) continue;
                const base_vd = func.values.items[ops[0].value.toIndex().?];
                const base_in_loop = switch (base_vd.def) {
                    .func_param => false,
                    .block_param => |bp| in_loop[bp.block.toIndex().?],
                    .inst_result => |ir| in_loop[func.insts.items[ir.inst.toIndex().?].block.toIndex().?],
                };
                if (base_in_loop) continue;
                if (ops[1] == .value and !ids.TypeId.eql(va.valueType(func, ops[1].value), idx_ty)) continue;
                const res = (func.instResults(iid) orelse continue)[0];
                if (!accessedEveryIteration(func, ud, cfg, res, latch)) continue;
                var ev2: Eval = .{ .func = func, .in_loop = in_loop, .iv = iv, .idx_ty = idx_ty, .chain = &chain, .allocator = allocator };
                const aff = (try ev2.operand(ops[1])) orelse continue;
                if (aff.iv_coef == 0) continue; // loop-invariant address: LICM's job
                try plan.cands.append(allocator, .{ .inst = iid, .result = res, .aff = aff });
            }
        }

        // Group candidates by base, element type and symbolic index part.
        var k = first_cand;
        while (k < plan.cands.items.len) : (k += 1) {
            const ck = plan.cands.items[k];
            if (plan.groups.items.len >= max_groups_per_loop) break;
            // Start a group with every later candidate of the same shape moved next to `k`.
            var j = k + 1;
            var end = k + 1;
            while (j < plan.cands.items.len) : (j += 1) {
                if (sameGroup(func, ck, plan.cands.items[j])) {
                    std.mem.swap(Cand, &plan.cands.items[end], &plan.cands.items[j]);
                    end += 1;
                }
            }
            const elem_ty = func.insts.items[ck.inst.toIndex().?].ty;
            const size = allocStride(mod, target, elem_ty) orelse continue;
            if (size == 0) continue;
            var scratch: [4]Operand = undefined;
            const ops = va.instOps(func, ck.inst, &scratch).?;
            try plan.groups.append(allocator, .{
                .iv_idx = pi,
                .base = ops[0],
                .elem_ty = elem_ty,
                .size = size,
                .ptr_ty = va.valueType(func, ck.result),
                .first = k,
                .count = end - k,
            });
            try plan.starts.append(allocator, start_args[pi]);
            try plan.steps.append(allocator, step_aff.c);
            k = end - 1;
        }
    }

    // Profitability: keep groups whose dying index arithmetic outweighs the latch `ptradd`.
    var keep: usize = 0;
    for (plan.groups.items, 0..) |g, gi| {
        const iv = params[g.iv_idx];
        chain.clearRetainingCapacity();
        var rewritten: std.ArrayList(ids.InstId) = .empty;
        defer rewritten.deinit(allocator);
        for (plan.cands.items[g.first..][0..g.count]) |c| {
            var scratch: [4]Operand = undefined;
            const ops = va.instOps(func, c.inst, &scratch).?;
            var ev: Eval = .{ .func = func, .in_loop = in_loop, .iv = iv, .idx_ty = types.TypePool.isize_id, .chain = &chain, .allocator = allocator };
            _ = try ev.operand(ops[1]);
            try rewritten.append(allocator, c.inst);
        }
        var w = try deadChainWeight(allocator, func, ud, chain.items, rewritten.items);
        if (target.arch == .aarch64) {
            for (plan.cands.items[g.first..][0..g.count]) |c| {
                if (needsOwnAdd(mod, func, ud, target, c.result, g.size)) w += 1;
            }
        }
        // No addressing mode scales by other sizes: each address costs a multiplication.
        switch (g.size) {
            1, 2, 4, 8 => {},
            else => w += 2 * @as(u32, @intCast(g.count)),
        }
        if (w < 2) continue;
        plan.groups.items[keep] = g;
        plan.starts.items[keep] = plan.starts.items[gi];
        plan.steps.items[keep] = plan.steps.items[gi];
        keep += 1;
    }
    plan.groups.shrinkRetainingCapacity(keep);
    plan.starts.shrinkRetainingCapacity(keep);
    plan.steps.shrinkRetainingCapacity(keep);
}

/// AArch64 scales a register index only by the size of the access: an element pointer read as a
/// whole vector is an addition of its own, which a displacement from a shared pointer saves.
fn needsOwnAdd(
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    ud: *const use_def_mod.UseDefAnalysis,
    target: target_mod.Target,
    ptr: ids.ValueId,
    elem_size: u64,
) bool {
    for (ud.usesOf(ptr)) |site| {
        if (site.slot != 0) continue;
        const val = switch (va.opcodeOf(func, site.inst) orelse continue) {
            .load => (func.instResults(site.inst) orelse continue)[0],
            .store => blk: {
                var scratch: [4]Operand = undefined;
                const ops = va.instOps(func, site.inst, &scratch) orelse continue;
                break :blk if (ops[1] == .value) ops[1].value else continue;
            },
            else => continue,
        };
        const ty = va.valueType(func, val);
        const size = allocStride(mod, target, ty) orelse continue;
        if (size != elem_size and size > 1) return true;
    }
    return false;
}

/// `ptrindex.T` step: the size of T rounded up to its alignment (HIR "allocated size").
pub fn allocStride(mod: *const module_mod.Module, target: target_mod.Target, ty: ids.TypeId) ?u64 {
    const lay = layout_mod.layoutOf(target, &mod.types, ty) catch return null;
    if (lay.@"align" == 0) return null;
    const mask: u64 = @as(u64, lay.@"align") - 1;
    const padded = std.math.add(u64, lay.size, mask) catch return null;
    return padded & ~mask;
}

fn sameGroup(func: *const module_mod.Function, a: Cand, b: Cand) bool {
    if (!a.aff.sameShape(b.aff)) return false;
    const ia = func.insts.items[a.inst.toIndex().?];
    const ib = func.insts.items[b.inst.toIndex().?];
    if (!ids.TypeId.eql(ia.ty, ib.ty)) return false;
    var sa: [4]Operand = undefined;
    var sb: [4]Operand = undefined;
    const oa = va.instOps(func, a.inst, &sa).?;
    const ob = va.instOps(func, b.inst, &sb).?;
    return ids.ValueId.eql(oa[0].value, ob[0].value) and
        ids.TypeId.eql(va.valueType(func, a.result), va.valueType(func, b.result));
}

/// Emits `Σ coefs*vals + c (+ iv_coef*start)` as isize arithmetic in `b`; returns the operand.
fn materializeIndex(b: *va.Builder, aff: Affine, start: Operand) module_mod.ModuleError!Operand {
    const isz = types.TypePool.isize_id;
    var acc: ?ids.ValueId = null;
    var konst: u64 = aff.c;
    const add = struct {
        fn f(bb: *va.Builder, cur: *?ids.ValueId, term: ids.ValueId) module_mod.ModuleError!void {
            cur.* = if (cur.*) |c| try bb.binop(.add, .{ .value = c }, .{ .value = term }, isz) else term;
        }
    }.f;
    const scaled = struct {
        fn f(bb: *va.Builder, v: ids.ValueId, k: u64) module_mod.ModuleError!ids.ValueId {
            if (k == 1) return v;
            return bb.binop(.mul, .{ .value = v }, .{ .literal = .{ .int = @as(i64, @bitCast(k)) } }, isz);
        }
    }.f;
    switch (start) {
        .literal => |lit| konst +%= aff.iv_coef *% @as(u64, @truncate(@as(u128, @bitCast(lit.int)))),
        .value => |sv| try add(b, &acc, try scaled(b, sv, aff.iv_coef)),
    }
    for (0..aff.n) |j| try add(b, &acc, try scaled(b, aff.vals[j], aff.coefs[j]));
    const kop: Operand = .{ .literal = .{ .int = @as(i64, @bitCast(konst)) } };
    if (acc) |a| {
        if (konst == 0) return .{ .value = a };
        return .{ .value = try b.binop(.add, .{ .value = a }, kop, isz) };
    }
    return kop;
}

fn transformLoop(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func: *module_mod.Function,
    lp: loops_mod.NaturalLoop,
    preheader: ids.BlockId,
    plan: *const LoopPlan,
) module_mod.ModuleError!void {
    const latch = lp.latches[0];
    var pre_args: std.ArrayList(Operand) = .empty;
    defer pre_args.deinit(allocator);
    var latch_args: std.ArrayList(Operand) = .empty;
    defer latch_args.deinit(allocator);

    for (plan.groups.items, 0..) |g, gi| {
        const cands = plan.cands.items[g.first..][0..g.count];
        var d_min: i64 = @bitCast(cands[0].aff.c);
        for (cands) |c| d_min = @min(d_min, @as(i64, @bitCast(c.aff.c)));

        // Preheader: p0 = ptrindex.T base, idx(start) with the smallest constant of the group.
        const pre_len = func.blocks.items[preheader.toIndex().?].insts.items.len;
        var pb: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = preheader, .cursor = pre_len - 1 };
        var aff0 = cands[0].aff;
        aff0.c = @bitCast(d_min);
        const idx0 = try materializeIndex(&pb, aff0, plan.starts.items[gi]);
        const p0: Operand = if (idx0 == .literal and idx0.literal.int == 0)
            g.base
        else
            .{ .value = try pb.value(.ptrindex, g.elem_ty, &.{ g.base, idx0 }, g.ptr_ty, .none) };
        try pre_args.append(allocator, p0);

        // Header parameter and latch increment.
        const p = try func.addBlockParam(allocator, lp.header, g.ptr_ty, &mod.types, mod.ctx.limits);
        const step_bytes: i64 = @bitCast(cands[0].aff.iv_coef *% plan.steps.items[gi] *% g.size);
        const latch_len = func.blocks.items[latch.toIndex().?].insts.items.len;
        var lb: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = latch, .cursor = latch_len - 1 };
        const pn = try lb.value(.ptradd, types.TypePool.void_id, &.{ .{ .value = p }, .{ .literal = .{ .int = step_bytes } } }, g.ptr_ty, .none);
        try latch_args.append(allocator, .{ .value = pn });

        // Rewrite the addresses.
        for (cands) |c| {
            const delta: i64 = @as(i64, @bitCast(c.aff.c)) -% d_min;
            const repl: ids.ValueId = if (delta == 0) p else blk: {
                const blk_id = func.insts.items[c.inst.toIndex().?].block;
                const list = func.blocks.items[blk_id.toIndex().?].insts.items;
                const pos = std.mem.indexOfScalar(ids.InstId, list, c.inst).?;
                var cb: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = blk_id, .cursor = pos };
                break :blk try cb.value(.ptradd, types.TypePool.void_id, &.{ .{ .value = p }, .{ .literal = .{ .int = delta *% @as(i64, @bitCast(g.size)) } } }, g.ptr_ty, .none);
            };
            _ = use_def_mod.replaceAllUses(func, c.result, repl);
            va.eraseInst(func, c.inst);
        }
    }
    try extendEdge(allocator, func, preheader, lp.header, pre_args.items);
    try extendEdge(allocator, func, latch, lp.header, latch_args.items);
}

/// Runs loop strength reduction on every natural loop of `func_id`. Returns true on change.
pub fn run(
    allocator: std.mem.Allocator,
    am: *analysis_mod.AnalysisManager,
    mod: *module_mod.Module,
    func_id: ids.FuncId,
    target: target_mod.Target,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) module_mod.ModuleError!bool {
    const f_idx = func_id.toIndex() orelse return error.InvalidFunction;
    const func = &mod.functions.items[f_idx];
    if (func.is_declaration or budget.exhausted) return false;

    var done: std.AutoHashMapUnmanaged(u32, void) = .empty;
    defer done.deinit(allocator);
    var any = false;

    // Each transformation changes the function, so loop information is recomputed after it; every
    // header is considered once, which bounds the work.
    outer: while (!budget.exhausted) {
        const cfg = try am.getCfg(mod, func_id);
        if (cfg.is_irreducible or !cfg.has_cycle) break;
        var li = try loops_mod.LoopInfo.compute(allocator, func, cfg);
        defer li.deinit(allocator);
        if (li.skipped_irreducible) break;
        const in_loop = try allocator.alloc(bool, cfg.num_blocks);
        defer allocator.free(in_loop);

        for (li.loops) |lp| {
            const hk: u32 = @intCast(lp.header.toIndex().?);
            if (done.contains(hk)) continue;
            try done.put(allocator, hk, {});
            if (!budget.consumeVisit(1)) break :outer;
            @memset(in_loop, false);
            for (lp.body_blocks) |bb| in_loop[bb.toIndex().?] = true;

            // Cheap filter before the use-def analysis: the loop must contain an address.
            var has_addr = false;
            for (lp.body_blocks) |bb| {
                const blk = func.blocks.items[bb.toIndex().?];
                if (!blk.alive) continue;
                for (blk.insts.items) |iid| {
                    if (va.opcodeOf(func, iid) == .ptrindex) has_addr = true;
                }
                if (has_addr) break;
            }
            if (!has_addr) continue;
            const ud = try am.getUseDef(mod, func_id);
            var plan: LoopPlan = .{};
            defer plan.deinit(allocator);
            try analyzeLoop(allocator, mod, func, target, cfg, ud, lp, in_loop, &plan);
            if (plan.groups.items.len == 0) continue;
            if (!budget.consumeRewrite(plan.groups.items.len)) break :outer;

            const pre = lp.preheader orelse (try loops_mod.insertPreheader(allocator, mod, func, cfg, lp, in_loop)) orelse continue;
            try transformLoop(allocator, mod, func, lp, pre, &plan);
            _ = mod.bumpRevision();
            any = true;
            if (remarks) |rl| try rl.record(.{ .pass_id = "O2-LSR", .func = func_id, .kind = .applied, .reason = "pointer induction variable replaces index scaling" });
            continue :outer;
        }
        break;
    }
    return any;
}

fn countOps(func: *const module_mod.Function, op: opcodes.Opcode) u32 {
    var n: u32 = 0;
    for (func.insts.items, 0..) |inst, i| {
        if (!inst.alive) continue;
        if (va.opcodeOf(func, @fromBackingInt(@intCast(i))) == op) n += 1;
    }
    return n;
}

test "P4.1 LSR: pointer IVs for strided, grouped and downward accesses; interpreter differential incl. provenance; negatives untouched" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    const o1 = @import("o1.zig");
    const value_mod = @import("../interp/value.zig");
    const testing = std.testing;
    const alloc = testing.allocator;

    // `strided`: column walk with stride 16 and two accesses one element apart (one shared pointer
    // IV, the second at a constant displacement); after the last column the pointer is past the
    // 257-element buffer, which must never be dereferenced. `down`: negative step and a start value
    // that is a function parameter (the start pointer of a zero-trip loop is out of bounds).
    // Negatives: `cond` (access not executed in every iteration), `condload` (address computed in
    // every iteration but dereferenced only in some), `varstep` (non-constant step),
    // `simple` (index is the IV itself: nothing to save).
    // P6.R8: `structs` reads both fields of 24-byte elements, a size no addressing mode scales by, so
    // the index alone pays for a pointer; `condfield` reads the field only in some iterations.
    const src =
        \\hir 0.1
        \\module @lsr_test
        \\type @T = struct<i64, i32, i64>
        \\func @strided(%n: isize) -> isize {
        \\entry:
        \\    %buf = stackalloc.isize 257 [align(8)]
        \\    jump fill(0)
        \\fill(%i: isize):
        \\    %fc = icmp.slt %i, 257
        \\    branch %fc, fb, rows(0, 0)
        \\fb:
        \\    %fp = ptrindex.isize %buf, %i
        \\    %fv = mul %i, 7
        \\    store %fp, %fv [align(8)]
        \\    %i1 = add %i, 1
        \\    jump fill(%i1)
        \\rows(%r: isize, %acc: isize):
        \\    %rc = icmp.slt %r, %n
        \\    branch %rc, cols(0, %acc), done(%acc)
        \\cols(%c: isize, %a: isize):
        \\    %cc = icmp.slt %c, 16
        \\    branch %cc, cb, rnext(%a)
        \\cb:
        \\    %t = mul %c, 16
        \\    %x = add %t, %r
        \\    %p0 = ptrindex.isize %buf, %x
        \\    %v0 = load.isize %p0 [align(8)]
        \\    %x1 = add %x, 1
        \\    %p1 = ptrindex.isize %buf, %x1
        \\    %v1 = load.isize %p1 [align(8)]
        \\    %s = add %v0, %v1
        \\    %a1 = add %a, %s
        \\    %c1 = add %c, 1
        \\    jump cols(%c1, %a1)
        \\rnext(%ra: isize):
        \\    %r1 = add %r, 1
        \\    jump rows(%r1, %ra)
        \\done(%res: isize):
        \\    ret %res
        \\}
        \\func @down(%n: isize) -> isize {
        \\entry:
        \\    %buf = stackalloc.isize 64 [align(8)]
        \\    jump fill(0)
        \\fill(%i: isize):
        \\    %fc = icmp.slt %i, 64
        \\    branch %fc, fb, lk(%n, 0)
        \\fb:
        \\    %fp = ptrindex.isize %buf, %i
        \\    %fv = mul %i, 3
        \\    store %fp, %fv [align(8)]
        \\    %i1 = add %i, 1
        \\    jump fill(%i1)
        \\lk(%k: isize, %a: isize):
        \\    %kc = icmp.sge %k, 0
        \\    branch %kc, kb, done
        \\kb:
        \\    %t = shl %k, 2
        \\    %x = add %t, 3
        \\    %p = ptrindex.isize %buf, %x
        \\    %v = load.isize %p [align(8)]
        \\    %a2 = add %a, %v
        \\    %k1 = sub %k, 1
        \\    jump lk(%k1, %a2)
        \\done:
        \\    ret %a
        \\}
        \\func @cond(%n: isize) -> isize {
        \\entry:
        \\    %buf = stackalloc.isize 64 [align(8)]
        \\    jump fill(0)
        \\fill(%i: isize):
        \\    %fc = icmp.slt %i, 64
        \\    branch %fc, fb, lk(0, 0)
        \\fb:
        \\    %fp = ptrindex.isize %buf, %i
        \\    store %fp, %i [align(8)]
        \\    %i1 = add %i, 1
        \\    jump fill(%i1)
        \\lk(%k: isize, %a: isize):
        \\    %kc = icmp.slt %k, %n
        \\    branch %kc, kb, done
        \\kb:
        \\    %bit = and %k, 1
        \\    %even = icmp.eq %bit, 0
        \\    branch %even, ld, join(%a)
        \\ld:
        \\    %t = mul %k, 4
        \\    %x = add %t, 2
        \\    %p = ptrindex.isize %buf, %x
        \\    %v = load.isize %p [align(8)]
        \\    %a2 = add %a, %v
        \\    jump join(%a2)
        \\join(%a3: isize):
        \\    %k1 = add %k, 1
        \\    jump lk(%k1, %a3)
        \\done:
        \\    ret %a
        \\}
        \\func @varstep(%n: isize, %st: isize) -> isize {
        \\entry:
        \\    %buf = stackalloc.isize 64 [align(8)]
        \\    jump fill(0)
        \\fill(%i: isize):
        \\    %fc = icmp.slt %i, 64
        \\    branch %fc, fb, lk(0, 0)
        \\fb:
        \\    %fp = ptrindex.isize %buf, %i
        \\    store %fp, %i [align(8)]
        \\    %i1 = add %i, 1
        \\    jump fill(%i1)
        \\lk(%k: isize, %a: isize):
        \\    %kc = icmp.slt %k, %n
        \\    branch %kc, kb, done
        \\kb:
        \\    %t = mul %k, 3
        \\    %x = add %t, 1
        \\    %p = ptrindex.isize %buf, %x
        \\    %v = load.isize %p [align(8)]
        \\    %a2 = add %a, %v
        \\    %k1 = add %k, %st
        \\    jump lk(%k1, %a2)
        \\done:
        \\    ret %a
        \\}
        \\func @condload(%n: isize) -> isize {
        \\entry:
        \\    %buf = stackalloc.isize 64 [align(8)]
        \\    jump fill(0)
        \\fill(%i: isize):
        \\    %fc = icmp.slt %i, 64
        \\    branch %fc, fb, lk(0, 0)
        \\fb:
        \\    %fp = ptrindex.isize %buf, %i
        \\    store %fp, %i [align(8)]
        \\    %i1 = add %i, 1
        \\    jump fill(%i1)
        \\lk(%k: isize, %a: isize):
        \\    %kc = icmp.slt %k, %n
        \\    branch %kc, kb, done
        \\kb:
        \\    %t = mul %k, 4
        \\    %x = add %t, 2
        \\    %p = ptrindex.isize %buf, %x
        \\    %bit = and %k, 1
        \\    %even = icmp.eq %bit, 0
        \\    branch %even, ld, join(%a)
        \\ld:
        \\    %v = load.isize %p [align(8)]
        \\    %a2 = add %a, %v
        \\    jump join(%a2)
        \\join(%a3: isize):
        \\    %k1 = add %k, 1
        \\    jump lk(%k1, %a3)
        \\done:
        \\    ret %a
        \\}
        \\func @simple(%n: isize) -> isize {
        \\entry:
        \\    %buf = stackalloc.isize 64 [align(8)]
        \\    jump fill(0)
        \\fill(%i: isize):
        \\    %fc = icmp.slt %i, 64
        \\    branch %fc, fb, lk(0, 0)
        \\fb:
        \\    %fp = ptrindex.isize %buf, %i
        \\    store %fp, %i [align(8)]
        \\    %i1 = add %i, 1
        \\    jump fill(%i1)
        \\lk(%k: isize, %a: isize):
        \\    %kc = icmp.slt %k, %n
        \\    branch %kc, kb, done
        \\kb:
        \\    %p = ptrindex.isize %buf, %k
        \\    %v = load.isize %p [align(8)]
        \\    %a2 = add %a, %v
        \\    %k1 = add %k, 1
        \\    jump lk(%k1, %a2)
        \\done:
        \\    ret %a
        \\}
        \\func @structs(%n: isize) -> isize {
        \\entry:
        \\    %buf = stackalloc.@T 32 [align(8)]
        \\    jump fill(0)
        \\fill(%i: isize):
        \\    %fc = icmp.slt %i, 96
        \\    branch %fc, fb, lk(0, 0)
        \\fb:
        \\    %fp = ptrindex.isize %buf, %i
        \\    store %fp, %i [align(8)]
        \\    %i1 = add %i, 1
        \\    jump fill(%i1)
        \\lk(%k: isize, %a: isize):
        \\    %kc = icmp.slt %k, %n
        \\    branch %kc, kb, done
        \\kb:
        \\    %p = ptrindex.@T %buf, %k
        \\    %f0 = fieldaddr.@T %p, 0
        \\    %f2 = fieldaddr.@T %p, 2
        \\    %v0 = load.isize %f0 [align(8)]
        \\    %v2 = load.isize %f2 [align(8)]
        \\    %t = mul %v0, %v2
        \\    %a2 = add %a, %t
        \\    %k1 = add %k, 1
        \\    jump lk(%k1, %a2)
        \\done:
        \\    ret %a
        \\}
        \\func @condfield(%n: isize) -> isize {
        \\entry:
        \\    %buf = stackalloc.@T 32 [align(8)]
        \\    jump fill(0)
        \\fill(%i: isize):
        \\    %fc = icmp.slt %i, 96
        \\    branch %fc, fb, lk(0, 0)
        \\fb:
        \\    %fp = ptrindex.isize %buf, %i
        \\    store %fp, %i [align(8)]
        \\    %i1 = add %i, 1
        \\    jump fill(%i1)
        \\lk(%k: isize, %a: isize):
        \\    %kc = icmp.slt %k, %n
        \\    branch %kc, kb, done
        \\kb:
        \\    %p = ptrindex.@T %buf, %k
        \\    %f0 = fieldaddr.@T %p, 0
        \\    %bit = and %k, 1
        \\    %even = icmp.eq %bit, 0
        \\    branch %even, ld, join(%a)
        \\ld:
        \\    %v = load.isize %f0 [align(8)]
        \\    %a2 = add %a, %v
        \\    jump join(%a2)
        \\join(%a3: isize):
        \\    %k1 = add %k, 1
        \\    jump lk(%k1, %a3)
        \\done:
        \\    ret %a
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    const tgt = target_mod.Target.aarch64_macos;

    var base = try parser.parse(&ctx, src, &diags);
    defer base.deinit();
    try verifier.verify(&base, &diags, .{});
    var opt = try parser.parse(&ctx, src, &diags);
    defer opt.deinit();
    try verifier.verify(&opt, &diags, .{});

    _ = try o1.runO1(alloc, &opt, tgt, .{ .enable_inline = false }, null);
    var am = analysis_mod.AnalysisManager.init(alloc);
    defer am.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(2);
    var rl = budget_mod.RemarkLog.init(alloc, 64);
    defer rl.deinit();
    const dce = @import("dce.zig");
    const names = [_][]const u8{ "strided", "down", "cond", "varstep", "condload", "simple", "structs", "condfield" };
    const want_ptradd = [_]u32{ 2, 1, 0, 0, 0, 0, 1, 0 };
    for (opt.functions.items, 0..) |_, fi| {
        const fid: ids.FuncId = @fromBackingInt(@intCast(fi));
        const changed = try run(alloc, &am, &opt, fid, tgt, &budget, &rl);
        if (changed) _ = try dce.run(alloc, &am, &opt, fid, &budget, null);
        try testing.expectEqual(want_ptradd[fi] != 0, changed);
        try testing.expectEqual(want_ptradd[fi], countOps(&opt.functions.items[fi], .ptradd));
    }
    // The strided column walk has no index multiply left; the downward walk no shift.
    try testing.expectEqual(@as(u32, 0), countOps(&opt.functions.items[0], .mul) -| 1); // fill loop keeps `i*7`
    try testing.expectEqual(@as(u32, 0), countOps(&opt.functions.items[1], .shl));
    try verifier.verify(&opt, &diags, .{});

    const Case = struct { f: usize, args: []const value_mod.RuntimeValue };
    const iz = struct {
        fn v(x: i64) value_mod.RuntimeValue {
            return .{ .isize_val = @bitCast(x) };
        }
    }.v;
    const cases = [_]Case{
        .{ .f = 0, .args = &.{iz(0)} },           .{ .f = 0, .args = &.{iz(1)} },           .{ .f = 0, .args = &.{iz(16)} },
        .{ .f = 1, .args = &.{iz(-1)} },          .{ .f = 1, .args = &.{iz(0)} },           .{ .f = 1, .args = &.{iz(7)} },
        .{ .f = 1, .args = &.{iz(15)} },          .{ .f = 2, .args = &.{iz(0)} },           .{ .f = 2, .args = &.{iz(15)} },
        .{ .f = 3, .args = &.{ iz(16), iz(1) } }, .{ .f = 3, .args = &.{ iz(16), iz(5) } }, .{ .f = 4, .args = &.{iz(15)} },
        .{ .f = 5, .args = &.{iz(64)} },          .{ .f = 6, .args = &.{iz(0)} },           .{ .f = 6, .args = &.{iz(32)} },
        .{ .f = 7, .args = &.{iz(32)} },
    };
    for (cases) |c| {
        var r0 = try interp.runFunction(alloc, &base, names[c.f], c.args, .{ .target = tgt });
        defer r0.deinit();
        var r1 = try interp.runFunction(alloc, &opt, names[c.f], c.args, .{ .target = tgt });
        defer r1.deinit();
        try testing.expect(r0.status == .returned);
        try testing.expect(r1.status == .returned);
        try testing.expectEqual(r0.status.returned[0].isize_val, r1.status.returned[0].isize_val);
    }
}

test "P6.R11 LSR: vector accesses through element pointers share one pointer on AArch64, where they need an addition each" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    // The index `%i + 4` has uses in two groups, so neither group ends it. `scalar`: the same with
    // accesses that scale the index themselves.
    const text =
        \\hir 0.1
        \\module @m
        \\func @f(%a: ptr, %b: ptr, %n: isize) -> void {{
        \\entry:
        \\    jump lp(0)
        \\lp(%i: isize):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %p0 = ptrindex.f32 %a, %i
        \\    %x0 = load.{0s} %p0 [align(4)]
        \\    %q0 = ptrindex.f32 %b, %i
        \\    store %q0, %x0 [align(4)]
        \\    %i4 = add %i, 4
        \\    %p1 = ptrindex.f32 %a, %i4
        \\    %x1 = load.{0s} %p1 [align(4)]
        \\    %q1 = ptrindex.f32 %b, %i4
        \\    store %q1, %x1 [align(4)]
        \\    %i8 = add %i, 8
        \\    jump lp(%i8)
        \\done:
        \\    ret
        \\}}
    ;
    const alloc = std.testing.allocator;
    for ([_]struct { target: target_mod.Target, vector: bool, reduced: bool }{
        .{ .target = target_mod.Target.aarch64_macos, .vector = true, .reduced = true },
        .{ .target = target_mod.Target.aarch64_macos, .vector = false, .reduced = false },
        .{ .target = target_mod.Target.x86_64_linux, .vector = true, .reduced = false },
    }) |c| {
        const src = if (c.vector) std.fmt.comptimePrint(text, .{"vec<4, f32>"}) else std.fmt.comptimePrint(text, .{"f32"});
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var am = analysis_mod.AnalysisManager.init(alloc);
        defer am.deinit();
        var budget = budget_mod.WorkBudget.forOptLevel(2);
        try std.testing.expectEqual(c.reduced, try run(alloc, &am, &mod, @fromBackingInt(0), c.target, &budget, null));
        try verifier.verify(&mod, &diags, .{});
    }
}
