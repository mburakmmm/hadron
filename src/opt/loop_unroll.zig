//! Bounded unrolling of canonical counted scalar loops (H06): O3, and small bodies at O2 (P6.R8).
//!
//! Shape (the same canonical form the loop vectorizer accepts): a preheader `P`, a header `H` that
//! holds exactly `%c = icmp.slt|ult %iv, %n` and `branch %c, B, X(...)`, one body block `B` that
//! ends in `jump H(...)`, an induction `%iv' = add %iv, S` with a constant `S` from 1 to 64 and a
//! loop-invariant bound. Below `S` is 1; otherwise `U-1` reads `(U-1)*S`, and copy k starts at `%iv + k*S`.
//! When the bounds are constants and the copies cover every trip, the original loop goes (P6.Z2).
//!
//! Transform with factor `U`:
//!
//!     P:  %lim = sub.saturating.s|u %n, U-1 ; jump UH(init...)
//!     UH(p...): branch (%iv < %lim), UB, H(p...)
//!     UB: U copies of B in order, copy k reading the latch values of copy k-1; jump UH(...)
//!
//! The original loop stays as the epilogue for the last `< U` iterations. The unrolled trip must
//! run exactly when `%iv < %n` and at least `U` iterations remain, i.e. when `%iv + U <= %n` over
//! the mathematical integers (`U >= 1`). Without saturation `%lim = %n - (U-1)` exactly, so
//! `%iv < %lim` is that condition; when `%n - (U-1)` saturates to the type's minimum, `%iv <= %n - U`
//! is unsatisfiable and `%iv < min` is false as well. The bound is loop-invariant, so `%lim` is
//! computed once in the preheader and the per-trip guard is one compare. Copies execute the body's
//! instructions in their original order (the induction step of copy k becomes `%iv + k`, the same
//! value modulo 2^N), so memory effects, traps, atomics and FP semantics are
//! untouched: this only removes `U - 1` compare/branch pairs per `U` iterations.
//!
//! P6.R11 full unrolling (`Options.full_trip`): a loop whose first value and bound are constants and
//! that runs `T` times becomes `T` copies of `B` in a row in front of `H`, whose test then fails.
//! Constants reach every copy, so the scalar passes run again afterwards.
//!
//! P6.R16c: a body of several blocks (branches, no inner loop, one latch) unrolls completely as well:
//! every copy is a copy of those blocks, `H`'s parameters replaced by the values of that trip. An edge
//! that leaves the loop early keeps its target; its arguments are the values of the copy it leaves, so
//! nothing outside may read a value of the loop in any other way.
const std = @import("std");
const ids = @import("../core/ids.zig");
const module_mod = @import("../hir/module.zig");
const opcodes = @import("../hir/opcodes.zig");
const types = @import("../hir/types.zig");
const cfg_mod = @import("cfg.zig");
const loops_mod = @import("loops.zig");
const loop_carry_mod = @import("loop_carry.zig");
const loop_rotate_mod = @import("loop_rotate.zig");
const lsr_mod = @import("lsr.zig");
const target_mod = @import("../target/target.zig");
const use_def_mod = @import("use_def.zig");
const budget_mod = @import("budget.zig");
const va = @import("vec_analysis.zig");
const loop_vec_mod = @import("loop_vectorize.zig");

const Operand = module_mod.Operand;

pub const pass_id = "O3-UNROLL";

pub const Options = struct {
    /// Largest unroll factor (2 or 4 are used).
    max_factor: u32 = 4,
    /// `factor * body instructions` stays within this bound.
    max_unrolled_insts: u32 = 64,
    /// Only loops of a known trip count up to this one, replaced by straight code (0 = off).
    full_trip: u32 = 0,
    /// P6.V2: such loops may also call functions, and what is read behind an early exit is handed over
    /// to it as a parameter.
    full_calls: bool = false,
    /// P6.V3: the bound instead of `max_unrolled_insts` for such a loop when a branch in its body goes
    /// different ways in different trips and only the counter decides (`if (i == 8)`): each copy keeps
    /// one side. Blocks a copy never reaches do not count. 0: no such rule.
    max_decided_insts: u32 = 0,
    /// Copies get their own registers to collect in only while all of them together stay within this
    /// number, and in bodies short enough for the copies to wait for each other at all. 0: never (x86-64,
    /// where it gained nothing and took registers from other values).
    max_collect_regs: u32 = 8,
    max_collect_body: usize = 12,
    /// P6.V1: partial unrolling leaves loops alone whose trips read what the previous one wrote
    /// (`loop_carry.feedsNextTrip`). Null: not checked.
    target: ?target_mod.Target = null,
};

pub const Error = module_mod.ModuleError || error{OutOfMemory};

/// Loop headers (`func_index << 32 | block_index`) that must not be unrolled, e.g. the scalar
/// epilogues of vectorized loops, which run fewer than `VF` iterations.
pub const SkipSet = std.AutoHashMapUnmanaged(u64, void);

pub fn skipKey(func_idx: usize, block: ids.BlockId) u64 {
    return (@as(u64, @intCast(func_idx)) << 32) | @as(u64, @intCast(block.toIndex().?));
}

/// The function index of a `skipKey`.
pub fn skipFunction(key: u64) usize {
    return @intCast(key >> 32);
}

const max_collect = 2;
const max_step = 64;

const Candidate = struct {
    header: ids.BlockId,
    body: ids.BlockId,
    pre: ids.BlockId,
    pre_term: ids.InstId,
    iv_idx: usize,
    iv_ty: ids.TypeId,
    signed: bool,
    bound: Operand,
    factor: u32,
    /// What the counter advances by.
    step: i64 = 1,
    full: bool = false,
    /// Parameters that only collect a sum, product or bitwise result (P6.R16c): each copy of the body
    /// has its own, so the copies do not wait for each other. Combined after the unrolled loop.
    collect: [max_collect]u8 = undefined,
    n_collect: u8 = 0,
    /// The body when it has several blocks, in reverse post-order; owned by the caller's arena.
    blocks: []const ids.BlockId = &.{},
};

pub fn terminator(func: *const module_mod.Function, bid: ids.BlockId) ?ids.InstId {
    const blk = &func.blocks.items[bid.toIndex().?];
    if (!blk.alive or blk.insts.items.len == 0) return null;
    return blk.insts.items[blk.insts.items.len - 1];
}

pub fn jumpArgs(func: *const module_mod.Function, term: ids.InstId, target: ids.BlockId) ?[]const Operand {
    const extra = func.instExtra(term) orelse return null;
    return switch (extra) {
        .jump => |e| if (ids.BlockId.eql(e.target, target)) e.args.slice(Operand, func.edge_arg_pool.items) else null,
        else => null,
    };
}

fn inBlock(func: *const module_mod.Function, v: ids.ValueId, bid: ids.BlockId) bool {
    return switch (func.values.items[v.toIndex().?].def) {
        .func_param => false,
        .block_param => |bp| ids.BlockId.eql(bp.block, bid),
        .inst_result => |ir| ids.BlockId.eql(func.insts.items[ir.inst.toIndex().?].block, bid),
    };
}

fn analyze(func: *const module_mod.Function, pool: *const types.TypePool, ud: *const use_def_mod.UseDefAnalysis, lp: loops_mod.NaturalLoop, opts: Options) ?Candidate {
    const pre = lp.preheader orelse return null;
    if (lp.latches.len != 1 or lp.body_blocks.len != 2) return null;
    const h = lp.header;
    const b = lp.latches[0];
    if (ids.BlockId.eql(b, h)) return null;
    const pre_term = terminator(func, pre) orelse return null;
    const pre_args = jumpArgs(func, pre_term, h) orelse return null;
    const b_term = terminator(func, b) orelse return null;
    const latch_args = jumpArgs(func, b_term, h) orelse return null;
    const h_blk = &func.blocks.items[h.toIndex().?];
    const n_params = h_blk.params.items.len;
    if (pre_args.len != n_params or latch_args.len != n_params) return null;
    if (func.blocks.items[b.toIndex().?].params.items.len != 0) return null;

    // Header: `%c = icmp.slt|ult %iv, %n` + `branch %c, B, X(...)`, `%c` used only by the branch.
    if (h_blk.insts.items.len != 2) return null;
    const cmp_iid = h_blk.insts.items[0];
    const h_term = h_blk.insts.items[1];
    const br = switch (func.instExtra(h_term) orelse return null) {
        .branch => |x| x,
        else => return null,
    };
    if (!ids.BlockId.eql(br.then_edge.target, b) or br.then_edge.args.len != 0) return null;
    const cmp_op = va.opcodeOf(func, cmp_iid) orelse return null;
    if (cmp_op != .icmp_slt and cmp_op != .icmp_ult) return null;
    const cmp_res = (func.instResults(cmp_iid) orelse return null)[0];
    if (ud.useCount(cmp_res) != 1) return null;
    var cs: [4]Operand = undefined;
    const cmp_ops = va.instOps(func, cmp_iid, &cs) orelse return null;
    if (cmp_ops.len != 2 or cmp_ops[0] != .value) return null;
    const iv = cmp_ops[0].value;
    if (cmp_ops[1] == .value and (inBlock(func, cmp_ops[1].value, h) or inBlock(func, cmp_ops[1].value, b))) return null;
    var iv_idx: ?usize = null;
    for (h_blk.params.items, 0..) |p, k| {
        if (ids.ValueId.eql(p, iv)) iv_idx = k;
    }
    const ivk = iv_idx orelse return null;
    const iv_ty = va.valueType(func, iv);
    if (!va.isIntType(pool, iv_ty)) return null;

    // Induction: latch value `add %iv, step` (either order) defined in the body.
    const la = latch_args[ivk];
    if (la != .value or !inBlock(func, la.value, b)) return null;
    const inc = va.defInst(func, la.value) orelse return null;
    if (va.opcodeOf(func, inc) != .add) return null;
    var is: [4]Operand = undefined;
    const iops = va.instOps(func, inc, &is) orelse return null;
    if (iops.len != 2) return null;
    const other = if (iops[0] == .value and ids.ValueId.eql(iops[0].value, iv)) iops[1] else iops[0];
    if (!(iops[0] == .value and ids.ValueId.eql(iops[0].value, iv)) and !(iops[1] == .value and ids.ValueId.eql(iops[1].value, iv))) return null;
    const step = va.constIntOperand(func, other) orelse return null;
    if (step < 1 or step > max_step) return null;
    // `(factor - 1) * step` has to fit the type.
    if (step != 1) switch (pool.get(iv_ty) orelse return null) {
        .i32, .i64, .isize => {},
        else => return null,
    };

    // Body: plain instructions only. Calls gain nothing from unrolling; `stackalloc` would change
    // how many allocations are live per trip.
    const b_insts = func.blocks.items[b.toIndex().?].insts.items;
    const n_body: u32 = @intCast(b_insts.len - 1);
    for (b_insts[0..n_body]) |iid| {
        const op = va.opcodeOf(func, iid) orelse return null;
        if (opcodes.info(op).is_terminator) return null;
        switch (op) {
            .call, .call_indirect, .stackalloc => return null,
            // A block copy of a length that is not constant becomes a call as well.
            .memcpy, .memmove, .memset => {
                var ms: [4]Operand = undefined;
                const mops = va.instOps(func, iid, &ms) orelse return null;
                if (mops.len < 3 or va.constIntOperand(func, mops[2]) == null) return null;
            },
            else => {},
        }
        switch (func.instExtra(iid) orelse .none) {
            .jump, .branch, .switch_data => return null,
            else => {},
        }
    }
    if (opts.full_trip != 0) {
        const ic = va.constIntOperand(func, pre_args[ivk]) orelse return null;
        const nc = va.constIntOperand(func, cmp_ops[1]) orelse return null;
        // Negative numbers are large unsigned ones: not a short loop.
        if (cmp_op == .icmp_ult and (ic < 0 or nc < 0)) return null;
        // A counter near the end of its type could wrap and go on.
        if (step != 1 and (nc > 1 << 30 or ic < -(1 << 30))) return null;
        const trip = @divFloor(@as(i128, nc) - ic + step - 1, step);
        if (trip < 1 or trip > opts.full_trip or trip * n_body > opts.max_unrolled_insts) return null;
        return .{ .header = h, .body = b, .pre = pre, .pre_term = pre_term, .iv_idx = ivk, .iv_ty = iv_ty, .signed = cmp_op == .icmp_slt, .bound = cmp_ops[1], .factor = @intCast(trip), .full = true };
    }
    var collect: [max_collect]u8 = undefined;
    var n_collect: u8 = 0;
    for (0..pre_args.len) |k| {
        if (k == ivk or n_collect == max_collect or k > std.math.maxInt(u8)) continue;
        if (collectOp(func, pool, h, b, k) == null) continue;
        collect[n_collect] = @intCast(k);
        n_collect += 1;
    }
    if (n_body > opts.max_collect_body or n_collect * @min(opts.max_factor, 4) > opts.max_collect_regs) n_collect = 0;
    var factor = @min(opts.max_factor, 4);
    // More copies pay off when they run side by side.
    const max_insts = opts.max_unrolled_insts * @as(u32, if (n_collect > 0) 2 else 1);
    while (factor >= 2 and factor * n_body > max_insts) factor /= 2;
    if (factor < 2) return null;

    // A constant trip count shorter than one unrolled trip gains nothing.
    if (va.constIntOperand(func, pre_args[ivk])) |ic| {
        if (va.constIntOperand(func, cmp_ops[1])) |nc| {
            if (@as(i128, nc) - @as(i128, ic) < @as(i128, factor) * step) return null;
        }
    }
    return .{
        .header = h,
        .body = b,
        .pre = pre,
        .pre_term = pre_term,
        .iv_idx = ivk,
        .iv_ty = iv_ty,
        .signed = cmp_op == .icmp_slt,
        .bound = cmp_ops[1],
        .factor = factor,
        .step = step,
        .collect = collect,
        .n_collect = n_collect,
    };
}

