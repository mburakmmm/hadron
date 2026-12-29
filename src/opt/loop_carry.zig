//! M05P/P6.R11: values that a loop stores and reads back in its next trip stay in a register.
//!
//!     H(i): %x = load [p + i]; ...; store [p + i + 1], %y; ...; branch %c, H(%i1), X
//!  => pre:  %x0 = load [p + start]
//!     H(i, x): ...; store [p + i + 1], %y; ...; branch %c, H(%i1, %y), X
//!
//! The load and its predecessor in the trace, the store of the previous trip, name the same bytes:
//! both addresses are the same linear form of values that do not change in the loop and of header
//! parameters that advance by constants, and their constants differ by exactly one step. No other
//! write of the loop between the two touches those bytes. A step of 0 is a cell that every trip
//! updates (P6.R14: `*p += x`). The first trip's load moves in front of the loop. It may do so
//! because the header always runs, nothing in front of the load there has a defined trap, and the
//! stores in front of it write other bytes; an access outside its object has no defined behavior
//! (HIR §6), so the order of plain accesses to different bytes is free. The store stays.
//!
//! P6.R16d: two parts of one object, `p + i` and `p + n + i`, are apart when the loop runs only for
//! an `n` above some constant. Offsets count as mathematical integers here: one that leaves the
//! object makes the access undefined.
//!
//! A load behind a store of the same bytes in the same block takes the stored value directly
//! (copies of an unrolled body).
//!
//! Runs after rotation: the header then holds the loop body.
const std = @import("std");
const opcodes = @import("../hir/opcodes.zig");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const layout_mod = @import("../target/layout.zig");
const cfg_mod = @import("cfg.zig");
const loops_mod = @import("loops.zig");
const lsr = @import("lsr.zig");
const va = @import("vec_analysis.zig");
const alias_mod = @import("alias.zig");
const effects_mod = @import("effects.zig");
const use_def_mod = @import("use_def.zig");
const analysis_mod = @import("analysis_manager.zig");
const budget_mod = @import("budget.zig");

const Operand = module_mod.Operand;
const V = ids.ValueId;

pub const pass_id = "O2-CARRY";

/// Each carried value occupies a register for the whole loop.
const max_carried = 8;
const max_accesses = 64;

/// `base + aff` bytes. The terms of `aff` are values from outside the loop or header parameters.
const Addr = struct { base: V, aff: lsr.Affine };

const Access = struct { inst: ids.InstId, block: ids.BlockId, pos: u32, addr: ?Addr, size: u64 };

