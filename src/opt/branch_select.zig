//! P6.R7: a branch on loaded data around a few cheap operations becomes `select`s.
//!
//!     x: branch %c, t, f                         x: t's and f's operations
//!     t: ...; jump m(a)              =>             %s = select %c, a, b
//!     f: ...; jump m(b)                             jump m(%s)        (or m's operations)
//!
//! A processor guesses such a branch wrong as often as the data is random, and a wrong guess costs
//! more than running both arms. Conditions:
//!   * the branch and `m` are in the same loop, whose trips would otherwise overlap;
//!   * the arms hold only operations that cannot trap, read or write memory, within a cost limit;
//!   * the condition depends on a load or on a loop value that is not a plain counter: tests of
//!     counters are predicted well;
//!   * no merged value reaches the address of a load in the loop while the condition itself is loaded:
//!     a `select` there makes every trip wait for the loads of the trip before, which a branch
//!     avoids (searches, interpreters, list walks; see `select_branch.zig`);
//!   * a test of a loop value alone counts only with work on both sides: `if (state == 0) ...` in a
//!     scanner is mostly predicted. The larger or smaller of two values is the exception (P6.V2, O2 and
//!     O3): dynamic programming takes several per trip, and each follows the data. Tests of overflow
//!     flags stay branches too: overflow is rare.
//!
//! P6.R16c: a chain of branches that share a target tests once.
//!
//!     x: branch %a, t, y        y: ...; branch %b, t, f        =>    x: ...; branch (%a or %b), t, f
//!
//! `y` has no other way in and only cheap operations. Two compares of one value with constants become
//! one: every such compare holds on one range of the numbers modulo 2^N, and the union of two ranges
//! that touch is a range, `x - lo <=u len`.
//!
//! P6.W1: four tests and more whose numbers are no single range but lie close together (`c == 'a' or
//! c == 'e' or ..`, the characters that end a word) become one lookup, at O2 and O3 (with two or three the branches were faster):
//! `d = x - lo; d <=u hi - lo and (mask >> (d & 63)) & 1`. Not where the chain ends the loop.
//!
//! A longer chain that tests one value for equality with constants, each test leading somewhere of its
//! own (the commands of an interpreter), becomes a `switch`, which the back ends turn into a search or
//! a table (`mir/switch_lower.zig`).
const std = @import("std");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const cfg_mod = @import("cfg.zig");
const loops_mod = @import("loops.zig");
const effects_mod = @import("effects.zig");
const ifc = @import("if_convert.zig");
const va = @import("vec_analysis.zig");
const target_mod = @import("../target/target.zig");
const budget_mod = @import("budget.zig");

const Operand = module_mod.Operand;

pub const Options = struct {
    /// Cost of the operations of both arms and the `select`s.
    max_cost: u32 = 12,
    max_selects: u32 = 3,
    /// Instructions of the innermost loop around the branch.
    max_loop_insts: u32 = 128,
    /// Whether merged values that go around the loop may be compared in it (`CpuModel.select_compared`).
    compared: bool = true,
    /// Take the larger or smaller of two values of the loop even if neither was loaded in this trip.
    extremes: bool = false,
    /// Operations other than tests of a block that joins the branch in front of it, and its tests.
    max_chain_cost: u32 = 3,
    max_chain_tests: u32 = 3,
    /// Tests of one value that make a `switch` (0: never).
    min_switch_cases: u32 = 4,
    /// Tests of one value with one target that make a lookup in a constant of 64 bits (0: never).
    min_mask_tests: u32 = 0,
};

const State = struct {
    allocator: std.mem.Allocator,
    func: *module_mod.Function,
    pool: *const types.TypePool,
    arch: target_mod.Arch,
    opts: Options,
    /// Edges into each block.
    preds: []u32,
    /// The innermost loop of each block, or `no_loop`.
    loop_of: []u32,
    loops: []const loops_mod.NaturalLoop,
    /// The block a merged block's instructions moved to; itself while it stands.
    home: []ids.BlockId,
    /// Values derived from the merged ones (scratch).
    marked: []bool = &.{},
    /// One of them is compared (scratch).
    compared: bool = false,
};
const no_loop = std.math.maxInt(u32);

/// Returns the number of branches replaced.
pub fn run(allocator: std.mem.Allocator, mod: *module_mod.Module, func_idx: usize, target: target_mod.Target, opts: Options, budget: *budget_mod.WorkBudget) module_mod.ModuleError!u32 {
    const func = &mod.functions.items[func_idx];
    var cfg = try cfg_mod.CfgAnalysis.compute(allocator, func);
    defer cfg.deinit(allocator);
    var li = try loops_mod.LoopInfo.compute(allocator, func, &cfg);
    defer li.deinit(allocator);
    if (li.skipped_irreducible or li.loops.len == 0) return 0;

    const n_blocks = func.blocks.items.len;
    const preds = try allocator.alloc(u32, n_blocks);
    defer allocator.free(preds);
    const loop_of = try allocator.alloc(u32, n_blocks);
    defer allocator.free(loop_of);
    @memset(preds, 0);
    @memset(loop_of, no_loop);
    for (li.loops, 0..) |lp, k| for (lp.body_blocks) |b| {
        const at = &loop_of[b.toIndex().?];
        if (at.* == no_loop or li.loops[at.*].body_blocks.len > lp.body_blocks.len) at.* = @intCast(k);
    };
    for (func.block_order.items) |b| {
        if (!cfg.isReachable(b)) continue;
        for (cfg.succs(b)) |s| preds[s] += 1;
        const t = ifc.lastLive(func, b) orelse continue;
        const extra = func.instExtra(t) orelse continue;
        // Both edges to one block: one entry in `succs`, but never an arm.
        if (extra == .branch and ids.BlockId.eql(extra.branch.then_edge.target, extra.branch.else_edge.target)) preds[extra.branch.then_edge.target.toIndex().?] += 1;
    }
    const home = try allocator.alloc(ids.BlockId, n_blocks);
    defer allocator.free(home);
    for (home, 0..) |*h, i| h.* = @fromBackingInt(@intCast(i));
    var st: State = .{ .allocator = allocator, .func = func, .pool = &mod.types, .arch = target.arch, .opts = opts, .preds = preds, .loop_of = loop_of, .loops = li.loops, .home = home };
    defer allocator.free(st.marked);

    var n: u32 = 0;
    // From the first test of a chain to the last.
    for (cfg.rpo) |b| {
        if (!budget.consumeVisit(1)) break;
        if (!try toSwitch(mod, &st, @fromBackingInt(b))) continue;
        n += 1;
        if (!budget.consumeRewrite(1)) break;
    }
    // P6.V2: tests that can join do so before one of them becomes a select: `'A' <= c and c <= 'Z'`
    // is one compare. O1 joins only on the way below.
    if (opts.min_mask_tests > 0) {
        // Ranges first: both ends of one are a single test then.
        var i = cfg.rpo.len;
        while (i > 0) {
            i -= 1;
            if (!budget.consumeVisit(1)) break;
            while (try joinNext(mod, &st, @fromBackingInt(cfg.rpo[i]), true)) {
                n += 1;
                if (!budget.consumeRewrite(1)) break;
            }
        }
        for (cfg.rpo) |b| {
            if (!budget.consumeVisit(1)) break;
            if (!try toMask(mod, &st, @fromBackingInt(b))) continue;
            n += 1;
            if (!budget.consumeRewrite(1)) break;
        }
    }
    if (opts.extremes) {
        var i = cfg.rpo.len;
        while (i > 0) {
            i -= 1;
            if (!budget.consumeVisit(1)) break;
            while (try joinNext(mod, &st, @fromBackingInt(cfg.rpo[i]), false)) {
                n += 1;
                if (!budget.consumeRewrite(1)) break;
            }
        }
    }
    // Inner branches first: the arms of an outer one are then straight-line code.
    var k = cfg.rpo.len;
    while (k > 0) {
        k -= 1;
        const x: ids.BlockId = @fromBackingInt(cfg.rpo[k]);
        if (!budget.consumeVisit(1)) break;
        while (try joinNext(mod, &st, x, false)) {
            n += 1;
            if (!budget.consumeRewrite(1)) break;
        }
        const p = try plan(&st, x) orelse continue;
        if (!budget.consumeRewrite(1)) break;
        try apply(allocator, mod, &st, x, p);
        n += 1;
    }
    if (n > 0) _ = mod.bumpRevision();
    return n;
}

