//! M05P/P6.R4: loop rotation (test at the bottom).
//!
//!     H(p): S; branch %c, B(..), X(..)          H(p): S; branch %c, B(.., live), X(.., live)
//!     B: ...                              =>    B(live): ...
//!     L: ...; jump H(a)                         L: ...; S[a]; branch %c[a], B(.., live[a]), X(.., live[a])
//!
//! The header runs once, as the zero-trip guard; each latch ends in its own copy of the test, so a
//! trip has one conditional branch instead of a branch and a jump. Every execution of the copied
//! `S` replaces exactly one execution of the original at the same point of the trace: effects, traps
//! and their order do not change and nothing is speculated.
//!
//! Header values used after the header need a parameter on `B` or `X`, because each of these is now
//! entered from the header and from the latches. This is done only when every such use is dominated
//! by `B`, or by an `X` whose only predecessor is the header; other loops are left alone.
//!
//! When the first test is known from the constants that enter the loop, the header needs no guard and
//! jumps to `B`.
//!
//! Loops that contain a call keep their form.
//!
//! Runs after every pass that expects the test in the header (vectorizer, unroller, LSR).
//! Dominance between the original blocks is not changed by a rotation (`B` and `X` stay immediately
//! dominated by `H`), so one CFG analysis serves all loops of a function.
const std = @import("std");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const cfg_mod = @import("cfg.zig");
const loops_mod = @import("loops.zig");
const alias_mod = @import("alias.zig");
const use_def_mod = @import("use_def.zig");
const effects_mod = @import("effects.zig");
const budget_mod = @import("budget.zig");
const fold_mod = @import("fold.zig");
const value_mod = @import("../interp/value.zig");
const target_mod = @import("../target/target.zig");

const Operand = module_mod.Operand;
pub const pass_id = "O1-ROTATE";

pub const Options = struct {
    /// Largest number of header instructions copied into each latch, the branch not counted.
    max_header_insts: u32 = 8,
    max_latches: u32 = 2,
    /// Loops with more instructions keep their form: a jump per trip is a small part of the trip, and
    /// the second copy of the test and its block parameters cost code and registers.
    max_loop_insts: u32 = 24,
    /// The same limit for a loop with one latch and a known first test: the test only moves.
    max_moved_insts: u32 = 256,
    /// Largest number of header values passed on to the body and the exit.
    max_live: u32 = 6,
    /// P6.S3: the size levels move a test whose first answer is known, which saves the jump back, and
    /// copy none. A call in the loop does not matter then: no value gets a second home.
    moves_only: bool = false,
};

const ValueMap = std.AutoHashMapUnmanaged(u32, Operand);

const State = struct {
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func: *module_mod.Function,
    cfg: *const cfg_mod.CfgAnalysis,
    /// Computed for the first loop that passes the structural checks.
    ud: ?use_def_mod.UseDefAnalysis = null,
    target: target_mod.Target,
    /// Block of every instruction that existed when the analyses were computed.
    where: []ids.BlockId = &.{},
    /// Instructions added since, with their blocks: further places where a value may be used.
    created: std.ArrayList(struct { inst: ids.InstId, block: ids.BlockId }) = .empty,
};

fn terminator(func: *const module_mod.Function, bid: ids.BlockId) ?ids.InstId {
    const insts = func.blocks.items[bid.toIndex().?].insts.items;
    var k = insts.len;
    while (k > 0) {
        k -= 1;
        if (func.insts.items[insts[k].toIndex().?].alive) return insts[k];
    }
    return null;
}

fn opOf(func: *const module_mod.Function, iid: ids.InstId) ?opcodes.Opcode {
    return opcodes.fromId(func.insts.items[iid.toIndex().?].opcode);
}

fn onlyPred(cfg: *const cfg_mod.CfgAnalysis, b: ids.BlockId, h: ids.BlockId) bool {
    const p = cfg.preds(b);
    return p.len == 1 and p[0] == h.toIndex().?;
}

pub fn usesValue(func: *const module_mod.Function, iid: ids.InstId, v: ids.ValueId) bool {
    if (!func.insts.items[iid.toIndex().?].alive) return false;
    var it: OperandIter = .init(func, iid);
    while (it.next()) |list| switch (list) {
        .values => |vals| for (vals) |x| if (ids.ValueId.eql(x, v)) return true,
        .operands => |ops| for (ops) |o| if (o == .value and ids.ValueId.eql(o.value, v)) return true,
    };
    return false;
}

pub fn replaceIn(func: *module_mod.Function, iid: ids.InstId, old: ids.ValueId, new: ids.ValueId) void {
    var it: OperandIter = .init(func, iid);
    while (it.next()) |list| switch (list) {
        .values => |vals| for (vals) |*x| if (ids.ValueId.eql(x.*, old)) {
            x.* = new;
        },
        .operands => |ops| for (ops) |*o| if (o.* == .value and ids.ValueId.eql(o.value, old)) {
            o.value = new;
        },
    };
}