/// The operation by which the loop collects into header parameter `k` and nothing else reads it.
fn collectOp(func: *const module_mod.Function, pool: *const types.TypePool, h: ids.BlockId, b: ids.BlockId, k: usize) ?opcodes.Opcode {
    const p = func.blocks.items[h.toIndex().?].params.items[k];
    switch (pool.get(va.valueType(func, p)) orelse return null) {
        .i32, .i64, .isize => {},
        else => return null,
    }
    const latch = jumpArgs(func, terminator(func, b).?, h) orelse return null;
    if (latch[k] != .value) return null;
    const next = latch[k].value;
    const at = va.defInst(func, next) orelse return null;
    const op = va.opcodeOf(func, at) orelse return null;
    if (op != .add and op != .mul and op != .bit_xor and op != .bit_or and op != .bit_and) return null;
    if (!inBlock(func, next, b)) return null;
    var reads: u32 = 0;
    var buf: [4]Operand = undefined;
    for ([_]ids.BlockId{ h, b }) |blk| for (func.blocks.items[blk.toIndex().?].insts.items) |iid| {
        const inst = func.insts.items[iid.toIndex().?];
        if (!inst.alive) continue;
        const ops = va.instOps(func, iid, &buf) orelse return null;
        for (ops) |o| {
            if (o != .value) continue;
            if (ids.ValueId.eql(o.value, next)) return null;
            if (!ids.ValueId.eql(o.value, p)) continue;
            if (iid != at) return null;
            reads += 1;
        }
    };
    for (latch, 0..) |a, i| if (i != k and a == .value and (ids.ValueId.eql(a.value, next) or ids.ValueId.eql(a.value, p))) return null;
    return if (reads == 1) op else null;
}

/// The operand that changes nothing.
fn neutral(op: opcodes.Opcode) Operand {
    return .{ .literal = .{ .int = switch (op) {
        .mul => 1,
        .bit_and => -1,
        else => 0,
    } } };
}

pub fn mapOperand(map: *const std.AutoHashMapUnmanaged(u32, Operand), op: Operand) Operand {
    return switch (op) {
        .value => |v| map.get(@intCast(v.toIndex().?)) orelse op,
        .literal => op,
    };
}

/// Returns the block that enters the loop `c.header` again when the trip count is known and the copies
/// cover all of it (P6.Z2).
fn transform(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, c: Candidate) Error!?ids.BlockId {
    const limits = mod.ctx.limits;
    const h = c.header;
    func.workFor(terminator(func, h).?);
    defer func.work_loc = 0;
    const uh = try func.createBlock(allocator, limits);

    var params: std.ArrayList(ids.ValueId) = .empty;
    defer params.deinit(allocator);
    const n_params = func.blocks.items[h.toIndex().?].params.items.len;
    for (0..n_params) |k| {
        const p = func.blocks.items[h.toIndex().?].params.items[k];
        try params.append(allocator, try func.addBlockParam(allocator, uh, va.valueType(func, p), &mod.types, limits));
    }
    var param_ops: std.ArrayList(Operand) = .empty;
    defer param_ops.deinit(allocator);
    for (params.items) |p| try param_ops.append(allocator, .{ .value = p });

    var loop_ops: std.ArrayList(Operand) = .empty;
    defer loop_ops.deinit(allocator);
    try loop_ops.appendSlice(allocator, param_ops.items);
    for (c.collect[0..c.n_collect]) |k| for (1..c.factor) |_| {
        const p = func.blocks.items[h.toIndex().?].params.items[k];
        try loop_ops.append(allocator, .{ .value = try func.addBlockParam(allocator, uh, va.valueType(func, p), &mod.types, limits) });
    };

    if (c.full) {
        // `ub` alone: entered once, from the preheader, straight into the copies.
        try copies(allocator, mod, func, c, uh, param_ops.items, h);
        const old = func.instExtra(c.pre_term).?.jump;
        func.inst_extras.items[c.pre_term.toIndex().?] = .{ .jump = .{ .target = uh, .args = old.args } };
        return null;
    }
    const ub = try func.createBlock(allocator, limits);

    // Preheader: `%lim = sub.saturating %n, U-1`, placed before the preheader's terminator (the
    // bound dominates the header, hence also its unique outside predecessor).
    var bp: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = c.pre };
    // A literal bound is first given its type (two untyped literals are ambiguous in HIR).
    var n_added: usize = 1;
    const bound: Operand = switch (c.bound) {
        .literal => |l| blk: {
            n_added += 1;
            break :blk .{ .value = try bp.constant(c.iv_ty, l) };
        },
        else => c.bound,
    };
    const old = func.instExtra(c.pre_term).?.jump;
    const back = (c.factor - 1) * c.step;
    const known: ?i64 = if (va.constIntOperand(func, c.bound)) |n| (if (n >= c.factor * c.step and n <= std.math.maxInt(i32)) n else null) else null;
    const covers = if (known) |n| covers: {
        const start = va.constIntOperand(func, old.args.slice(Operand, func.edge_arg_pool.items)[c.iv_idx]) orelse break :covers false;
        break :covers start >= 0 and start < n and @rem(n - start, c.factor * c.step) == 0;
    } else false;
    const lim = if (known) |n|
        try bp.constant(c.iv_ty, .{ .int = n - back })
    else
        try bp.binop(if (c.signed) .sub_saturating_s else .sub_saturating_u, bound, .{ .literal = .{ .int = back } }, c.iv_ty);
    {
        // Move the appended instructions (after the terminator) in front of it, in order.
        const pre_insts = &func.blocks.items[c.pre.toIndex().?].insts;
        const term = pre_insts.items[pre_insts.items.len - 1 - n_added];
        std.mem.copyForwards(ids.InstId, pre_insts.items[pre_insts.items.len - 1 - n_added .. pre_insts.items.len - 1], pre_insts.items[pre_insts.items.len - n_added ..]);
        pre_insts.items[pre_insts.items.len - 1] = term;
    }

    // Unrolled header: one compare against the precomputed limit.
    var bh: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = uh };
    const ivu: Operand = .{ .value = params.items[c.iv_idx] };
    const go = try bh.binop(if (c.signed) .icmp_slt else .icmp_ult, ivu, .{ .value = lim }, types.TypePool.bool_id);
    var from: ?ids.BlockId = null;
    var enter = old.args;
    if (c.n_collect == 0 and !covers) {
        try bh.branch(go, ub, &.{}, h, param_ops.items);
    } else {
        // `ue` combines what the copies collected.
        const ue = try func.createBlock(allocator, limits);
        if (covers) from = ue;
        try bh.branch(go, ub, &.{}, ue, &.{});
        var be: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = ue };
        var args: std.ArrayList(Operand) = .empty;
        defer args.deinit(allocator);
        try args.appendSlice(allocator, old.args.slice(Operand, func.edge_arg_pool.items));
        for (c.collect[0..c.n_collect], 0..) |k, i| {
            const op = collectOp(func, &mod.types, h, c.body, k).?;
            const ty = va.valueType(func, params.items[k]);
            for (1..c.factor) |u| {
                try args.append(allocator, neutral(op));
                param_ops.items[k] = .{ .value = try be.binop(op, param_ops.items[k], loop_ops.items[n_params + i * (c.factor - 1) + u - 1], ty) };
            }
        }
        try be.jump(h, param_ops.items);
        enter = try func.appendEdgeArgs(allocator, args.items);
    }

    try copies(allocator, mod, func, c, ub, loop_ops.items, uh);

    // The preheader enters the unrolled loop with the original initial values.
    func.inst_extras.items[c.pre_term.toIndex().?] = .{ .jump = .{ .target = uh, .args = enter } };
    return from;
}

