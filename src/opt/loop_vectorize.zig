//! Loop vectorizer (M05/V05).
//!
//! Scope (ARCHITECTURE §6 "Vectorization", HIR §§5.2, 6, 8): simple counted, reducible innermost
//! loops of the canonical shape produced by frontends and by the O1 pipeline:
//!
//! ```
//! P:       ...                         jump H(init_iv, init_acc...)
//! H(%i, %acc...):  %c = icmp.ult|slt %i, %n    branch %c, B, X(...)
//! B:       <affine loads/stores, lane-wise ops, reductions>   %i1 = add %i, 1   jump H(%i1, %acc1...)
//! ```
//!
//! The scalar loop is kept unchanged as the epilogue (tail) and as the fallback path of runtime
//! alias guards. The vector loop `vh/vb` only executes iterations `i` with `i < n` and
//! `n - i >= VF`, so it never touches memory the scalar loop would not touch (no overread).
//!
//! Legality is decided before any mutation:
//! - every body instruction must be a non-volatile affine (`ptrindex.T base, i + c`) load/store,
//!   a non-trapping lane-wise op (§8 lifts §5 exactly) or an integer reduction;
//! - loop-carried memory dependences are checked exactly on a shared base (distance test against
//!   the vector factor) or proven absent by provenance alias analysis; otherwise a runtime range
//!   guard (defined integer arithmetic on `ptrtoint` addresses) selects the scalar loop;
//! - floating-point reductions are never reassociated (HIR §8 strict left fold) and are rejected;
//! - trapping operations, calls, atomics, volatile accesses and IV-as-data uses are rejected.
const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const cost_mod = @import("../target/cost.zig");
const cfg_mod = @import("cfg.zig");
const use_def_mod = @import("use_def.zig");
const alias_mod = @import("alias.zig");
const loops_mod = @import("loops.zig");
const budget_mod = @import("budget.zig");
const va = @import("vec_analysis.zig");
const effects_mod = @import("effects.zig");

const Operand = module_mod.Operand;
pub const pass_id = "O2-LOOPVEC";
const unroll_mod = @import("loop_unroll.zig");

pub const Options = struct {
    allow_runtime_alias_guards: bool = true,
    max_guard_pairs: u32 = 8,
    max_body_insts: u32 = 256,
    /// Vector iterations per vector-loop trip (O3: 2). Each interleaved copy keeps its own
    /// reduction accumulators, combined lane-wise at loop exit; only exact wrapping integer
    /// reductions are vectorized, so the regrouping cannot change any result.
    interleave: u32 = 1,
    /// When set, receives the header of every vectorized loop (now its scalar epilogue), keyed by
    /// `loop_unroll.skipKey`, so later loop passes leave those short loops alone.
    vectorized_headers: ?*unroll_mod.SkipSet = null,
};

pub const Error = module_mod.ModuleError || error{OutOfMemory};

/// Reasons are stable remark strings (optimizer `explain` codes).
pub const Reject = enum {
    no_simd,
    shape,
    no_preheader,
    multi_block_body,
    header_not_simple,
    unsupported_compare,
    bound_not_invariant,
    no_induction,
    unsupported_carried_value,
    strict_fp_reduction,
    iv_used_as_data,
    unsupported_inst,
    trapping_or_effectful_inst,
    volatile_access,
    non_affine_address,
    mixed_element_width,
    no_native_vector_op,
    trip_count_too_small,
    dependence_distance,
    mixed_size_same_base,
    alias_unproven,
    too_many_guards,
    unprofitable,
    too_large,

    pub fn text(self: Reject) []const u8 {
        return switch (self) {
            .no_simd => "missed: target has no native SIMD lowering",
            .shape => "missed: loop is not a canonical counted single-latch loop",
            .no_preheader => "missed: loop has no dedicated preheader",
            .multi_block_body => "missed: loop body has more than one block",
            .header_not_simple => "missed: loop header has extra instructions",
            .unsupported_compare => "missed: exit compare is not icmp.ult/slt on the induction variable",
            .bound_not_invariant => "missed: trip bound is not loop invariant",
            .no_induction => "missed: no unit-stride induction variable",
            .unsupported_carried_value => "missed: unsupported loop-carried value",
            .strict_fp_reduction => "missed: strict FP reduction cannot be reassociated without HIR permission",
            .iv_used_as_data => "missed: induction variable used as data",
            .unsupported_inst => "missed: unsupported instruction in loop body",
            .trapping_or_effectful_inst => "missed: trapping/effectful instruction order cannot be preserved",
            .volatile_access => "missed: volatile access",
            .non_affine_address => "missed: non-affine or non-contiguous address",
            .mixed_element_width => "missed: mixed element widths",
            .no_native_vector_op => "missed: operation has no native vector lowering",
            .trip_count_too_small => "missed: constant trip count below vector factor",
            .dependence_distance => "missed: loop-carried dependence distance below vector factor",
            .mixed_size_same_base => "missed: mixed access sizes on one base",
            .alias_unproven => "missed: alias unproven and runtime guards disabled",
            .too_many_guards => "missed: too many runtime alias guards",
            .unprofitable => "missed: vector cost not below scalar cost",
            .too_large => "missed: loop body exceeds size budget",
        };
    }
};

const Induction = struct {
    param_idx: usize,
    param: ids.ValueId,
    ty: ids.TypeId,
    inc_inst: ids.InstId,
    cmp_inst: ids.InstId,
    signed: bool,
    bound: Operand,
};

const Reduction = struct {
    param_idx: usize,
    param: ids.ValueId,
    op: va.LaneOp,
    inst: ids.InstId,
    elem: va.ElemInfo,
};