/// Every operand list of an instruction: its operands, then the arguments of its edges.
const OperandIter = struct {
    const List = union(enum) { values: []ids.ValueId, operands: []Operand };
    func: *const module_mod.Function,
    iid: ids.InstId,
    step: usize = 0,

    fn init(func: *const module_mod.Function, iid: ids.InstId) OperandIter {
        return .{ .func = func, .iid = iid };
    }

    fn next(self: *OperandIter) ?List {
        const f = self.func;
        const step = self.step;
        self.step += 1;
        const inst = f.insts.items[self.iid.toIndex().?];
        if (step == 0) {
            const s: usize = inst.operands.start;
            return if (inst.uses_rich_operands) .{ .operands = f.rich_operand_pool.items[s..][0..inst.operands.len] } else .{ .values = f.operand_pool.items[s..][0..inst.operands.len] };
        }
        const edge: module_mod.Edge = switch (f.inst_extras.items[self.iid.toIndex().?]) {
            .jump => |e| if (step == 1) e else return null,
            .branch => |br| switch (step) {
                1 => br.then_edge,
                2 => br.else_edge,
                else => return null,
            },
            .switch_data => |sw| if (step == 1) sw.default_edge else blk: {
                const cases = f.switch_cases.items[sw.cases.start..][0..sw.cases.len];
                if (step - 2 >= cases.len) return null;
                break :blk cases[step - 2].edge;
            },
            else => return null,
        };
        return .{ .operands = f.edge_arg_pool.items[edge.args.start..][0..edge.args.len] };
    }
};

const Side = enum { none, body, exit };

/// Where the uses of `v` outside `h` need a parameter; null when some use has no such place.
fn sidesOf(st: *const State, v: ids.ValueId, h: ids.BlockId, body: ids.BlockId, exit: ids.BlockId) ?struct { body: bool, exit: bool } {
    var in_body = false;
    var in_exit = false;
    const classify = struct {
        fn f(s: *const State, w: ids.BlockId, hh: ids.BlockId, bb: ids.BlockId, xx: ids.BlockId) ?Side {
            if (ids.BlockId.eql(w, hh)) return .none;
            if (s.cfg.dominates(bb, w)) return .body;
            if (s.cfg.dominates(xx, w)) return .exit;
            return null;
        }
    }.f;
    for (st.ud.?.usesOf(v)) |u| {
        if (!usesValue(st.func, u.inst, v)) continue;
        switch (classify(st, st.where[u.inst.toIndex().?], h, body, exit) orelse return null) {
            .none => {},
            .body => in_body = true,
            .exit => in_exit = true,
        }
    }
    for (st.created.items) |c| {
        if (!usesValue(st.func, c.inst, v)) continue;
        switch (classify(st, c.block, h, body, exit) orelse return null) {
            .none => {},
            .body => in_body = true,
            .exit => in_exit = true,
        }
    }
    if (in_exit and !onlyPred(st.cfg, exit, h)) return null;
    return .{ .body = in_body, .exit = in_exit };
}

fn replaceUses(st: *State, v: ids.ValueId, h: ids.BlockId, region: ids.BlockId, new: ids.ValueId) void {
    for (st.ud.?.usesOf(v)) |u| {
        const w = st.where[u.inst.toIndex().?];
        if (!ids.BlockId.eql(w, h) and st.cfg.dominates(region, w)) replaceIn(st.func, u.inst, v, new);
    }
    for (st.created.items) |c| {
        if (!ids.BlockId.eql(c.block, h) and st.cfg.dominates(region, c.block)) replaceIn(st.func, c.inst, v, new);
    }
}

fn mapped(map: *const ValueMap, op: Operand) Operand {
    return switch (op) {
        .value => |v| map.get(@intCast(v.toIndex().?)) orelse op,
        .literal => op,
    };
}

/// A new argument span: `edge`'s arguments then `extra`, all through `map`.
fn makeEdge(st: *State, edge: module_mod.Edge, extra: []const ids.ValueId, map: *const ValueMap) module_mod.ModuleError!module_mod.Edge {
    const pool = &st.func.edge_arg_pool;
    const n = edge.args.len + extra.len;
    if (pool.items.len + n > std.math.maxInt(u32)) return error.IdOverflow;
    try pool.ensureUnusedCapacity(st.allocator, n);
    const start: u32 = @intCast(pool.items.len);
    for (0..edge.args.len) |k| pool.appendAssumeCapacity(mapped(map, pool.items[edge.args.start + k]));
    for (extra) |v| pool.appendAssumeCapacity(mapped(map, .{ .value = v }));
    return .{ .target = edge.target, .args = if (n == 0) .empty else .{ .start = start, .len = @intCast(n) } };
}

