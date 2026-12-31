//! Superword-level parallelism (SLP) vectorizer (M05/V05, ARCHITECTURE §6 "Vectorization").
//!
//! Bottom-up grouping inside one basic block: seeds are groups of `VF` non-volatile scalar stores
//! to consecutive addresses (`root + off + k*size`, exact constant-offset decomposition). From the
//! stored values a tree of isomorphic lane-wise operations is grown whose leaves are consecutive
//! non-volatile loads or a broadcast (identical value/literal in every lane).
//!
//! The vector code is placed at the position of the last group store. This moves leaf loads later
//! and group stores later, which is legal only if:
//! - no group store that precedes a leaf load overlaps it (the scalar load would observe it);
//! - no other memory writer between a leaf load and the insertion point may overlap it;
//! - between a delayed group store and the insertion point there is no instruction that may
//!   observe/overwrite its bytes and no trapping, effectful, atomic, volatile or call instruction
//!   (HIR §7.1 trap ordering: effects before a trap must stay before it).
//! Overlap is exact on a shared SSA root and otherwise uses provenance alias analysis; `may_alias`
//! is treated as overlap. Lane-wise ops are non-trapping §8 liftings of §5 ops, so FP results are
//! bit-identical to the scalar code (no reassociation, contraction or reduction is introduced).
const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const cost_mod = @import("../target/cost.zig");
const use_def_mod = @import("use_def.zig");
const alias_mod = @import("alias.zig");
const effects_mod = @import("effects.zig");
const budget_mod = @import("budget.zig");
const va = @import("vec_analysis.zig");

const Operand = module_mod.Operand;
pub const pass_id = "O2-SLP";
const max_lanes = 32;

pub const Options = struct {
    max_tree_depth: u32 = 8,
    max_nodes: u32 = 64,
};

pub const Error = module_mod.ModuleError || error{OutOfMemory};

const NodeKind = enum { op, load, splat };

const Node = struct {
    kind: NodeKind,
    lane_op: va.LaneOp = .add,
    insts: [max_lanes]ids.InstId = undefined,
    splat_src: Operand = .{ .literal = .{ .int = 0 } },
    children: [2]u32 = .{ 0, 0 },
};

const Candidate = struct {
    inst: ids.InstId,
    pos: u32,
    ptr: ids.ValueId,
    value: ids.ValueId,
    root: ids.ValueId,
    offset: i64,
    elem: va.ElemInfo,
    size: u64,
};

