//! Bounded unrolling of canonical counted scalar loops (H06): O3, and small bodies at O2 (P6.R8).
//!
//! Shape (the same canonical form the loop vectorizer accepts): a preheader `P`, a header `H` that
//! holds exactly `%c = icmp.slt|ult %iv, %n` and `branch %c, B, X(...)`, one body block `B` that
//! ends in `jump H(...)`, a unit-stride induction `%iv' = add %iv, 1` and a loop-invariant bound.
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
const std = @import("std");
const ids = @import("../core/ids.zig");
const module_mod = @import("../hir/module.zig");
const opcodes = @import("../hir/opcodes.zig");
const types = @import("../hir/types.zig");
const cfg_mod = @import("cfg.zig");
const loops_mod = @import("loops.zig");
const use_def_mod = @import("use_def.zig");
const budget_mod = @import("budget.zig");
const va = @import("vec_analysis.zig");

const Operand = module_mod.Operand;

pub const pass_id = "O3-UNROLL";

pub const Options = struct {
    /// Largest unroll factor (2 or 4 are used).
    max_factor: u32 = 4,
    /// `factor * body instructions` stays within this bound.
    max_unrolled_insts: u32 = 64,
    /// Only loops of a known trip count up to this one, replaced by straight code (0 = off).
    full_trip: u32 = 0,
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
    full: bool = false,
};

fn terminator(func: *const module_mod.Function, bid: ids.BlockId) ?ids.InstId {
    const blk = &func.blocks.items[bid.toIndex().?];
    if (!blk.alive or blk.insts.items.len == 0) return null;
    return blk.insts.items[blk.insts.items.len - 1];
}

fn jumpArgs(func: *const module_mod.Function, term: ids.InstId, target: ids.BlockId) ?[]const Operand {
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

    // Unit-stride induction: latch value `add %iv, 1` (either order) defined in the body.
    const la = latch_args[ivk];
    if (la != .value or !inBlock(func, la.value, b)) return null;
    const inc = va.defInst(func, la.value) orelse return null;
    if (va.opcodeOf(func, inc) != .add) return null;
    var is: [4]Operand = undefined;
    const iops = va.instOps(func, inc, &is) orelse return null;
    if (iops.len != 2) return null;
    const one = struct {
        fn f(fc: *const module_mod.Function, o: Operand) bool {
            return (va.constIntOperand(fc, o) orelse return false) == 1;
        }
    }.f;
    const ok_inc = (iops[0] == .value and ids.ValueId.eql(iops[0].value, iv) and one(func, iops[1])) or
        (iops[1] == .value and ids.ValueId.eql(iops[1].value, iv) and one(func, iops[0]));
    if (!ok_inc) return null;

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
        const trip = @as(i128, nc) - ic;
        if (trip < 1 or trip > opts.full_trip or trip * n_body > opts.max_unrolled_insts) return null;
        return .{ .header = h, .body = b, .pre = pre, .pre_term = pre_term, .iv_idx = ivk, .iv_ty = iv_ty, .signed = cmp_op == .icmp_slt, .bound = cmp_ops[1], .factor = @intCast(trip), .full = true };
    }
    var factor = @min(opts.max_factor, 4);
    while (factor >= 2 and factor * n_body > opts.max_unrolled_insts) factor /= 2;
    if (factor < 2) return null;

    // A constant trip count shorter than one unrolled trip gains nothing.
    if (va.constIntOperand(func, pre_args[ivk])) |ic| {
        if (va.constIntOperand(func, cmp_ops[1])) |nc| {
            if (@as(i128, nc) - @as(i128, ic) < factor) return null;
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
    };
}

fn mapOperand(map: *const std.AutoHashMapUnmanaged(u32, Operand), op: Operand) Operand {
    return switch (op) {
        .value => |v| map.get(@intCast(v.toIndex().?)) orelse op,
        .literal => op,
    };
}