/// Whether every trip, in the header or the block after it (`blocks`), reads a fixed address and writes it afterwards: `loop_carry.zig` keeps such a value in a
/// register, in rotated loops.
fn updatesCell(func: *const module_mod.Function, blocks: [2]ids.BlockId, in_loop: []const bool) bool {
    var seen: [8]ids.ValueId = undefined;
    var n: usize = 0;
    for (blocks) |b| for (func.blocks.items[b.toIndex().?].insts.items) |iid| {
        const op = opOf(func, iid) orelse continue;
        if (!func.insts.items[iid.toIndex().?].alive or (op != .load and op != .store)) continue;
        const p = alias_mod.AliasAnalysis.instPtrOperand(func, iid, 0) orelse continue;
        const fixed = switch (func.values.items[p.toIndex().?].def) {
            .func_param => true,
            .block_param => |bp| !in_loop[bp.block.toIndex().?],
            .inst_result => |ir| !in_loop[func.insts.items[ir.inst.toIndex().?].block.toIndex().?],
        };
        if (!fixed) continue;
        if (op == .store) {
            for (seen[0..n]) |s| if (ids.ValueId.eql(s, p)) return true;
        } else if (n < seen.len) {
            seen[n] = p;
            n += 1;
        }
    };
    return false;
}