const Builder = struct {
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func: *module_mod.Function,
    target: target_mod.Target,
    ud: *const use_def_mod.UseDefAnalysis,
    block: ids.BlockId,
    elem: va.ElemInfo,
    vf: u32,
    opts: Options,
    nodes: std.ArrayList(Node) = .empty,

    fn deinit(self: *Builder) void {
        self.nodes.deinit(self.allocator);
    }

    fn inThisBlock(self: *const Builder, iid: ids.InstId) bool {
        return ids.BlockId.eql(self.func.insts.items[iid.toIndex().?].block, self.block);
    }

    fn build(self: *Builder, lanes: []const Operand, depth: u32) error{OutOfMemory}!?u32 {
        if (depth > self.opts.max_tree_depth or self.nodes.items.len >= self.opts.max_nodes) return null;
        const func = self.func;

        var all_same = true;
        for (lanes[1..]) |o| {
            if (!va.operandsIdentical(lanes[0], o)) all_same = false;
        }
        if (all_same) {
            if (lanes[0] == .value and !ids.TypeId.eql(va.valueType(func, lanes[0].value), self.elem.ty)) return null;
            if (lanes[0] == .literal and lanes[0].literal != .int and lanes[0].literal != .float_f64 and lanes[0].literal != .float_bits) return null;
            try self.nodes.append(self.allocator, .{ .kind = .splat, .splat_src = lanes[0] });
            return @intCast(self.nodes.items.len - 1);
        }

        var insts: [max_lanes]ids.InstId = undefined;
        for (lanes, 0..) |o, k| {
            if (o != .value) return null;
            if (!ids.TypeId.eql(va.valueType(func, o.value), self.elem.ty)) return null;
            const d = va.defInst(func, o.value) orelse return null;
            if (!self.inThisBlock(d)) return null;
            insts[k] = d;
        }
        const op0 = va.opcodeOf(func, insts[0]) orelse return null;
        for (insts[1..lanes.len]) |iid| {
            if (va.opcodeOf(func, iid) != op0) return null;
        }

        if (op0 == .load) {
            var base_ptr: ?va.PtrDecomp = null;
            for (insts[0..lanes.len], 0..) |iid, k| {
                if (va.memAlign(func, iid).is_volatile) return null;
                var os: [4]Operand = undefined;
                const ops = va.instOps(func, iid, &os) orelse return null;
                if (ops[0] != .value) return null;
                const d = va.decomposePtr(self.mod, func, self.target, ops[0].value);
                if (base_ptr) |bp| {
                    if (!ids.ValueId.eql(bp.root, d.root)) return null;
                    const want = std.math.add(i64, bp.offset, @as(i64, @intCast(k)) * @as(i64, self.elem.bits / 8)) catch return null;
                    if (d.offset != want) return null;
                } else base_ptr = d;
            }
            var n: Node = .{ .kind = .load };
            @memcpy(n.insts[0..lanes.len], insts[0..lanes.len]);
            try self.nodes.append(self.allocator, n);
            return @intCast(self.nodes.items.len - 1);
        }

        const lane_op = va.LaneOp.fromOpcode(op0) orelse return null;
        if (lane_op.isShift()) return null; // per-lane amounts have no immediate vector form
        if (lane_op.isFloat() != self.elem.is_float) return null;
        var left: [max_lanes]Operand = undefined;
        var right: [max_lanes]Operand = undefined;
        for (insts[0..lanes.len], 0..) |iid, k| {
            for (insts[0..k]) |prev| {
                if (ids.InstId.eql(prev, iid)) return null;
            }
            const res = func.instResults(iid).?[0];
            if (self.ud.useCount(res) != 1) return null;
            var os: [4]Operand = undefined;
            const ops = va.instOps(func, iid, &os) orelse return null;
            if (ops.len != 2) return null;
            left[k] = ops[0];
            right[k] = ops[1];
        }
        const l = (try self.build(left[0..lanes.len], depth + 1)) orelse return null;
        const r = (try self.build(right[0..lanes.len], depth + 1)) orelse return null;
        var n: Node = .{ .kind = .op, .lane_op = lane_op, .children = .{ l, r } };
        @memcpy(n.insts[0..lanes.len], insts[0..lanes.len]);
        try self.nodes.append(self.allocator, n);
        return @intCast(self.nodes.items.len - 1);
    }
};

fn instPos(func: *const module_mod.Function, block: ids.BlockId, iid: ids.InstId) u32 {
    for (func.blocks.items[block.toIndex().?].insts.items, 0..) |cur, k| {
        if (ids.InstId.eql(cur, iid)) return @intCast(k);
    }
    unreachable;
}

const PlainAccess = struct { ptr: ids.ValueId, size: u64, is_store: bool };

fn plainAccess(mod: *const module_mod.Module, func: *const module_mod.Function, target: target_mod.Target, iid: ids.InstId) ?PlainAccess {
    const op = va.opcodeOf(func, iid) orelse return null;
    if (op != .load and op != .store) return null;
    if (va.memAlign(func, iid).is_volatile) return null;
    var os: [4]Operand = undefined;
    const ops = va.instOps(func, iid, &os) orelse return null;
    if (ops[0] != .value) return null;
    const ty = if (op == .load) func.insts.items[iid.toIndex().?].ty else blk: {
        break :blk switch (ops[1]) {
            .value => |v| va.valueType(func, v),
            .literal => return null,
        };
    };
    const sz = va.elemSize(mod, target, ty) orelse return null;
    return .{ .ptr = ops[0].value, .size = sz, .is_store = op == .store };
}

const Reject = enum {
    tree,
    load_after_group_store,
    clobbered_load,
    store_reordered,
    no_native,
    unprofitable,

    fn text(self: Reject) []const u8 {
        return switch (self) {
            .tree => "missed: store group operands are not isomorphic",
            .load_after_group_store => "missed: leaf load reads a preceding group store",
            .clobbered_load => "missed: leaf load may be clobbered before insertion point",
            .store_reordered => "missed: delayed store crosses aliasing/trapping/effectful instruction",
            .no_native => "missed: operation has no native vector lowering",
            .unprofitable => "missed: vector cost not below scalar cost",
        };
    }
};