/// Appends `factor` copies of B to `ub`, the first with the header parameters `first`, and a jump to
/// `to` with the values after the last one.
fn copies(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, c: Candidate, ub: ids.BlockId, first: []const Operand, to: ids.BlockId) Error!void {
    const limits = mod.ctx.limits;
    const h = c.header;
    const b = c.body;
    const n_params = func.blocks.items[h.toIndex().?].params.items.len;
    // The registers of the copies that collect, by parameter and copy.
    var own: [max_collect][4]Operand = undefined;
    for (c.collect[0..c.n_collect], 0..) |k, i| {
        own[i][0] = first[k];
        for (1..c.factor) |u| own[i][u] = first[n_params + i * (c.factor - 1) + u - 1];
    }
    const iv_step = va.defInst(func, jumpArgs(func, terminator(func, b).?, h).?[c.iv_idx].value).?;
    var map: std.AutoHashMapUnmanaged(u32, Operand) = .empty;
    defer map.deinit(allocator);
    var cur: std.ArrayList(Operand) = .empty;
    defer cur.deinit(allocator);
    try cur.appendSlice(allocator, first[0..n_params]);
    var ops_buf: std.ArrayList(Operand) = .empty;
    defer ops_buf.deinit(allocator);
    var res_tys: std.ArrayList(ids.TypeId) = .empty;
    defer res_tys.deinit(allocator);

    var u: u32 = 0;
    while (u < c.factor) : (u += 1) {
        map.clearRetainingCapacity();
        for (c.collect[0..c.n_collect], 0..) |k, i| cur.items[k] = own[i][u];
        for (0..n_params) |k| {
            const p = func.blocks.items[h.toIndex().?].params.items[k];
            try map.put(allocator, @intCast(p.toIndex().?), cur.items[k]);
        }
        const n_body = func.blocks.items[b.toIndex().?].insts.items.len - 1;
        for (0..n_body) |k| {
            const iid = func.blocks.items[b.toIndex().?].insts.items[k];
            func.workFor(iid);
            const inst = func.insts.items[iid.toIndex().?];
            ops_buf.clearRetainingCapacity();
            if (iid == iv_step and !c.full) {
                // `%iv + k` instead of a chain of k additions: addresses of the copies differ from the
                // first one's by a constant and do not wait for each other.
                try ops_buf.appendSlice(allocator, &.{ first[c.iv_idx], .{ .literal = .{ .int = (u + 1) * c.step } } });
            } else if (func.instRichOperands(iid)) |rich| {
                for (rich) |o| try ops_buf.append(allocator, mapOperand(&map, o));
            } else if (func.instOperands(iid)) |vals| {
                for (vals) |v| try ops_buf.append(allocator, mapOperand(&map, .{ .value = v }));
            }
            res_tys.clearRetainingCapacity();
            const old_res = func.instResults(iid) orelse &.{};
            for (old_res) |rv| try res_tys.append(allocator, va.valueType(func, rv));
            const new_iid = try func.appendRichInst(
                allocator,
                ub,
                inst.opcode,
                inst.ty,
                ops_buf.items,
                res_tys.items,
                &.{},
                func.instExtra(iid) orelse .none,
                func.spanOf(iid),
                false,
                &mod.types,
                limits,
            );
            const old_res2 = func.instResults(iid) orelse &.{};
            const new_res = func.instResults(new_iid) orelse &.{};
            for (old_res2, new_res) |ov, nv| try map.put(allocator, @intCast(ov.toIndex().?), .{ .value = nv });
        }
        const b_term = terminator(func, b).?;
        const latch = jumpArgs(func, b_term, h).?;
        var next: std.ArrayList(Operand) = .empty;
        defer next.deinit(allocator);
        for (latch) |a| try next.append(allocator, mapOperand(&map, a));
        cur.clearRetainingCapacity();
        try cur.appendSlice(allocator, next.items);
        for (c.collect[0..c.n_collect], 0..) |k, i| own[i][u] = cur.items[k];
    }
    for (c.collect[0..c.n_collect], 0..) |k, i| cur.items[k] = own[i][0];
    for (own[0..c.n_collect]) |o| try cur.appendSlice(allocator, o[1..c.factor]);
    func.workFor(terminator(func, b).?);
    var bb: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = ub };
    try bb.jump(to, cur.items);
}

/// Largest number of blocks in a body that is copied block by block.
const max_blocks = 24;
/// Instructions a call counts for.
const call_weight = 4;

/// Whether operand `o` is defined in one of `set`.
pub fn definedIn(func: *const module_mod.Function, o: Operand, set: []const ids.BlockId) bool {
    if (o != .value) return false;
    for (set) |b| if (inBlock(func, o.value, b)) return true;
    return false;
}

pub fn contains(set: []const ids.BlockId, b: ids.BlockId) bool {
    for (set) |x| if (ids.BlockId.eql(x, b)) return true;
    return false;
}

/// A short counted loop of known length whose body has several blocks.
/// How often the body of a loop runs whose counter starts at `first`, moves by `step` and goes on while
/// `op(counter, bound)` is `go`. Null above `most`, for no trip, and where a number leaves -100..100,
/// which every type holds: 0..100 for the unsigned compares.
fn tripsOf(op: opcodes.Opcode, go: bool, first: i64, bound: i64, step: i64, most: u32) ?u32 {
    const low: i64 = switch (op) {
        .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_eq, .icmp_ne => -100,
        .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => 0,
        else => return null,
    };
    if (step == 1 and go and (op == .icmp_slt or op == .icmp_ult)) {
        const trip = @as(i128, bound) - first;
        return if (trip < 1 or trip > most or (low == 0 and first < 0)) null else @intCast(trip);
    }
    if (bound < low or bound > 100) return null;
    var x = first;
    var n: u32 = 0;
    while (true) : (n += 1) {
        if (x < low or x > 100) return null;
        const holds = switch (op) {
            .icmp_slt, .icmp_ult => x < bound,
            .icmp_sle, .icmp_ule => x <= bound,
            .icmp_sgt, .icmp_ugt => x > bound,
            .icmp_sge, .icmp_uge => x >= bound,
            .icmp_eq => x == bound,
            else => x != bound,
        };
        if (holds != go) return if (n == 0) null else n;
        if (n == most) return null;
        x += step;
    }
}

fn analyzeBlocks(arena: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, pool: *const types.TypePool, cfg: *const cfg_mod.CfgAnalysis, li: *const loops_mod.LoopInfo, lp: loops_mod.NaturalLoop, opts: Options) Error!?Candidate {
    const pre = lp.preheader orelse return null;
    if (lp.latches.len != 1 or lp.body_blocks.len < 3 or lp.body_blocks.len > max_blocks + 1) return null;
    const h = lp.header;
    const latch = lp.latches[0];
    if (ids.BlockId.eql(latch, h)) return null;
    const pre_term = terminator(func, pre) orelse return null;
    const pre_args = jumpArgs(func, pre_term, h) orelse return null;
    const latch_args = jumpArgs(func, terminator(func, latch) orelse return null, h) orelse return null;
    const h_blk = &func.blocks.items[h.toIndex().?];
    if (h_blk.insts.items.len != 2) return null;
    const br = switch (func.instExtra(h_blk.insts.items[1]) orelse return null) {
        .branch => |x| x,
        else => return null,
    };
    // The body is behind `then`; behind `else` only with the rules of P6.V2.
    const then_in = contains(lp.body_blocks, br.then_edge.target);
    if (then_in == contains(lp.body_blocks, br.else_edge.target) or (!then_in and !opts.full_calls)) return null;
    const into = if (then_in) br.then_edge else br.else_edge;
    if (into.args.len != 0 or func.blocks.items[into.target.toIndex().?].params.items.len != 0) return null;
    const cmp_iid = h_blk.insts.items[0];
    const cmp_op = va.opcodeOf(func, cmp_iid) orelse return null;
    var cs: [4]Operand = undefined;
    const cmp_ops = va.instOps(func, cmp_iid, &cs) orelse return null;
    if (cmp_ops.len != 2 or cmp_ops[0] != .value) return null;
    const iv = cmp_ops[0].value;
    const ivk = for (h_blk.params.items, 0..) |p, k| {
        if (ids.ValueId.eql(p, iv)) break k;
    } else return null;
    const iv_ty = va.valueType(func, iv);
    if (!va.isIntType(pool, iv_ty)) return null;
    const ic = va.constIntOperand(func, pre_args[ivk]) orelse return null;
    const nc = va.constIntOperand(func, cmp_ops[1]) orelse return null;

    // A constant step.
    if (latch_args[ivk] != .value) return null;
    const inc = va.defInst(func, latch_args[ivk].value) orelse return null;
    const inc_op = va.opcodeOf(func, inc) orelse return null;
    if (inc_op != .add and inc_op != .sub) return null;
    var is: [4]Operand = undefined;
    const iops = va.instOps(func, inc, &is) orelse return null;
    if (iops[0] != .value or !ids.ValueId.eql(iops[0].value, iv)) return null;
    const by = va.constIntOperand(func, iops[1]) orelse return null;
    if (by < -max_step or by > max_step) return null;
    const step = if (inc_op == .add) by else -by;
    if (!opts.full_calls and (step != 1 or (cmp_op != .icmp_slt and cmp_op != .icmp_ult))) return null;
    const trip = tripsOf(cmp_op, then_in, ic, nc, step, opts.full_trip) orelse return null;

    for (li.loops) |other| {
        if (!opts.full_calls and !ids.BlockId.eql(other.header, h) and contains(lp.body_blocks, other.header)) return null;
    }
    var n: i128 = 0;
    var leaves = false;
    var blocks: std.ArrayList(ids.BlockId) = .empty;
    for (cfg.rpo) |r| {
        const b: ids.BlockId = @fromBackingInt(r);
        if (ids.BlockId.eql(b, h) or !contains(lp.body_blocks, b)) continue;
        try blocks.append(arena, b);
        for (func.blocks.items[r].insts.items) |iid| {
            if (!func.insts.items[iid.toIndex().?].alive) continue;
            const op = va.opcodeOf(func, iid) orelse return null;
            switch (op) {
                // P6.V2: each copy has branches of its own around the call, which are predicted apart.
                .call => if (opts.full_calls) {
                    n += call_weight - 1;
                } else return null,
                .call_indirect, .stackalloc, .memcpy, .memmove, .memset => return null,
                .jump => continue,
                .branch, .switch_term => {},
                else => if (opcodes.info(op).is_terminator) return null,
            }
            n += 1;
        }
        for (cfg.succs(b)) |t| leaves = leaves or !contains(lp.body_blocks, @fromBackingInt(t));
    }
    if (blocks.items.len + 1 != lp.body_blocks.len) return null;
    if (n * trip > opts.max_unrolled_insts) {
        const size = try decidedSize(arena, func, cfg, blocks.items, iv, ic, step, trip) orelse return null;
        if (size > opts.max_decided_insts) return null;
    }
    if (leaves and readOutside(func, cfg, lp.body_blocks)) {
        if (!opts.full_calls) return null;
        try closeExits(arena, mod, func, cfg, lp.body_blocks);
        if (readOutside(func, cfg, lp.body_blocks)) return null;
    }
    return .{ .header = h, .body = latch, .pre = pre, .pre_term = pre_term, .iv_idx = ivk, .iv_ty = iv_ty, .signed = cmp_op == .icmp_slt, .bound = cmp_ops[1], .factor = trip, .full = true, .blocks = blocks.items };
}