fn rotate(st: *State, lp: loops_mod.NaturalLoop, in_loop: []const bool, opts: Options) module_mod.ModuleError!bool {
    const func = st.func;
    const allocator = st.allocator;
    const h = lp.header;
    if (lp.latches.len == 0 or lp.latches.len > opts.max_latches) return false;
    const term = terminator(func, h) orelse return false;
    if (opOf(func, term) != .branch) return false;
    const br = func.instExtra(term).?.branch;
    const then_in = in_loop[br.then_edge.target.toIndex().?];
    if (then_in == in_loop[br.else_edge.target.toIndex().?]) return false; // the header does not leave the loop
    const body = if (then_in) br.then_edge.target else br.else_edge.target;
    const exit = if (then_in) br.else_edge.target else br.then_edge.target;
    if (ids.BlockId.eql(body, h) or !onlyPred(st.cfg, body, h)) return false;
    for (lp.latches) |l| {
        const t = terminator(func, l) orelse return false;
        if (opOf(func, t) != .jump or !ids.BlockId.eql(func.instExtra(t).?.jump.target, h)) return false;
    }

    // A call dwarfs the saved jump, while the extra block parameters cost call-preserved registers.
    // Except in a recursive function that `recursion.zig` turned into a loop: its first test becomes
    // an early return without a frame (`shrink_wrap.zig`).
    const leaves = opOf(func, terminator(func, exit) orelse return false) == .ret;
    var loop_insts: u32 = 0;
    for (lp.body_blocks) |b| for (func.blocks.items[b.toIndex().?].insts.items) |iid| {
        if (!func.insts.items[iid.toIndex().?].alive) continue;
        loop_insts += 1;
        if (loop_insts > if (lp.latches.len == 1) @max(opts.max_moved_insts, opts.max_loop_insts) else opts.max_loop_insts) return false;
        switch (opOf(func, iid) orelse return false) {
            .call_indirect => if (!opts.moves_only) return false,
            .call => if (!opts.moves_only) {
                const extra = func.instExtra(iid) orelse return false;
                if (!leaves or extra != .symbol or !ids.SymbolId.eql(extra.symbol, func.name)) return false;
            },
            else => {},
        }
    };

    var copied: std.ArrayList(ids.InstId) = .empty;
    defer copied.deinit(allocator);
    for (func.blocks.items[h.toIndex().?].insts.items) |iid| {
        if (!func.insts.items[iid.toIndex().?].alive or ids.InstId.eql(iid, term)) continue;
        if (copied.items.len == opts.max_header_insts) return false;
        const op = opOf(func, iid) orelse return false;
        if (op == .stackalloc or effects_mod.classifyInst(func, iid).is_allocation) return false;
        switch (func.instExtra(iid) orelse .none) {
            .none, .symbol, .field_index, .mem_attrs, .atomic_attrs, .trap_code, .shuffle_mask => {},
            else => return false,
        }
        try copied.append(allocator, iid);
    }
    const cond: Operand = if (func.instRichOperands(term)) |rich| rich[0] else .{ .value = func.instOperands(term).?[0] };
    const no_guard = try entersBody(st, lp, in_loop, copied.items, cond, then_in);
    if ((loop_insts > opts.max_loop_insts or opts.moves_only) and !no_guard and (opts.moves_only or !updatesCell(func, .{ h, body }, in_loop))) return false;

    if (st.ud == null) {
        st.ud = try use_def_mod.UseDefAnalysis.compute(allocator, func);
        st.where = try allocator.alloc(ids.BlockId, func.insts.items.len);
        @memset(st.where, .invalid);
        for (func.block_order.items) |bid| {
            for (func.blocks.items[bid.toIndex().?].insts.items) |iid| st.where[iid.toIndex().?] = bid;
        }
    }

    // Header values that are still needed in the body or behind the exit.
    var live_body: std.ArrayList(ids.ValueId) = .empty;
    defer live_body.deinit(allocator);
    var live_exit: std.ArrayList(ids.ValueId) = .empty;
    defer live_exit.deinit(allocator);
    var defs: std.ArrayList(ids.ValueId) = .empty;
    defer defs.deinit(allocator);
    try defs.appendSlice(allocator, func.blocks.items[h.toIndex().?].params.items);
    for (copied.items) |iid| try defs.appendSlice(allocator, func.instResults(iid) orelse &.{});
    for (defs.items) |v| {
        const sides = sidesOf(st, v, h, body, exit) orelse return false;
        if (sides.body) try live_body.append(allocator, v);
        if (sides.exit) try live_exit.append(allocator, v);
    }
    if (live_body.items.len + live_exit.items.len > opts.max_live) return false;

    const limits = st.mod.ctx.limits;
    for ([_][]const ids.ValueId{ live_body.items, live_exit.items }, [_]ids.BlockId{ body, exit }) |live, region| {
        for (live) |v| {
            const p = try func.addBlockParam(allocator, region, func.values.items[v.toIndex().?].ty, &st.mod.types, limits);
            replaceUses(st, v, h, region, p);
        }
    }
    const then_live = if (then_in) live_body.items else live_exit.items;
    const else_live = if (then_in) live_exit.items else live_body.items;
    var map: ValueMap = .empty;
    defer map.deinit(allocator);
    if (!no_guard) func.inst_extras.items[term.toIndex().?] = .{ .branch = .{
        .then_edge = try makeEdge(st, br.then_edge, then_live, &map),
        .else_edge = try makeEdge(st, br.else_edge, else_live, &map),
    } };

    var ops: std.ArrayList(Operand) = .empty;
    defer ops.deinit(allocator);
    var tys: std.ArrayList(ids.TypeId) = .empty;
    defer tys.deinit(allocator);
    try copied.append(allocator, term);
    for (lp.latches) |l| {
        const jump = terminator(func, l).?;
        const args = func.instExtra(jump).?.jump.args;
        map.clearRetainingCapacity();
        for (func.blocks.items[h.toIndex().?].params.items, 0..) |p, k| {
            try map.put(allocator, @intCast(p.toIndex().?), func.edge_arg_pool.items[args.start + k]);
        }
        func.insts.items[jump.toIndex().?].alive = false;
        const list = &func.blocks.items[l.toIndex().?].insts;
        while (list.items.len > 0 and !func.insts.items[list.items[list.items.len - 1].toIndex().?].alive) _ = list.pop();

        for (copied.items) |iid| {
            const inst = func.insts.items[iid.toIndex().?];
            ops.clearRetainingCapacity();
            if (func.instRichOperands(iid)) |rich| {
                for (rich) |o| try ops.append(allocator, mapped(&map, o));
            } else if (func.instOperands(iid)) |vals| {
                for (vals) |v| try ops.append(allocator, mapped(&map, .{ .value = v }));
            }
            tys.clearRetainingCapacity();
            for (func.instResults(iid) orelse &.{}) |r| try tys.append(allocator, func.values.items[r.toIndex().?].ty);
            var extra = func.instExtra(iid) orelse .none;
            if (extra == .branch) extra = .{ .branch = .{
                .then_edge = try makeEdge(st, br.then_edge, then_live, &map),
                .else_edge = try makeEdge(st, br.else_edge, else_live, &map),
            } };
            const new = try func.appendRichInst(allocator, l, inst.opcode, inst.ty, ops.items, tys.items, &.{}, extra, func.inst_spans.items[iid.toIndex().?], false, &st.mod.types, limits);
            for (func.instResults(iid) orelse &.{}, func.instResults(new) orelse &.{}) |a, b| try map.put(allocator, @intCast(a.toIndex().?), .{ .value = b });
            try st.created.append(allocator, .{ .inst = new, .block = l });
        }
    }
    if (no_guard) {
        map.clearRetainingCapacity();
        const edge = try makeEdge(st, if (then_in) br.then_edge else br.else_edge, live_body.items, &map);
        const span = func.inst_spans.items[term.toIndex().?];
        const list = &func.blocks.items[h.toIndex().?].insts;
        // The test is dead now, and so is what only it used.
        var k = copied.items.len;
        while (k > 0) {
            k -= 1;
            const iid = copied.items[k];
            if (!ids.InstId.eql(iid, term) and !effects_mod.classifyInst(func, iid).isPure()) continue;
            const used = for (func.instResults(iid) orelse &.{}) |v| {
                const in_header = for (copied.items[k + 1 ..]) |u| {
                    if (usesValue(func, u, v)) break true;
                } else false;
                const passed = for (edge.args.slice(Operand, func.edge_arg_pool.items)) |a| {
                    if (a == .value and ids.ValueId.eql(a.value, v)) break true;
                } else false;
                if (in_header or passed) break true;
            } else false;
            if (!used) func.insts.items[iid.toIndex().?].alive = false;
        }
        var keep: usize = 0;
        for (list.items) |iid| if (func.insts.items[iid.toIndex().?].alive) {
            list.items[keep] = iid;
            keep += 1;
        };
        list.shrinkRetainingCapacity(keep);
        const j = try func.appendRichInst(allocator, h, opcodes.info(.jump).id, types.TypePool.void_id, &.{}, &.{}, &.{}, .{ .jump = edge }, span, false, &st.mod.types, limits);
        try st.created.append(allocator, .{ .inst = j, .block = h });
    }
    return true;
}