fn checkLegal(
    b: *const Builder,
    aa: *const alias_mod.AliasAnalysis,
    group: []const Candidate,
    insert_pos: u32,
) ?Reject {
    const func = b.func;
    const mod = b.mod;
    const blk_insts = func.blocks.items[b.block.toIndex().?].insts.items;
    const isGroup = struct {
        fn f(g: []const Candidate, iid: ids.InstId) bool {
            for (g) |c| if (ids.InstId.eql(c.inst, iid)) return true;
            return false;
        }
    }.f;

    for (b.nodes.items) |n| {
        if (n.kind != .load) continue;
        for (n.insts[0..b.vf]) |l| {
            const la = plainAccess(mod, func, b.target, l).?;
            const pl = instPos(func, b.block, l);
            for (group) |g| {
                if (g.pos < pl and va.accessOverlap(mod, func, b.target, aa, g.ptr, g.size, la.ptr, la.size) != .disjoint) return .load_after_group_store;
            }
            var p = pl + 1;
            while (p < insert_pos) : (p += 1) {
                const x = blk_insts[p];
                if (isGroup(group, x)) continue;
                if (plainAccess(mod, func, b.target, x)) |xa| {
                    if (xa.is_store and va.accessOverlap(mod, func, b.target, aa, xa.ptr, xa.size, la.ptr, la.size) != .disjoint) return .clobbered_load;
                    continue;
                }
                const eff = effects_mod.classifyInst(func, x);
                if (eff.writes_memory or eff.is_atomic or eff.is_volatile) return .clobbered_load;
            }
        }
    }
    for (group) |g| {
        var p = g.pos + 1;
        while (p < insert_pos) : (p += 1) {
            const x = blk_insts[p];
            if (isGroup(group, x)) continue;
            if (plainAccess(mod, func, b.target, x)) |xa| {
                if (va.accessOverlap(mod, func, b.target, aa, xa.ptr, xa.size, g.ptr, g.size) != .disjoint) return .store_reordered;
                continue;
            }
            const eff = effects_mod.classifyInst(func, x);
            if (!eff.isPure()) return .store_reordered;
        }
    }
    return null;
}

fn costCheck(b: *const Builder, cm: cost_mod.VectorCostModel) ?Reject {
    const bits = b.elem.bits;
    const fl = b.elem.is_float;
    var scalar: u64 = @as(u64, b.vf) * cm.scalarCost(.store);
    var vector: u64 = cm.vectorCost(.store, bits, fl, b.vf) orelse return .no_native;
    for (b.nodes.items) |n| switch (n.kind) {
        .splat => vector += cm.vectorCost(.splat, bits, fl, b.vf) orelse return .no_native,
        .load => {
            scalar += @as(u64, b.vf) * cm.scalarCost(.load);
            vector += cm.vectorCost(.load, bits, fl, b.vf) orelse return .no_native;
        },
        .op => {
            scalar += @as(u64, b.vf) * cm.scalarCost(n.lane_op.costClass());
            vector += cm.vectorCost(n.lane_op.costClass(), bits, fl, b.vf) orelse return .no_native;
        },
    };
    if (vector >= scalar) return .unprofitable;
    return null;
}

fn emitTree(
    b: *Builder,
    ib: *va.Builder,
    vec_ty: ids.TypeId,
    node_idx: u32,
    out: []ids.ValueId,
) Error!ids.ValueId {
    const n = b.nodes.items[node_idx];
    const v: ids.ValueId = switch (n.kind) {
        .splat => switch (n.splat_src) {
            .value => |sv| try ib.splat(vec_ty, sv),
            .literal => |l| try ib.splat(vec_ty, try ib.constant(b.elem.ty, l)),
        },
        .load => blk: {
            var os: [4]Operand = undefined;
            const ptr = va.instOps(b.func, n.insts[0], &os).?[0];
            var ma = va.memAlign(b.func, n.insts[0]);
            ma.is_volatile = false;
            ib.span.loc = commonLoc(b.func, n.insts[0], n.insts[0..b.vf]);
            break :blk try ib.value(.load, vec_ty, &.{ptr}, vec_ty, .{ .mem_attrs = ma });
        },
        .op => blk: {
            const l = try emitTree(b, ib, vec_ty, n.children[0], out);
            const r = try emitTree(b, ib, vec_ty, n.children[1], out);
            ib.span.loc = commonLoc(b.func, n.insts[0], n.insts[0..b.vf]);
            break :blk try ib.binop(n.lane_op.opcode(), .{ .value = l }, .{ .value = r }, vec_ty);
        },
    };
    out[node_idx] = v;
    return v;
}