/// Instructions of all `trips` copies of `blocks` (reverse post-order), without the blocks a copy cannot
/// reach because its counter decides a branch. Null when no such branch changes its way from trip to
/// trip. An estimate: the scalar passes do the folding.
fn decidedSize(arena: std.mem.Allocator, func: *const module_mod.Function, cfg: *const cfg_mod.CfgAnalysis, blocks: []const ids.BlockId, iv: ids.ValueId, first: i64, step: i64, trips: u32) Error!?u64 {
    const reached = try arena.alloc(bool, func.blocks.items.len);
    // Which ways each block's branch has gone: bit 0 `then`, bit 1 `else`.
    const ways = try arena.alloc(u2, func.blocks.items.len);
    @memset(ways, 0);
    var size: u64 = 0;
    for (0..trips) |t| {
        const x = first + step * @as(i64, @intCast(t));
        @memset(reached, false);
        reached[blocks[0].toIndex().?] = true;
        for (blocks) |b| {
            const bi = b.toIndex().?;
            if (!reached[bi]) continue;
            for (func.blocks.items[bi].insts.items) |iid| {
                const op = va.opcodeOf(func, iid) orelse continue;
                if (op != .jump and func.insts.items[iid.toIndex().?].alive) size += if (op == .call) call_weight else 1;
            }
            const term = terminator(func, b) orelse return null;
            if ((func.instExtra(term) orelse return null) == .branch) {
                var buf: [4]Operand = undefined;
                if (atTrip(func, (va.instOps(func, term, &buf) orelse return null)[0], iv, x, 0)) |c| {
                    const e = func.instExtra(term).?.branch;
                    ways[bi] |= if (c != 0) 1 else 2;
                    reached[(if (c != 0) e.then_edge else e.else_edge).target.toIndex().?] = true;
                    continue;
                }
            }
            for (cfg.succs(b)) |s| reached[s] = true;
        }
    }
    for (blocks) |b| {
        if (ways[b.toIndex().?] == 3) return size;
    }
    return null;
}

/// The value of `o` in the trip whose counter is `x`, for what programs compute from counters.
fn atTrip(func: *const module_mod.Function, o: Operand, iv: ids.ValueId, x: i64, depth: u32) ?i64 {
    if (o == .value and o.value == iv) return x;
    if (va.constIntOperand(func, o)) |k| return if (std.math.cast(i32, k)) |s| s else null;
    if (o != .value or depth == 6) return null;
    const def = va.defInst(func, o.value) orelse return null;
    const op = va.opcodeOf(func, def) orelse return null;
    var buf: [4]Operand = undefined;
    const ops = va.instOps(func, def, &buf) orelse return null;
    if (ops.len == 0 or ops.len > 2) return null;
    const a = atTrip(func, ops[0], iv, x, depth + 1) orelse return null;
    if (ops.len == 1) return switch (op) {
        .sext, .zext, .trunc => a,
        else => null,
    };
    const b = atTrip(func, ops[1], iv, x, depth + 1) orelse return null;
    const r: i64 = switch (op) {
        .add => a + b,
        .sub => a - b,
        .mul => a * b,
        .bit_and => a & b,
        .bit_or => a | b,
        .bit_xor => a ^ b,
        .urem, .srem => if (a >= 0 and b > 0) @rem(a, b) else return null,
        .udiv, .sdiv => if (a >= 0 and b > 0) @divTrunc(a, b) else return null,
        .icmp_eq => @intFromBool(a == b),
        .icmp_ne => @intFromBool(a != b),
        .icmp_slt, .icmp_ult => @intFromBool(a < b),
        .icmp_sle, .icmp_ule => @intFromBool(a <= b),
        .icmp_sgt, .icmp_ugt => @intFromBool(a > b),
        .icmp_sge, .icmp_uge => @intFromBool(a >= b),
        else => return null,
    };
    return if (std.math.cast(i32, r)) |s| s else null;
}

/// Hands values of the blocks `set` that are read behind an exit to it as parameters. Only for exits
/// with one way in; `cfg` stays valid.
fn closeExits(arena: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, cfg: *const cfg_mod.CfgAnalysis, set: []const ids.BlockId) Error!void {
    for (cfg.rpo) |e| {
        const exit: ids.BlockId = @fromBackingInt(e);
        const preds = cfg.preds(exit);
        if (contains(set, exit) or preds.len != 1 or !contains(set, @fromBackingInt(preds[0]))) continue;
        const from: ids.BlockId = @fromBackingInt(preds[0]);
        if (lsr_mod.edgeArgs(func, from, exit) == null) continue;
        for (set) |b| {
            const blk = &func.blocks.items[b.toIndex().?];
            var vals: std.ArrayList(ids.ValueId) = .empty;
            try vals.appendSlice(arena, blk.params.items);
            for (blk.insts.items) |iid| try vals.appendSlice(arena, func.instResults(iid) orelse &.{});
            for (vals.items) |v| {
                var param: ?ids.ValueId = null;
                for (cfg.rpo) |r| {
                    const at: ids.BlockId = @fromBackingInt(r);
                    if (contains(set, at) or !cfg.dominates(exit, at)) continue;
                    for (func.blocks.items[r].insts.items) |iid| {
                        if (!loop_rotate_mod.usesValue(func, iid, v)) continue;
                        if (param == null) {
                            param = try func.addBlockParam(mod.ctx.allocator, exit, va.valueType(func, v), &mod.types, mod.ctx.limits);
                            try lsr_mod.extendEdge(mod.ctx.allocator, func, from, exit, &.{.{ .value = v }});
                            _ = mod.bumpRevision();
                        }
                        loop_rotate_mod.replaceIn(func, iid, v, param.?);
                    }
                }
            }
        }
    }
}

/// Whether a block outside `set` reads a value defined inside, other than through its parameters.
pub fn readOutside(func: *const module_mod.Function, cfg: *const cfg_mod.CfgAnalysis, set: []const ids.BlockId) bool {
    for (cfg.rpo) |r| {
        if (contains(set, @fromBackingInt(r))) continue;
        for (func.blocks.items[r].insts.items) |iid| {
            if (!func.insts.items[iid.toIndex().?].alive) continue;
            if (func.instRichOperands(iid)) |rich| {
                for (rich) |o| if (definedIn(func, o, set)) return true;
            } else if (func.instOperands(iid)) |vals| {
                for (vals) |v| if (definedIn(func, .{ .value = v }, set)) return true;
            }
            switch (func.instExtra(iid) orelse .none) {
                .jump => |e| if (readsLoop(func, e, set)) return true,
                .branch => |x| if (readsLoop(func, x.then_edge, set) or readsLoop(func, x.else_edge, set)) return true,
                .switch_data => |sw| {
                    if (readsLoop(func, sw.default_edge, set)) return true;
                    for (sw.cases.slice(module_mod.SwitchCase, func.switch_cases.items)) |c| if (readsLoop(func, c.edge, set)) return true;
                },
                else => {},
            }
        }
    }
    return false;
}

fn readsLoop(func: *const module_mod.Function, e: module_mod.Edge, set: []const ids.BlockId) bool {
    for (e.args.slice(Operand, func.edge_arg_pool.items)) |o| if (definedIn(func, o, set)) return true;
    return false;
}

/// Replaces the loop of `c.blocks` by its trips in a row.
fn transformBlocks(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, c: Candidate) Error!void {
    const limits = mod.ctx.limits;
    const gpa = mod.ctx.allocator;
    const h = c.header.toIndex().?;
    const br = func.instExtra(terminator(func, c.header).?).?.branch;
    const then_in = contains(c.blocks, br.then_edge.target);
    const first_body = if (then_in) br.then_edge.target else br.else_edge.target;
    // The first trip's values, typed: `entry(init...)`.
    const entry = try func.createBlock(gpa, limits);
    var cur: std.ArrayList(Operand) = .empty;
    defer cur.deinit(allocator);
    for (0..func.blocks.items[h].params.items.len) |k| {
        const ty = va.valueType(func, func.blocks.items[h].params.items[k]);
        try cur.append(allocator, .{ .value = try func.addBlockParam(gpa, entry, ty, &mod.types, limits) });
    }
    var map: std.AutoHashMapUnmanaged(u32, Operand) = .empty;
    defer map.deinit(allocator);
    var ops: std.ArrayList(Operand) = .empty;
    defer ops.deinit(allocator);
    var tys: std.ArrayList(ids.TypeId) = .empty;
    defer tys.deinit(allocator);
    const new = try allocator.alloc(ids.BlockId, c.blocks.len);
    defer allocator.free(new);
    var from = entry; // still without a terminator
    // GVN lets the body read the test of the header, which has one value there.
    const going = func.instResults(func.blocks.items[h].insts.items[0]).?[0];
    const head_term = terminator(func, c.header).?;
    func.workFor(head_term);
    defer func.work_loc = 0;
    var b0: va.Builder = .{ .allocator = gpa, .mod = mod, .func = func, .block = entry };
    const yes: Operand = .{ .value = try b0.constant(types.TypePool.bool_id, .{ .boolean = then_in }) };

    for (0..c.factor) |_| {
        map.clearRetainingCapacity();
        for (func.blocks.items[h].params.items, cur.items) |p, v| try map.put(allocator, @intCast(p.toIndex().?), v);
        try map.put(allocator, @intCast(going.toIndex().?), yes);
        for (c.blocks, new) |b, *nb| {
            nb.* = try func.createBlock(gpa, limits);
            for (0..func.blocks.items[b.toIndex().?].params.items.len) |k| {
                const p = func.blocks.items[b.toIndex().?].params.items[k];
                const q = try func.addBlockParam(gpa, nb.*, va.valueType(func, p), &mod.types, limits);
                try map.put(allocator, @intCast(p.toIndex().?), .{ .value = q });
            }
        }
        const start = for (c.blocks, new) |b, nb| {
            if (ids.BlockId.eql(b, first_body)) break nb;
        } else unreachable;
        var bf: va.Builder = .{ .allocator = gpa, .mod = mod, .func = func, .block = from };
        func.workFor(head_term);
        try bf.jump(start, &.{});
        for (c.blocks, new) |b, nb| {
            var k: usize = 0;
            while (k < func.blocks.items[b.toIndex().?].insts.items.len) : (k += 1) {
                const iid = func.blocks.items[b.toIndex().?].insts.items[k];
                const inst = func.insts.items[iid.toIndex().?];
                if (!inst.alive) continue;
                func.workFor(iid);
                if (ids.BlockId.eql(b, c.body) and iid == terminator(func, b).?) {
                    // The next trip starts with these values; literals get their type first.
                    const n_args = jumpArgs(func, iid, c.header).?.len;
                    cur.clearRetainingCapacity();
                    for (0..n_args) |a| {
                        const o = mapOperand(&map, jumpArgs(func, iid, c.header).?[a]);
                        const ty = va.valueType(func, func.blocks.items[h].params.items[a]);
                        var bn: va.Builder = .{ .allocator = gpa, .mod = mod, .func = func, .block = nb };
                        try cur.append(allocator, if (o == .literal) .{ .value = try bn.constant(ty, o.literal) } else o);
                    }
                    from = nb;
                    continue;
                }
                ops.clearRetainingCapacity();
                if (func.instRichOperands(iid)) |rich| {
                    for (rich) |o| try ops.append(allocator, mapOperand(&map, o));
                } else if (func.instOperands(iid)) |vals| {
                    for (vals) |v| try ops.append(allocator, mapOperand(&map, .{ .value = v }));
                }
                tys.clearRetainingCapacity();
                for (func.instResults(iid) orelse &.{}) |r| try tys.append(allocator, va.valueType(func, r));
                const extra: module_mod.InstExtra = switch (func.instExtra(iid) orelse .none) {
                    .jump => |e| .{ .jump = try copyEdge(allocator, gpa, func, e, c.blocks, new, &map) },
                    .branch => |x| .{ .branch = .{
                        .then_edge = try copyEdge(allocator, gpa, func, x.then_edge, c.blocks, new, &map),
                        .else_edge = try copyEdge(allocator, gpa, func, x.else_edge, c.blocks, new, &map),
                    } },
                    .switch_data => |sw| sw: {
                        const cases = try allocator.dupe(module_mod.SwitchCase, sw.cases.slice(module_mod.SwitchCase, func.switch_cases.items));
                        defer allocator.free(cases);
                        for (cases) |*x| x.edge = try copyEdge(allocator, gpa, func, x.edge, c.blocks, new, &map);
                        const default = try copyEdge(allocator, gpa, func, sw.default_edge, c.blocks, new, &map);
                        break :sw .{ .switch_data = .{ .default_edge = default, .cases = try func.appendSwitchCases(gpa, cases) } };
                    },
                    else => |e| e,
                };
                const made = try func.appendRichInst(gpa, nb, inst.opcode, inst.ty, ops.items, tys.items, &.{}, extra, func.spanOf(iid), false, &mod.types, limits);
                for (func.instResults(iid) orelse &.{}, func.instResults(made) orelse &.{}) |o, v| try map.put(allocator, @intCast(o.toIndex().?), .{ .value = v });
            }
        }
    }
    var bl: va.Builder = .{ .allocator = gpa, .mod = mod, .func = func, .block = from };
    func.workFor(head_term);
    try bl.jump(c.header, cur.items);
    const old = func.instExtra(c.pre_term).?.jump;
    func.inst_extras.items[c.pre_term.toIndex().?] = .{ .jump = .{ .target = entry, .args = old.args } };
}