/// Joins the branch of `x` with the one of the block it alone leads to. True when it did.
fn joinNext(mod: *module_mod.Module, st: *State, x: ids.BlockId, ranges_only: bool) module_mod.ModuleError!bool {
    const func = st.func;
    const gpa = mod.ctx.allocator;
    const lp = st.loop_of[x.toIndex().?];
    if (lp == no_loop or !func.blocks.items[x.toIndex().?].alive) return false;
    const term = ifc.lastLive(func, x) orelse return false;
    const extra = func.instExtra(term) orelse return false;
    if (extra != .branch) return false;
    for ([_]bool{ false, true }) |taken| {
        // `y` on the edge `taken`; the other one goes to `t`.
        const y = (if (taken) extra.branch.then_edge else extra.branch.else_edge).target;
        const t = (if (taken) extra.branch.else_edge else extra.branch.then_edge).target;
        const yi = y.toIndex().?;
        if (st.preds[yi] != 1 or st.loop_of[yi] != lp or ids.BlockId.eql(x, y) or func.blocks.items[yi].params.items.len != 0) continue;
        const yterm = ifc.lastLive(func, y) orelse continue;
        const yextra = func.instExtra(yterm) orelse continue;
        if (yextra != .branch) continue;
        const ye = yextra.branch;
        if (ids.BlockId.eql(ye.then_edge.target, ye.else_edge.target)) continue;
        const y_then = ids.BlockId.eql(ye.then_edge.target, t);
        if (!y_then and !ids.BlockId.eql(ye.else_edge.target, t)) continue;
        const same = for (ifc.edgeArgs(func, term, !taken), ifc.edgeArgs(func, yterm, y_then)) |a, b| {
            if (!va.operandsIdentical(a, b)) break false;
        } else true;
        if (!same) continue;

        var cost: u32 = 0;
        var tests: u32 = 0;
        const cheap = for (func.blocks.items[yi].insts.items) |iid| {
            const inst = func.insts.items[iid.toIndex().?];
            if (!inst.alive or iid == yterm) continue;
            const op = opcodes.fromId(inst.opcode) orelse break false;
            if (!effects_mod.classifyInst(func, iid).isSafeToSpeculate()) break false;
            switch (op) {
                .const_op => {},
                .mul, .sdiv, .udiv, .srem, .urem => break false,
                else => if (isTest(func, iid)) {
                    tests += 1;
                } else {
                    cost += 1;
                },
            }
        } else true;
        if (!cheap or cost > 2 * st.opts.max_chain_cost or tests > 8) continue;

        var buf: [4]Operand = undefined;
        const a = (va.instOps(func, term, &buf) orelse continue)[0];
        const b = (va.instOps(func, yterm, &buf) orelse continue)[0];
        if (a != .value or b != .value) continue;
        var w: Walk = .{ .st = st, .lp = st.loops[lp] };
        w.visit(b, 8);
        if (w.overflow or !(w.loaded or w.varying)) continue;
        // Each condition as a range when it holds for `t`.
        const ra = Range.of(func, st.pool, a.value, !taken);
        const rb = Range.of(func, st.pool, b.value, y_then);
        const joined: ?Range = if (ra != null and rb != null) ra.?.join(rb.?) else null;
        // Tests that joined before are still there, but nothing reads them any more.
        if (joined == null and ranges_only) continue;
        if (joined == null and (cost > st.opts.max_chain_cost or tests > st.opts.max_chain_tests)) continue;
        if (joined == null and !(st.arch == .aarch64 and simpleTest(st, a.value) and simpleTest(st, b.value))) continue;

        func.workFor(ifc.lastLive(func, x).?);
        defer func.work_loc = 0;
        ifc.killTerm(func, x);
        ifc.killTerm(func, y);
        try ifc.rehome(gpa, func, x, y);
        st.home[yi] = x;
        var bld: va.Builder = .{ .allocator = gpa, .mod = mod, .func = func, .block = x };
        var cond: ids.ValueId = undefined;
        var to_t = true;
        if (joined) |r| {
            cond = try r.build(&bld);
        } else {
            // `a or b` leads to `t`; when both lead there by failing, `a and b` leads away from it.
            to_t = !taken or y_then;
            const pa = if (!taken == to_t) a.value else try inverted(func, &bld, a.value);
            const pb = if (y_then == to_t) b.value else try inverted(func, &bld, b.value);
            cond = try bld.binop(if (to_t) .bit_or else .bit_and, .{ .value = pa }, .{ .value = pb }, types.TypePool.bool_id);
        }
        const te = if (y_then) ye.then_edge else ye.else_edge;
        const fe = if (y_then) ye.else_edge else ye.then_edge;
        const edges: module_mod.InstExtra = .{ .branch = if (to_t) .{ .then_edge = te, .else_edge = fe } else .{ .then_edge = fe, .else_edge = te } };
        _ = try func.appendRichInst(gpa, x, opcodes.info(.branch).id, types.TypePool.void_id, &.{.{ .value = cond }}, &.{}, &.{}, edges, func.span, false, &mod.types, mod.ctx.limits);
        st.preds[t.toIndex().?] -= 1;
        return true;
    }
    return false;
}

/// P6.W1: replaces the chain of tests that starts at the end of `x` and leaves for one target by a
/// lookup of the tested value in a constant.
fn toMask(mod: *module_mod.Module, st: *State, x: ids.BlockId) module_mod.ModuleError!bool {
    const func = st.func;
    const lp = st.loop_of[x.toIndex().?];
    if (lp == no_loop or !func.blocks.items[x.toIndex().?].alive) return false;
    const term = ifc.lastLive(func, x) orelse return false;
    const extra = func.instExtra(term) orelse return false;
    if (extra != .branch or ids.BlockId.eql(extra.branch.then_edge.target, extra.branch.else_edge.target)) return false;
    for ([_]bool{ true, false }) |yes| if (try toMaskFor(mod, st, x, lp, term, yes)) return true;
    return false;
}

fn toMaskFor(mod: *module_mod.Module, st: *State, x: ids.BlockId, lp: u32, term: ids.InstId, yes: bool) module_mod.ModuleError!bool {
    const func = st.func;
    const gpa = mod.ctx.allocator;
    const br = func.instExtra(term).?.branch;
    const te = if (yes) br.then_edge else br.else_edge;
    var buf: [4]Operand = undefined;
    const cond = (va.instOps(func, term, &buf) orelse return false)[0];
    if (cond != .value) return false;
    const first = Range.of(func, st.pool, cond.value, yes) orelse return false;
    if (first.lo > first.mask() - first.len) return false;
    // The numbers that lead to the target, as long as 64 bits hold them.
    var sets: [max_mask_tests]Range = undefined;
    var links: [max_mask_tests]ids.BlockId = undefined;
    sets[0] = first;
    var n: usize = 1;
    var rest = if (yes) br.else_edge else br.then_edge;
    var min = first.lo;
    var max = first.lo + first.len;
    if (max - min > 63) return false;
    chain: while (n < sets.len) {
        const y = rest.target;
        const yb = &func.blocks.items[y.toIndex().?];
        if (st.preds[y.toIndex().?] != 1 or st.loop_of[y.toIndex().?] != lp or ids.BlockId.eql(x, y) or yb.params.items.len != 0) break;
        const yterm = ifc.lastLive(func, y) orelse break;
        const yextra = func.instExtra(yterm) orelse break;
        if (yextra != .branch) break;
        const e = yextra.branch;
        if (ids.BlockId.eql(e.then_edge.target, e.else_edge.target)) break;
        const holds = sameEdge(func, e.then_edge, te);
        if (!holds and !sameEdge(func, e.else_edge, te)) break;
        const c = (va.instOps(func, yterm, &buf) orelse break)[0];
        if (c != .value) break;
        const r = Range.of(func, st.pool, c.value, holds) orelse break;
        if (!ids.ValueId.eql(r.x, first.x) or r.bits != first.bits or r.lo > r.mask() - r.len) break;
        const lo = @min(min, r.lo);
        const hi = @max(max, r.lo + r.len);
        if (hi - lo > 63) break;
        var cost: u32 = 0;
        for (yb.insts.items) |iid| {
            const inst = func.insts.items[iid.toIndex().?];
            if (!inst.alive or iid == yterm or opcodes.fromId(inst.opcode) == .const_op or isTest(func, iid)) continue;
            // The subtraction and the widening of a range, dead from here on.
            if (!effects_mod.classifyInst(func, iid).isSafeToSpeculate()) break :chain;
            cost += 1;
        }
        if (cost > 2 * st.opts.max_chain_cost) break;
        min = lo;
        max = hi;
        sets[n] = r;
        links[n] = y;
        n += 1;
        rest = if (holds) e.else_edge else e.then_edge;
    }
    if (st.opts.min_mask_tests == 0 or n < st.opts.min_mask_tests) return false;
    // A test that ends the loop is mostly predicted, and its first compare often decides alone.
    if (st.loop_of[te.target.toIndex().?] != lp or st.loop_of[rest.target.toIndex().?] != lp) return false;
    var w: Walk = .{ .st = st, .lp = st.loops[lp] };
    w.visit(cond, 8);
    if (w.overflow or !(w.loaded or w.varying)) return false;

    // No subtraction where the numbers are small already.
    if (max <= 63) min = 0;
    var bits: u64 = 0;
    for (sets[0..n]) |r| bits |= (@as(u64, std.math.maxInt(u64)) >> @intCast(63 - r.len)) << @intCast(r.lo - min);

    func.workFor(ifc.lastLive(func, x).?);
    defer func.work_loc = 0;
    ifc.killTerm(func, x);
    for (links[1..n]) |y| {
        ifc.killTerm(func, y);
        try ifc.rehome(gpa, func, x, y);
        st.home[y.toIndex().?] = x;
    }
    var b: va.Builder = .{ .allocator = gpa, .mod = mod, .func = func, .block = x };
    const i64_id = types.TypePool.i64_id;
    const bool_id = types.TypePool.bool_id;
    const all: Range = .{ .x = first.x, .ty = i64_id, .bits = 64, .lo = 0, .len = 0 };
    var d: Operand = .{ .value = first.x };
    if (first.bits < 64) d = .{ .value = try b.value(.zext, i64_id, &.{d}, i64_id, .none) };
    if (min != 0) d = .{ .value = try b.binop(.sub, d, all.literal(min), i64_id) };
    const inside = try b.binop(.icmp_ule, d, all.literal(max - min), bool_id);
    const at = try b.binop(.bit_and, d, all.literal(63), i64_id);
    const moved = try b.binop(.lshr, all.literal(bits), .{ .value = at }, i64_id);
    const bit = try b.binop(.bit_and, .{ .value = moved }, all.literal(1), i64_id);
    const set = try b.binop(.icmp_ne, .{ .value = bit }, all.literal(0), bool_id);
    const both = try b.binop(.bit_and, .{ .value = inside }, .{ .value = set }, bool_id);
    _ = try func.appendRichInst(gpa, x, opcodes.info(.branch).id, types.TypePool.void_id, &.{.{ .value = both }}, &.{}, &.{}, .{ .branch = .{ .then_edge = te, .else_edge = rest } }, func.span, false, &mod.types, mod.ctx.limits);
    st.preds[te.target.toIndex().?] -= @intCast(n - 1);
    return true;
}