const Loop = struct {
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    target: target_mod.Target,
    in_loop: []const bool,
    header: ids.BlockId,
    params: []const V,
    latch_args: []const Operand,
    cfg: *const cfg_mod.CfgAnalysis,
    /// The block that enters the loop.
    outside: ids.BlockId,
    nodes: u32 = 0,

    fn isTerm(l: *const Loop, v: V) bool {
        return switch (l.func.values.items[v.toIndex().?].def) {
            .func_param => true,
            .block_param => |bp| !l.in_loop[bp.block.toIndex().?] or ids.BlockId.eql(bp.block, l.header),
            .inst_result => |ir| !l.in_loop[l.func.insts.items[ir.inst.toIndex().?].block.toIndex().?],
        };
    }

    fn index(l: *Loop, o: Operand) ?lsr.Affine {
        l.nodes += 1;
        if (l.nodes > 64) return null;
        const v = switch (o) {
            .literal => |lit| return if (lit == .int) .{ .c = @bitCast(std.math.cast(i64, lit.int) orelse return null) } else null,
            .value => |v| v,
        };
        if (va.constIntOperand(l.func, o)) |k| return .{ .c = @bitCast(k) };
        if (!ids.TypeId.eql(va.valueType(l.func, v), types.TypePool.isize_id)) return null;
        if (l.isTerm(v)) {
            var a: lsr.Affine = .{};
            _ = a.addTerm(v, 1);
            return a;
        }
        const vd = l.func.values.items[v.toIndex().?];
        if (vd.def != .inst_result) return null;
        var scratch: [4]Operand = undefined;
        const ops = va.instOps(l.func, vd.def.inst_result.inst, &scratch) orelse return null;
        const op = va.opcodeOf(l.func, vd.def.inst_result.inst) orelse return null;
        switch (op) {
            .add, .sub, .mul, .shl => {},
            else => return null,
        }
        const a = l.index(ops[0]) orelse return null;
        const b = l.index(ops[1]) orelse return null;
        return switch (op) {
            .add => lsr.Affine.combine(a, b, 1),
            .sub => lsr.Affine.combine(a, b, @bitCast(@as(i64, -1))),
            .mul => if (b.isConst()) a.scale(b.c) else if (a.isConst()) b.scale(a.c) else null,
            else => if (b.isConst() and b.c < 64) a.scale(@as(u64, 1) << @intCast(b.c)) else null,
        };
    }

    fn address(l: *Loop, start: V) ?Addr {
        var v = start;
        var aff: lsr.Affine = .{};
        l.nodes = 0;
        while (!l.isTerm(v)) {
            l.nodes += 1;
            if (l.nodes > 64) return null;
            const vd = l.func.values.items[v.toIndex().?];
            if (vd.def != .inst_result) return null;
            const iid = vd.def.inst_result.inst;
            var scratch: [4]Operand = undefined;
            const ops = va.instOps(l.func, iid, &scratch) orelse return null;
            const size: u64 = switch (va.opcodeOf(l.func, iid) orelse return null) {
                .ptradd => 1,
                .ptrindex => lsr.allocStride(l.mod, l.target, l.func.insts.items[iid.toIndex().?].ty) orelse return null,
                else => return null,
            };
            if (ops[0] != .value) return null;
            const off = l.index(ops[1]) orelse return null;
            aff = lsr.Affine.combine(aff, off.scale(size), 1) orelse return null;
            v = ops[0].value;
        }
        return .{ .base = v, .aff = aff };
    }

    /// The offset at which `base` lies behind the pointer it was computed from outside the loop.
    fn behind(l: *const Loop, base: V) Addr {
        var r: Addr = .{ .base = base, .aff = .{} };
        for (0..4) |_| {
            const iid = va.defInst(l.func, r.base) orelse break;
            var scratch: [4]Operand = undefined;
            const size: u64 = switch (va.opcodeOf(l.func, iid) orelse break) {
                .ptradd => 1,
                .ptrindex => lsr.allocStride(l.mod, l.target, l.func.insts.items[iid.toIndex().?].ty) orelse break,
                else => break,
            };
            const ops = va.instOps(l.func, iid, &scratch) orelse break;
            if (ops[0] != .value) break;
            const p = ops[0].value;
            // `n + c` that wraps is an offset no object has; `n * k` may wrap to a small one.
            var at = ops[1];
            var aff = r.aff;
            for (0..3) |_| {
                if (at != .value) break;
                const d = va.defInst(l.func, at.value) orelse break;
                const op = va.opcodeOf(l.func, d) orelse break;
                if (op != .add and op != .sub) break;
                const t = va.instOps(l.func, d, &scratch) orelse break;
                const c: u64 = @bitCast(va.constIntOperand(l.func, t[1]) orelse break);
                aff.c = if (op == .add) aff.c +% c *% size else aff.c -% c *% size;
                at = t[0];
            }
            if (va.constIntOperand(l.func, at)) |c|
                aff.c +%= @as(u64, @bitCast(c)) *% size
            else if (at != .value or !aff.addTerm(at.value, size)) break;
            r = .{ .base = p, .aff = aff };
        }
        return r;
    }

    /// The number `o` is, also as a parameter of a block with one way in (the test in front of a
    /// rotated loop has the loop's first values as parameters).
    fn constant(l: *const Loop, o: Operand) ?i64 {
        if (va.constIntOperand(l.func, o)) |c| return c;
        if (o != .value) return null;
        const def = l.func.values.items[o.value.toIndex().?].def;
        if (def != .block_param) return null;
        const b = def.block_param.block;
        const preds = l.cfg.preds(b);
        if (preds.len != 1) return null;
        const args = lsr.edgeArgs(l.func, @fromBackingInt(preds[0]), b) orelse return null;
        for (l.func.blocks.items[b.toIndex().?].params.items, args) |p, a| {
            if (ids.ValueId.eql(p, o.value)) return va.constIntOperand(l.func, a);
        }
        return null;
    }

    /// A number that `v`, a value from outside, is never below when the loop runs.
    fn atLeast(l: *const Loop, v: V) ?i64 {
        var best: ?i64 = null;
        var from = l.outside;
        var to = l.header;
        for (0..4) |_| {
            const insts = l.func.blocks.items[from.toIndex().?].insts.items;
            const extra = if (insts.len > 0) l.func.instExtra(insts[insts.len - 1]) orelse .none else .none;
            if (extra == .branch and !ids.BlockId.eql(extra.branch.then_edge.target, extra.branch.else_edge.target)) {
                if (floorOf(l, insts[insts.len - 1], v, ids.BlockId.eql(extra.branch.then_edge.target, to))) |m| best = @max(best orelse m, m);
            }
            const preds = l.cfg.preds(from);
            if (preds.len != 1) break;
            to = from;
            from = @fromBackingInt(preds[0]);
        }
        return best;
    }

    /// What the parameter `v` gains per trip; 0 for a value from outside the loop.
    fn stepOf(l: *Loop, v: V) ?u64 {
        for (l.params, l.latch_args) |p, arg| {
            if (!ids.ValueId.eql(p, v)) continue;
            if (arg != .value) return null;
            l.nodes = 0;
            const n: lsr.Affine = if (ids.TypeId.eql(va.valueType(l.func, v), types.TypePool.isize_id)) l.index(arg) orelse return null else blk: {
                const a = l.address(arg.value) orelse return null;
                var r = a.aff;
                if (!r.addTerm(a.base, 1)) return null;
                break :blk r;
            };
            if (n.n != 1 or n.coefs[0] != 1 or !ids.ValueId.eql(n.vals[0], v)) return null;
            return n.c;
        }
        return 0;
    }

    /// How far `a` moves per trip.
    fn shift(l: *Loop, a: Addr) ?u64 {
        var s = l.stepOf(a.base) orelse return null;
        for (0..a.aff.n) |j| s +%= a.aff.coefs[j] *% (l.stepOf(a.aff.vals[j]) orelse return null);
        return s;
    }

    fn startOf(l: *const Loop, v: V, start: []const Operand) Operand {
        for (l.params, start) |p, s| if (ids.ValueId.eql(p, v)) return s;
        return .{ .value = v };
    }
};