pub fn copyEdge(allocator: std.mem.Allocator, gpa: std.mem.Allocator, func: *module_mod.Function, e: module_mod.Edge, blocks: []const ids.BlockId, new: []const ids.BlockId, map: *const std.AutoHashMapUnmanaged(u32, Operand)) Error!module_mod.Edge {
    const args = try allocator.dupe(Operand, e.args.slice(Operand, func.edge_arg_pool.items));
    defer allocator.free(args);
    for (args) |*o| o.* = mapOperand(map, o.*);
    const target = for (blocks, new) |b, nb| {
        if (ids.BlockId.eql(b, e.target)) break nb;
    } else e.target;
    return .{ .target = target, .args = try func.appendEdgeArgs(gpa, args) };
}

/// Unrolls eligible loops of `func_idx`. Returns the number of loops transformed.
pub fn run(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func_idx: usize,
    opts: Options,
    skip: ?*const SkipSet,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) Error!u32 {
    const func = &mod.functions.items[func_idx];
    if (func.is_declaration) return 0;
    var cfg = try cfg_mod.CfgAnalysis.compute(allocator, func);
    defer cfg.deinit(allocator);
    var li = try loops_mod.LoopInfo.compute(allocator, func, &cfg);
    defer li.deinit(allocator);
    if (li.skipped_irreducible) return 0;
    for (li.loops) |lp| {
        if (lp.latches.len == 1 and (lp.body_blocks.len == 2 or opts.full_trip != 0) and lp.preheader != null) break;
    } else return 0;
    var arena_state: std.heap.ArenaAllocator = .init(allocator);
    defer arena_state.deinit();
    var ud = try use_def_mod.UseDefAnalysis.compute(allocator, func);
    defer ud.deinit(allocator);

    // Candidate loops are disjoint, so one
    // snapshot of the loop forest stays valid while they are rewritten.
    var cands: std.ArrayList(Candidate) = .empty;
    defer cands.deinit(allocator);
    const in_loop = try arena_state.allocator().alloc(bool, func.blocks.items.len);
    for (li.loops) |lp| {
        if (skip) |s| if (s.contains(skipKey(func_idx, lp.header))) continue;
        if (analyze(func, &mod.types, &ud, lp, opts)) |c| {
            if (opts.target) |t| if (!c.full) {
                @memset(in_loop, false);
                in_loop[c.header.toIndex().?] = true;
                in_loop[c.body.toIndex().?] = true;
                if (loop_carry_mod.feedsNextTrip(mod, func, t, &cfg, in_loop, c.header, c.body, c.pre)) continue;
            };
            try cands.append(allocator, c);
        } else if (opts.full_trip != 0) if (try analyzeBlocks(arena_state.allocator(), mod, func, &mod.types, &cfg, &li, lp, opts)) |c| try cands.append(allocator, c);
    }
    // Of nested candidates the inner one stays.
    var kept: usize = 0;
    for (cands.items) |c| {
        const outer = for (cands.items) |o| {
            if (contains(c.blocks, o.header)) break true;
        } else false;
        if (outer) continue;
        cands.items[kept] = c;
        kept += 1;
    }
    cands.shrinkRetainingCapacity(kept);
    var covered: std.ArrayList(loop_vec_mod.FullExit) = .empty;
    defer covered.deinit(allocator);
    var done: u32 = 0;
    for (cands.items) |c| {
        var n_body: u64 = 0;
        for (if (c.blocks.len > 0) c.blocks else &.{c.body}) |b| n_body += func.blocks.items[b.toIndex().?].insts.items.len;
        if (!budget.consumeRewrite(1) or !budget.consumeGrowth(n_body * c.factor + 6)) {
            if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = @fromBackingInt(@intCast(func_idx)), .kind = .budget_exhausted, .reason = "budget exhausted before loop unrolling" });
            break;
        }
        if (c.blocks.len > 0) try transformBlocks(allocator, mod, func, c) else if (try transform(allocator, mod, func, c)) |from|
            try covered.append(allocator, .{ .from = from, .header = c.header, .body = c.body, .guarded = false });
        done += 1;
        if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = @fromBackingInt(@intCast(func_idx)), .kind = .applied, .reason = if (c.full) "unrolled short counted loop completely" else if (c.factor == 4) "unrolled counted loop by 4 with scalar remainder" else "unrolled counted loop by 2 with scalar remainder" });
    }
    try loop_vec_mod.skipScalarLoops(allocator, func, covered.items);
    if (done > 0) _ = mod.bumpRevision();
    return done;
}

const testing = std.testing;

const unroll_fixture =
    \\hir 0.1
    \\module @unroll
    \\func @fsum(%n: isize) -> f64 [cc(c), export] {
    \\entry:
    \\    jump lp(0, -0.0)
    \\lp(%i: isize, %acc: f64):
    \\    %go = icmp.slt %i, %n
    \\    branch %go, body, done(%acc)
    \\body:
    \\    %x = sitofp.f64 %i
    \\    %y = fmul %x, 0.1
    \\    %acc1 = fadd %acc, %y
    \\    %i1 = add %i, 1
    \\    jump lp(%i1, %acc1)
    \\done(%r: f64):
    \\    ret %r
    \\}
    \\func @divs(%n: isize, %z: i32) -> i32 [cc(c), export] {
    \\entry:
    \\    jump lp(0, 1000)
    \\lp(%i: isize, %acc: i32):
    \\    %go = icmp.slt %i, %n
    \\    branch %go, body, done(%acc)
    \\body:
    \\    %t = trunc.i32 %i
    \\    %d = sub %t, %z
    \\    %q = sdiv 100000, %d
    \\    %acc1 = add %acc, %q
    \\    %i1 = add %i, 1
    \\    jump lp(%i1, %acc1)
    \\done(%r: i32):
    \\    ret %r
    \\}
    \\func @prefix(%n: isize) -> i32 [cc(c), export] {
    \\entry:
    \\    %a = stackalloc.i32 40
    \\    %seven = const.i32 7
    \\    store %a, %seven [align(4)]
    \\    jump lp(1)
    \\lp(%i: isize):
    \\    %go = icmp.slt %i, %n
    \\    branch %go, body, done
    \\body:
    \\    %im = sub %i, 1
    \\    %pp = ptrindex.i32 %a, %im
    \\    %pc = ptrindex.i32 %a, %i
    \\    %v = load.i32 %pp [align(4)]
    \\    %w = mul %v, 3
    \\    %w1 = add %w, 1
    \\    store %pc, %w1 [align(4)]
    \\    %i1 = add %i, 1
    \\    jump lp(%i1)
    \\done:
    \\    %nm = sub %n, 1
    \\    %c = icmp.slt %nm, 0
    \\    %ix = select %c, 0, %nm
    \\    %pl = ptrindex.i32 %a, %ix
    \\    %r = load.i32 %pl [align(4)]
    \\    ret %r
    \\}
    \\func @bytes(%lo: i8 [zeroext], %hi: i8 [zeroext]) -> i32 [cc(c), export] {
    \\entry:
    \\    jump lp(%lo, 0)
    \\lp(%i: i8, %acc: i32):
    \\    %go = icmp.ult %i, %hi
    \\    branch %go, body, done(%acc)
    \\body:
    \\    %e = zext.i32 %i
    \\    %m = mul %acc, 31
    \\    %acc1 = add %m, %e
    \\    %i1 = add %i, 1
    \\    jump lp(%i1, %acc1)
    \\done(%r: i32):
    \\    ret %r
    \\}
    \\func @sbytes(%lo: i8 [signext], %hi: i8 [signext]) -> i32 [cc(c), export] {
    \\entry:
    \\    jump lp(%lo, 0)
    \\lp(%i: i8, %acc: i32):
    \\    %go = icmp.slt %i, %hi
    \\    branch %go, body, done(%acc)
    \\body:
    \\    %e = sext.i32 %i
    \\    %m = mul %acc, 31
    \\    %acc1 = add %m, %e
    \\    %i1 = add %i, 1
    \\    jump lp(%i1, %acc1)
    \\done(%r: i32):
    \\    ret %r
    \\}
    \\func @lit(%lo: isize) -> i32 [cc(c), export] {
    \\entry:
    \\    jump lp(%lo, 0)
    \\lp(%i: isize, %acc: i32):
    \\    %go = icmp.slt %i, 10
    \\    branch %go, body, done(%acc)
    \\body:
    \\    %t = trunc.i32 %i
    \\    %m = mul %acc, 7
    \\    %acc1 = add %m, %t
    \\    %i1 = add %i, 1
    \\    jump lp(%i1, %acc1)
    \\done(%r: i32):
    \\    ret %r
    \\}
    \\extern func @ext(%x: i32) -> i32 [cc(c)]
    \\func @calls(%n: isize) -> i32 [cc(c), export] {
    \\entry:
    \\    jump lp(0, 0)
    \\lp(%i: isize, %acc: i32):
    \\    %go = icmp.slt %i, %n
    \\    branch %go, body, done(%acc)
    \\body:
    \\    %r = call @ext(%acc)
    \\    %i1 = add %i, 1
    \\    jump lp(%i1, %r)
    \\done(%s: i32):
    \\    ret %s
    \\}
    \\func @short() -> i32 [cc(c), export] {
    \\entry:
    \\    jump lp(0, 0)
    \\lp(%i: isize, %acc: i32):
    \\    %go = icmp.slt %i, 3
    \\    branch %go, body, done(%acc)
    \\body:
    \\    %t = trunc.i32 %i
    \\    %acc1 = add %acc, %t
    \\    %i1 = add %i, 1
    \\    jump lp(%i1, %acc1)
    \\done(%r: i32):
    \\    ret %r
    \\}