const Access = struct {
    inst: ids.InstId,
    is_store: bool,
    base: ids.ValueId,
    offset: i64,
    elem_ty: ids.TypeId,
    size: u64,
    pos: u32,
    mem: module_mod.MemAttrs,
    addr_res_ty: ids.TypeId,
};

const GuardPair = struct { a: u32, b: u32 };

const Plan = struct {
    header: ids.BlockId,
    body: ids.BlockId,
    pre: ids.BlockId,
    pre_term: ids.InstId,
    iv: Induction,
    reductions: std.ArrayList(Reduction) = .empty,
    accesses: std.ArrayList(Access) = .empty,
    guards: std.ArrayList(GuardPair) = .empty,
    /// Index offsets of `add/sub %iv, C` index instructions (inst index -> offset).
    index_off: std.AutoHashMapUnmanaged(u32, i64) = .empty,
    /// `ptrindex` address instructions -> access address info.
    addr_info: std.AutoHashMapUnmanaged(u32, struct { base: ids.ValueId, offset: i64, elem_ty: ids.TypeId }) = .empty,
    pre_args: []const Operand,
    elem_bits: u16 = 0,
    vf: u32 = 0,
    /// Interleave count chosen for this loop (1 = no interleaving).
    ic: u32 = 1,

    fn deinit(self: *Plan, allocator: std.mem.Allocator) void {
        self.reductions.deinit(allocator);
        self.accesses.deinit(allocator);
        self.guards.deinit(allocator);
        self.index_off.deinit(allocator);
        self.addr_info.deinit(allocator);
    }
};

fn edgeArgsTo(func: *const module_mod.Function, term: ids.InstId, target: ids.BlockId) ?[]const Operand {
    const extra = func.instExtra(term) orelse return null;
    switch (extra) {
        .jump => |e| if (ids.BlockId.eql(e.target, target)) return e.args.slice(Operand, func.edge_arg_pool.items),
        else => {},
    }
    return null;
}

fn terminator(func: *const module_mod.Function, bid: ids.BlockId) ?ids.InstId {
    const blk = &func.blocks.items[bid.toIndex().?];
    if (!blk.alive or blk.insts.items.len == 0) return null;
    return blk.insts.items[blk.insts.items.len - 1];
}

fn inBlock(func: *const module_mod.Function, v: ids.ValueId, bid: ids.BlockId) bool {
    const vd = func.values.items[v.toIndex().?];
    return switch (vd.def) {
        .func_param => false,
        .block_param => |bp| ids.BlockId.eql(bp.block, bid),
        .inst_result => |ir| ids.BlockId.eql(func.insts.items[ir.inst.toIndex().?].block, bid),
    };
}

fn definedInLoop(func: *const module_mod.Function, v: ids.ValueId, h: ids.BlockId, b: ids.BlockId) bool {
    return inBlock(func, v, h) or inBlock(func, v, b);
}

fn isUnitConst(func: *const module_mod.Function, op: Operand) bool {
    return (va.constIntOperand(func, op) orelse return false) == 1;
}

const Ctx = struct {
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func: *module_mod.Function,
    func_id: ids.FuncId,
    target: target_mod.Target,
    cm: cost_mod.VectorCostModel,
    /// Vector width tried by `analyze` (one of `cm.widths()`).
    vec_bits: u16 = 0,
    opts: Options,
    ud: *const use_def_mod.UseDefAnalysis,
    aa: *const alias_mod.AliasAnalysis,
};