/// Whether the loop `header`, `body` (one latch, two blocks) reads what its previous trip wrote: such
/// trips wait for each other, and copies of the body (`loop_unroll.zig`) would hide the value from
/// this pass. An integer read from the neighbouring element does not count: the wait is a cycle or
/// two, less than the rest of the trip, which copies do shorten.
pub fn feedsNextTrip(mod: *const module_mod.Module, func: *const module_mod.Function, target: target_mod.Target, cfg: *const cfg_mod.CfgAnalysis, in_loop: []const bool, header: ids.BlockId, body: ids.BlockId, outside: ids.BlockId) bool {
    const latch_args = lsr.edgeArgs(func, body, header) orelse return false;
    var l: Loop = .{ .mod = mod, .func = func, .target = target, .in_loop = in_loop, .header = header, .params = func.blocks.items[header.toIndex().?].params.items, .latch_args = latch_args, .cfg = cfg, .outside = outside };
    const Cell = struct { addr: Addr, ty: ids.TypeId };
    var loads: [16]Cell = undefined;
    var n: usize = 0;
    // A load of the same trip that follows the store takes the value directly, so only loads in
    // front of a store count for a fixed address.
    for (func.blocks.items[body.toIndex().?].insts.items) |iid| {
        const op = va.opcodeOf(func, iid) orelse continue;
        if (op != .load and op != .store) continue;
        const p = alias_mod.AliasAnalysis.instPtrOperand(func, iid, 0) orelse continue;
        const addr = l.address(p) orelse continue;
        if (op == .load) {
            if (n == loads.len) return false;
            loads[n] = .{ .addr = addr, .ty = func.insts.items[iid.toIndex().?].ty };
            n += 1;
            continue;
        }
        const val = alias_mod.AliasAnalysis.instAnyOperand(func, iid, 1) orelse continue;
        if (val != .value) continue;
        for (loads[0..n]) |r| {
            if (!sameBase(r.addr, addr) or !ids.TypeId.eql(r.ty, va.valueType(func, val.value))) continue;
            const move = l.shift(r.addr) orelse continue;
            const float = switch (mod.types.get(r.ty) orelse continue) {
                .f32, .f64 => true,
                else => false,
            };
            if (addr.aff.c -% r.addr.aff.c == move and (float or move == 0)) return true;
        }
    }
    return false;
}

fn sameBase(a: Addr, b: Addr) bool {
    return ids.ValueId.eql(a.base, b.base) and a.aff.sameShape(b.aff);
}