;

fn parseVerified(ctx: anytype, src: []const u8) !module_mod.Module {
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const diag_mod = @import("../core/diag.zig");
    var diags = diag_mod.DiagnosticBag.init(testing.allocator, 32);
    defer diags.deinit();
    var mod = parser.parse(ctx, src, &diags) catch |err| {
        for (diags.items.items) |d| std.debug.print("{s} {s}: {s} @{d}\n", .{ d.code, d.function orelse "-", d.message, if (d.span) |sp| sp.start else 0 });
        return err;
    };
    errdefer mod.deinit();
    verifier.verify(&mod, &diags, .{}) catch |err| {
        for (diags.items.items) |d| std.debug.print("{s} {s}: {s}\n", .{ d.code, d.function orelse "-", d.message });
        return err;
    };
    return mod;
}

fn expectSame(a: anytype, b: anytype) !void {
    try testing.expectEqual(std.meta.activeTag(a.status), std.meta.activeTag(b.status));
    switch (a.status) {
        .returned => |ra| {
            const rb = b.status.returned;
            try testing.expectEqual(ra.len, rb.len);
            for (ra, rb) |x, y| try testing.expect(std.meta.eql(x, y));
        },
        .trapped => |ta| try testing.expectEqualStrings(ta, b.status.trapped),
        else => return error.TestUnexpectedResult,
    }
}

test "H06 unroll: counted loops unroll by 4 with scalar remainder; FP order, traps, memory order and i8 wrap preserved; calls and short loops rejected" {
    const context = @import("../core/context.zig");
    const interp = @import("../interp/interp.zig");
    const verifier = @import("../hir/verifier.zig");
    const diag_mod = @import("../core/diag.zig");
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    const tgt = target_mod.Target.x86_64_linux;

    var base = try parseVerified(&ctx, unroll_fixture);
    defer base.deinit();
    var un = try parseVerified(&ctx, unroll_fixture);
    defer un.deinit();
    var rl = budget_mod.RemarkLog.init(testing.allocator, 64);
    defer rl.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(3);
    var total: u32 = 0;
    for (un.functions.items, 0..) |_, fi| total += try run(testing.allocator, &un, fi, .{}, null, &budget, &rl);
    // fsum, divs, prefix, bytes, sbytes, lit; not `calls` (call in body) nor `short` (3 < 4
    // iterations).
    try testing.expectEqual(@as(u32, 6), total);
    var diags = diag_mod.DiagnosticBag.init(testing.allocator, 32);
    defer diags.deinit();
    verifier.verify(&un, &diags, .{}) catch |err| {
        for (diags.items.items) |d| std.debug.print("{s} {s}: {s}\n", .{ d.code, d.function orelse "-", d.message });
        return err;
    };

    var n: i64 = -2;
    while (n <= 23) : (n += 1) {
        const a1 = [_]interp.RuntimeValue{.{ .isize_val = @bitCast(n) }};
        inline for (.{ "fsum", "prefix" }) |name| {
            var rb = try interp.runFunction(testing.allocator, &base, name, &a1, .{ .target = tgt });
            defer rb.deinit();
            var ru = try interp.runFunction(testing.allocator, &un, name, &a1, .{ .target = tgt });
            defer ru.deinit();
            try expectSame(rb, ru);
            if (n >= 12) try testing.expect(ru.steps_executed < rb.steps_executed);
        }
        // A zero divisor at iteration `z` traps at the same point, after the same earlier work.
        for ([_]i32{ -1, 0, 3, 6, 11 }) |z| {
            const a2 = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .i32_val = @bitCast(z) } };
            var rb = try interp.runFunction(testing.allocator, &base, "divs", &a2, .{ .target = tgt });
            defer rb.deinit();
            var ru = try interp.runFunction(testing.allocator, &un, "divs", &a2, .{ .target = tgt });
            defer ru.deinit();
            try expectSame(rb, ru);
        }
    }
    // Unsigned i8 bounds near the wrap point.
    for ([_]u8{ 0, 1, 200, 250, 251, 252, 253, 254, 255 }) |lo| {
        for ([_]u8{ 0, 3, 7, 250, 253, 254, 255 }) |hi| {
            const a3 = [_]interp.RuntimeValue{ .{ .i8_val = @bitCast(lo) }, .{ .i8_val = @bitCast(hi) } };
            var rb = try interp.runFunction(testing.allocator, &base, "bytes", &a3, .{ .target = tgt });
            defer rb.deinit();
            var ru = try interp.runFunction(testing.allocator, &un, "bytes", &a3, .{ .target = tgt });
            defer ru.deinit();
            try expectSame(rb, ru);
        }
    }
    // Signed i8 bounds: `%hi - 3` saturates to -128 for `%hi <= -126` (the unrolled trip must then
    // never run), and stays exact one step above.
    for ([_]i8{ -128, -127, -126, -125, -124, -1, 0, 3, 120, 123, 124, 126, 127 }) |lo| {
        for ([_]i8{ -128, -127, -126, -125, -124, -121, -1, 0, 1, 4, 5, 124, 126, 127 }) |hi| {
            const a4 = [_]interp.RuntimeValue{ .{ .i8_val = @bitCast(lo) }, .{ .i8_val = @bitCast(hi) } };
            var rb = try interp.runFunction(testing.allocator, &base, "sbytes", &a4, .{ .target = tgt });
            defer rb.deinit();
            var ru = try interp.runFunction(testing.allocator, &un, "sbytes", &a4, .{ .target = tgt });
            defer ru.deinit();
            try expectSame(rb, ru);
        }
    }
    // Literal bound: the limit `10 - 3` is formed from two literals.
    var lo_l: i64 = -9;
    while (lo_l <= 14) : (lo_l += 1) {
        const a5 = [_]interp.RuntimeValue{.{ .isize_val = @bitCast(lo_l) }};
        var rb = try interp.runFunction(testing.allocator, &base, "lit", &a5, .{ .target = tgt });
        defer rb.deinit();
        var ru = try interp.runFunction(testing.allocator, &un, "lit", &a5, .{ .target = tgt });
        defer ru.deinit();
        try expectSame(rb, ru);
    }
    // Guard shape: each unrolled loop computes its limit once (one `sub.saturating`) and its
    // unrolled header is a single compare against it plus the branch.
    var n_sat: u32 = 0;
    var n_guard_hdr: u32 = 0;
    for (un.functions.items) |*f| {
        for (f.insts.items, 0..) |inst, ii| {
            if (!inst.alive) continue;
            const op = va.opcodeOf(f, @fromBackingInt(@intCast(ii))) orelse continue;
            if (op == .sub_saturating_s or op == .sub_saturating_u) {
                n_sat += 1;
                const lim = f.instResults(@fromBackingInt(@intCast(ii))).?[0];
                for (f.blocks.items) |blk| {
                    if (blk.insts.items.len != 2) continue;
                    var gs: [4]Operand = undefined;
                    const gops = va.instOps(f, blk.insts.items[0], &gs) orelse continue;
                    if (gops.len == 2 and gops[1] == .value and ids.ValueId.eql(gops[1].value, lim)) n_guard_hdr += 1;
                }
            }
        }
    }
    // The bound of `lit` is a literal: its limit is the constant 10 - 3 (P6.Z2).
    try testing.expectEqual(@as(u32, 5), n_sat);
    try testing.expectEqual(@as(u32, 5), n_guard_hdr);
    var n_const_hdr: u32 = 0;
    const lit = for (un.functions.items) |*f| {
        if (std.mem.eql(u8, un.symbols.resolve(f.name) orelse "", "lit")) break f;
    } else return error.TestUnexpectedResult;
    for (lit.blocks.items) |blk| {
        if (blk.insts.items.len != 2 or va.opcodeOf(lit, blk.insts.items[0]) != .icmp_slt) continue;
        var gs: [4]Operand = undefined;
        n_const_hdr += @intFromBool(va.constIntOperand(lit, va.instOps(lit, blk.insts.items[0], &gs).?[1]) == 7);
    }
    try testing.expectEqual(@as(u32, 1), n_const_hdr);

    var sb = try interp.runFunction(testing.allocator, &base, "short", &.{}, .{ .target = tgt });
    defer sb.deinit();
    var su = try interp.runFunction(testing.allocator, &un, "short", &.{}, .{ .target = tgt });
    defer su.deinit();
    try expectSame(sb, su);

    var applied: u32 = 0;
    for (rl.items.items) |e| {
        if (std.mem.eql(u8, e.pass_id, pass_id) and e.kind == .applied) applied += 1;
    }
    try testing.expectEqual(@as(u32, 6), applied);
}

test "H06 unroll: size bound halves the factor and rejects large bodies; budget exhaustion is reported" {
    const context = @import("../core/context.zig");
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var m = try parseVerified(&ctx, unroll_fixture);
    defer m.deinit();
    // fsum body has 5 instructions incl. the jump: 4 non-terminators. Bound 8 -> factor 2.
    var budget = budget_mod.WorkBudget.forOptLevel(3);
    var rl = budget_mod.RemarkLog.init(testing.allocator, 64);
    defer rl.deinit();
    try testing.expectEqual(@as(u32, 1), try run(testing.allocator, &m, 0, .{ .max_unrolled_insts = 8 }, null, &budget, &rl));
    try testing.expectEqualStrings("unrolled counted loop by 2 with scalar remainder", rl.items.items[rl.items.items.len - 1].reason);
    var m2 = try parseVerified(&ctx, unroll_fixture);
    defer m2.deinit();
    try testing.expectEqual(@as(u32, 0), try run(testing.allocator, &m2, 0, .{ .max_unrolled_insts = 7 }, null, &budget, null));
    // A skip set entry (vectorized loop epilogue) is honored.
    var skip: SkipSet = .empty;
    defer skip.deinit(testing.allocator);
    const hdr: ids.BlockId = @fromBackingInt(1);
    try skip.put(testing.allocator, skipKey(0, hdr), {});
    try testing.expectEqual(@as(u32, 0), try run(testing.allocator, &m2, 0, .{}, &skip, &budget, null));
    var empty = budget_mod.WorkBudget.forOptLevel(3);
    empty.max_rewrites = 0;
    var rl2 = budget_mod.RemarkLog.init(testing.allocator, 64);
    defer rl2.deinit();
    try testing.expectEqual(@as(u32, 0), try run(testing.allocator, &m2, 0, .{}, null, &empty, &rl2));
    try testing.expectEqual(budget_mod.RemarkKind.budget_exhausted, rl2.items.items[0].kind);
}