fn analyze(ctx: *Ctx, lp: loops_mod.NaturalLoop, plan: *Plan) Error!?Reject {
    const func = ctx.func;
    const mod = ctx.mod;
    if (ctx.cm.max_vector_bits == 0 or ctx.vec_bits == 0) return .no_simd;
    const pre = lp.preheader orelse return .no_preheader;
    if (lp.latches.len != 1) return .shape;
    if (lp.body_blocks.len != 2) return .multi_block_body;
    const h = lp.header;
    const b = lp.latches[0];
    if (ids.BlockId.eql(b, h)) return .shape;

    const pre_term = terminator(func, pre) orelse return .shape;
    const pre_args = edgeArgsTo(func, pre_term, h) orelse return .shape;
    const b_term = terminator(func, b) orelse return .shape;
    const latch_args = edgeArgsTo(func, b_term, h) orelse return .shape;
    const h_blk = &func.blocks.items[h.toIndex().?];
    if (pre_args.len != h_blk.params.items.len or latch_args.len != h_blk.params.items.len) return .shape;
    if (func.blocks.items[b.toIndex().?].params.items.len != 0) return .shape;

    // Header: exactly `%c = icmp.ult|slt %iv, %n` + `branch %c, B, X(...)`.
    if (h_blk.insts.items.len != 2) return .header_not_simple;
    const cmp_iid = h_blk.insts.items[0];
    const h_term = h_blk.insts.items[1];
    const h_extra = func.instExtra(h_term) orelse return .shape;
    if (h_extra != .branch) return .shape;
    const br = h_extra.branch;
    if (!ids.BlockId.eql(br.then_edge.target, b) or br.then_edge.args.len != 0) return .shape;
    if (ids.BlockId.eql(br.else_edge.target, b) or ids.BlockId.eql(br.else_edge.target, h)) return .shape;
    var scratch: [4]Operand = undefined;
    const br_ops = va.instOps(func, h_term, &scratch) orelse return .shape;
    const cmp_res = (func.instResults(cmp_iid) orelse return .shape)[0];
    if (br_ops.len != 1 or br_ops[0] != .value or !ids.ValueId.eql(br_ops[0].value, cmp_res)) return .header_not_simple;
    if (ctx.ud.useCount(cmp_res) != 1) return .header_not_simple;
    const cmp_op = va.opcodeOf(func, cmp_iid) orelse return .unsupported_compare;
    if (cmp_op != .icmp_ult and cmp_op != .icmp_slt) return .unsupported_compare;
    var cs: [4]Operand = undefined;
    const cmp_ops = (va.instOps(func, cmp_iid, &cs) orelse return .unsupported_compare);
    if (cmp_ops.len != 2 or cmp_ops[0] != .value) return .unsupported_compare;
    const iv_param = cmp_ops[0].value;
    if (cmp_ops[1] == .value and definedInLoop(func, cmp_ops[1].value, h, b)) return .bound_not_invariant;

    // Classify header parameters.
    var iv_found = false;
    for (h_blk.params.items, 0..) |p, k| {
        const la = latch_args[k];
        if (la != .value) return .unsupported_carried_value;
        const def = va.defInst(func, la.value) orelse return .unsupported_carried_value;
        if (!inBlock(func, la.value, b)) return .unsupported_carried_value;
        const op = va.opcodeOf(func, def) orelse return .unsupported_carried_value;
        var ds: [4]Operand = undefined;
        const dops = va.instOps(func, def, &ds) orelse return .unsupported_carried_value;
        if (dops.len != 2) return .unsupported_carried_value;
        const lhs_is_p = dops[0] == .value and ids.ValueId.eql(dops[0].value, p);
        const rhs_is_p = dops[1] == .value and ids.ValueId.eql(dops[1].value, p);
        if (ids.ValueId.eql(p, iv_param)) {
            if (op != .add) return .no_induction;
            if (!((lhs_is_p and isUnitConst(func, dops[1])) or (rhs_is_p and isUnitConst(func, dops[0])))) return .no_induction;
            const iv_ty = va.valueType(func, p);
            if (!va.isIntType(&mod.types, iv_ty)) return .no_induction;
            // The increment may also serve as the `i + 1` address index (common after GVN).
            var inc_as_index = false;
            for (ctx.ud.usesOf(la.value)) |site| {
                if (ids.InstId.eql(site.inst, b_term) and site.kind == .jump_edge_arg) continue;
                if (va.opcodeOf(func, site.inst) == .ptrindex and site.slot == 1) {
                    inc_as_index = true;
                    continue;
                }
                return .iv_used_as_data;
            }
            if (inc_as_index) try plan.index_off.put(ctx.allocator, @intCast(def.toIndex().?), 1);
            plan.iv = .{
                .param_idx = k,
                .param = p,
                .ty = iv_ty,
                .inc_inst = def,
                .cmp_inst = cmp_iid,
                .signed = cmp_op == .icmp_slt,
                .bound = cmp_ops[1],
            };
            iv_found = true;
            continue;
        }
        const lane_op = va.LaneOp.fromOpcode(op) orelse return .unsupported_carried_value;
        if (!(lhs_is_p != rhs_is_p)) return .unsupported_carried_value;
        if (lane_op.isFloat()) return .strict_fp_reduction;
        if (va.reductionIdentity(lane_op) == null) return .unsupported_carried_value;
        const ei = va.elemInfo(&mod.types, ctx.target, va.valueType(func, p)) orelse return .unsupported_carried_value;
        // `p` may only feed the reduction op and exit edges; the reduction result only the latch.
        for (ctx.ud.usesOf(p)) |site| {
            if (ids.InstId.eql(site.inst, def)) continue;
            if (ids.InstId.eql(site.inst, h_term) and site.kind == .branch_else_arg) continue;
            return .unsupported_carried_value;
        }
        if (ctx.ud.useCount(la.value) != 1) return .unsupported_carried_value;
        try plan.reductions.append(ctx.allocator, .{ .param_idx = k, .param = p, .op = lane_op, .inst = def, .elem = ei });
    }
    if (!iv_found) return .no_induction;

    plan.header = h;
    plan.body = b;
    plan.pre = pre;
    plan.pre_term = pre_term;
    plan.pre_args = pre_args;

    const b_insts = func.blocks.items[b.toIndex().?].insts.items;
    if (b_insts.len > ctx.opts.max_body_insts) return .too_large;

    // IV uses: compare, increment, exit edge args, and address indices only.
    for (ctx.ud.usesOf(plan.iv.param)) |site| {
        if (ids.InstId.eql(site.inst, cmp_iid) or ids.InstId.eql(site.inst, plan.iv.inc_inst)) continue;
        if (ids.InstId.eql(site.inst, h_term) and site.kind == .branch_else_arg) continue;
        const op = va.opcodeOf(func, site.inst) orelse return .iv_used_as_data;
        if (op == .ptrindex and site.slot == 1) continue;
        if (op == .add or op == .sub) {
            var is: [4]Operand = undefined;
            const iops = va.instOps(func, site.inst, &is) orelse return .iv_used_as_data;
            const other = if (site.slot == 0) iops[1] else iops[0];
            if (op == .sub and site.slot != 0) return .iv_used_as_data;
            const c = va.constIntOperand(func, other) orelse return .iv_used_as_data;
            if (other == .value and definedInLoop(func, other.value, h, b) and va.opcodeOf(func, va.defInst(func, other.value).?) != .const_op) return .iv_used_as_data;
            const res = func.instResults(site.inst).?[0];
            for (ctx.ud.usesOf(res)) |rs| {
                if (va.opcodeOf(func, rs.inst) != .ptrindex or rs.slot != 1) return .iv_used_as_data;
            }
            const off = if (op == .add) c else std.math.negate(c) catch return .iv_used_as_data;
            try plan.index_off.put(ctx.allocator, @intCast(site.inst.toIndex().?), off);
            continue;
        }
        return .iv_used_as_data;
    }

    // Body classification.
    var varying: std.AutoHashMapUnmanaged(u32, void) = .empty;
    defer varying.deinit(ctx.allocator);
    var elem_bits: u16 = 0;
    var classes: std.ArrayList(struct { class: cost_mod.VecOpClass, is_float: bool }) = .empty;
    defer classes.deinit(ctx.allocator);
    var num_addr: u32 = 0;

    for (b_insts[0 .. b_insts.len - 1], 0..) |iid, pos| {
        const ii: u32 = @intCast(iid.toIndex().?);
        if (ids.InstId.eql(iid, plan.iv.inc_inst)) continue;
        if (plan.index_off.contains(ii)) continue;
        const op = va.opcodeOf(func, iid) orelse return .unsupported_inst;
        var os: [4]Operand = undefined;
        const ops = va.instOps(func, iid, &os) orelse return .unsupported_inst;
        const results = func.instResults(iid) orelse return .unsupported_inst;

        switch (op) {
            .const_op => continue,
            .ptrindex => {
                if (ops.len != 2 or ops[0] != .value or ops[1] != .value) return .non_affine_address;
                if (definedInLoop(func, ops[0].value, h, b)) return .non_affine_address;
                const idx = ops[1].value;
                const off: i64 = if (ids.ValueId.eql(idx, plan.iv.param))
                    0
                else blk: {
                    const di = va.defInst(func, idx) orelse return .non_affine_address;
                    break :blk plan.index_off.get(@intCast(di.toIndex().?)) orelse return .non_affine_address;
                };
                for (ctx.ud.usesOf(results[0])) |site| {
                    const uop = va.opcodeOf(func, site.inst) orelse return .non_affine_address;
                    if ((uop != .load and uop != .store) or site.slot != 0) return .non_affine_address;
                }
                try plan.addr_info.put(ctx.allocator, ii, .{ .base = ops[0].value, .offset = off, .elem_ty = func.insts.items[ii].ty });
                num_addr += 1;
            },
            .load, .store => {
                const ma = va.memAlign(func, iid);
                if (ma.is_volatile) return .volatile_access;
                if (ops[0] != .value) return .non_affine_address;
                const ai = va.defInst(func, ops[0].value) orelse return .non_affine_address;
                const info = plan.addr_info.get(@intCast(ai.toIndex().?)) orelse return .non_affine_address;
                const val_ty = if (op == .load) func.insts.items[ii].ty else blk: {
                    if (ops[1] != .value) return .unsupported_inst;
                    break :blk va.valueType(func, ops[1].value);
                };
                if (!ids.TypeId.eql(val_ty, info.elem_ty)) return .non_affine_address;
                const ei = va.elemInfo(&mod.types, ctx.target, val_ty) orelse return .unsupported_inst;
                if (elem_bits != 0 and elem_bits != ei.bits) return .mixed_element_width;
                elem_bits = ei.bits;
                const sz = va.elemSize(mod, ctx.target, val_ty) orelse return .unsupported_inst;
                try plan.accesses.append(ctx.allocator, .{
                    .inst = iid,
                    .is_store = op == .store,
                    .base = info.base,
                    .offset = info.offset,
                    .elem_ty = val_ty,
                    .size = sz,
                    .pos = @intCast(pos),
                    .mem = ma,
                    .addr_res_ty = va.valueType(func, ops[0].value),
                });
                try classes.append(ctx.allocator, .{ .class = if (op == .load) .load else .store, .is_float = ei.is_float });
                if (op == .load) try varying.put(ctx.allocator, @intCast(results[0].toIndex().?), {});
            },
            else => {
                const lane_op = va.LaneOp.fromOpcode(op) orelse {
                    const eff = effects_mod.classifyInst(func, iid);
                    if (!eff.isPure()) return .trapping_or_effectful_inst;
                    return .unsupported_inst;
                };
                if (results.len != 1 or ops.len != 2) return .unsupported_inst;
                const ei = va.elemInfo(&mod.types, ctx.target, va.valueType(func, results[0])) orelse return .unsupported_inst;
                if (elem_bits != 0 and elem_bits != ei.bits) return .mixed_element_width;
                elem_bits = ei.bits;
                var is_red = false;
                for (plan.reductions.items) |r| {
                    if (ids.InstId.eql(r.inst, iid)) is_red = true;
                }
                for (ops) |o| {
                    if (o != .value) continue;
                    if (ids.ValueId.eql(o.value, plan.iv.param)) return .iv_used_as_data;
                    if (!definedInLoop(func, o.value, h, b)) continue;
                    if (varying.contains(@intCast(o.value.toIndex().?))) continue;
                    if (is_red) {
                        var is_param = false;
                        for (plan.reductions.items) |r| {
                            if (ids.InstId.eql(r.inst, iid) and ids.ValueId.eql(r.param, o.value)) is_param = true;
                        }
                        if (is_param) continue;
                    }
                    const d = va.defInst(func, o.value) orelse return .unsupported_carried_value;
                    if (va.opcodeOf(func, d) == .const_op) continue;
                    return .unsupported_carried_value;
                }
                try classes.append(ctx.allocator, .{ .class = lane_op.costClass(), .is_float = ei.is_float });
                if (!is_red) try varying.put(ctx.allocator, @intCast(results[0].toIndex().?), {});
            },
        }
    }
    // Stores must store varying values, body-local constants or invariants.
    for (plan.reductions.items) |r| {
        if (elem_bits != 0 and elem_bits != r.elem.bits) return .mixed_element_width;
        elem_bits = r.elem.bits;
    }
    if (elem_bits == 0) return .unsupported_inst;
    if (plan.reductions.items.len == 0 and plan.accesses.items.len == 0) return .unsupported_inst;

    const vf: u32 = ctx.vec_bits / elem_bits;
    if (vf < 2) return .no_native_vector_op;
    plan.elem_bits = elem_bits;
    plan.vf = vf;

    // Target capability + cost.
    var vec_cost: u64 = 0;
    var scalar_cost: u64 = 0;
    for (classes.items) |c| {
        vec_cost += ctx.cm.vectorCost(c.class, elem_bits, c.is_float, vf) orelse return .no_native_vector_op;
        scalar_cost += ctx.cm.scalarCost(c.class);
    }
    for (plan.reductions.items) |r| {
        // Reductions run lane-wise inside the loop; the final horizontal fold is one-time.
        _ = ctx.cm.vectorCost(r.op.costClass(), elem_bits, false, vf) orelse return .no_native_vector_op;
        if (r.op == .add) _ = ctx.cm.vectorCost(.reduce_add, elem_bits, false, vf) orelse return .no_native_vector_op;
    }
    const s = ctx.cm.scalar;
    scalar_cost += num_addr * s.alu_cost + 2 * s.alu_cost + s.branch_cost;
    vec_cost += num_addr * s.alu_cost + 4 * s.alu_cost + s.branch_cost;
    if (vec_cost >= scalar_cost * vf) return .unprofitable;

    // Constant trip count shorter than one vector iteration.
    const init_op = pre_args[plan.iv.param_idx];
    if (va.constIntOperand(func, init_op)) |ic| {
        if (va.constIntOperand(func, plan.iv.bound)) |nc| {
            const trip: i128 = @as(i128, nc) - @as(i128, ic);
            if (trip < vf) return .trip_count_too_small;
        }
    }
    plan.ic = @max(1, @min(ctx.opts.interleave, 4));
    if (va.constIntOperand(func, init_op)) |ic| {
        if (va.constIntOperand(func, plan.iv.bound)) |nc| {
            // A constant trip count shorter than one interleaved trip keeps a single copy.
            if (@as(i128, nc) - @as(i128, ic) < @as(i128, vf) * plan.ic) plan.ic = 1;
        }
    }

    // Dependence analysis over every pair with at least one store.
    const accs = plan.accesses.items;
    for (accs, 0..) |x, xi| {
        for (accs[xi + 1 ..], xi + 1..) |y, yi| {
            if (!x.is_store and !y.is_store) continue;
            // x precedes y in body order.
            var same_base = ids.ValueId.eql(x.base, y.base);
            const ox = x.offset;
            var oy = y.offset;
            if (!same_base) {
                const lx = ctx.aa.resolveLocation(mod, func, x.base, null);
                const ly = ctx.aa.resolveLocation(mod, func, y.base, null);
                if (lx.base.isKnownDistinctObject() and lx.base.eql(ly.base) and lx.offset != null and ly.offset != null and x.size == y.size) {
                    const diff: i128 = @as(i128, ly.offset.?) - @as(i128, lx.offset.?);
                    if (@rem(diff, @as(i128, x.size)) == 0) {
                        const de = std.math.cast(i64, @divExact(diff, @as(i128, x.size))) orelse return .dependence_distance;
                        oy = std.math.add(i64, oy, de) catch return .dependence_distance;
                        same_base = true;
                    }
                }
                if (!same_base) {
                    switch (ctx.aa.alias(lx, ly)) {
                        .no_alias => continue,
                        else => {
                            if (!ctx.opts.allow_runtime_alias_guards) return .alias_unproven;
                            if (plan.guards.items.len >= ctx.opts.max_guard_pairs) return .too_many_guards;
                            try plan.guards.append(ctx.allocator, .{ .a = @intCast(xi), .b = @intCast(yi) });
                            continue;
                        },
                    }
                }
            }
            if (x.size != y.size) return .mixed_size_same_base;
            // Element e is touched by x at iteration e-ox and by y at e-oy. Within one vector chunk
            // all lanes of x execute before y, so a dependence with y's iteration strictly earlier
            // (delta = ox - oy < 0) and closer than VF would be reordered.
            const delta: i128 = @as(i128, ox) - @as(i128, oy);
            if (delta < 0 and -delta < vf) return .dependence_distance;
        }
    }
    if (plan.guards.items.len > 0 and !ids.TypeId.eql(plan.iv.ty, types.TypePool.isize_id)) return .alias_unproven;
    return null;
}