/// The least signed `v` for which the condition of the branch `term` is `holds`.
fn floorOf(l: *const Loop, term: ids.InstId, v: V, holds: bool) ?i64 {
    const func = l.func;
    var buf: [4]Operand = undefined;
    const cond = (va.instOps(func, term, &buf) orelse return null)[0];
    if (cond != .value) return null;
    const cmp = va.defInst(func, cond.value) orelse return null;
    const ops = va.instOps(func, cmp, &buf) orelse return null;
    if (ops.len != 2) return null;
    const over = [2]?i64{ aboveOf(func, ops[0], v), aboveOf(func, ops[1], v) };
    const left = over[0] != null;
    if (!left and over[1] == null) return null;
    const c = l.constant(ops[if (left) 1 else 0]) orelse return null;
    // `v > c` or `v >= c`, as the edge says it.
    const strict = switch (va.opcodeOf(func, cmp) orelse return null) {
        .icmp_sgt => if (left == holds) left else return null,
        .icmp_sge => if (left == holds) !left else return null,
        .icmp_slt => if (left != holds) !left else return null,
        .icmp_sle => if (left != holds) left else return null,
        else => return null,
    };
    if (c == std.math.minInt(i64)) return null;
    const m = std.math.add(i64, c, if (left) over[0].? else over[1].?) catch return null;
    return if (strict) std.math.add(i64, m, 1) catch null else m;
}

/// How much `v` is above `o`: 0 for `v` itself, `k` for `sub.saturating %v, k`, the limit of an
/// unrolled loop. That one saturates only at the smallest number, which is above nothing.
fn aboveOf(func: *const module_mod.Function, o: Operand, v: V) ?i64 {
    if (o != .value) return null;
    if (ids.ValueId.eql(o.value, v)) return 0;
    const d = va.defInst(func, o.value) orelse return null;
    if (va.opcodeOf(func, d) != .sub_saturating_s) return null;
    var buf: [4]Operand = undefined;
    const ops = va.instOps(func, d, &buf) orelse return null;
    if (ops[0] != .value or !ids.ValueId.eql(ops[0].value, v)) return null;
    const k = va.constIntOperand(func, ops[1]) orelse return null;
    return if (k >= 0) k else null;
}

const Pick = struct { load: ids.InstId, store: ids.InstId, addr: Addr, carried: bool };

fn attrsOf(func: *const module_mod.Function, iid: ids.InstId) module_mod.MemAttrs {
    return switch (func.instExtra(iid) orelse .none) {
        .mem_attrs => |m| m,
        else => .{},
    };
}

fn known(a: Access) ?u64 {
    return if (a.size == std.math.maxInt(u32)) null else a.size;
}

/// Whether the bytes of `q` stay untouched by `w` in the same trip.
fn disjoint(l: *const Loop, aa: *const alias_mod.AliasAnalysis, q: Access, w: Access) bool {
    if (q.addr != null and w.addr != null and sameBase(q.addr.?, w.addr.?)) {
        const d: i64 = @bitCast(w.addr.?.aff.c -% q.addr.?.aff.c);
        return if (d >= 0) @as(u64, @intCast(d)) >= q.size else @abs(d) >= w.size;
    }
    if (q.addr != null and w.addr != null and apart(l, q, w)) return true;
    // Other forms: only different objects are known to be apart.
    const a = aa.resolveLocation(l.mod, l.func, alias_mod.AliasAnalysis.instPtrOperand(l.func, q.inst, 0) orelse return false, known(q));
    const b = aa.resolveLocation(l.mod, l.func, alias_mod.AliasAnalysis.instPtrOperand(l.func, w.inst, 0) orelse return false, known(w));
    return aa.alias(a, b) == .no_alias;
}

/// `w - q` is `k * n + c` with an `n` that has a lower bound, all of it from the bases.
fn apart(l: *const Loop, q: Access, w: Access) bool {
    const inner = lsr.Affine.combine(w.addr.?.aff, q.addr.?.aff, std.math.maxInt(u64)) orelse return false;
    if (!inner.isConst()) return false;
    const a = l.behind(q.addr.?.base);
    const b = l.behind(w.addr.?.base);
    if (!ids.ValueId.eql(a.base, b.base)) return false;
    const d = lsr.Affine.combine(b.aff, a.aff, std.math.maxInt(u64)) orelse return false;
    if (d.n != 1) return false;
    const m = l.atLeast(d.vals[0]) orelse return false;
    const k: i64 = @bitCast(d.coefs[0]);
    const c: i64 = @bitCast(d.c +% inner.c);
    const least = @as(i128, m) * k + c; // of `w - q`, or with `k` below 0 the most of it
    return if (k > 0) least >= q.size else -least >= w.size;
}