const max_mask_tests = 16;
const max_switch_cases = 64;

/// A test of a value for equality with a constant that ends block `b`.
const EqualTest = struct { x: ids.ValueId, cmp: ids.InstId, value: i64, yes: module_mod.Edge, no: module_mod.Edge };

fn equalTest(func: *const module_mod.Function, pool: *const types.TypePool, b: ids.BlockId) ?EqualTest {
    const term = ifc.lastLive(func, b) orelse return null;
    const extra = func.instExtra(term) orelse return null;
    if (extra != .branch) return null;
    var buf: [4]Operand = undefined;
    const cond = (va.instOps(func, term, &buf) orelse return null)[0];
    if (cond != .value) return null;
    const cmp = va.defInst(func, cond.value) orelse return null;
    const op = va.opcodeOf(func, cmp) orelse return null;
    if (op != .icmp_eq and op != .icmp_ne) return null;
    const ops = va.instOps(func, cmp, &buf) orelse return null;
    if (ops.len != 2 or ops[0] != .value) return null;
    switch (pool.get(va.valueType(func, ops[0].value)) orelse return null) {
        .i8, .i16, .i32, .i64 => {},
        else => return null,
    }
    const value = va.constIntOperand(func, ops[1]) orelse return null;
    const e = extra.branch;
    return if (op == .icmp_eq)
        .{ .x = ops[0].value, .cmp = cmp, .value = value, .yes = e.then_edge, .no = e.else_edge }
    else
        .{ .x = ops[0].value, .cmp = cmp, .value = value, .yes = e.else_edge, .no = e.then_edge };
}

fn sameEdge(func: *const module_mod.Function, a: module_mod.Edge, b: module_mod.Edge) bool {
    if (!ids.BlockId.eql(a.target, b.target)) return false;
    for (a.args.slice(Operand, func.edge_arg_pool.items), b.args.slice(Operand, func.edge_arg_pool.items)) |p, q| if (!va.operandsIdentical(p, q)) return false;
    return true;
}

/// Replaces the chain of equality tests that starts at the end of `x` by a `switch`.
fn toSwitch(mod: *module_mod.Module, st: *State, x: ids.BlockId) module_mod.ModuleError!bool {
    const func = st.func;
    const gpa = mod.ctx.allocator;
    const lp = st.loop_of[x.toIndex().?];
    if (st.opts.min_switch_cases == 0 or lp == no_loop or !func.blocks.items[x.toIndex().?].alive) return false;
    const first = equalTest(func, st.pool, x) orelse return false;
    var cases: [max_switch_cases]module_mod.SwitchCase = undefined;
    var links: [max_switch_cases]ids.BlockId = undefined;
    cases[0] = .{ .value = .{ .int = first.value }, .edge = first.yes };
    var n: usize = 1;
    var rest = first.no;
    chain: while (n < cases.len) {
        const y = rest.target;
        const yb = &func.blocks.items[y.toIndex().?];
        if (st.preds[y.toIndex().?] != 1 or st.loop_of[y.toIndex().?] != lp or ids.BlockId.eql(x, y) or yb.params.items.len != 0) break;
        const t = equalTest(func, st.pool, y) orelse break;
        if (!ids.ValueId.eql(t.x, first.x)) break;
        const term = ifc.lastLive(func, y).?;
        for (yb.insts.items) |iid| {
            const inst = func.insts.items[iid.toIndex().?];
            if (inst.alive and iid != term and iid != t.cmp and opcodes.fromId(inst.opcode) != .const_op) break :chain;
        }
        // Two tests that do the same are for `joinNext`.
        for (cases[0..n]) |c| if (c.value.int == t.value or sameEdge(func, c.edge, t.yes)) break :chain;
        cases[n] = .{ .value = .{ .int = t.value }, .edge = t.yes };
        links[n] = y;
        n += 1;
        rest = t.no;
    }
    if (n < st.opts.min_switch_cases) return false;
    func.workFor(ifc.lastLive(func, x).?);
    defer func.work_loc = 0;
    ifc.killTerm(func, x);
    for (links[1..n]) |y| {
        ifc.killTerm(func, y);
        try ifc.rehome(gpa, func, x, y);
    }
    const list = try func.appendSwitchCases(gpa, cases[0..n]);
    _ = try func.appendRichInst(gpa, x, opcodes.info(.switch_term).id, types.TypePool.void_id, &.{.{ .value = first.x }}, &.{}, &.{}, .{ .switch_data = .{ .default_edge = rest, .cases = list } }, func.span, false, &mod.types, mod.ctx.limits);
    return true;
}

fn isTest(func: *const module_mod.Function, iid: ids.InstId) bool {
    const res = func.instResults(iid) orelse return false;
    return res.len == 1 and res[0].isValid() and va.valueType(func, res[0]).raw() == types.TypePool.bool_id.raw();
}

/// A test whose combination with another one is cheaper than a branch: an integer compare, a bool made
/// of two of them, and a floating-point compare where flags combine.
fn simpleTest(st: *const State, v: ids.ValueId) bool {
    const d = va.defInst(st.func, v) orelse return false;
    return switch (va.opcodeOf(st.func, d) orelse return false) {
        .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => true,
        .bit_and, .bit_or => true,
        .fcmp_oeq, .fcmp_ogt, .fcmp_oge, .fcmp_olt, .fcmp_ole => st.arch == .aarch64,
        else => false,
    };
}