/// Body-local `const.T` values are not visible in the vector preheader; use their literal instead.
fn liftBodyConst(func: *const module_mod.Function, op: Operand, body: ids.BlockId) Operand {
    if (op != .value) return op;
    const d = va.defInst(func, op.value) orelse return op;
    if (va.opcodeOf(func, d) != .const_op or !inBlock(func, op.value, body)) return op;
    return func.instRichOperands(d).?[0];
}

fn invariantVector(
    ctx: *Ctx,
    vpre: *va.Builder,
    cache: *std.AutoHashMapUnmanaged(u32, ids.ValueId),
    op: Operand,
    elem_ty: ids.TypeId,
    vec_ty: ids.TypeId,
) Error!ids.ValueId {
    switch (op) {
        .literal => |l| {
            const c = try vpre.constant(elem_ty, l);
            return vpre.splat(vec_ty, c);
        },
        .value => |v| {
            const key: u32 = @intCast(v.toIndex().?);
            if (cache.get(key)) |hit| return hit;
            const vv = try vpre.splat(vec_ty, v);
            try cache.put(ctx.allocator, key, vv);
            return vv;
        },
    }
}

fn emit(ctx: *Ctx, plan: *const Plan) Error!void {
    const allocator = ctx.allocator;
    const mod = ctx.mod;
    const func = ctx.func;
    const limits = mod.ctx.limits;
    const h = plan.header;
    const b = plan.body;
    const vf = plan.vf;
    const ic = plan.ic;
    const iv_ty = plan.iv.ty;

    const vpre_id = try func.createBlock(allocator, limits);
    const vh_id = try func.createBlock(allocator, limits);
    const vb_id = try func.createBlock(allocator, limits);
    const vx_id = try func.createBlock(allocator, limits);

    const vi = try func.addBlockParam(allocator, vh_id, iv_ty, &mod.types, limits);
    var vaccs: std.ArrayList(ids.ValueId) = .empty;
    defer vaccs.deinit(allocator);
    // One accumulator per (reduction, interleaved copy), reduction-major.
    for (plan.reductions.items) |r| {
        const vt = try mod.types.internVec(vf, r.elem.ty);
        for (0..ic) |_| try vaccs.append(allocator, try func.addBlockParam(allocator, vh_id, vt, &mod.types, limits));
    }

    // `plan.pre_args` aliases `func.edge_arg_pool`, which grows while emitting edges: copy it.
    const pre_args = try allocator.dupe(Operand, plan.pre_args);
    defer allocator.free(pre_args);

    var vpre: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = vpre_id };
    var vh: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = vh_id };
    var vb: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = vb_id };
    var vx: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = vx_id };

    var inv_cache: std.AutoHashMapUnmanaged(u32, ids.ValueId) = .empty;
    defer inv_cache.deinit(allocator);
    var vmap: std.AutoHashMapUnmanaged(u32, ids.ValueId) = .empty;
    defer vmap.deinit(allocator);

    // Reduction accumulators start at the identity; the scalar initial value is folded in at exit.
    var acc_init: std.ArrayList(Operand) = .empty;
    defer acc_init.deinit(allocator);
    for (plan.reductions.items) |r| {
        const vt = try mod.types.internVec(vf, r.elem.ty);
        const idc = try vpre.constant(r.elem.ty, va.reductionIdentity(r.op).?);
        const ident = try vpre.splat(vt, idc);
        for (0..ic) |_| try acc_init.append(allocator, .{ .value = ident });
    }

    // Vector header: run while `i < n` and `n - i >= VF` (no wrap: `i < n` holds first).
    const bound: Operand = switch (plan.iv.bound) {
        .value => plan.iv.bound,
        .literal => |l| .{ .value = try vpre.constant(iv_ty, l) },
    };
    const rem = try vh.binop(.sub, bound, .{ .value = vi }, iv_ty);
    const c_lt = try vh.binop(if (plan.iv.signed) .icmp_slt else .icmp_ult, .{ .value = vi }, bound, types.TypePool.bool_id);
    const c_ge = try vh.binop(.icmp_uge, .{ .value = rem }, .{ .literal = .{ .int = @as(i64, vf) * ic } }, types.TypePool.bool_id);
    const c_run = try vh.binop(.bit_and, .{ .value = c_lt }, .{ .value = c_ge }, types.TypePool.bool_id);
    try vh.branch(c_run, vb_id, &.{}, vx_id, &.{});

    // Vector body in original order.
    const b_insts = func.blocks.items[b.toIndex().?].insts.items;
    const n_body = b_insts.len - 1;
    var acc_next: std.ArrayList(Operand) = .empty;
    defer acc_next.deinit(allocator);
    try acc_next.resize(allocator, plan.reductions.items.len * ic);

    // Copy `u` performs vector iteration `vi + u*VF`; copies run in order, exactly like `ic`
    // consecutive trips of a non-interleaved vector loop.
    for (0..ic) |u| {
        for (plan.reductions.items, 0..) |r, ri| try vmap.put(allocator, @intCast(r.param.toIndex().?), vaccs.items[ri * ic + u]);
        const lane_base: i64 = @as(i64, @intCast(u)) * vf;
        var k: usize = 0;
        while (k < n_body) : (k += 1) {
            // `b_insts` is not mutated while emitting into other blocks.
            const iid = func.blocks.items[b.toIndex().?].insts.items[k];
            const ii: u32 = @intCast(iid.toIndex().?);
            if (ids.InstId.eql(iid, plan.iv.inc_inst) or plan.index_off.contains(ii)) continue;
            const op = va.opcodeOf(func, iid).?;
            var os: [4]Operand = undefined;
            const ops_src = va.instOps(func, iid, &os).?;
            var ops_buf: [4]Operand = undefined;
            @memcpy(ops_buf[0..ops_src.len], ops_src);
            const ops = ops_buf[0..ops_src.len];
            switch (op) {
                .const_op, .ptrindex => {},
                .load, .store => {
                    const ai = va.defInst(func, ops[0].value).?;
                    const info = plan.addr_info.get(@intCast(ai.toIndex().?)).?;
                    const off = info.offset + lane_base;
                    const idx: ids.ValueId = if (off == 0) vi else try vb.binop(.add, .{ .value = vi }, .{ .literal = .{ .int = off } }, iv_ty);
                    const addr = try vb.value(.ptrindex, info.elem_ty, &.{ .{ .value = info.base }, .{ .value = idx } }, va.valueType(func, ops[0].value), .none);
                    const vt = try mod.types.internVec(vf, info.elem_ty);
                    const ma = va.memAlign(func, iid);
                    if (op == .load) {
                        const res = func.instResults(iid).?[0];
                        const vl = try vb.value(.load, vt, &.{.{ .value = addr }}, vt, .{ .mem_attrs = ma });
                        try vmap.put(allocator, @intCast(res.toIndex().?), vl);
                    } else {
                        const sv = ops[1].value;
                        const vec_val = vmap.get(@intCast(sv.toIndex().?)) orelse try invariantVector(ctx, &vpre, &inv_cache, liftBodyConst(func, ops[1], b), info.elem_ty, vt);
                        _ = try vb.emit(.store, types.TypePool.void_id, &.{ .{ .value = addr }, .{ .value = vec_val } }, null, .{ .mem_attrs = ma });
                    }
                },
                else => {
                    const lane_op = va.LaneOp.fromOpcode(op).?;
                    const res = func.instResults(iid).?[0];
                    const res_ty = va.valueType(func, res);
                    const vt = try mod.types.internVec(vf, res_ty);
                    var vops: [2]Operand = undefined;
                    for (ops, 0..) |o, oi| {
                        const mapped: ?ids.ValueId = if (o == .value) vmap.get(@intCast(o.value.toIndex().?)) else null;
                        if (mapped) |m| {
                            vops[oi] = .{ .value = m };
                            continue;
                        }
                        vops[oi] = .{ .value = try invariantVector(ctx, &vpre, &inv_cache, liftBodyConst(func, o, b), res_ty, vt) };
                    }
                    const vres = try vb.binop(lane_op.opcode(), vops[0], vops[1], vt);
                    var red_idx: ?usize = null;
                    for (plan.reductions.items, 0..) |r, ri| {
                        if (ids.InstId.eql(r.inst, iid)) red_idx = ri;
                    }
                    if (red_idx) |ri| {
                        acc_next.items[ri * ic + u] = .{ .value = vres };
                    } else {
                        try vmap.put(allocator, @intCast(res.toIndex().?), vres);
                    }
                },
            }
        }
    }
    const vni = try vb.binop(.add, .{ .value = vi }, .{ .literal = .{ .int = @as(i64, vf) * ic } }, iv_ty);
    var vb_args: std.ArrayList(Operand) = .empty;
    defer vb_args.deinit(allocator);
    try vb_args.append(allocator, .{ .value = vni });
    for (acc_next.items) |a| try vb_args.append(allocator, a);
    try vb.jump(vh_id, vb_args.items);

    // Vector exit: horizontal reductions (exact for wrapping integer ops), then resume the scalar
    // loop as the epilogue from `vi`.
    var h_args: std.ArrayList(Operand) = .empty;
    defer h_args.deinit(allocator);
    try h_args.resize(allocator, func.blocks.items[h.toIndex().?].params.items.len);
    h_args.items[plan.iv.param_idx] = .{ .value = vi };
    for (plan.reductions.items, 0..) |r, ri| {
        // Combine the interleaved accumulators lane-wise (exact: wrapping integer ops only).
        var vacc = vaccs.items[ri * ic];
        for (1..ic) |u| vacc = try vx.binop(r.op.opcode(), .{ .value = vacc }, .{ .value = vaccs.items[ri * ic + u] }, va.valueType(func, vacc));
        const folded: ids.ValueId = if (r.op == .add)
            try vx.value(.reduce_add, types.TypePool.void_id, &.{.{ .value = vacc }}, r.elem.ty, .none)
        else blk: {
            var cur = try vx.binop(.extractlane, .{ .value = vacc }, .{ .literal = .{ .int = 0 } }, r.elem.ty);
            var lane: u32 = 1;
            while (lane < vf) : (lane += 1) {
                const e = try vx.binop(.extractlane, .{ .value = vacc }, .{ .literal = .{ .int = lane } }, r.elem.ty);
                cur = try vx.binop(r.op.opcode(), .{ .value = cur }, .{ .value = e }, r.elem.ty);
            }
            break :blk cur;
        };
        const init_op = pre_args[r.param_idx];
        const init_v: Operand = if (init_op == .literal) .{ .value = try vx.constant(r.elem.ty, init_op.literal) } else init_op;
        h_args.items[r.param_idx] = .{ .value = try vx.binop(r.op.opcode(), init_v, .{ .value = folded }, r.elem.ty) };
    }
    try vx.jump(h, h_args.items);

    // Runtime alias guards: disjoint byte ranges `[base+(init+o)*sz, base+(n+o)*sz)`.
    var vh_args: std.ArrayList(Operand) = .empty;
    defer vh_args.deinit(allocator);
    try vh_args.append(allocator, pre_args[plan.iv.param_idx]);
    for (acc_init.items) |a| try vh_args.append(allocator, a);
    if (plan.guards.items.len > 0) {
        const isz = types.TypePool.isize_id;
        const init_v: ids.ValueId = switch (pre_args[plan.iv.param_idx]) {
            .value => |v| v,
            .literal => |l| try vpre.constant(isz, l),
        };
        const bound_v: ids.ValueId = bound.value;
        // One `ptrtoint` per base and one byte range per (base, offset, size).
        const RangeKey = struct { base: u32, offset: i64, size: u64 };
        var addr_cache: std.AutoHashMapUnmanaged(u32, ids.ValueId) = .empty;
        defer addr_cache.deinit(allocator);
        var range_cache: std.AutoHashMapUnmanaged(RangeKey, [2]ids.ValueId) = .empty;
        defer range_cache.deinit(allocator);
        var ok: ?ids.ValueId = null;
        for (plan.guards.items) |g| {
            const pair = [2]Access{ plan.accesses.items[g.a], plan.accesses.items[g.b] };
            var starts: [2]ids.ValueId = undefined;
            var ends: [2]ids.ValueId = undefined;
            for (pair, 0..) |acc, pi| {
                const key: RangeKey = .{ .base = @intCast(acc.base.toIndex().?), .offset = acc.offset, .size = acc.size };
                if (range_cache.get(key)) |r| {
                    starts[pi] = r[0];
                    ends[pi] = r[1];
                    continue;
                }
                const addr = addr_cache.get(key.base) orelse blk: {
                    const a = try vpre.value(.ptrtoint, isz, &.{.{ .value = acc.base }}, isz, .none);
                    try addr_cache.put(allocator, key.base, a);
                    break :blk a;
                };
                const lo_i = if (acc.offset == 0) init_v else try vpre.binop(.add, .{ .value = init_v }, .{ .literal = .{ .int = acc.offset } }, isz);
                const hi_i = if (acc.offset == 0) bound_v else try vpre.binop(.add, .{ .value = bound_v }, .{ .literal = .{ .int = acc.offset } }, isz);
                const lo_b = try vpre.binop(.mul, .{ .value = lo_i }, .{ .literal = .{ .int = @intCast(acc.size) } }, isz);
                const hi_b = try vpre.binop(.mul, .{ .value = hi_i }, .{ .literal = .{ .int = @intCast(acc.size) } }, isz);
                starts[pi] = try vpre.binop(.add, .{ .value = addr }, .{ .value = lo_b }, isz);
                ends[pi] = try vpre.binop(.add, .{ .value = addr }, .{ .value = hi_b }, isz);
                try range_cache.put(allocator, key, .{ starts[pi], ends[pi] });
            }
            const d0 = try vpre.binop(.icmp_ule, .{ .value = ends[0] }, .{ .value = starts[1] }, types.TypePool.bool_id);
            const d1 = try vpre.binop(.icmp_ule, .{ .value = ends[1] }, .{ .value = starts[0] }, types.TypePool.bool_id);
            const disj = try vpre.binop(.bit_or, .{ .value = d0 }, .{ .value = d1 }, types.TypePool.bool_id);
            ok = if (ok) |prev| try vpre.binop(.bit_and, .{ .value = prev }, .{ .value = disj }, types.TypePool.bool_id) else disj;
        }
        try vpre.branch(ok.?, vh_id, vh_args.items, h, pre_args);
    } else {
        try vpre.jump(vh_id, vh_args.items);
    }

    // Redirect the preheader to the vector preheader.
    func.inst_extras.items[plan.pre_term.toIndex().?] = .{ .jump = .{ .target = vpre_id } };
}