const Known = struct {
    st: *const State,
    map: std.AutoHashMapUnmanaged(u32, value_mod.RuntimeValue) = .empty,

    fn lookup(self: *const Known, v: ids.ValueId) ?value_mod.RuntimeValue {
        if (self.map.get(@intCast(v.toIndex().?))) |rv| return rv;
        const func = self.st.func;
        const def = func.values.items[v.toIndex().?].def;
        if (def != .inst_result or opOf(func, def.inst_result.inst) != .const_op) return null;
        const r = fold_mod.foldInst(self.st.mod, func, def.inst_result.inst, self.st.target, self, lookup);
        return if (r == .one) r.one else null;
    }
};

/// Whether the first execution of the header is known to continue into the body.
fn entersBody(st: *const State, lp: loops_mod.NaturalLoop, in_loop: []const bool, copied: []const ids.InstId, cond: Operand, then_in: bool) error{OutOfMemory}!bool {
    const func = st.func;
    var pre: ?ids.BlockId = null;
    for (st.cfg.preds(lp.header)) |p| {
        if (in_loop[p]) continue;
        if (pre != null) return false;
        pre = @fromBackingInt(p);
    }
    const t = terminator(func, pre orelse return false) orelse return false;
    // The predecessor may be the header of a loop rotated before, which now jumps to its own body.
    if (opOf(func, t) != .jump or !ids.BlockId.eql(func.instExtra(t).?.jump.target, lp.header)) return false;
    const args = func.instExtra(t).?.jump.args.slice(Operand, func.edge_arg_pool.items);
    var known: Known = .{ .st = st };
    defer known.map.deinit(st.allocator);
    for (func.blocks.items[lp.header.toIndex().?].params.items, args) |p, a| {
        const ty = func.values.items[p.toIndex().?].ty;
        const rv = fold_mod.resolveConstOperand(st.mod, st.target, a, ty, &known, Known.lookup) orelse continue;
        try known.map.put(st.allocator, @intCast(p.toIndex().?), rv);
    }
    for (copied) |iid| {
        const res = func.instResults(iid) orelse &.{};
        if (res.len != 1) continue;
        const v = fold_mod.foldInst(st.mod, func, iid, st.target, &known, Known.lookup);
        if (v == .one) try known.map.put(st.allocator, @intCast(res[0].toIndex().?), v.one);
    }
    if (cond != .value) return false;
    const c = known.lookup(cond.value) orelse return false;
    return c == .bool_val and c.bool_val == then_in;
}

/// Whether some edge leads to the same or an earlier block of the layout. A cycle cannot consist of
/// forward edges only, so a function without one has no loop.
fn hasBackwardEdge(allocator: std.mem.Allocator, func: *const module_mod.Function) error{OutOfMemory}!bool {
    const pos = try allocator.alloc(u32, func.blocks.items.len);
    defer allocator.free(pos);
    @memset(pos, 0);
    for (func.block_order.items, 0..) |bid, i| pos[bid.toIndex().?] = @intCast(i);
    for (func.block_order.items, 0..) |bid, i| {
        const t = terminator(func, bid) orelse continue;
        switch (func.instExtra(t) orelse continue) {
            .jump => |e| if (pos[e.target.toIndex().?] <= i) return true,
            .branch => |br| if (pos[br.then_edge.target.toIndex().?] <= i or pos[br.else_edge.target.toIndex().?] <= i) return true,
            .switch_data => return true, // not worth a walk over the cases
            else => {},
        }
    }
    return false;
}

/// Rotates the loops of function `func_idx`; returns how many.
pub fn run(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func_idx: usize,
    target: target_mod.Target,
    opts: Options,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) module_mod.ModuleError!u32 {
    const func = &mod.functions.items[func_idx];
    if (func.block_order.items.len < 2 or !try hasBackwardEdge(allocator, func)) return 0; // most functions: no analysis needed
    var cfg = try cfg_mod.CfgAnalysis.compute(allocator, func);
    defer cfg.deinit(allocator);
    if (!cfg.has_cycle or cfg.is_irreducible) return 0;
    var li = try loops_mod.LoopInfo.compute(allocator, func, &cfg);
    defer li.deinit(allocator);
    if (li.loops.len == 0) return 0;
    const in_loop = try allocator.alloc(bool, func.blocks.items.len);
    defer allocator.free(in_loop);
    @memset(in_loop, false);

    var st: State = .{ .allocator = allocator, .mod = mod, .func = func, .cfg = &cfg, .target = target };
    defer st.created.deinit(allocator);
    defer allocator.free(st.where);
    defer if (st.ud) |*ud| ud.deinit(allocator);
    var rotated: u32 = 0;
    for (li.loops) |lp| {
        if (!budget.consumeVisit(lp.body_blocks.len + st.created.items.len)) break;
        for (lp.body_blocks) |b| in_loop[b.toIndex().?] = true;
        defer for (lp.body_blocks) |b| {
            in_loop[b.toIndex().?] = false;
        };
        if (!try rotate(&st, lp, in_loop, opts)) continue;
        rotated += 1;
        if (!budget.consumeRewrite(1)) break;
    }
    if (rotated > 0) {
        _ = mod.bumpRevision();
        if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = @fromBackingInt(@intCast(func_idx)), .kind = .applied, .reason = "moved loop tests to the latches" });
    }
    return rotated;
}