fn find(l: *Loop, cfg: *const cfg_mod.CfgAnalysis, aa: *const alias_mod.AliasAnalysis, latch: ids.BlockId, stores: []const Access, load: Access) ?Pick {
    const addr = load.addr orelse return null;
    const ty = l.func.insts.items[load.inst.toIndex().?].ty;
    const move = l.shift(addr);
    for (stores) |q| {
        const qa = q.addr orelse continue;
        if (!sameBase(addr, qa) or q.size != load.size) continue;
        const val = alias_mod.AliasAnalysis.instAnyOperand(l.func, q.inst, 1) orelse continue;
        if (val != .value or !ids.TypeId.eql(va.valueType(l.func, val.value), ty)) continue;
        if ((attrsOf(l.func, load.inst).align_bytes orelse 1) > (attrsOf(l.func, q.inst).align_bytes orelse 1)) continue;
        const same_block = ids.BlockId.eql(q.block, load.block);
        const d = qa.aff.c -% addr.aff.c;
        if (d == 0 and same_block and q.pos < load.pos) {
            for (stores) |w| {
                if (ids.BlockId.eql(w.block, load.block) and w.pos > q.pos and w.pos < load.pos and !disjoint(l, aa, q, w)) break;
            } else return .{ .load = load.inst, .store = q.inst, .addr = addr, .carried = false };
            continue;
        }
        if (move == null or d != move.?) continue;
        if (!ids.BlockId.eql(load.block, l.header) or !cfg.dominates(q.block, latch)) continue;
        // Writes of the same trip in front of the load, on the first trip as well.
        for (stores) |w| {
            if (ids.BlockId.eql(w.block, load.block) and w.pos < load.pos and !disjoint(l, aa, load, w)) break;
        } else {
            // A write that runs before `q` in each trip is overwritten by it.
            for (stores) |w| {
                if (ids.InstId.eql(w.inst, q.inst)) continue;
                const before = if (ids.BlockId.eql(w.block, q.block)) w.pos < q.pos else cfg.strictlyDominates(w.block, q.block);
                if (!before and !disjoint(l, aa, q, w)) break;
            } else return .{ .load = load.inst, .store = q.inst, .addr = addr, .carried = true };
        }
    }
    return null;
}

fn apply(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, l: *const Loop, pre: ids.BlockId, start: []const Operand, latch: ids.BlockId, p: Pick) module_mod.ModuleError!void {
    const x = func.instResults(p.load).?[0];
    if (!p.carried) {
        _ = use_def_mod.replaceAllUses(func, x, alias_mod.AliasAnalysis.instAnyOperand(func, p.store, 1).?.value);
        return va.eraseInst(func, p.load);
    }
    const isz = types.TypePool.isize_id;
    var b: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = pre, .cursor = func.blocks.items[pre.toIndex().?].insts.items.len - 1 };
    var at = l.startOf(p.addr.base, start);
    var konst = p.addr.aff.c;
    var idx: ?V = null;
    for (0..p.addr.aff.n) |j| {
        const k = p.addr.aff.coefs[j];
        switch (l.startOf(p.addr.aff.vals[j], start)) {
            .literal => |lit| konst +%= k *% @as(u64, @truncate(@as(u128, @bitCast(lit.int)))),
            .value => |v| {
                const t = if (k == 1) v else try b.binop(.mul, .{ .value = v }, .{ .literal = .{ .int = @as(i64, @bitCast(k)) } }, isz);
                idx = if (idx) |i| try b.binop(.add, .{ .value = i }, .{ .value = t }, isz) else t;
            },
        }
    }
    const ptr_ty = va.valueType(func, p.addr.base);
    if (idx) |i| {
        const o: Operand = if (konst == 0) .{ .value = i } else .{ .value = try b.binop(.add, .{ .value = i }, .{ .literal = .{ .int = @as(i64, @bitCast(konst)) } }, isz) };
        at = .{ .value = try b.value(.ptradd, types.TypePool.void_id, &.{ at, o }, ptr_ty, .none) };
    } else if (konst != 0) {
        at = .{ .value = try b.value(.ptradd, types.TypePool.void_id, &.{ at, .{ .literal = .{ .int = @as(i64, @bitCast(konst)) } } }, ptr_ty, .none) };
    }
    const ty = va.valueType(func, x);
    const first = try b.value(.load, ty, &.{at}, ty, func.instExtra(p.load) orelse .none);
    const prm = try func.addBlockParam(allocator, l.header, ty, &mod.types, mod.ctx.limits);
    try lsr.extendEdge(allocator, func, pre, l.header, &.{.{ .value = first }});
    _ = use_def_mod.replaceAllUses(func, x, prm);
    try lsr.extendEdge(allocator, func, latch, l.header, &.{alias_mod.AliasAnalysis.instAnyOperand(func, p.store, 1).?});
    va.eraseInst(func, p.load);
}