/// Vectorizes eligible loops of `func_id`. Returns the number of loops transformed. On any
/// rejection the function is left untouched and a `missed` remark records the reason.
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
    var done_headers: std.AutoHashMapUnmanaged(u32, void) = .empty;
    defer done_headers.deinit(allocator);
    var transformed: u32 = 0;

    outer: while (!budget.exhausted) {
        const func = &mod.functions.items[f_idx];
        if (func.is_declaration) return 0;
        var cfg = try cfg_mod.CfgAnalysis.compute(allocator, func);
        defer cfg.deinit(allocator);
        var li = try loops_mod.LoopInfo.compute(allocator, func, &cfg);
        defer li.deinit(allocator);
        if (li.skipped_irreducible) {
            if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = func_id, .kind = .missed, .reason = "missed: irreducible CFG skipped safely" });
            return transformed;
        }
        var ud = try use_def_mod.UseDefAnalysis.compute(allocator, func);
        defer ud.deinit(allocator);
        var aa = try alias_mod.AliasAnalysis.compute(allocator, mod, func_id, &ud, target);
        defer aa.deinit(allocator);

        for (li.loops) |lp| {
            const hk: u32 = @intCast(lp.header.toIndex().?);
            if (done_headers.contains(hk)) continue;
            try done_headers.put(allocator, hk, {});
            if (!budget.consumeVisit(@max(1, lp.body_blocks.len))) break :outer;

            var ctx: Ctx = .{
                .allocator = allocator,
                .mod = mod,
                .func = func,
                .func_id = func_id,
                .target = target,
                .cm = cm,
                .opts = opts,
                .ud = &ud,
                .aa = &aa,
            };
            // Widest legal and profitable width first (AVX2: 256, then 128 bits); the reported miss
            // is the reason at the widest width.
            var plan: Plan = .{ .header = lp.header, .body = lp.header, .pre = lp.header, .pre_term = .invalid, .iv = undefined, .pre_args = &.{} };
            defer plan.deinit(allocator);
            var first_why: ?Reject = if (cm.widths().len == 0) .no_simd else null;
            var found = false;
            for (cm.widths()) |w| {
                plan.deinit(allocator);
                plan = .{ .header = lp.header, .body = lp.header, .pre = lp.header, .pre_term = .invalid, .iv = undefined, .pre_args = &.{} };
                ctx.vec_bits = w;
                if (try analyze(&ctx, lp, &plan)) |why| {
                    if (first_why == null) first_why = why;
                    continue;
                }
                found = true;
                break;
            }
            if (!found) {
                if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = func_id, .kind = .missed, .reason = first_why.?.text() });
                continue;
            }
            if (!budget.consumeRewrite(1) or !budget.consumeGrowth(4 + plan.accesses.items.len * 3 * plan.ic + plan.guards.items.len * 16)) {
                if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = func_id, .kind = .budget_exhausted, .reason = "budget exhausted before loop vectorization" });
                break :outer;
            }
            const first_new_block = func.blocks.items.len;
            try emit(&ctx, &plan);
            if (opts.vectorized_headers) |set| try set.put(allocator, unroll_mod.skipKey(f_idx, lp.header), {});
            // New vector loop headers are never re-vectorized.
            var nb = first_new_block;
            while (nb < mod.functions.items[f_idx].blocks.items.len) : (nb += 1) try done_headers.put(allocator, @intCast(nb), {});
            mod.requires_simd = true;
            _ = mod.bumpRevision();
            transformed += 1;
            if (remarks) |rl| try rl.record(.{
                .pass_id = pass_id,
                .func = func_id,
                .kind = .applied,
                .reason = if (plan.guards.items.len > 0) "vectorized loop with runtime alias guard and scalar epilogue" else "vectorized loop with scalar epilogue",
            });
            continue :outer;
        }
        break;
    }
    return transformed;
}