fn inverted(func: *const module_mod.Function, b: *va.Builder, v: ids.ValueId) module_mod.ModuleError!ids.ValueId {
    if (va.defInst(func, v)) |d| {
        const op: ?opcodes.Opcode = switch (va.opcodeOf(func, d) orelse .trap) {
            .icmp_eq => .icmp_ne,
            .icmp_ne => .icmp_eq,
            .icmp_slt => .icmp_sge,
            .icmp_sge => .icmp_slt,
            .icmp_sgt => .icmp_sle,
            .icmp_sle => .icmp_sgt,
            .icmp_ult => .icmp_uge,
            .icmp_uge => .icmp_ult,
            .icmp_ugt => .icmp_ule,
            .icmp_ule => .icmp_ugt,
            else => null,
        };
        var buf: [4]Operand = undefined;
        if (op) |o| if (va.instOps(func, d, &buf)) |ops| {
            const p: [2]Operand = .{ ops[0], ops[1] };
            return b.binop(o, p[0], p[1], types.TypePool.bool_id);
        };
    }
    return b.binop(.bit_xor, .{ .value = v }, .{ .literal = .{ .boolean = true } }, types.TypePool.bool_id);
}

/// The numbers `lo, lo + 1, ... lo + len` modulo 2^bits.
const Range = struct {
    x: ids.ValueId,
    ty: ids.TypeId,
    bits: u7,
    lo: u64,
    len: u64,

    fn mask(r: Range) u64 {
        return if (r.bits == 64) std.math.maxInt(u64) else (@as(u64, 1) << @intCast(r.bits)) - 1;
    }

    /// The numbers for which `cond == holds`, when `cond` compares an integer with a constant.
    fn of(func: *const module_mod.Function, pool: *const types.TypePool, cond: ids.ValueId, holds: bool) ?Range {
        const d = va.defInst(func, cond) orelse return null;
        const op = va.opcodeOf(func, d) orelse return null;
        var buf: [4]Operand = undefined;
        const ops = va.instOps(func, d, &buf) orelse return null;
        if (ops.len != 2 or ops[0] != .value) return null;
        var r: Range = .{ .x = ops[0].value, .ty = va.valueType(func, ops[0].value), .bits = 0, .lo = 0, .len = 0 };
        r.bits = switch (pool.get(r.ty) orelse return null) {
            .i8 => 8,
            .i16 => 16,
            .i32 => 32,
            .i64 => 64,
            else => return null,
        };
        const m = r.mask();
        const min = @as(u64, 1) << @intCast(r.bits - 1); // the smallest signed number
        const c = @as(u64, @bitCast(va.constIntOperand(func, ops[1]) orelse return null)) & m;
        // `[lo, hi]`; the compares that hold nowhere are left to the folder.
        const hi: u64 = switch (op) {
            .icmp_eq, .icmp_ne => blk: {
                r.lo = c;
                break :blk c;
            },
            .icmp_ult, .icmp_uge => if (c == 0) return null else c - 1,
            .icmp_ule, .icmp_ugt => if (c == m) return null else c,
            .icmp_slt, .icmp_sge => blk: {
                if (c == min) return null;
                r.lo = min;
                break :blk (c -% 1) & m;
            },
            .icmp_sle, .icmp_sgt => blk: {
                if (c == min - 1) return null;
                r.lo = min;
                break :blk c;
            },
            else => return null,
        };
        r.len = (hi -% r.lo) & m;
        r = r.source(func, pool);
        const straight = switch (op) {
            .icmp_eq, .icmp_ult, .icmp_ule, .icmp_slt, .icmp_sle => true,
            else => false,
        };
        if (straight != holds) r = r.others();
        return r;
    }

    /// The same numbers told of the value behind `x - k` and behind a widening.
    fn source(start: Range, func: *const module_mod.Function, pool: *const types.TypePool) Range {
        var r = start;
        var buf: [4]Operand = undefined;
        for (0..2) |_| {
            const d = va.defInst(func, r.x) orelse break;
            const op = va.opcodeOf(func, d) orelse break;
            const ops = va.instOps(func, d, &buf) orelse break;
            if (ops[0] != .value) break;
            switch (op) {
                .add, .sub => {
                    const k: u64 = @bitCast(va.constIntOperand(func, ops[1]) orelse break);
                    r.lo = (if (op == .sub) r.lo +% k else r.lo -% k) & r.mask();
                },
                .zext => {
                    const ty = va.valueType(func, ops[0].value);
                    const bits: u7 = switch (pool.get(ty) orelse break) {
                        .i8 => 8,
                        .i16 => 16,
                        .i32 => 32,
                        else => break,
                    };
                    const top = (@as(u64, 1) << @intCast(bits)) - 1;
                    if (r.lo > top or r.len > top - r.lo) break;
                    r.bits = bits;
                    r.ty = ty;
                },
                else => break,
            }
            r.x = ops[0].value;
        }
        return r;
    }

    fn others(r: Range) Range {
        var o = r;
        o.lo = (r.lo +% r.len +% 1) & r.mask();
        o.len = (r.mask() - r.len) -% 1;
        return o;
    }

    /// The union, when it is a range and not everything.
    fn join(a: Range, b: Range) ?Range {
        if (!ids.ValueId.eql(a.x, b.x) or a.bits != b.bits) return null;
        for ([_][2]Range{ .{ a, b }, .{ b, a } }) |p| {
            const gap = (p[1].lo -% p[0].lo) & a.mask();
            if (gap > @as(u128, p[0].len) + 1) continue;
            const end = @as(u128, gap) + p[1].len;
            if (@max(end, p[0].len) >= a.mask()) return null;
            var r = p[0];
            r.len = @intCast(@max(end, p[0].len));
            return r;
        }
        return null;
    }

    fn build(own: Range, b: *va.Builder) module_mod.ModuleError!ids.ValueId {
        // The range or what is left of it does not pass the largest number.
        const out = own.len > own.mask() - own.lo;
        const r = if (out) own.others() else own;
        const x: Operand = .{ .value = r.x };
        const bool_id = types.TypePool.bool_id;
        if (r.len == 0) return b.binop(if (out) .icmp_ne else .icmp_eq, x, r.literal(r.lo), bool_id);
        if (r.lo == 0) return b.binop(if (out) .icmp_ugt else .icmp_ule, x, r.literal(r.len), bool_id);
        if (r.lo + r.len == r.mask()) return b.binop(if (out) .icmp_ult else .icmp_uge, x, r.literal(r.lo), bool_id);
        var w = r;
        if (r.bits < 32) {
            // In 32 bits nothing has to be cut off after the subtraction.
            w.bits = 32;
            w.ty = types.TypePool.i32_id;
            w.x = try b.value(.zext, w.ty, &.{x}, w.ty, .none);
        }
        const d = try b.binop(.sub, .{ .value = w.x }, w.literal(w.lo), w.ty);
        return b.binop(if (out) .icmp_ugt else .icmp_ule, .{ .value = d }, w.literal(w.len), bool_id);
    }

    fn literal(r: Range, v: u64) Operand {
        const w = v & r.mask();
        const top = @as(u64, 1) << @intCast(r.bits - 1);
        const s: i128 = if (w & top != 0) @as(i128, w) - (@as(i128, r.mask()) + 1) else w;
        return .{ .literal = .{ .int = s } };
    }
};

const Plan = struct { t: ?ids.BlockId, f: ?ids.BlockId, m: ids.BlockId };

fn armTarget(st: *const State, b: ids.BlockId) ?ids.BlockId {
    if (st.preds[b.toIndex().?] != 1 or st.func.blocks.items[b.toIndex().?].params.items.len != 0) return null;
    const extra = st.func.instExtra(ifc.lastLive(st.func, b) orelse return null) orelse return null;
    return if (extra == .jump and !ids.BlockId.eql(extra.jump.target, b)) extra.jump.target else null;
}