/// Whether there is anything to do at all; much cheaper than the loops.
fn loadsAndStores(func: *const module_mod.Function) bool {
    var load = false;
    var store = false;
    for (func.insts.items) |inst| {
        if (!inst.alive) continue;
        if (opcodes.fromId(inst.opcode) == .load) load = true;
        if (opcodes.fromId(inst.opcode) == .store) store = true;
        if (load and store) return true;
    }
    return false;
}

/// Returns the number of removed loads.
pub fn run(
    allocator: std.mem.Allocator,
    am: *analysis_mod.AnalysisManager,
    mod: *module_mod.Module,
    func_id: ids.FuncId,
    target: target_mod.Target,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) module_mod.ModuleError!u32 {
    const func = &mod.functions.items[func_id.toIndex() orelse return error.InvalidFunction];
    if (func.is_declaration or !loadsAndStores(func)) return 0;
    var removed: u32 = 0;
    var first: usize = 0; // loops before this one are finished
    var carried: u32 = 0;
    outer: while (!budget.exhausted) {
        const cfg = try am.getCfg(mod, func_id);
        if (cfg.is_irreducible or !cfg.has_cycle) break;
        var li = try loops_mod.LoopInfo.compute(allocator, func, cfg);
        defer li.deinit(allocator);
        if (li.skipped_irreducible) break;
        const in_loop = try allocator.alloc(bool, cfg.num_blocks);
        defer allocator.free(in_loop);
        while (first < li.loops.len) : ({
            first += 1;
            carried = 0;
        }) {
            const lp = li.loops[first];
            if (lp.latches.len != 1 or carried >= max_carried) continue;
            const hb = lp.header.toIndex().?;
            var loads: [max_accesses]Access = undefined;
            var stores: [max_accesses]Access = undefined;
            var nl: usize = 0;
            var ns: usize = 0;
            var ok = true;
            @memset(in_loop, false);
            for (lp.body_blocks) |bb| in_loop[bb.toIndex().?] = true;
            const latch = lp.latches[0];
            const outside = lp.preheader orelse (loops_mod.uniqueOutsidePred(cfg, lp, in_loop) orelse continue);
            const start = lsr.edgeArgs(func, outside, lp.header) orelse continue;
            const latch_args = lsr.edgeArgs(func, latch, lp.header) orelse continue;
            const params = func.blocks.items[hb].params.items;
            if (start.len != params.len or latch_args.len != params.len) continue;

            var early = true; // nothing in the header so far has a defined trap
            scan: for ([_]bool{ true, false }) |header_pass| for (lp.body_blocks) |bb| {
                if (ids.BlockId.eql(bb, lp.header) != header_pass) continue;
                for (func.blocks.items[bb.toIndex().?].insts.items, 0..) |iid, pos| {
                    const inst = func.insts.items[iid.toIndex().?];
                    if (!inst.alive) continue;
                    const op = va.opcodeOf(func, iid) orelse {
                        ok = false;
                        break :scan;
                    };
                    const eff = effects_mod.classifyInst(func, iid);
                    if (eff.is_volatile or eff.is_atomic or eff.may_not_terminate or (eff.writes_memory and op != .store)) {
                        ok = false;
                        break :scan;
                    }
                    if (op == .load and header_pass) {
                        const size = (layout_mod.layoutOf(target, &mod.types, inst.ty) catch continue).size;
                        if (nl < max_accesses) {
                            // `size` 0 marks a load that may only take a value of its own trip.
                            loads[nl] = .{ .inst = iid, .block = bb, .pos = @intCast(pos), .addr = null, .size = size };
                            if (early) nl += 1;
                        }
                        continue;
                    }
                    if (op == .store) {
                        const val = alias_mod.AliasAnalysis.instAnyOperand(func, iid, 1);
                        if (ns == max_accesses or val == null) {
                            ok = false;
                            break :scan;
                        }
                        const vty = if (val.? == .value) va.valueType(func, val.?.value) else inst.ty;
                        const size = if (val.? == .value) (layout_mod.layoutOf(target, &mod.types, vty) catch null) else null;
                        stores[ns] = .{ .inst = iid, .block = bb, .pos = @intCast(pos), .addr = null, .size = if (size) |s| s.size else std.math.maxInt(u32) };
                        ns += 1;
                    }
                    if (eff.may_trap and op != .store) early = false;
                }
            };
            if (!ok or nl == 0 or ns == 0) continue;
            if (!budget.consumeVisit(nl + ns)) break :outer;
            var l: Loop = .{ .mod = mod, .func = func, .target = target, .in_loop = in_loop, .header = lp.header, .params = params, .latch_args = latch_args, .cfg = cfg, .outside = outside };
            for ([_][]Access{ loads[0..nl], stores[0..ns] }) |list| for (list) |*a| {
                a.addr = if (alias_mod.AliasAnalysis.instPtrOperand(func, a.inst, 0)) |ptr| l.address(ptr) else null;
            };
            // Cheap filter before the alias analysis.
            for (loads[0..nl]) |ld| {
                if (ld.addr == null) continue;
                for (stores[0..ns]) |st| {
                    if (st.addr != null and sameBase(ld.addr.?, st.addr.?)) break;
                } else continue;
                break;
            } else continue;
            var aa = try alias_mod.AliasAnalysis.compute(allocator, mod, func_id, try am.getUseDef(mod, func_id), target);
            defer aa.deinit(allocator);
            const pick = for (loads[0..nl]) |ld| {
                if (find(&l, cfg, &aa, latch, stores[0..ns], ld)) |p| break p;
            } else continue;
            if (!budget.consumeRewrite(1)) break :outer;
            const pre = if (!pick.carried) outside else lp.preheader orelse (try loops_mod.insertPreheader(allocator, mod, func, cfg, lp, in_loop)) orelse continue;
            // `insertPreheader` may move the block list; the header's parameters are read again.
            l.params = func.blocks.items[hb].params.items;
            const keep = try allocator.dupe(Operand, lsr.edgeArgs(func, pre, lp.header) orelse start);
            defer allocator.free(keep);
            try apply(allocator, mod, func, &l, pre, keep, latch, pick);
            _ = mod.bumpRevision();
            removed += 1;
            carried += 1;
            if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = func_id, .kind = .applied, .reason = "stored value kept for the next trip" });
            continue :outer;
        }
        break;
    }
    return removed;
}