const TestSetup = struct {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");

    fn parse(ctx: *context.Context, diags: *diag.DiagnosticBag, src: []const u8) !module_mod.Module {
        var mod = try parser.parse(ctx, src, diags);
        errdefer mod.deinit();
        try verifier.verify(&mod, diags, .{});
        return mod;
    }

    fn rotateFunc(alloc: std.mem.Allocator, mod: *module_mod.Module, name: []const u8) !u32 {
        for (mod.functions.items, 0..) |f, k| {
            if (!std.mem.eql(u8, mod.symbols.resolve(f.name).?, name)) continue;
            var budget = budget_mod.WorkBudget.forOptLevel(2);
            return run(alloc, mod, k, target_mod.Target.x86_64_linux, .{}, &budget, null);
        }
        return error.TestUnexpectedResult;
    }

    fn count(mod: *const module_mod.Module, name: []const u8, op: opcodes.Opcode) u32 {
        var n: u32 = 0;
        for (mod.functions.items) |*f| {
            if (!std.mem.eql(u8, mod.symbols.resolve(f.name).?, name)) continue;
            for (f.block_order.items) |bid| for (f.blocks.items[bid.toIndex().?].insts.items) |iid| {
                if (f.insts.items[iid.toIndex().?].alive and opOf(f, iid) == op) n += 1;
            };
        }
        return n;
    }
};

test "P6.R4 rotation: which loops of the fixture change, and results equal to the interpreter's" {
    const T = TestSetup;
    const alloc = std.testing.allocator;
    var ctx = T.context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = T.diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    const src = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "tests/fixtures/loop_rot.hir", alloc, .limited(1 << 20));
    defer alloc.free(src);
    var base = try T.parse(&ctx, &diags, src);
    defer base.deinit();
    var mod = try T.parse(&ctx, &diags, src);
    defer mod.deinit();

    const Case = struct { name: []const u8, rotated: u32, branches: u32, args: u8 };
    for ([_]Case{
        // Each rotated loop: guard and latch test; a known guard is gone.
        .{ .name = "lr_sum", .rotated = 1, .branches = 2, .args = 2 },
        .{ .name = "lr_swap", .rotated = 1, .branches = 2, .args = 3 },
        .{ .name = "lr_latches", .rotated = 1, .branches = 4, .args = 1 },
        .{ .name = "lr_header_effects", .rotated = 1, .branches = 2, .args = 1 },
        // %i is needed where the exits of the header and the body meet.
        .{ .name = "lr_break", .rotated = 0, .branches = 2, .args = 2 },
        .{ .name = "lr_break3", .rotated = 0, .branches = 2, .args = 2 },
        .{ .name = "lr_break2", .rotated = 1, .branches = 3, .args = 2 },
        .{ .name = "lr_nest", .rotated = 2, .branches = 4, .args = 1 },
        .{ .name = "lr_nest2", .rotated = 2, .branches = 4, .args = 1 },
        .{ .name = "lr_known", .rotated = 2, .branches = 3, .args = 1 },
        .{ .name = "lr_known2", .rotated = 2, .branches = 3, .args = 1 },
        .{ .name = "lr_chain", .rotated = 3, .branches = 5, .args = 1 },
        .{ .name = "step", .rotated = 1, .branches = 2, .args = 1 },
        .{ .name = "lr_call", .rotated = 0, .branches = 1, .args = 1 },
    }) |c| {
        try std.testing.expectEqual(c.rotated, try T.rotateFunc(alloc, &mod, c.name));
        try T.verifier.verify(&mod, &diags, .{});
        try std.testing.expectEqual(c.branches, T.count(&mod, c.name, .branch));
        for ([_]u64{ 0, 1, 2, 7, 13, 30 }) |n| {
            const all = [_]T.interp.RuntimeValue{ .{ .i64_val = n }, .{ .i64_val = 40 }, .{ .i64_val = 9 } };
            var x = try T.interp.runFunction(alloc, &base, c.name, all[0..c.args], .{});
            defer x.deinit();
            var y = try T.interp.runFunction(alloc, &mod, c.name, all[0..c.args], .{});
            defer y.deinit();
            try std.testing.expectEqual(x.status.returned[0].i64_val, y.status.returned[0].i64_val);
        }
        // Rotated loops test at the bottom: nothing left to do.
        if (c.rotated > 0) try std.testing.expectEqual(@as(u32, 0), try T.rotateFunc(alloc, &mod, c.name));
    }
}