fn plan(st: *State, x: ids.BlockId) error{OutOfMemory}!?Plan {
    const func = st.func;
    const lp = st.loop_of[x.toIndex().?];
    if (lp == no_loop or !func.blocks.items[x.toIndex().?].alive) return null;
    const term = ifc.lastLive(func, x) orelse return null;
    const extra = func.instExtra(term) orelse return null;
    if (extra != .branch) return null;
    const te = extra.branch.then_edge.target;
    const fe = extra.branch.else_edge.target;
    if (ids.BlockId.eql(te, fe)) return null;
    const tm = armTarget(st, te);
    const fm = armTarget(st, fe);
    const p: Plan = if (tm != null and fm != null and ids.BlockId.eql(tm.?, fm.?))
        .{ .t = te, .f = fe, .m = tm.? }
    else if (tm != null and ids.BlockId.eql(tm.?, fe))
        .{ .t = te, .f = null, .m = fe }
    else if (fm != null and ids.BlockId.eql(fm.?, te))
        .{ .t = null, .f = fe, .m = te }
    else
        return null;
    if (st.loop_of[p.m.toIndex().?] != lp) return null;

    var cost: u32 = 0;
    for ([_]?ids.BlockId{ p.t, p.f }) |arm| for (func.blocks.items[(arm orelse continue).toIndex().?].insts.items) |iid| {
        const inst = func.insts.items[iid.toIndex().?];
        if (!inst.alive) continue;
        const op = opcodes.fromId(inst.opcode) orelse return null;
        if (op == .jump) continue;
        if (!effects_mod.classifyInst(func, iid).isSafeToSpeculate()) return null;
        cost += switch (op) {
            .const_op => 0,
            .mul, .select => 2,
            .sdiv, .udiv, .srem, .urem => return null, // also by a constant: several instructions later on
            else => 1,
        };
        for (func.instResults(iid) orelse &.{}) |r| if (!cheapType(st, func.values.items[r.toIndex().?].ty)) return null;
        if (cost > st.opts.max_cost) return null;
    };
    const a, const b = argsOf(func, term, p);
    var selects: u32 = 0;
    for (func.blocks.items[p.m.toIndex().?].params.items, a, b) |q, u, v| {
        if (va.operandsIdentical(u, v)) continue;
        if (!cheapType(st, func.values.items[q.toIndex().?].ty)) return null;
        selects += 1;
    }
    if (selects > st.opts.max_selects or cost + selects > st.opts.max_cost) return null;

    var ops: [4]Operand = undefined;
    const cond = (va.instOps(func, term, &ops) orelse return null)[0];
    if (cond != .value) return null;
    var w: Walk = .{ .st = st, .lp = st.loops[lp] };
    w.visit(cond, 8);
    const extreme = st.opts.extremes and w.varying and isMinMax(func, cond, selects, a, b);
    if (w.overflow or !(w.loaded or extreme or (w.varying and p.t != null and p.f != null))) return null;
    if (w.loaded or extreme) {
        if (!try freeOfAddresses(st, st.loops[lp], p.m, a, b)) return null;
        if (!st.opts.compared and st.compared and !isMinMax(func, cond, selects, a, b) and !(st.opts.extremes and fixedArms(st, x, a, b)) and comparedLater(st, st.loops[lp])) return null;
    }
    return p;
}

/// `x < y ? x : y` and its relatives: the branch follows the data, and the select is one instruction
/// after a comparison both forms need.
fn isMinMax(func: *const module_mod.Function, cond: Operand, selects: u32, a: []const Operand, b: []const Operand) bool {
    if (selects != 1) return false;
    const def = va.defInst(func, cond.value) orelse return false;
    switch (va.opcodeOf(func, def) orelse return false) {
        .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => {},
        else => return false,
    }
    var buf: [4]Operand = undefined;
    const ops = va.instOps(func, def, &buf) orelse return false;
    for (a, b) |u, v| {
        if (va.operandsIdentical(u, v)) continue;
        return (sameValue(func, u, ops[0]) and sameValue(func, v, ops[1])) or (sameValue(func, u, ops[1]) and sameValue(func, v, ops[0]));
    }
    return false;
}

/// Both arms choose between numbers known here: what waits for the `select` waits for this trip's
/// data only, not for the trips before.
fn fixedArms(st: *const State, x: ids.BlockId, a: []const Operand, b: []const Operand) bool {
    for (a, b) |u, v| {
        if (va.operandsIdentical(u, v)) continue;
        if (!knownAt(st, x, u) or !knownAt(st, x, v)) return false;
    }
    return true;
}

/// A constant, or a value that the way to `x` tested for equality with one.
fn knownAt(st: *const State, x: ids.BlockId, o: Operand) bool {
    const func = st.func;
    if (va.constIntOperand(func, o) != null) return true;
    if (o != .value) return false;
    for (func.block_order.items) |b| {
        const term = ifc.lastLive(func, b) orelse continue;
        switch (func.instExtra(term) orelse continue) {
            .switch_data => |sw| {
                var buf: [4]Operand = undefined;
                const on = (va.instOps(func, term, &buf) orelse continue)[0];
                if (!va.operandsIdentical(on, o)) continue;
                for (sw.cases.slice(module_mod.SwitchCase, func.switch_cases.items)) |c| if (c.edge.target == x and st.preds[x.toIndex().?] == 1) return true;
            },
            .branch => {
                const t = equalTest(func, st.pool, b) orelse continue;
                if (t.x == o.value and t.yes.target == x and st.preds[x.toIndex().?] == 1) return true;
            },
            else => {},
        }
    }
    return false;
}

/// One value, or two equal constants.
fn sameValue(func: *const module_mod.Function, x: Operand, y: Operand) bool {
    if (va.operandsIdentical(x, y)) return true;
    return (va.constIntOperand(func, x) orelse return false) == (va.constIntOperand(func, y) orelse return false);
}

fn argsOf(func: *const module_mod.Function, term: ids.InstId, p: Plan) struct { []const Operand, []const Operand } {
    return .{
        if (p.t) |t| ifc.edgeArgs(func, ifc.lastLive(func, t).?, null) else ifc.edgeArgs(func, term, true),
        if (p.f) |f| ifc.edgeArgs(func, ifc.lastLive(func, f).?, null) else ifc.edgeArgs(func, term, false),
    };
}

/// Integers and pointers of one register, and floating point where one instruction selects it.
fn cheapType(st: *const State, ty: ids.TypeId) bool {
    return switch (st.pool.get(ty) orelse return false) {
        .bool, .i8, .i16, .i32, .i64, .isize, .ptr => true,
        .f32, .f64 => st.arch == .aarch64,
        else => false,
    };
}

/// What a condition is computed from.
const Walk = struct {
    st: *const State,
    lp: loops_mod.NaturalLoop,
    fuel: u32 = 32,
    loaded: bool = false,
    varying: bool = false,
    overflow: bool = false,

    fn visit(w: *Walk, op: Operand, depth: u32) void {
        if (op != .value or depth == 0 or w.fuel == 0) return;
        w.fuel -= 1;
        const func = w.st.func;
        switch (func.values.items[op.value.toIndex().?].def) {
            .func_param => {},
            .block_param => |b| if (w.contains(b.block) and !w.counts(b.block, b.index, op.value)) {
                w.varying = true;
            },
            .inst_result => |r| {
                const inst = func.insts.items[r.inst.toIndex().?];
                if (!w.contains(inst.block)) return;
                if (r.index > 0) w.overflow = true;
                if (opcodes.fromId(inst.opcode) == .load) {
                    w.loaded = true;
                    return;
                }
                var buf: [4]Operand = undefined;
                for (va.instOps(func, r.inst, &buf) orelse return) |o| w.visit(o, depth - 1);
            },
        }
    }

    fn contains(w: *const Walk, b: ids.BlockId) bool {
        for (w.lp.body_blocks) |x| if (ids.BlockId.eql(x, b)) return true;
        return false;
    }

    /// Whether every latch passes `p + c` or `p - c`, or `p` itself.
    fn counts(w: *const Walk, b: ids.BlockId, slot: usize, p: ids.ValueId) bool {
        if (!ids.BlockId.eql(b, w.lp.header)) return false;
        const func = w.st.func;
        for (w.lp.latches) |latch| {
            var l = latch;
            // P6.V2: a merge further down the trip took the latch. O1 keeps the older, blind answer.
            if (w.st.opts.extremes) while (!ids.BlockId.eql(w.st.home[l.toIndex().?], l)) {
                l = w.st.home[l.toIndex().?];
            };
            const term = ifc.lastLive(func, l) orelse return true; // merged already: unknown
            const extra = func.instExtra(term) orelse return false;
            const args = switch (extra) {
                .jump => ifc.edgeArgs(func, term, null),
                .branch => |br| ifc.edgeArgs(func, term, ids.BlockId.eql(br.then_edge.target, b)),
                else => return false,
            };
            const v = args[slot];
            if (v != .value) return false;
            if (ids.ValueId.eql(v.value, p)) continue;
            const def = va.defInst(func, v.value) orelse return false;
            const op = va.opcodeOf(func, def) orelse return false;
            if (op != .add and op != .sub) return false;
            var buf: [4]Operand = undefined;
            const ops = va.instOps(func, def, &buf) orelse return false;
            if (ops[0] != .value or !ids.ValueId.eql(ops[0].value, p) or va.constIntOperand(func, ops[1]) == null) return false;
        }
        return true;
    }
};