test "P6.R11 loop carry: a value stored for the next trip stays in a register, unless something may change it" {
    // The store of a trip writes `ahead` elements after its load; `extra` runs behind it.
    const T = struct { ahead: []const u8, extra: []const u8, removed: u32 };
    for ([_]T{
        .{ .ahead = "1", .extra = "", .removed = 1 },
        .{ .ahead = "2", .extra = "", .removed = 0 }, // two trips later
        .{ .ahead = "1", .extra = "    store %q, %i [align(8)]\n", .removed = 0 }, // may write the same bytes
        .{ .ahead = "1", .extra = "    %e = ptrindex.i64 %p, %i\n    store %e, %n [align(8)]\n", .removed = 1 }, // the loaded element itself
        .{ .ahead = "1", .extra = "    call @g()\n", .removed = 0 },
    }) |t| {
        const src = try std.fmt.allocPrintSentinel(std.testing.allocator,
            \\hir 0.1
            \\module @m
            \\extern func @g() -> void [cc(c)]
            \\func @f(%p: ptr<host>, %q: ptr<host>, %n: isize) -> void {{
            \\entry:
            \\    jump body(0)
            \\body(%i: isize):
            \\    %a = ptrindex.i64 %p, %i
            \\    %x = load.i64 %a [align(8)]
            \\    %y = mul %x, 3
            \\    %j = add %i, {s}
            \\    %b = ptrindex.i64 %p, %j
            \\    store %b, %y [align(8)]
            \\{s}    %i1 = add %i, 1
            \\    %c = icmp.slt %i1, %n
            \\    branch %c, body(%i1), done
            \\done:
            \\    ret
            \\}}
        , .{ t.ahead, t.extra }, 0);
        defer std.testing.allocator.free(src);
        try expectCarried(src, t.removed);
    }
}