/// The location of the lanes, 0 when they are from several places.
fn commonLoc(func: *const module_mod.Function, first: ids.InstId, more: anytype) u32 {
    const loc = func.spanOf(first).loc;
    for (more) |m| {
        const iid = if (@TypeOf(m) == ids.InstId) m else m.inst;
        if (func.spanOf(iid).loc != loc) return 0;
    }
    return loc;
}

fn lessCandidate(_: void, a: Candidate, b: Candidate) bool {
    const ra = a.root.toIndex().?;
    const rb = b.root.toIndex().?;
    if (ra != rb) return ra < rb;
    const ta = a.elem.ty.toIndex().?;
    const tb = b.elem.ty.toIndex().?;
    if (ta != tb) return ta < tb;
    if (a.offset != b.offset) return a.offset < b.offset;
    return a.pos < b.pos;
}

/// Runs SLP vectorization over every block of `func_id`. Returns the number of store groups
/// vectorized. Rejected groups leave the IR untouched.
pub fn run(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func_id: ids.FuncId,
    target: target_mod.Target,
    cm: cost_mod.VectorCostModel,
    opts: Options,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) Error!u32 {
    const f_idx = func_id.toIndex() orelse return error.InvalidFunction;
    const func = &mod.functions.items[f_idx];
    if (func.is_declaration or cm.max_vector_bits == 0) return 0;
    var vectorized: u32 = 0;
    // Computed for the first group of stores and kept until a rewrite.
    var ud_now: ?use_def_mod.UseDefAnalysis = null;
    defer if (ud_now) |*u| u.deinit(allocator);
    var aa_now: ?alias_mod.AliasAnalysis = null;
    defer if (aa_now) |*a| a.deinit(allocator);

    var blk_i: usize = 0;
    while (blk_i < func.blocks.items.len) : (blk_i += 1) {
        const bid: ids.BlockId = @fromBackingInt(@intCast(blk_i));
        // Restart the block scan after every successful rewrite (positions/uses change).
        var rejected: std.AutoHashMapUnmanaged(u32, void) = .empty;
        defer rejected.deinit(allocator);
        block_loop: while (!budget.exhausted) {
            if (!func.blocks.items[blk_i].alive) break;
            var cands: std.ArrayList(Candidate) = .empty;
            defer cands.deinit(allocator);
            for (func.blocks.items[blk_i].insts.items, 0..) |iid, pos| {
                if (va.opcodeOf(func, iid) != .store) continue;
                if (rejected.contains(@intCast(iid.toIndex().?))) continue;
                if (va.memAlign(func, iid).is_volatile) continue;
                var os: [4]Operand = undefined;
                const ops = va.instOps(func, iid, &os) orelse continue;
                if (ops[0] != .value or ops[1] != .value) continue;
                const ty = va.valueType(func, ops[1].value);
                const ei = va.elemInfo(&mod.types, target, ty) orelse continue;
                const sz = va.elemSize(mod, target, ty) orelse continue;
                if (sz * 8 != ei.bits) continue;
                const d = va.decomposePtr(mod, func, target, ops[0].value);
                try cands.append(allocator, .{
                    .inst = iid,
                    .pos = @intCast(pos),
                    .ptr = ops[0].value,
                    .value = ops[1].value,
                    .root = d.root,
                    .offset = d.offset,
                    .elem = ei,
                    .size = sz,
                });
            }
            if (cands.items.len < 2) break;
            std.mem.sort(Candidate, cands.items, {}, lessCandidate);

            var ci: usize = 0;
            cand_loop: while (ci < cands.items.len) : (ci += 1) {
                if (!budget.consumeVisit(1)) break :block_loop;
                const c0 = cands.items[ci];
                const widths = cm.widths();
                width_loop: for (widths, 0..) |w, wi| {
                    const vf: u32 = w / c0.elem.bits;
                    if (vf < 2 or vf > max_lanes or ci + vf > cands.items.len) continue;
                    var group: [max_lanes]Candidate = undefined;
                    group[0] = c0;
                    var ok = true;
                    var k: u32 = 1;
                    while (k < vf) : (k += 1) {
                        const ck = cands.items[ci + k];
                        if (!ids.ValueId.eql(ck.root, c0.root) or !ids.TypeId.eql(ck.elem.ty, c0.elem.ty) or
                            ck.offset != c0.offset + @as(i64, @intCast(k)) * @as(i64, @intCast(c0.size)))
                        {
                            ok = false;
                            break;
                        }
                        group[k] = ck;
                    }
                    if (!ok) continue;
                    const g = group[0..vf];
                    if (ud_now == null) ud_now = try .compute(allocator, func);
                    if (aa_now == null) aa_now = try .compute(allocator, mod, func_id, &ud_now.?, target);
                    const ud = &ud_now.?;
                    const aa = &aa_now.?;

                    var tb: Builder = .{
                        .allocator = allocator,
                        .mod = mod,
                        .func = func,
                        .target = target,
                        .ud = ud,
                        .block = bid,
                        .elem = c0.elem,
                        .vf = vf,
                        .opts = opts,
                    };
                    defer tb.deinit();
                    var lanes: [max_lanes]Operand = undefined;
                    for (g, 0..) |c, li| lanes[li] = .{ .value = c.value };
                    const root_node = try tb.build(lanes[0..vf], 0);
                    var insert_pos: u32 = 0;
                    for (g) |c| insert_pos = @max(insert_pos, c.pos);
                    const why: ?Reject = if (root_node == null) .tree else checkLegal(&tb, aa, g, insert_pos) orelse costCheck(&tb, cm);
                    if (why) |r| {
                        // A narrower width may still be legal and profitable (AVX2: 256, then 128 bits).
                        if (wi + 1 < widths.len) continue :width_loop;
                        if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = func_id, .kind = .missed, .reason = r.text() });
                        for (g) |c| try rejected.put(allocator, @intCast(c.inst.toIndex().?), {});
                        ci += vf - 1;
                        continue :cand_loop;
                    }
                    if (!budget.consumeRewrite(1) or !budget.consumeGrowth(tb.nodes.items.len + 1)) {
                        if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = func_id, .kind = .budget_exhausted, .reason = "budget exhausted before SLP rewrite" });
                        break :block_loop;
                    }

                    // Rewrite: vector tree + one vector store before the last group store.
                    defer {
                        aa_now.?.deinit(allocator);
                        aa_now = null;
                        ud_now.?.deinit(allocator);
                        ud_now = null;
                    }
                    const vec_ty = try mod.types.internVec(vf, c0.elem.ty);
                    var ib: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = bid, .cursor = insert_pos, .at_cursor = false };
                    const vals = try allocator.alloc(ids.ValueId, tb.nodes.items.len);
                    defer allocator.free(vals);
                    const vroot = try emitTree(&tb, &ib, vec_ty, root_node.?, vals);
                    var lowest = g[0];
                    for (g) |c| {
                        if (c.offset < lowest.offset) lowest = c;
                    }
                    var ma = va.memAlign(func, lowest.inst);
                    ma.is_volatile = false;
                    ib.span.loc = commonLoc(func, g[0].inst, g);
                    _ = try ib.emit(.store, types.TypePool.void_id, &.{ .{ .value = lowest.ptr }, .{ .value = vroot } }, null, .{ .mem_attrs = ma });
                    for (g) |c| va.eraseInst(func, c.inst);

                    // Delete scalar tree instructions that became dead (leaf loads may stay live).
                    var changed = true;
                    while (changed) {
                        changed = false;
                        var ud2 = try use_def_mod.UseDefAnalysis.compute(allocator, func);
                        defer ud2.deinit(allocator);
                        for (tb.nodes.items) |n| {
                            if (n.kind == .splat) continue;
                            for (n.insts[0..vf]) |iid| {
                                if (!func.insts.items[iid.toIndex().?].alive) continue;
                                const res = func.instResults(iid).?[0];
                                if (ud2.hasUses(res)) continue;
                                va.eraseInst(func, iid);
                                changed = true;
                            }
                        }
                    }
                    mod.requires_simd = true;
                    _ = mod.bumpRevision();
                    vectorized += 1;
                    if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = func_id, .kind = .applied, .reason = "vectorized consecutive store group" });
                    continue :block_loop;
                }
            }
            break;
        }
    }
    return vectorized;
}