test "P6.R8 unroll: a copy of variable length stays in its loop, one of constant length does not hinder" {
    const context = @import("../core/context.zig");
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    inline for (.{ .{ "%n", 0 }, .{ "8", 1 } }) |c| {
        var m = try parseVerified(&ctx, "hir 0.1\nmodule @t\nfunc @f(%a: ptr, %b: ptr, %n: isize) -> void [cc(c), export] {\nentry:\n    jump lp(0)\n" ++
            "lp(%i: isize):\n    %go = icmp.slt %i, %n\n    branch %go, body, done\nbody:\n    %p = ptradd %a, %i\n    memcpy %b, %p, " ++ c[0] ++
            "\n    %i1 = add %i, 1\n    jump lp(%i1)\ndone:\n    ret\n}\n");
        defer m.deinit();
        var budget = budget_mod.WorkBudget.forOptLevel(2);
        try testing.expectEqual(@as(u32, c[1]), try run(testing.allocator, &m, 0, .{ .max_unrolled_insts = 32 }, null, &budget, null));
    }
}

test "P6.R16c unroll: collected values split over the copies, short loops with branches unroll completely" {
    const context = @import("../core/context.zig");
    const interp = @import("../interp/interp.zig");
    const verifier = @import("../hir/verifier.zig");
    const diag_mod = @import("../core/diag.zig");
    const src =
        \\hir 0.1
        \\module @collect
        \\func @both(%n: isize, %k: i64) -> i64 {
        \\entry:
        \\    jump lp(0, 5, 3, 0)
        \\lp(%i: isize, %s: i64, %p: i64, %last: i64):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, b, done
        \\b:
        \\    %x = sext.i64 %i
        \\    %y = xor %x, %k
        \\    %s1 = add %y, %s
        \\    %p1 = mul %p, %y
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %s1, %p1, %y)
        \\done:
        \\    %a = xor %s, %p
        \\    %r = add %a, %last
        \\    ret %r
        \\}
        \\func @read(%n: isize, %k: i64) -> i64 {
        \\entry:
        \\    jump lp(0, 5, 0)
        \\lp(%i: isize, %s: i64, %t: i64):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, b, done
        \\b:
        \\    %s1 = add %s, %k
        \\    %t1 = xor %t, %s1
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %s1, %t1)
        \\done:
        \\    ret %t
        \\}
        \\func @blocks(%n: isize, %k: i64) -> i64 {
        \\entry:
        \\    %m = sext.i64 %n
        \\    jump lp(0, %k)
        \\lp(%i: isize, %s: i64):
        \\    %go = icmp.slt %i, 5
        \\    branch %go, b, done(%s)
        \\b:
        \\    %o = and %s, 1
        \\    %c = icmp.eq %o, 0
        \\    branch %c, even, odd
        \\even:
        \\    %h = lshr %s, 1
        \\    jump next(%h)
        \\odd:
        \\    %w = mul %s, 3
        \\    %q = icmp.sgt %w, %m
        \\    branch %q, done(%w), next(%w)
        \\next(%v: i64):
        \\    %v1 = add %v, 1
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %v1)
        \\done(%r: i64):
        \\    ret %r
        \\}
    ;
    const alloc = testing.allocator;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var base = try parseVerified(&ctx, src);
    defer base.deinit();
    var un = try parseVerified(&ctx, src);
    defer un.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(3);
    var n_params: [2]usize = undefined;
    for (&n_params, 0..) |*w, f| {
        const first = un.functions.items[f].blocks.items.len;
        try testing.expectEqual(@as(u32, 1), try run(alloc, &un, f, .{}, null, &budget, null));
        w.* = un.functions.items[f].blocks.items[first].params.items.len;
    }
    // Two values split over four copies; `%s1` is read by the loop itself, `%t` is not.
    try testing.expectEqual([2]usize{ 4 + 2 * 3, 3 + 3 }, n_params);
    try testing.expectEqual(@as(u32, 1), try run(alloc, &un, 2, .{ .full_trip = 16, .max_unrolled_insts = 128 }, null, &budget, null));
    var diags = diag_mod.DiagnosticBag.init(alloc, 32);
    defer diags.deinit();
    try verifier.verify(&un, &diags, .{});
    var n: i64 = -1;
    while (n <= 14) : (n += 1) for ([_]i64{ 0, 1, 6, 1000003, -7, std.math.minInt(i64) }) |k| {
        const args = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .i64_val = @bitCast(k) } };
        inline for (.{ "both", "read", "blocks" }) |name| {
            var rb = try interp.runFunction(alloc, &base, name, &args, .{ .target = target_mod.Target.x86_64_linux });
            defer rb.deinit();
            var ru = try interp.runFunction(alloc, &un, name, &args, .{ .target = target_mod.Target.x86_64_linux });
            defer ru.deinit();
            try expectSame(rb, ru);
        }
    };
}

test "P6.Z2 unroll: larger steps, and copies that cover a known trip count leave no loop behind" {
    const context = @import("../core/context.zig");
    const interp = @import("../interp/interp.zig");
    const verifier = @import("../hir/verifier.zig");
    const diag_mod = @import("../core/diag.zig");
    const alloc = testing.allocator;
    const Case = struct { ty: []const u8 = "isize", start: []const u8 = "0", bound: []const u8, step: []const u8, done: u32 = 1, gone: bool = false };
    for ([_]Case{
        .{ .bound = "%n", .step = "3" },
        .{ .start = "%n", .bound = "50", .step = "4" },
        .{ .bound = "48", .step = "4", .gone = true },
        .{ .bound = "50", .step = "4" },
        .{ .bound = "32", .step = "1", .gone = true },
        .{ .bound = "33", .step = "1" },
        // Shorter than one trip of four copies.
        .{ .bound = "12", .step = "4", .done = 0 },
        .{ .bound = "%n", .step = "65", .done = 0 },
        .{ .bound = "%n", .step = "-1", .done = 0 },
        // `3 * 64` does not fit.
        .{ .ty = "i8", .bound = "%n", .step = "64", .done = 0 },
    }, 0..) |c, ci| {
        errdefer std.debug.print("case {d}\n", .{ci});
        const src = try std.fmt.allocPrint(alloc,
            \\hir 0.1
            \\module @t
            \\func @f(%n: {0s}, %k: i64) -> i64 {{
            \\entry:
            \\    jump lp({1s}, %k)
            \\lp(%i: {0s}, %s: i64):
            \\    %go = icmp.slt %i, {2s}
            \\    branch %go, b, done
            \\b:
            \\    %m = mul %s, 31
            \\    %c = icmp.eq %i, 8
            \\    %z = booltoint.i64 %c
            \\    %s1 = add %m, %z
            \\    %i1 = add %i, {3s}
            \\    jump lp(%i1, %s1)
            \\done:
            \\    ret %s
            \\}}
        , .{ c.ty, c.start, c.bound, c.step });
        defer alloc.free(src);
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var base = try parseVerified(&ctx, src);
        defer base.deinit();
        var un = try parseVerified(&ctx, src);
        defer un.deinit();
        var budget = budget_mod.WorkBudget.forOptLevel(3);
        try testing.expectEqual(c.done, try run(alloc, &un, 0, .{}, null, &budget, null));
        if (c.done == 0) continue;
        try testing.expectEqual(!c.gone, un.functions.items[0].blocks.items[1].alive);
        var diags = diag_mod.DiagnosticBag.init(alloc, 32);
        defer diags.deinit();
        try verifier.verify(&un, &diags, .{});
        for ([_]i64{ std.math.minInt(i64), -5, 0, 1, 11, 12, 13, 24, 37, 38, 39, 50, 51 }) |n| {
            if (n < -5 and c.start[0] == '%') continue;
            const args = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .i64_val = 7 } };
            var rb = try interp.runFunction(alloc, &base, "f", &args, .{ .target = target_mod.Target.x86_64_linux });
            defer rb.deinit();
            var ru = try interp.runFunction(alloc, &un, "f", &args, .{ .target = target_mod.Target.x86_64_linux });
            defer ru.deinit();
            try expectSame(rb, ru);
        }
    }
}

test "P6.Z3 a loop with several blocks whose body reads the test of the header unrolls completely" {
    const context = @import("../core/context.zig");
    const interp = @import("../interp/interp.zig");
    const verifier = @import("../hir/verifier.zig");
    const diag_mod = @import("../core/diag.zig");
    const src =
        \\hir 0.1
        \\module @m
        \\func @f(%k: i64) -> i64 {
        \\entry:
        \\    jump h(4, %k)
        \\h(%i: i64, %s: i64):
        \\    %go = icmp.slt %i, 12
        \\    branch %go, body, done
        \\body:
        \\    %x = mul %s, 31
        \\    %z = booltoint.i64 %go
        \\    %y = add %x, %z
        \\    %c = icmp.slt %y, 0
        \\    branch %c, t, l(%y)
        \\t:
        \\    %w = xor %y, %i
        \\    branch %go, l(%w), l(%k)
        \\l(%v: i64):
        \\    %i1 = add %i, 1
        \\    jump h(%i1, %v)
        \\done:
        \\    ret %s
        \\}
    ;
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var base = try parseVerified(&ctx, src);
    defer base.deinit();
    var un = try parseVerified(&ctx, src);
    defer un.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(3);
    try testing.expectEqual(@as(u32, 1), try run(testing.allocator, &un, 0, .{ .full_trip = 16, .max_unrolled_insts = 256 }, null, &budget, null));
    var diags = diag_mod.DiagnosticBag.init(testing.allocator, 8);
    defer diags.deinit();
    try verifier.verify(&un, &diags, .{});
    for ([_]i64{ 0, 1, -1, -77, std.math.minInt(i64), 123456789012345 }) |k| {
        const args = [_]interp.RuntimeValue{.{ .i64_val = @bitCast(k) }};
        var a = try interp.runFunction(testing.allocator, &base, "f", &args, .{ .target = target_mod.Target.x86_64_linux });
        defer a.deinit();
        var b = try interp.runFunction(testing.allocator, &un, "f", &args, .{ .target = target_mod.Target.x86_64_linux });
        defer b.deinit();
        try testing.expectEqual(a.status.returned[0].i64_val, b.status.returned[0].i64_val);
    }
}