test "P6.R14 loop carry: a cell every trip updates stays in a register, also behind stores to other bytes" {
    const T = struct { before: []const u8, after: []const u8 = "", removed: u32 };
    for ([_]T{
        .{ .before = "", .removed = 1 },
        .{ .before = "    %b = ptradd %p, 8\n    store %b, %i [align(8)]\n", .removed = 1 },
        .{ .before = "    %b = ptradd %p, 4\n    store %b, %i [align(4)]\n", .removed = 0 }, // overlaps the cell
        .{ .before = "    store %q, %i [align(8)]\n", .removed = 0 }, // may be the cell
        .{ .before = "    guard %g, overflow\n", .removed = 0 }, // the load must stay behind the trap
        .{ .before = "", .after = "    store %q, %i [align(8)]\n", .removed = 0 },
    }) |t| {
        const src = try std.fmt.allocPrintSentinel(std.testing.allocator,
            \\hir 0.1
            \\module @m
            \\func @f(%p: ptr<host>, %q: ptr<host>, %n: isize) -> void {{
            \\entry:
            \\    %g = icmp.sgt %n, 5
            \\    jump body(0)
            \\body(%i: isize):
            \\{s}    %x = load.i64 %p [align(8)]
            \\    %y = mul %x, 3
            \\    store %p, %y [align(8)]
            \\{s}    %i1 = add %i, 1
            \\    %c = icmp.slt %i1, %n
            \\    branch %c, body(%i1), done
            \\done:
            \\    ret
            \\}}
        , .{ t.before, t.after }, 0);
        defer std.testing.allocator.free(src);
        try expectCarried(src, t.removed);
    }
}

/// Runs the pass on the function of `src` and expects `removed` of the loop's one load to go.
fn expectCarried(src: [:0]const u8, removed: u32) !void {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    {
        var ctx = context.Context.init(std.testing.allocator, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var am = analysis_mod.AnalysisManager.init(std.testing.allocator);
        defer am.deinit();
        var budget = budget_mod.WorkBudget.forOptLevel(2);
        const f: ids.FuncId = for (mod.functions.items, 0..) |*fun, i| {
            if (!fun.is_declaration) break @fromBackingInt(@intCast(i));
        } else unreachable;
        try std.testing.expectEqual(removed, try run(std.testing.allocator, &am, &mod, f, target_mod.Target.x86_64_linux, &budget, null));
        try verifier.verify(&mod, &diags, .{});
        const func = &mod.functions.items[f.toIndex().?];
        const body = func.blocks.items[func.block_order.items[func.block_order.items.len - 2].toIndex().?];
        var loads: u32 = 0;
        for (body.insts.items) |iid| {
            if (func.insts.items[iid.toIndex().?].alive and va.opcodeOf(func, iid) == .load) loads += 1;
        }
        try std.testing.expectEqual(1 - removed, loads);
    }
}

test "P6.R16d loop_carry: parts of one object are apart where the loop's guard bounds their distance" {
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%b: ptr, %n: isize) -> i64 {{
        \\entry:
        \\    %m = {s}
        \\    %t = ptrindex.i64 %b, %m
        \\    %g = icmp.slt {s}, %n
        \\    branch %g, body({s}, 1), done(0)
        \\body(%i: isize, %s: i64):
        \\    %h = sub %i, 1
        \\    %p = ptrindex.i64 %t, %h
        \\    %x = load.i64 %p [align(8)]
        \\    %y = mul %x, 3
        \\    %q = ptrindex.i64 %t, %i
        \\    store %q, %y [align(8)]
        \\    %r = ptrindex.i64 %b, %i
        \\    store %r, %s [align(8)]
        \\    %i1 = add %i, 1
        \\    %c = icmp.slt %i1, %n
        \\    branch %c, body(%i1, %y), done(%y)
        \\done(%z: i64):
        \\    ret %z
        \\}}
    ;
    const Case = struct { index: []const u8, start: []const u8, removed: u32 };
    inline for ([_]Case{
        .{ .index = "add %n, 0", .start = "1", .removed = 1 },
        // `n` is 2 at least: the parts may be one and the same, or not.
        .{ .index = "sub %n, 2", .start = "1", .removed = 0 },
        .{ .index = "sub %n, 1", .start = "1", .removed = 1 },
        .{ .index = "add %n, 0", .start = "-1", .removed = 0 },
        // A product may wrap to a small offset.
        .{ .index = "mul %n, 2", .start = "1", .removed = 0 },
    }) |c| {
        errdefer std.debug.print("{s}, from {s}\n", .{ c.index, c.start });
        const text = std.fmt.comptimePrint(src, .{ c.index, c.start, c.start });
        try expectCarried(text, c.removed);
    }
}