/// No value computed from the merged parameters of `m` is the address of a load in the loop. Leaves
/// those values marked and notes whether one is compared.
fn freeOfAddresses(st: *State, lp: loops_mod.NaturalLoop, m: ids.BlockId, a: []const Operand, b: []const Operand) error{OutOfMemory}!bool {
    const func = st.func;
    var insts: u32 = 0;
    for (lp.body_blocks) |x| insts += @intCast(func.blocks.items[x.toIndex().?].insts.items.len);
    if (insts > st.opts.max_loop_insts) return false;
    // Earlier rewrites made new values.
    if (st.marked.len < func.values.items.len) st.marked = try st.allocator.realloc(st.marked, func.values.items.len);
    @memset(st.marked, false);
    st.compared = false;
    for (func.blocks.items[m.toIndex().?].params.items, a, b) |q, u, v| {
        if (va.operandsIdentical(u, v)) continue;
        st.marked[q.toIndex().?] = true;
    }
    return propagate(st, lp);
}

/// Marks what is computed in the loop from the marked values; false when one is the address of a load.
fn propagate(st: *State, lp: loops_mod.NaturalLoop) bool {
    const func = st.func;
    var again = true;
    while (again) {
        again = false;
        for (lp.body_blocks) |x| {
            for (func.blocks.items[x.toIndex().?].insts.items) |iid| {
                if (!func.insts.items[iid.toIndex().?].alive) continue;
                const op = va.opcodeOf(func, iid) orelse return false;
                const extra = func.instExtra(iid) orelse .none;
                switch (extra) {
                    .jump => |e| again = markParams(st, e) or again,
                    .branch => |e| {
                        again = markParams(st, e.then_edge) or again;
                        again = markParams(st, e.else_edge) or again;
                    },
                    .switch_data => |sw| {
                        // i5: `comments` x.97 with it, so only where the processor asks for care.
                        if (!st.opts.extremes or st.opts.compared) return false;
                        again = markParams(st, sw.default_edge) or again;
                        for (sw.cases.slice(module_mod.SwitchCase, func.switch_cases.items)) |c| again = markParams(st, c.edge) or again;
                        var buf: [4]Operand = undefined;
                        for (va.instOps(func, iid, &buf) orelse return false) |o| if (isMarked(st, o)) {
                            st.compared = true;
                        };
                    },
                    else => {},
                }
                var buf: [4]Operand = undefined;
                const ops = va.instOps(func, iid, &buf) orelse return false;
                const hit = for (ops) |o| {
                    if (isMarked(st, o)) break true;
                } else false;
                if (!hit) continue;
                if (op == .load) return false;
                if (op == .store) continue;
                for (func.instResults(iid) orelse &.{}) |r| {
                    if (st.pool.get(func.values.items[r.toIndex().?].ty)) |ty| {
                        if (ty == .bool) st.compared = true;
                    }
                    if (st.marked[r.toIndex().?]) continue;
                    st.marked[r.toIndex().?] = true;
                    again = true;
                }
            }
        }
    }
    return true;
}

/// Whether a comparison waits for a marked value of the trip before.
fn comparedLater(st: *State, lp: loops_mod.NaturalLoop) bool {
    const header = st.func.blocks.items[lp.header.toIndex().?].params.items;
    var buf: [64]bool = undefined;
    if (header.len > buf.len) return true;
    for (header, buf[0..header.len]) |q, *m| m.* = st.marked[q.toIndex().?];
    @memset(st.marked, false);
    st.compared = false;
    for (header, buf[0..header.len]) |q, m| st.marked[q.toIndex().?] = m;
    return !propagate(st, lp) or st.compared;
}

fn isMarked(st: *const State, o: Operand) bool {
    return o == .value and st.marked[o.value.toIndex().?];
}

fn markParams(st: *State, e: module_mod.Edge) bool {
    var any = false;
    const params = st.func.blocks.items[e.target.toIndex().?].params.items;
    for (params, e.args.slice(Operand, st.func.edge_arg_pool.items)) |q, o| {
        if (!isMarked(st, o) or st.marked[q.toIndex().?]) continue;
        st.marked[q.toIndex().?] = true;
        any = true;
    }
    return any;
}

fn apply(allocator: std.mem.Allocator, mod: *module_mod.Module, st: *State, x: ids.BlockId, p: Plan) module_mod.ModuleError!void {
    const func = st.func;
    const gpa = mod.ctx.allocator;
    const term = ifc.lastLive(func, x).?;
    var buf: [4]Operand = undefined;
    const cond = va.instOps(func, term, &buf).?[0].value;
    const a_, const b_ = argsOf(func, term, p);
    // The rewrites below append to the pool these point into.
    const a = try allocator.dupe(Operand, a_);
    defer allocator.free(a);
    const b = try allocator.dupe(Operand, b_);
    defer allocator.free(b);
    func.workFor(ifc.lastLive(func, x).?);
    defer func.work_loc = 0;
    ifc.killTerm(func, x);
    for ([_]?ids.BlockId{ p.t, p.f }) |arm| {
        const y = arm orelse continue;
        ifc.killTerm(func, y);
        try ifc.rehome(gpa, func, x, y);
    }
    const mi = p.m.toIndex().?;
    if (st.preds[mi] == 2 and !ids.BlockId.eql(p.m, x)) {
        try ifc.bindParams(gpa, mod, func, x, p.m, cond, a, b);
        try ifc.rehome(gpa, func, x, p.m);
        st.home[mi] = x;
    } else {
        try ifc.jumpWithSelects(gpa, mod, func, x, p.m, cond, a, b);
        st.preds[mi] -= 1;
    }
}

test "P6.R7 branch_select: cheap branches on data become selects, counters, searches and effects stay" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    const src = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "tests/fixtures/branch_select.hir", alloc, .limited(1 << 20));
    defer alloc.free(src);
    const Want = struct { name: []const u8, x86: u32, arm: u32 };
    const wants = [_]Want{
        // The running maximum tests a loop value and has one side.
        .{ .name = "bs_runs", .x86 = 1, .arm = 1 },
        .{ .name = "bs_collatz", .x86 = 1, .arm = 1 },
        // Six merged values.
        .{ .name = "bs_types", .x86 = 0, .arm = 0 },
        .{ .name = "bs_chain", .x86 = 2, .arm = 2 },
        .{ .name = "bs_guarded", .x86 = 0, .arm = 0 },
        .{ .name = "bs_search", .x86 = 0, .arm = 0 },
        .{ .name = "bs_overflow", .x86 = 0, .arm = 0 },
        .{ .name = "bs_counter", .x86 = 0, .arm = 0 },
        .{ .name = "bs_float", .x86 = 0, .arm = 1 },
    };
    for ([_]target_mod.Target{ .x86_64_linux, .aarch64_macos }) |t| {
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        for (mod.functions.items, 0..) |*f, k| {
            const w = for (wants) |w| {
                if (std.mem.eql(u8, w.name, mod.symbols.resolve(f.name).?)) break w;
            } else return error.TestUnexpectedResult;
            var b = budget_mod.WorkBudget.forOptLevel(2);
            const n = try run(alloc, &mod, k, t, .{}, &b);
            errdefer std.debug.print("{s} {t}: {d}\n", .{ w.name, t.arch, n });
            try std.testing.expectEqual(if (t.arch == .x86_64) w.x86 else w.arm, n);
        }
        try verifier.verify(&mod, &diags, .{});
    }
    // P6.V2: `extremes` also takes the running maximum of `bs_runs`.
    {
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        var b = budget_mod.WorkBudget.forOptLevel(2);
        try std.testing.expectEqual(@as(u32, 2), try run(alloc, &mod, 0, .x86_64_linux, .{ .extremes = true }, &b));
        try verifier.verify(&mod, &diags, .{});
    }
    // Where compared values keep their branch: `bs_runs` compares the merged run length.
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    var b = budget_mod.WorkBudget.forOptLevel(2);
    try std.testing.expectEqual(@as(u32, 0), try run(alloc, &mod, 0, .aarch64_macos, .{ .compared = false }, &b));
}