test "P6.R4 rotation: a trap in the copied test stays behind the work of earlier trips; limits hold" {
    const T = TestSetup;
    const alloc = std.testing.allocator;
    var ctx = T.context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = T.diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    const src =
        \\hir 0.1
        \\module @t
        \\func @trap_or_not(%i0: i64, %stop: i64) -> i64 {
        \\entry:
        \\    jump lp(%i0, 0)
        \\lp(%i: i64, %s: i64):
        \\    %q = sdiv 100, %i
        \\    %go = icmp.sgt %i, %stop
        \\    branch %go, body, done
        \\body:
        \\    %s1 = add %s, %q
        \\    %i1 = sub %i, 1
        \\    jump lp(%i1, %s1)
        \\done:
        \\    %r = add %s, %q
        \\    ret %r
        \\}
        \\func @alloca(%n: i64) -> i64 {
        \\entry:
        \\    jump lp(0)
        \\lp(%i: i64):
        \\    %p = stackalloc.i64 1 [align(8)]
        \\    store %p, %i [align(8)]
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done
        \\body:
        \\    %i1 = add %i, 1
        \\    jump lp(%i1)
        \\done:
        \\    ret %i
        \\}
        \\func @long(%n: i64) -> i64 {
        \\entry:
        \\    jump lp(0)
        \\lp(%i: i64):
        \\    %a = mul %i, 3
        \\    %b = xor %a, %n
        \\    %c = mul %b, 5
        \\    %d = xor %c, %n
        \\    %e = mul %d, 7
        \\    %f = xor %e, %n
        \\    %g = mul %f, 9
        \\    %h = xor %g, %n
        \\    %go = icmp.ne %h, 0
        \\    branch %go, body, done
        \\body:
        \\    %i1 = add %i, 1
        \\    jump lp(%i1)
        \\done:
        \\    ret %i
        \\}
    ;
    var mod = try T.parse(&ctx, &diags, src);
    defer mod.deinit();
    try std.testing.expectEqual(@as(u32, 1), try T.rotateFunc(alloc, &mod, "trap_or_not"));
    try std.testing.expectEqual(@as(u32, 0), try T.rotateFunc(alloc, &mod, "alloca"));
    try std.testing.expectEqual(@as(u32, 0), try T.rotateFunc(alloc, &mod, "long"));
    // Three header values stay live: allowed with max_live 3, not with 2. Five instructions in the loop.
    for ([_]struct { live: u32, insts: u32, want: u32 }{ .{ .live = 2, .insts = 24, .want = 0 }, .{ .live = 9, .insts = 4, .want = 0 }, .{ .live = 9, .insts = 24, .want = 1 } }) |c| {
        var fresh = try T.parse(&ctx, &diags, src);
        defer fresh.deinit();
        var budget = budget_mod.WorkBudget.forOptLevel(2);
        try std.testing.expectEqual(c.want, try run(alloc, &fresh, 0, target_mod.Target.x86_64_linux, .{ .max_live = c.live, .max_loop_insts = c.insts }, &budget, null));
    }
    try T.verifier.verify(&mod, &diags, .{});
    // 100/3 + 100/2 + 100/1; the guard's own division is the first of them.
    var ok = try T.interp.runFunction(alloc, &mod, "trap_or_not", &.{ .{ .i64_val = 3 }, .{ .i64_val = 1 } }, .{});
    defer ok.deinit();
    try std.testing.expectEqual(@as(u64, 183), ok.status.returned[0].i64_val);
    for ([_]u64{ 0, 3 }) |start| {
        var bad = try T.interp.runFunction(alloc, &mod, "trap_or_not", &.{ .{ .i64_val = start }, .{ .i64_val = @bitCast(@as(i64, -2)) } }, .{});
        defer bad.deinit();
        try std.testing.expectEqualStrings("division_by_zero", bad.status.trapped);
    }
}