fn transform(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, c: Candidate) Error!void {
    const limits = mod.ctx.limits;
    const h = c.header;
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

    if (c.full) {
        // `ub` alone: entered once, from the preheader, straight into the copies.
        try copies(allocator, mod, func, c, uh, param_ops.items, h);
        const old = func.instExtra(c.pre_term).?.jump;
        func.inst_extras.items[c.pre_term.toIndex().?] = .{ .jump = .{ .target = uh, .args = old.args } };
        return;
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
    const lim = try bp.binop(if (c.signed) .sub_saturating_s else .sub_saturating_u, bound, .{ .literal = .{ .int = c.factor - 1 } }, c.iv_ty);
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
    try bh.branch(go, ub, &.{}, h, param_ops.items);

    try copies(allocator, mod, func, c, ub, param_ops.items, uh);

    // The preheader enters the unrolled loop with the original initial values.
    const old = func.instExtra(c.pre_term).?.jump;
    func.inst_extras.items[c.pre_term.toIndex().?] = .{ .jump = .{ .target = uh, .args = old.args } };
}

/// Appends `factor` copies of B to `ub`, the first with the header parameters `first`, and a jump to
/// `to` with the values after the last one.
fn copies(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, c: Candidate, ub: ids.BlockId, first: []const Operand, to: ids.BlockId) Error!void {
    const limits = mod.ctx.limits;
    const h = c.header;
    const b = c.body;
    const n_params = first.len;
    const iv_step = va.defInst(func, jumpArgs(func, terminator(func, b).?, h).?[c.iv_idx].value).?;
    var map: std.AutoHashMapUnmanaged(u32, Operand) = .empty;
    defer map.deinit(allocator);
    var cur: std.ArrayList(Operand) = .empty;
    defer cur.deinit(allocator);
    try cur.appendSlice(allocator, first);
    var ops_buf: std.ArrayList(Operand) = .empty;
    defer ops_buf.deinit(allocator);
    var res_tys: std.ArrayList(ids.TypeId) = .empty;
    defer res_tys.deinit(allocator);

    var u: u32 = 0;
    while (u < c.factor) : (u += 1) {
        map.clearRetainingCapacity();
        for (0..n_params) |k| {
            const p = func.blocks.items[h.toIndex().?].params.items[k];
            try map.put(allocator, @intCast(p.toIndex().?), cur.items[k]);
        }
        const n_body = func.blocks.items[b.toIndex().?].insts.items.len - 1;
        for (0..n_body) |k| {
            const iid = func.blocks.items[b.toIndex().?].insts.items[k];
            const inst = func.insts.items[iid.toIndex().?];
            ops_buf.clearRetainingCapacity();
            if (iid == iv_step and !c.full) {
                // `%iv + k` instead of a chain of k additions: addresses of the copies differ from the
                // first one's by a constant and do not wait for each other.
                try ops_buf.appendSlice(allocator, &.{ first[c.iv_idx], .{ .literal = .{ .int = u + 1 } } });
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
                func.inst_spans.items[iid.toIndex().?],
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
    }
    var bb: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = ub };
    try bb.jump(to, cur.items);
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
    // `analyze` accepts only a header and one body block.
    for (li.loops) |lp| {
        if (lp.latches.len == 1 and lp.body_blocks.len == 2 and lp.preheader != null) break;
    } else return 0;
    var ud = try use_def_mod.UseDefAnalysis.compute(allocator, func);
    defer ud.deinit(allocator);

    // Candidate loops are disjoint (each has exactly a header and one body block), so one
    // snapshot of the loop forest stays valid while they are rewritten.
    var cands: std.ArrayList(Candidate) = .empty;
    defer cands.deinit(allocator);
    for (li.loops) |lp| {
        if (skip) |s| if (s.contains(skipKey(func_idx, lp.header))) continue;
        if (analyze(func, &mod.types, &ud, lp, opts)) |c| try cands.append(allocator, c);
    }
    var done: u32 = 0;
    for (cands.items) |c| {
        const n_body: u64 = func.blocks.items[c.body.toIndex().?].insts.items.len;
        if (!budget.consumeRewrite(1) or !budget.consumeGrowth(n_body * c.factor + 6)) {
            if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = @fromBackingInt(@intCast(func_idx)), .kind = .budget_exhausted, .reason = "budget exhausted before loop unrolling" });
            break;
        }
        try transform(allocator, mod, func, c);
        done += 1;
        if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = @fromBackingInt(@intCast(func_idx)), .kind = .applied, .reason = if (c.full) "unrolled short counted loop completely" else if (c.factor == 4) "unrolled counted loop by 4 with scalar remainder" else "unrolled counted loop by 2 with scalar remainder" });
    }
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
    const target_mod = @import("../target/target.zig");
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
    try testing.expectEqual(@as(u32, 6), n_sat);
    try testing.expectEqual(@as(u32, 6), n_guard_hdr);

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