test "P6.V1 partial unrolling leaves loops alone whose trips read what the previous one wrote" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    // Per case: element type, operation, address of the load, unrolled with the check.
    const text =
        \\hir 0.1
        \\module @m
        \\func @f(%a: ptr, %x: {0s}, %n: isize) -> void {{
        \\entry:
        \\    jump lp(1)
        \\lp(%i: isize):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %j = sub %i, {2s}
        \\    %p = ptrindex.{0s} %a, {3s}
        \\    %v = load.{0s} %p [align(4)]
        \\    %w = {1s} %v, %x
        \\    %q = ptrindex.{0s} %a, {4s}
        \\    store %q, %w [align(4)]
        \\    %i1 = add %i, 1
        \\    jump lp(%i1)
        \\done:
        \\    ret
        \\}}
    ;
    const alloc = testing.allocator;
    inline for (.{
        .{ "f32", "fmul", "1", "%j", "%i", false }, // the value of the trip before
        .{ "f32", "fmul", "2", "%j", "%i", true }, // of the one before that
        .{ "f32", "fmul", "1", "%i", "%i", true }, // no trip waits
        .{ "i32", "add", "1", "%j", "%i", true }, // a short wait
        .{ "i32", "add", "1", "0", "0", false }, // one cell for all trips
    }) |c| {
        const src = std.fmt.comptimePrint(text, .{ c[0], c[1], c[2], c[3], c[4] });
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 16);
        defer diags.deinit();
        for ([_]?target_mod.Target{ null, .x86_64_linux }) |target| {
            var mod = try parser.parse(&ctx, src, &diags);
            defer mod.deinit();
            try verifier.verify(&mod, &diags, .{});
            var budget = budget_mod.WorkBudget.forOptLevel(3);
            const n = try run(alloc, &mod, 0, .{ .target = target }, null, &budget, null);
            try testing.expectEqual(@as(u32, @intFromBool(c[5] or target == null)), n);
            try verifier.verify(&mod, &diags, .{});
        }
    }
}

test "P6.V2 short loops with a call and values read behind an early exit unroll completely" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const text =
        \\hir 0.1
        \\module @m
        \\func @g(%x: i32) -> i32 {
        \\entry:
        \\    %r = mul %x, %x
        \\    ret %r
        \\}
        \\func @f(%m: i32) -> i32 {
        \\entry:
        \\    jump lp(0, 0)
        \\lp(%i: i32, %s: i32):
        \\    %go = icmp.slt %i, 4
        \\    branch %go, body, done(%s)
        \\body:
        \\    %b = and %m, %i
        \\    %z = icmp.eq %b, 0
        \\    branch %z, take, next(%s)
        \\take:
        \\    %c = call @g(%i)
        \\    %t = add %s, %c
        \\    %big = icmp.sgt %t, 9
        \\    branch %big, out, next(%t)
        \\next(%s1: i32):
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %s1)
        \\out:
        \\    %u = add %t, %c
        \\    ret %u
        \\done(%r: i32):
        \\    ret %r
        \\}
    ;
    const alloc = testing.allocator;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, text, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    var budget = budget_mod.WorkBudget.forOptLevel(3);
    try testing.expectEqual(@as(u32, 1), try run(alloc, &mod, 1, .{ .full_trip = 9, .full_calls = true, .max_unrolled_insts = 144 }, null, &budget, null));
    try verifier.verify(&mod, &diags, .{});
    // Four copies, and the loop behind them whose test is false by then (removed afterwards).
    var calls: usize = 0;
    const func = &mod.functions.items[1];
    var cfg = try cfg_mod.CfgAnalysis.compute(alloc, func);
    defer cfg.deinit(alloc);
    for (cfg.rpo) |r| {
        for (func.blocks.items[r].insts.items) |iid| calls += @intFromBool(func.insts.items[iid.toIndex().?].alive and va.opcodeOf(func, iid) == .call);
    }
    try testing.expectEqual(@as(usize, 5), calls);
    const interp = @import("../interp/interp.zig");
    var base = try parser.parse(&ctx, text, &diags);
    defer base.deinit();
    try verifier.verify(&base, &diags, .{});
    var early: usize = 0;
    for (0..8) |m| {
        const args = [_]interp.RuntimeValue{.{ .i32_val = @intCast(m) }};
        var want = try interp.runFunction(alloc, &base, "f", &args, .{ .target = .x86_64_linux });
        defer want.deinit();
        var got = try interp.runFunction(alloc, &mod, "f", &args, .{ .target = .x86_64_linux });
        defer got.deinit();
        try testing.expectEqual(want.status.returned[0].i32_val, got.status.returned[0].i32_val);
        early += @intFromBool(want.status.returned[0].i32_val > 9);
    }
    try testing.expect(early > 0 and early < 8);
}

test "P6.V2 trips of short loops: every compare, both directions, and what does not fit" {
    const E = struct { opcodes.Opcode, bool, i64, i64, i64, ?u32 };
    for ([_]E{
        .{ .icmp_slt, true, 0, 9, 1, 9 },
        .{ .icmp_slt, true, 1000, 1009, 1, 9 },
        .{ .icmp_slt, true, 0, 17, 1, null },
        .{ .icmp_slt, true, 3, 3, 1, null },
        .{ .icmp_sge, true, 7, 0, -1, 8 },
        .{ .icmp_slt, false, 7, 0, -1, 8 },
        .{ .icmp_sgt, true, 8, 0, -3, 3 },
        .{ .icmp_ne, true, 6, 0, -2, 3 },
        .{ .icmp_ne, true, 5, 0, -2, null }, // never meets the bound in range
        .{ .icmp_eq, false, 0, 4, 1, 4 },
        .{ .icmp_uge, true, 3, 0, -1, null }, // below zero there is no end
        .{ .icmp_ugt, true, 3, 0, -1, 3 },
        .{ .icmp_ult, true, -1, 5, 1, null },
        .{ .icmp_sle, true, 120, 127, 1, null },
        .{ .icmp_sge, true, 5, 0, 0, null },
        .{ .fcmp_olt, true, 0, 5, 1, null },
    }) |e| try testing.expectEqual(e[5], tripsOf(e[0], e[1], e[2], e[3], e[4], 16));
}

test "P6.V2 a short loop that counts down around another loop unrolls completely" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    const text =
        \\hir 0.1
        \\module @m
        \\func @f(%m: i32) -> i32 {
        \\entry:
        \\    jump lp(7, %m)
        \\lp(%i: i32, %s: i32):
        \\    %end = icmp.slt %i, 0
        \\    branch %end, done(%s), body
        \\body:
        \\    jump in(%s, 0)
        \\in(%a: i32, %k: i32):
        \\    %b = mul %a, 3
        \\    %c = add %b, %i
        \\    %d = and %c, 1023
        \\    %k1 = add %k, 1
        \\    %e = icmp.sgt %d, 300
        \\    branch %e, in(%d, %k1), next
        \\next:
        \\    %t = add %d, %k1
        \\    %i1 = sub %i, 1
        \\    jump lp(%i1, %t)
        \\done(%r: i32):
        \\    ret %r
        \\}
    ;
    const alloc = testing.allocator;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var base = try parser.parse(&ctx, text, &diags);
    defer base.deinit();
    try verifier.verify(&base, &diags, .{});
    for ([_]bool{ false, true }) |on| {
        var mod = try parser.parse(&ctx, text, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var budget = budget_mod.WorkBudget.forOptLevel(3);
        try testing.expectEqual(@as(u32, @intFromBool(on)), try run(alloc, &mod, 0, .{ .full_trip = 16, .full_calls = on, .max_unrolled_insts = 160 }, null, &budget, null));
        try verifier.verify(&mod, &diags, .{});
        for (0..40) |m| {
            const args = [_]interp.RuntimeValue{.{ .i32_val = @intCast(m * 37) }};
            var want = try interp.runFunction(alloc, &base, "f", &args, .{ .target = .x86_64_linux });
            defer want.deinit();
            var got = try interp.runFunction(alloc, &mod, "f", &args, .{ .target = .x86_64_linux });
            defer got.deinit();
            try testing.expectEqual(want.status.returned[0].i32_val, got.status.returned[0].i32_val);
        }
    }
}

test "P6.V3 larger loops unroll completely when their counter decides a branch" {
    const context = @import("../core/context.zig");
    const interp = @import("../interp/interp.zig");
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%x: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    jump lp(%x, 0)
        \\lp(%s: i64, %i: isize):
        \\    %go = icmp.slt %i, 12
        \\    branch %go, body, done
        \\body:
        \\    %m = and %i, 3
        \\    %c = COND
        \\    branch %c, odd, even
        \\odd:
        \\    %a = mul %s, 31
        \\    %b = add %a, 7
        \\    %d = xor %b, %x
        \\    jump next(%d)
        \\even:
        \\    %e = rotl %s, 13
        \\    %g = sub %e, 5
        \\    jump next(%g)
        \\next(%s1: i64):
        \\    %i1 = add %i, 1
        \\    jump lp(%s1, %i1)
        \\done:
        \\    ret %s
        \\}
    ;
    const Case = struct { cond: []const u8, limit: u32, unrolls: bool };
    // 12 trips of 4 instructions, 3 of them also through `odd` (3 more), 9 through `even` (2 more): 75.
    for ([_]Case{
        .{ .cond = "icmp.eq %m, 3", .limit = 75, .unrolls = true },
        .{ .cond = "icmp.eq %m, 3", .limit = 74, .unrolls = false },
        .{ .cond = "icmp.eq %m, 3", .limit = 0, .unrolls = false },
        // The same way in every trip, and a branch the data decides.
        .{ .cond = "icmp.slt %i, 99", .limit = 1000, .unrolls = false },
        .{ .cond = "icmp.eq %s, 3", .limit = 1000, .unrolls = false },
    }) |c| {
        errdefer std.debug.print("{s} {d}\n", .{ c.cond, c.limit });
        const text = try std.mem.replaceOwned(u8, testing.allocator, src, "COND", c.cond);
        defer testing.allocator.free(text);
        var base = try parseVerified(&ctx, text);
        defer base.deinit();
        var mod = try parseVerified(&ctx, text);
        defer mod.deinit();
        var budget = budget_mod.WorkBudget.forOptLevel(3);
        const n = try run(testing.allocator, &mod, 0, .{ .full_trip = 16, .full_calls = true, .max_unrolled_insts = 20, .max_decided_insts = c.limit }, null, &budget, null);
        try testing.expectEqual(@as(u32, @intFromBool(c.unrolls)), n);
        var diags = @import("../core/diag.zig").DiagnosticBag.init(testing.allocator, 4);
        defer diags.deinit();
        try @import("../hir/verifier.zig").verify(&mod, &diags, .{});
        for ([_]u64{ 0, 1 << 63, 0x123456789abcdef }) |x| {
            const args = [_]interp.RuntimeValue{.{ .i64_val = x }};
            var ra = try interp.runFunction(testing.allocator, &base, "f", &args, .{});
            defer ra.deinit();
            var rb = try interp.runFunction(testing.allocator, &mod, "f", &args, .{});
            defer rb.deinit();
            try testing.expect(ra.status == .returned and rb.status == .returned);
            try testing.expect(ra.status.returned[0].eqlBits(rb.status.returned[0]));
        }
    }
}