test "P6.R16a branch_select: a compared value may be merged when no later trip compares it" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    const head =
        \\(%a: ptr, %n: i64) -> i64 {
        \\entry:
        \\    jump lp(0, 0)
        \\lp(%i: i64, %s: i64):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %x = trunc.isize %i
        \\    %p = ptrindex.i64 %a, %x
        \\    %v = load.i64 %p [align(8)]
        \\    %i1 = add %i, 1
        \\    %c = icmp.slt %v, 9
        \\
    ;
    const tail =
        \\
        \\done:
        \\    ret %s
        \\}
        \\
    ;
    const Case = struct { body: []const u8, selects: u32 };
    const cases = [_]Case{
        // Compared in the same trip only: Apple M takes the `select`.
        .{ .body = "    branch %c, t, m(%v)\nt:\n    %w = add %v, 5\n    jump m(%w)\nm(%r: i64):\n    %d = icmp.slt %r, 0\n    %z = booltoint.i64 %d\n    %q = add %s, %z\n    jump lp(%i1, %q)", .selects = 1 },
        // The merged value goes around and is compared.
        .{ .body = "    branch %c, t, m(%v)\nt:\n    %w = add %s, 5\n    jump m(%w)\nm(%r: i64):\n    %d = icmp.slt %r, 0\n    %z = booltoint.i64 %d\n    %q = add %r, %z\n    jump lp(%i1, %q)", .selects = 0 },
        // P6.X: so is the larger or smaller of the two compared values, but that is one instruction.
        .{ .body = "    %b = icmp.sgt %v, %s\n    branch %b, t, f\nt:\n    jump m(%v)\nf:\n    jump m(%s)\nm(%r: i64):\n    jump lp(%i1, %r)", .selects = 1 },
        .{ .body = "    branch %c, t, f\nt:\n    jump m(9)\nf:\n    jump m(%v)\nm(%r: i64):\n    %d = icmp.slt %r, %s\n    %z = booltoint.i64 %d\n    %q = add %r, %z\n    jump lp(%i1, %q)", .selects = 1 },
        // Neither of the two compared values: the branch stays.
        .{ .body = "    %b = icmp.sgt %v, %s\n    branch %b, t, f\nt:\n    jump m(%v)\nf:\n    jump m(%i)\nm(%r: i64):\n    jump lp(%i1, %r)", .selects = 0 },
    };
    for (cases, 0..) |c, k| {
        errdefer std.debug.print("case {d}\n", .{k});
        const src = try std.mem.concat(alloc, u8, &.{ "hir 0.1\nmodule @t\nfunc @f", head, c.body, tail });
        defer alloc.free(src);
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var b = budget_mod.WorkBudget.forOptLevel(2);
        try std.testing.expectEqual(c.selects, try run(alloc, &mod, 0, .aarch64_macos, .{ .compared = false }, &b));
        try verifier.verify(&mod, &diags, .{});
    }
}

test "P6.R16c branch_select: tests with one target join, a chain of equality tests becomes a switch from its first test on" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const diag = @import("../core/diag.zig");
    const alloc = std.testing.allocator;
    const head =
        \\hir 0.1
        \\module @t
        \\func @f(%a: ptr, %n: isize) -> i64 {
        \\entry:
        \\    jump lp(0, 0)
        \\lp(%i: isize, %s: i64):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %p = ptrindex.i32 %a, %i
        \\    %x = load.i32 %p [align(4)]
        \\    %i1 = add %i, 1
        \\
    ;
    const arms =
        \\a:
        \\    %s1 = mul %s, 3
        \\    jump lp(%i1, %s1)
        \\b:
        \\    %s2 = xor %s, 77
        \\    jump lp(%i1, %s2)
        \\c:
        \\    %s3 = add %s, 5
        \\    jump lp(%i1, %s3)
        \\d:
        \\    jump lp(%i1, 0)
        \\e:
        \\    jump lp(%i1, %s)
        \\done:
        \\    ret %s
        \\}
        \\
    ;
    const Case = struct { body: []const u8, arch: target_mod.Target, branches: u32, cases: u32 };
    const cases = [_]Case{
        // '0' to '9' and the two characters behind them are one range.
        .{ .arch = .x86_64_linux, .branches = 2, .cases = 0, .body = "    %c0 = icmp.ult %x, 48\n    branch %c0, b, k1\nk1:\n    %c1 = icmp.ule %x, 57\n    branch %c1, a, k2\nk2:\n    %c2 = icmp.eq %x, 58\n    branch %c2, a, k3\nk3:\n    %c3 = icmp.eq %x, 59\n    branch %c3, a, b\n" },
        // No range: joined only where flags combine.
        .{ .arch = .x86_64_linux, .branches = 3, .cases = 0, .body = "    %c0 = icmp.eq %x, 10\n    branch %c0, a, k1\nk1:\n    %c1 = icmp.eq %x, 32\n    branch %c1, a, b\n" },
        .{ .arch = .aarch64_macos, .branches = 2, .cases = 0, .body = "    %c0 = icmp.eq %x, 10\n    branch %c0, a, k1\nk1:\n    %c1 = icmp.eq %x, 32\n    branch %c1, a, b\n" },
        .{ .arch = .x86_64_linux, .branches = 1, .cases = 4, .body = "    %c0 = icmp.eq %x, 0\n    branch %c0, a, k1\nk1:\n    %c1 = icmp.ne %x, 1\n    branch %c1, k2, b\nk2:\n    %c2 = icmp.eq %x, -2\n    branch %c2, c, k3\nk3:\n    %c3 = icmp.eq %x, 3\n    branch %c3, d, e\n" },
        // A value tested twice ends the chain.
        .{ .arch = .x86_64_linux, .branches = 5, .cases = 0, .body = "    %c0 = icmp.eq %x, 0\n    branch %c0, a, k1\nk1:\n    %c1 = icmp.eq %x, 9\n    branch %c1, b, k2\nk2:\n    %c2 = icmp.eq %x, 0\n    branch %c2, c, k3\nk3:\n    %c3 = icmp.eq %x, 3\n    branch %c3, d, e\n" },
    };
    for (cases, 0..) |c, k| {
        errdefer std.debug.print("case {d}\n", .{k});
        // The checker refuses blocks nothing reaches: keep the arms this body uses.
        var text: std.ArrayList(u8) = .empty;
        defer text.deinit(alloc);
        try text.appendSlice(alloc, head);
        try text.appendSlice(alloc, c.body);
        var rest: []const u8 = arms;
        for ("abcde") |name| {
            const next = if (name == 'e') std.mem.indexOf(u8, rest, "done:").? else std.mem.indexOf(u8, rest, &.{ '\n', name + 1, ':', '\n' }).? + 1;
            if (std.mem.indexOf(u8, c.body, &.{ ',', ' ', name, ',' }) != null or std.mem.indexOf(u8, c.body, &.{ ',', ' ', name, '\n' }) != null) try text.appendSlice(alloc, rest[0..next]);
            rest = rest[next..];
        }
        try text.appendSlice(alloc, rest);

        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, text.items, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var b = budget_mod.WorkBudget.forOptLevel(2);
        _ = try run(alloc, &mod, 0, c.arch, .{ .max_selects = 0 }, &b);
        try verifier.verify(&mod, &diags, .{});
        var branches: u32 = 0;
        var n_cases: u32 = 0;
        for (mod.functions.items[0].insts.items, mod.functions.items[0].inst_extras.items) |inst, extra| {
            if (!inst.alive) continue;
            if (extra == .branch) branches += 1;
            if (extra == .switch_data) n_cases += extra.switch_data.cases.len;
        }
        try std.testing.expectEqual([2]u32{ c.branches, c.cases }, .{ branches, n_cases });
    }
}

test "P6.V2 branch_select: an earlier branch still sees the loop's end after a later one took it" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    // `m1`'s branch goes first and takes `m2`, the latch. `%s` is no counter: `m2` passed `%r`.
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%a: ptr, %n: i64) -> i64 {
        \\entry:
        \\    jump lp(0, 0)
        \\lp(%i: i64, %s: i64):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %d = sub %s, 4
        \\    %b = icmp.sgt %d, %n
        \\    branch %b, t1, m1(%n)
        \\t1:
        \\    jump m1(%d)
        \\m1(%g: i64):
        \\    %x = trunc.isize %i
        \\    %p = ptrindex.i64 %a, %x
        \\    %v = load.i64 %p [align(8)]
        \\    %c = icmp.sgt %v, %g
        \\    branch %c, t2, m2(%g)
        \\t2:
        \\    jump m2(%v)
        \\m2(%r: i64):
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %r)
        \\done:
        \\    ret %s
        \\}
    ;
    for ([_]target_mod.Target{ .x86_64_linux, .aarch64_macos }) |t| for ([_]bool{ false, true }) |extremes| {
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var b = budget_mod.WorkBudget.forOptLevel(2);
        try std.testing.expectEqual(@as(u32, if (extremes) 2 else 1), try run(alloc, &mod, 0, t, .{ .extremes = extremes }, &b));
        try verifier.verify(&mod, &diags, .{});
    };
}