test "P6.R4 compactPools: drops the lists of dead instructions, keeps the live ones" {
    const T = TestSetup;
    const alloc = std.testing.allocator;
    var ctx = T.context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = T.diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    const src = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "tests/fixtures/loop_rot.hir", alloc, .limited(1 << 20));
    defer alloc.free(src);
    var mod = try T.parse(&ctx, &diags, src);
    defer mod.deinit();
    var shrunk: u32 = 0;
    for (mod.functions.items, 0..) |*f, k| {
        var budget = budget_mod.WorkBudget.forOptLevel(2);
        const n = try run(alloc, &mod, k, target_mod.Target.x86_64_linux, .{ .max_live = 64 }, &budget, null);
        const before = f.edge_arg_pool.items.len;
        try f.compactPools(alloc);
        if (n > 0) try std.testing.expect(f.edge_arg_pool.items.len < before); // the old edges are gone
        if (n > 0) shrunk += 1;
        const args = f.edge_arg_pool.items.ptr;
        try f.compactPools(alloc); // nothing left to drop
        try std.testing.expectEqual(args, f.edge_arg_pool.items.ptr);
    }
    try std.testing.expect(shrunk >= 9);
    try T.verifier.verify(&mod, &diags, .{});
    var r = try T.interp.runFunction(alloc, &mod, "lr_nest2", &.{.{ .i64_val = 5 }}, .{});
    defer r.deinit();
    var want: u64 = 1;
    for (0..5) |i| for (0..i) |j| {
        want = want *% 5 +% (i ^ j);
    };
    try std.testing.expectEqual(want + 5, r.status.returned[0].i64_val);
}

test "P6.S1 compact: dead instructions and their values go, the rest keeps its order, names and meaning" {
    const T = TestSetup;
    const alloc = std.testing.allocator;
    var ctx = T.context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = T.diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%n: i64, %k: i64) -> i64 {
        \\entry:
        \\    %unused1 = add %n, 1
        \\    %unused2 = mul %unused1, 3
        \\    jump head(0, 1)
        \\head(%i: i64, %s: i64):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done(%s)
        \\body:
        \\    %unused3 = xor %s, %k
        \\    %t = mul %s, %k
        \\    %u = add %t, %i
        \\    %i1 = add %i, 1
        \\    jump head(%i1, %u)
        \\done(%r: i64):
        \\    ret %r
        \\}
    ;
    var mod = try T.parse(&ctx, &diags, src);
    defer mod.deinit();
    const f = &mod.functions.items[0];
    const n = f.insts.items.len;
    const v = f.values.items.len;
    try f.compact(alloc); // nothing is dead yet
    try std.testing.expectEqual(n, f.insts.items.len);
    for (f.insts.items) |*inst| for (inst.results.slice(ids.ValueId, f.result_pool.items)) |r| {
        const name = mod.symbols.resolve(f.value_names.items[r.toIndex().?]).?;
        if (std.mem.startsWith(u8, name, "unused")) inst.alive = false;
    };
    try f.compact(alloc);
    try std.testing.expectEqual(n - 3, f.insts.items.len);
    try std.testing.expectEqual(v - 3, f.values.items.len);
    try std.testing.expect(!f.hasSlack());
    for ([_][]const u8{ "n", "k", "i", "s", "r", "go", "t", "u", "i1" }) |want| {
        const found = for (f.value_names.items) |name| {
            if (std.mem.eql(u8, mod.symbols.resolve(name).?, want)) break true;
        } else false;
        try std.testing.expect(found);
    }
    _ = mod.bumpRevision();
    try T.verifier.verify(&mod, &diags, .{});
    var out = try T.interp.runFunction(alloc, &mod, "f", &.{ .{ .i64_val = 4 }, .{ .i64_val = 5 } }, .{});
    defer out.deinit();
    try std.testing.expectEqual(@as(u64, ((((1 * 5 + 0) * 5 + 1) * 5) + 2) * 5 + 3), out.status.returned[0].i64_val);

    // A live user of a dropped value: nothing is renumbered.
    f.insts.items[f.blocks.items[2].insts.items[0].toIndex().?].alive = false; // %t, used by %u
    const before = f.insts.items.len;
    try f.compact(alloc);
    try std.testing.expectEqual(before, f.insts.items.len);
}

test "P6.R4 pipeline: O2/O3 rotate small loops, O1 and the size levels do not" {
    const T = TestSetup;
    const pipeline = @import("pipeline.zig");
    const alloc = std.testing.allocator;
    var ctx = T.context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = T.diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    const src = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "tests/fixtures/loop_rot.hir", alloc, .limited(1 << 20));
    defer alloc.free(src);
    for ([_]pipeline.OptLevel{ .o1, .o2, .o3, .os, .oz }) |level| {
        var mod = try T.parse(&ctx, &diags, src);
        defer mod.deinit();
        _ = try pipeline.run(alloc, &mod, target_mod.Target.x86_64_linux, level, null);
        try std.testing.expect(mod.isVerified());
        try std.testing.expectEqual(@as(u32, if (level == .o2 or level == .o3) 2 else 1), T.count(&mod, "lr_swap", .branch));
    }
    // Two latches: by the CPU model, not on Apple cores.
    for ([_]target_mod.Target{ .x86_64_linux, .aarch64_macos }, [_]u32{ 4, 2 }) |t, branches| {
        var mod = try T.parse(&ctx, &diags, src);
        defer mod.deinit();
        _ = try pipeline.run(alloc, &mod, t, .o2, null);
        try std.testing.expectEqual(branches, T.count(&mod, "lr_latches_store", .branch));
    }
}