test "P6.V2 branch_select: both ends of a range are one compare before they are a select" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%a: ptr, %n: isize) -> i64 {
        \\entry:
        \\    jump lp(0, 0)
        \\lp(%i: isize, %k: i64):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %p = ptrindex.i8 %a, %i
        \\    %v = load.i8 %p [align(1)]
        \\    %c = icmp.uge %v, 65
        \\    branch %c, more, next(%k)
        \\more:
        \\    %d = icmp.ule %v, 90
        \\    branch %d, hit, next(%k)
        \\hit:
        \\    %k1 = add %k, 1
        \\    jump next(%k1)
        \\next(%m: i64):
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %m)
        \\done:
        \\    ret %k
        \\}
    ;
    for ([_]target_mod.Target{ .x86_64_linux, .aarch64_macos }) |t| for ([_]bool{ false, true }) |extremes| {
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var b = budget_mod.WorkBudget.forOptLevel(2);
        try std.testing.expectEqual(2, try run(alloc, &mod, 0, t, .{ .extremes = extremes }, &b));
        try verifier.verify(&mod, &diags, .{});
        const f = &mod.functions.items[0];
        var selects: u32 = 0;
        for (f.block_order.items) |bid| for (f.blocks.items[bid.toIndex().?].insts.items) |iid| {
            const inst = f.insts.items[iid.toIndex().?];
            selects += @intFromBool(inst.alive and opcodes.fromId(inst.opcode) == .select);
        };
        // O1 (`extremes` off) keeps the older order: a select of a select.
        try std.testing.expectEqual(@as(u32, if (extremes) 1 else 2), selects);
    };
}

test "P6.V2 branch_select: a state chosen between known numbers is a select although it is compared later" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%a: ptr, %n: isize, %k: i32) -> i32 {
        \\entry:
        \\    jump lp(0, 0)
        \\lp(%i: isize, %st: i32):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %p = ptrindex.i32 %a, %i
        \\    %v = load.i32 %p [align(4)]
        \\    %two = icmp.eq %st, 2
        \\    branch %two, second, other
        \\second:
        \\    %e = icmp.eq %v, 4
        \\    branch %e, zero, next(ARM)
        \\zero:
        \\    jump next(0)
        \\other:
        \\    store %p, %st [align(4)]
        \\    jump next(2)
        \\next(%t: i32):
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %t)
        \\done:
        \\    ret %st
        \\}
    ;
    // `%st` is 2 where the test stands; `%k` is known to nobody.
    for ([_][]const u8{ "%st", "%k" }) |arm| for ([_]bool{ false, true }) |extremes| {
        errdefer std.debug.print("{s} {}\n", .{ arm, extremes });
        const text = try std.mem.replaceOwned(u8, alloc, src, "ARM", arm);
        defer alloc.free(text);
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, text, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var b = budget_mod.WorkBudget.forOptLevel(2);
        const goes = extremes and arm[1] == 's';
        try std.testing.expectEqual(@as(u32, @intFromBool(goes)), try run(alloc, &mod, 0, .aarch64_macos, .{ .extremes = extremes, .compared = false }, &b));
        try verifier.verify(&mod, &diags, .{});
    };
}

test "P6.W1 branch_select: tests of one value for scattered numbers become one lookup" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const diag = @import("../core/diag.zig");
    const interp = @import("../interp/interp.zig");
    const alloc = std.testing.allocator;
    const Test = struct { op: []const u8, c: i64, yes: bool = true };
    const Case = struct { ty: []const u8 = "i8", tests: []const Test, min: u32 = 3, found: bool = true, leaves: bool = false };
    const cases = [_]Case{
        .{ .tests = &.{ .{ .op = "eq", .c = 97 }, .{ .op = "eq", .c = 101 }, .{ .op = "ne", .c = 105, .yes = false }, .{ .op = "eq", .c = 111 }, .{ .op = "eq", .c = 117 } } },
        // Both ends of a window of 64 numbers, at the bottom and at the top of the type.
        .{ .tests = &.{ .{ .op = "eq", .c = 0 }, .{ .op = "eq", .c = 63 }, .{ .op = "eq", .c = 30 } } },
        .{ .tests = &.{ .{ .op = "eq", .c = -64 }, .{ .op = "eq", .c = -1 }, .{ .op = "eq", .c = -9 } } },
        .{ .ty = "i64", .tests = &.{ .{ .op = "eq", .c = -64 }, .{ .op = "eq", .c = -1 }, .{ .op = "eq", .c = -9 } } },
        .{ .ty = "i32", .tests = &.{ .{ .op = "ult", .c = 5 }, .{ .op = "eq", .c = 40 }, .{ .op = "eq", .c = 9 } } },
        // One number too far away, two tests, a chain that ends the loop, switched off.
        .{ .tests = &.{ .{ .op = "eq", .c = 1 }, .{ .op = "eq", .c = 65 }, .{ .op = "eq", .c = 30 } }, .found = false },
        .{ .tests = &.{ .{ .op = "eq", .c = 1 }, .{ .op = "eq", .c = 30 } }, .found = false },
        .{ .tests = &.{ .{ .op = "eq", .c = 1 }, .{ .op = "eq", .c = 30 }, .{ .op = "eq", .c = 9 } }, .leaves = true, .found = false },
        .{ .tests = &.{ .{ .op = "eq", .c = 1 }, .{ .op = "eq", .c = 30 }, .{ .op = "eq", .c = 9 } }, .min = 0, .found = false },
    };
    for (cases, 0..) |c, k| for ([_]target_mod.Target{ .x86_64_linux, .aarch64_macos }) |target| {
        errdefer std.debug.print("case {d} {s}\n", .{ k, target.canonical_triple });
        var text: std.ArrayList(u8) = .empty;
        defer text.deinit(alloc);
        try text.print(alloc, "hir 0.1\nmodule @t\nfunc @f(%lo: {0s}, %n: isize) -> i64 {{\nentry:\n    %m = stackalloc.{0s} 1 [align(8)]\n    store %m, %lo [align(8)]\n    jump lp(0, 0)\nlp(%i: isize, %s: i64):\n    %go = icmp.slt %i, %n\n    branch %go, k0, done(%s)\nk0:\n    %x = load.{0s} %m [align(8)]\n    %x1 = add %x, 1\n    store %m, %x1 [align(8)]\n    %i1 = add %i, 1\n    %s2 = mul %s, 3\n", .{c.ty});
        for (c.tests, 0..) |t, j| {
            try text.print(alloc, "    %c{d} = icmp.{s} %x, {d}\n    branch %c{d}, ", .{ j, t.op, t.c, j });
            const other = if (j + 1 == c.tests.len) "no" else try std.fmt.allocPrint(alloc, "k{d}", .{j + 1});
            defer if (j + 1 != c.tests.len) alloc.free(other);
            try text.print(alloc, "{s}, {s}\n", if (t.yes) .{ "yes", other } else .{ other, "yes" });
            if (j + 1 != c.tests.len) try text.print(alloc, "k{d}:\n", .{j + 1});
        }
        try text.print(alloc, "yes:\n    %s1 = add %s2, 1\n    jump {s}\nno:\n    jump lp(%i1, %s2)\ndone(%r: i64):\n    ret %r\n}}\n", .{if (c.leaves) "done(%s1)" else "lp(%i1, %s1)"});
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 16);
        defer diags.deinit();
        var base = try parser.parse(&ctx, text.items, &diags);
        defer base.deinit();
        try verifier.verify(&base, &diags, .{});
        var mod = try parser.parse(&ctx, text.items, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var b = budget_mod.WorkBudget.forOptLevel(2);
        _ = try run(alloc, &mod, 0, target, .{ .extremes = true, .min_mask_tests = c.min }, &b);
        try verifier.verify(&mod, &diags, .{});
        var lookups: u32 = 0;
        for (mod.functions.items[0].insts.items) |inst| lookups += @intFromBool(inst.alive and opcodes.fromId(inst.opcode) == .lshr);
        try std.testing.expectEqual(@intFromBool(c.found), lookups);
        // The digits of the result in base 3 show which numbers were taken: 39 to a call.
        var lo: i64 = -160;
        while (lo < 160) : (lo += 39) {
            const start: interp.RuntimeValue = if (c.ty[1] == '8') .{ .i8_val = @truncate(@as(u64, @bitCast(lo))) } else if (c.ty[1] == '3') .{ .i32_val = @truncate(@as(u64, @bitCast(lo))) } else .{ .i64_val = @bitCast(lo) };
            const args = [_]interp.RuntimeValue{ start, .{ .isize_val = 39 } };
            var want = try interp.runFunction(alloc, &base, "f", &args, .{});
            defer want.deinit();
            var got = try interp.runFunction(alloc, &mod, "f", &args, .{});
            defer got.deinit();
            try std.testing.expect(want.status.returned[0].eqlBits(got.status.returned[0]));
        }
    };
}
