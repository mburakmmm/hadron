//! M05P/P4.4 if-conversion of innermost counted-loop bodies for the loop vectorizer.
//!
//! A loop body made of nested if/else "hammocks" (a two-way branch whose arms are straight-line
//! blocks that rejoin at one merge block) is collapsed into a single block: both arms execute
//! unconditionally (speculation) and each merge-block parameter becomes `select %cond, a, b`.
//! The transformation preserves HIR semantics because only instructions that cannot trap and
//! have no side effects are speculated (HIR §4: no new traps, no new memory writes):
//!   * pure, non-trapping instructions (integer arithmetic wraps; division, shifts by a possibly
//!     out-of-range amount, calls and atomics are not speculated);
//!   * plain loads whose exact address (same pointer value, or `ptrindex` of the same base and
//!     index) is accessed with the same type and at least the same alignment by a block that runs
//!     on every iteration — the speculated load reads memory the iteration reads anyway;
//!   * plain loads between two such addresses less than a page apart (P6.R7: the middle cell of a
//!     stencil): the byte lies in the same object and on the page of one of the two;
//!   * no calls or other effects in a conditional arm;
//!   * a store in an arm of one branch on a compare becomes a store of `select c, x, x` marked
//!     `MemAttrs.kept`, which `cond_store.zig` turns back into a store of the chosen lanes only.
//! Order is preserved along every original path: the branch block, then the true arm, the false
//! arm, the selects and the merge block. Empty blocks shared by several branches (`a || (b && c)`)
//! are looked through. The decision is all-or-nothing: the region is first
//! simulated (shape and speculation checks) and only then rewritten with the same steps.
const std = @import("std");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const cfg_mod = @import("cfg.zig");
const loops_mod = @import("loops.zig");
const use_def_mod = @import("use_def.zig");
const effects_mod = @import("effects.zig");
const va = @import("vec_analysis.zig");
const types = @import("../hir/types.zig");

const Operand = module_mod.Operand;

pub const Limits = struct {
    /// Body blocks besides the header.
    max_blocks: u32 = 12,
    /// Instructions moved out of conditional arms (speculated).
    max_speculated: u32 = 24,
    /// P6.Z2: stores in conditional arms, see `cond_store.zig`.
    cond_stores: bool = false,
};

const max_region = 16;

const Term = union(enum) {
    jump: ids.BlockId,
    branch: struct { t: ids.BlockId, f: ids.BlockId },
};

const Sim = struct {
    func: *const module_mod.Function,
    header: ids.BlockId,
    n: usize = 0,
    blocks: [max_region]ids.BlockId = undefined,
    alive: [max_region]bool = @splat(true),
    term: [max_region]Term = undefined,
    preds: [max_region][max_region]u8 = undefined,
    n_preds: [max_region]u8 = @splat(0),
    /// Original blocks that run conditionally (moved out of an arm).
    speculated: [max_region]bool = @splat(false),
    /// Original blocks merged into each live block, in execution order.
    members: [max_region][max_region]u8 = undefined,
    n_members: [max_region]u8 = @splat(0),

    fn local(self: *const Sim, b: ids.BlockId) ?u8 {
        for (self.blocks[0..self.n], 0..) |x, i| {
            if (ids.BlockId.eql(x, b)) return @intCast(i);
        }
        return null;
    }

    fn predsAre(self: *const Sim, m: u8, want: []const u8) bool {
        if (self.n_preds[m] != want.len) return false;
        for (want) |w| {
            var found = false;
            for (self.preds[m][0..self.n_preds[m]]) |p| found = found or p == w;
            if (!found) return false;
        }
        return true;
    }

    fn hasPreds(self: *const Sim, m: u8, want: []const u8) bool {
        for (want) |w| {
            var found = false;
            for (self.preds[m][0..self.n_preds[m]]) |p| found = found or p == w;
            if (!found) return false;
        }
        return true;
    }

    fn replacePred(self: *Sim, succ: ids.BlockId, old: u8, new: u8) void {
        const s = self.local(succ) orelse return; // the header
        for (self.preds[s][0..self.n_preds[s]]) |*p| {
            if (p.* == old) p.* = new;
        }
        // A merge can make `new` appear twice (both arms jumped to `succ`); keep one entry.
        var w: u8 = 0;
        var k: u8 = 0;
        while (k < self.n_preds[s]) : (k += 1) {
            const p = self.preds[s][k];
            var dup = false;
            for (self.preds[s][0..w]) |q| dup = dup or q == p;
            if (dup) continue;
            self.preds[s][w] = p;
            w += 1;
        }
        self.n_preds[s] = w;
    }

    fn absorb(self: *Sim, into: u8, from: u8, spec: bool) void {
        for (self.members[from][0..self.n_members[from]]) |m| {
            if (spec) self.speculated[m] = true;
            self.members[into][self.n_members[into]] = m;
            self.n_members[into] += 1;
        }
        self.alive[from] = false;
    }

    fn succsOf(t: Term, out: *[2]ids.BlockId) []const ids.BlockId {
        switch (t) {
            .jump => |j| {
                out[0] = j;
                return out[0..1];
            },
            .branch => |b| {
                out[0] = b.t;
                out[1] = b.f;
                return out[0..2];
            },
        }
    }
};

/// One rewrite step chosen by the simulation.
const Step = union(enum) {
    /// `x: jump y(args)` with `preds(y) == {x}`.
    straight: struct { x: u8, y: u8 },
    /// `x: branch c, t, f`; `t_arm`/`f_arm` are the arm blocks (null: direct edge to `m`).
    /// `shared`: `m` has other predecessors too, so it stays a block and `x` ends with
    /// `jump m(selects)` instead of absorbing it (an inner if/else whose join was threaded into
    /// an outer join).
    hammock: struct { x: u8, t_arm: ?u8, f_arm: ?u8, m: u8, shared: bool = false },
};

pub fn edgeArgs(func: *const module_mod.Function, term: ids.InstId, to_then: ?bool) []const Operand {
    const extra = func.instExtra(term) orelse return &.{};
    return switch (extra) {
        .jump => |j| j.args.slice(Operand, func.edge_arg_pool.items),
        .branch => |b| if (to_then.?) b.then_edge.args.slice(Operand, func.edge_arg_pool.items) else b.else_edge.args.slice(Operand, func.edge_arg_pool.items),
        else => &.{},
    };
}

pub fn lastLive(func: *const module_mod.Function, b: ids.BlockId) ?ids.InstId {
    const items = func.blocks.items[b.toIndex().?].insts.items;
    var k = items.len;
    while (k > 0) {
        k -= 1;
        if (func.insts.items[items[k].toIndex().?].alive) return items[k];
    }
    return null;
}

/// Finds the next step, or null when no step applies.
fn nextStep(sim: *const Sim) ?Step {
    for (0..sim.n) |xi| {
        const x: u8 = @intCast(xi);
        if (!sim.alive[x]) continue;
        switch (sim.term[x]) {
            .jump => |y_blk| {
                const y = sim.local(y_blk) orelse continue;
                if (y == x or !sim.predsAre(y, &.{x})) continue;
                return .{ .straight = .{ .x = x, .y = y } };
            },
            .branch => |br| {
                const t = sim.local(br.t) orelse continue;
                const f = sim.local(br.f) orelse continue;
                if (t == x or f == x) continue;
                // Both edges lead to the merge block with different arguments.
                if (t == f) return .{ .hammock = .{ .x = x, .t_arm = null, .f_arm = null, .m = t, .shared = !sim.predsAre(t, &.{x}) } };
                // An arm is entered only from `x`; its parameters are bound to the branch's edge
                // arguments when it is merged.
                const t_is_arm = sim.predsAre(t, &.{x}) and sim.term[t] == .jump;
                const f_is_arm = sim.predsAre(f, &.{x}) and sim.term[f] == .jump;
                // Diamond: both arms jump to one merge block reached only from them.
                if (t_is_arm and f_is_arm) {
                    const mt = sim.local(sim.term[t].jump) orelse continue;
                    const mf = sim.local(sim.term[f].jump) orelse continue;
                    if (mt == mf and mt != x and sim.predsAre(mt, &.{ t, f })) return .{ .hammock = .{ .x = x, .t_arm = t, .f_arm = f, .m = mt } };
                    if (mt == mf and mt != x and sim.hasPreds(mt, &.{ t, f })) return .{ .hammock = .{ .x = x, .t_arm = t, .f_arm = f, .m = mt, .shared = true } };
                }
                // Triangle: one arm, the other edge goes straight to the merge block.
                if (t_is_arm) {
                    if (sim.local(sim.term[t].jump)) |m| {
                        if (m == f and sim.predsAre(m, &.{ x, t })) return .{ .hammock = .{ .x = x, .t_arm = t, .f_arm = null, .m = m } };
                        if (m == f and m != x and sim.hasPreds(m, &.{ x, t })) return .{ .hammock = .{ .x = x, .t_arm = t, .f_arm = null, .m = m, .shared = true } };
                    }
                }
                if (f_is_arm) {
                    if (sim.local(sim.term[f].jump)) |m| {
                        if (m == t and sim.predsAre(m, &.{ x, f })) return .{ .hammock = .{ .x = x, .t_arm = null, .f_arm = f, .m = m } };
                        if (m == t and m != x and sim.hasPreds(m, &.{ x, f })) return .{ .hammock = .{ .x = x, .t_arm = null, .f_arm = f, .m = m, .shared = true } };
                    }
                }
            },
        }
    }
    return null;
}

fn applyToSim(sim: *Sim, step: Step) void {
    var sb: [2]ids.BlockId = undefined;
    switch (step) {
        .straight => |s| {
            sim.term[s.x] = sim.term[s.y];
            for (Sim.succsOf(sim.term[s.y], &sb)) |succ| sim.replacePred(succ, s.y, s.x);
            sim.absorb(s.x, s.y, false);
        },
        .hammock => |h| {
            if (h.t_arm) |t| sim.absorb(h.x, t, true);
            if (h.f_arm) |f| sim.absorb(h.x, f, true);
            if (h.shared) {
                sim.term[h.x] = .{ .jump = sim.blocks[h.m] };
                if (h.t_arm) |t| sim.replacePred(sim.blocks[h.m], t, h.x);
                if (h.f_arm) |f| sim.replacePred(sim.blocks[h.m], f, h.x);
                return;
            }
            sim.term[h.x] = sim.term[h.m];
            for (Sim.succsOf(sim.term[h.m], &sb)) |succ| sim.replacePred(succ, h.m, h.x);
            sim.absorb(h.x, h.m, false);
        },
    }
}

/// Whether the load `iid` in conditional block `blk` may be executed on every iteration: the same
/// address is accessed by a block that runs unconditionally *before* the speculated position
/// (`pos` = execution order of the original blocks in the final block), so the hoisted load can
/// neither fault first nor run ahead of an earlier trap.
fn loadIsSafe(func: *const module_mod.Function, sim: *const Sim, pos: []const u8, blk: usize, iid: ids.InstId) bool {
    const ma = va.memAlign(func, iid);
    if (ma.is_volatile) return false;
    var os: [4]Operand = undefined;
    const ops = va.instOps(func, iid, &os) orelse return false;
    if (ops.len != 1 or ops[0] != .value) return false;
    const ty = func.insts.items[iid.toIndex().?].ty;
    const at = Affine.of(func, ops[0].value);
    var below: ?i64 = null;
    var above: ?i64 = null;
    for (0..sim.n) |bi| {
        if (sim.speculated[bi] or pos[bi] >= pos[blk]) continue;
        for (func.blocks.items[sim.blocks[bi].toIndex().?].insts.items) |other| {
            if (!func.insts.items[other.toIndex().?].alive) continue;
            const op = va.opcodeOf(func, other) orelse continue;
            if (op != .load and op != .store) continue;
            const oma = va.memAlign(func, other);
            if (oma.is_volatile) continue;
            // Same alignment requirement, or a weaker one than an access that executes anyway.
            const same_align = std.meta.eql(oma.align_bytes, ma.align_bytes);
            const weaker = ma.align_bytes != null and oma.align_bytes != null and ma.align_bytes.? <= oma.align_bytes.?;
            if (!same_align and !weaker) continue;
            var oos: [4]Operand = undefined;
            const oops = va.instOps(func, other, &oos) orelse continue;
            if (oops[0] != .value) continue;
            const oty = if (op == .load) func.insts.items[other.toIndex().?].ty else switch (oops[1]) {
                .value => |v| va.valueType(func, v),
                .literal => continue,
            };
            if (!ids.TypeId.eql(oty, ty)) continue;
            if (samePointer(func, ops[0].value, oops[0].value)) return true;
            const x = at orelse continue;
            const y = Affine.of(func, oops[0].value) orelse continue;
            if (!ids.TypeId.eql(x.ty, ty) or !x.sameTerms(y)) continue;
            const by = std.math.sub(i64, y.off, x.off) catch continue;
            if (by <= 0) below = @max(below orelse by, by);
            if (by >= 0) above = @min(above orelse by, by);
            // At most 16 bytes per element.
            if (below != null and above != null and above.? - below.? < 4096 / 16) return true;
        }
    }
    return false;
}

/// `base + size * (sum of terms + off)`.
const Affine = struct {
    base: ids.ValueId,
    ty: ids.TypeId,
    off: i64 = 0,
    terms: [4]Term1 = undefined,
    n: u8 = 0,

    const Term1 = struct { v: ids.ValueId, neg: bool };

    fn of(func: *const module_mod.Function, ptr: ids.ValueId) ?Affine {
        const d = va.defInst(func, ptr) orelse return null;
        if (va.opcodeOf(func, d) != .ptrindex) return null;
        var os: [4]Operand = undefined;
        const ops = va.instOps(func, d, &os) orelse return null;
        if (ops.len != 2 or ops[0] != .value) return null;
        var a: Affine = .{ .base = ops[0].value, .ty = func.insts.items[d.toIndex().?].ty };
        return if (a.add(func, ops[1], false, 6)) a else null;
    }

    fn add(a: *Affine, func: *const module_mod.Function, o: Operand, neg: bool, depth: u32) bool {
        if (va.constIntOperand(func, o)) |c| {
            a.off = if (neg) a.off -% c else a.off +% c;
            return true;
        }
        if (o != .value) return false;
        if (depth > 0) if (va.defInst(func, o.value)) |d| {
            const op = va.opcodeOf(func, d) orelse return false;
            if (op == .add or op == .sub) {
                var os: [4]Operand = undefined;
                const ops = va.instOps(func, d, &os) orelse return false;
                const l = ops[0];
                const r = ops[1];
                return a.add(func, l, neg, depth - 1) and a.add(func, r, neg != (op == .sub), depth - 1);
            }
        };
        if (a.n == a.terms.len) return false;
        a.terms[a.n] = .{ .v = o.value, .neg = neg };
        a.n += 1;
        return true;
    }

    fn sameTerms(a: Affine, b: Affine) bool {
        if (a.n != b.n or !ids.ValueId.eql(a.base, b.base) or !ids.TypeId.eql(a.ty, b.ty)) return false;
        var used: [4]bool = @splat(false);
        for (a.terms[0..a.n]) |x| {
            const k = for (b.terms[0..b.n], 0..) |y, k| {
                if (!used[k] and x.neg == y.neg and ids.ValueId.eql(x.v, y.v)) break k;
            } else return false;
            used[k] = true;
        }
        return true;
    }
};

fn samePointer(func: *const module_mod.Function, a: ids.ValueId, b: ids.ValueId) bool {
    if (ids.ValueId.eql(a, b)) return true;
    const da = va.defInst(func, a) orelse return false;
    const db = va.defInst(func, b) orelse return false;
    if (va.opcodeOf(func, da) != .ptrindex or va.opcodeOf(func, db) != .ptrindex) return false;
    if (!ids.TypeId.eql(func.insts.items[da.toIndex().?].ty, func.insts.items[db.toIndex().?].ty)) return false;
    var as: [4]Operand = undefined;
    var bs: [4]Operand = undefined;
    const ao = va.instOps(func, da, &as) orelse return false;
    const bo = va.instOps(func, db, &bs) orelse return false;
    return ao.len == 2 and bo.len == 2 and va.operandsIdentical(ao[0], bo[0]) and va.operandsIdentical(ao[1], bo[1]);
}

/// The target of an edge to `b`: an empty block that several blocks jump to is passed over.
fn through(func: *const module_mod.Function, cfg: *const cfg_mod.CfgAnalysis, b: ids.BlockId) ids.BlockId {
    if (func.blocks.items[b.toIndex().?].params.items.len != 0 or cfg.preds(b).len < 2) return b;
    const t = lastLive(func, b) orelse return b;
    for (func.blocks.items[b.toIndex().?].insts.items) |iid| {
        if (func.insts.items[iid.toIndex().?].alive and !ids.InstId.eql(iid, t)) return b;
    }
    const extra = func.instExtra(t) orelse return b;
    return if (extra == .jump and !ids.BlockId.eql(extra.jump.target, b) and func.blocks.items[extra.jump.target.toIndex().?].params.items.len > 0) extra.jump.target else b;
}

/// Makes the edges of the loop body skip the blocks `through` passes over.
fn passEmpty(allocator: std.mem.Allocator, func: *module_mod.Function, cfg: *const cfg_mod.CfgAnalysis, lp: loops_mod.NaturalLoop) !void {
    // Decided before any edge moves: `through` looks at the edges.
    var target: [max_region + 1]ids.BlockId = undefined;
    for (lp.body_blocks, 0..) |b, i| target[i] = through(func, cfg, b);
    for (lp.body_blocks, 0..) |b, i| {
        if (ids.BlockId.eql(b, lp.header) or !ids.BlockId.eql(target[i], b)) continue;
        const term = lastLive(func, b) orelse continue;
        for ([_]?bool{ true, false }) |side| {
            const extra = &func.inst_extras.items[term.toIndex().?];
            const e: *module_mod.Edge = switch (extra.*) {
                .jump => |*j| j,
                .branch => |*br| if (side.?) &br.then_edge else &br.else_edge,
                else => continue,
            };
            const mid = e.target;
            const to = for (lp.body_blocks, 0..) |x, j| {
                if (ids.BlockId.eql(x, mid)) break target[j];
            } else mid;
            if (ids.BlockId.eql(to, mid)) continue;
            // The same values are available in every predecessor of an empty block.
            const args = try allocator.dupe(Operand, edgeArgs(func, lastLive(func, mid).?, null));
            defer allocator.free(args);
            const span = try func.appendEdgeArgs(allocator, args);
            e.* = .{ .target = to, .args = span };
        }
    }
    for (lp.body_blocks, 0..) |b, i| {
        if (ids.BlockId.eql(b, lp.header) or ids.BlockId.eql(target[i], b)) continue;
        killTerm(func, b);
        func.blocks.items[b.toIndex().?].alive = false;
    }
}

fn boolConst(func: *const module_mod.Function, o: Operand) ?bool {
    const lit = switch (o) {
        .literal => |l| l,
        .value => |v| blk: {
            const d = va.defInst(func, v) orelse return null;
            if (va.opcodeOf(func, d) != .const_op) return null;
            const ops = func.instRichOperands(d) orelse return null;
            if (ops.len != 1 or ops[0] != .literal) return null;
            break :blk ops[0].literal;
        },
    };
    return if (lit == .boolean) lit.boolean else null;
}

/// `booltoint.T` of a parameter of a body block moves to the edges: `select v, 1, 0`, or a constant.
/// Lanes have no `bool` data.
fn castOnEdges(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, lp: loops_mod.NaturalLoop) !void {
    for (lp.body_blocks) |m| {
        const mb = &func.blocks.items[m.toIndex().?];
        if (ids.BlockId.eql(m, lp.header) or !mb.alive) continue;
        params: for (mb.params.items, 0..) |p, slot| {
            if (!ids.TypeId.eql(func.values.items[p.toIndex().?].ty, types.TypePool.bool_id)) continue;
            var ud = try use_def_mod.UseDefAnalysis.compute(allocator, func);
            defer ud.deinit(allocator);
            if (ud.useCount(p) == 0) continue;
            const ty = func.insts.items[ud.usesOf(p)[0].inst.toIndex().?].ty;
            for (ud.usesOf(p)) |u| {
                if (va.opcodeOf(func, u.inst) != .booltoint or !ids.TypeId.eql(func.insts.items[u.inst.toIndex().?].ty, ty)) continue :params;
            }
            for (lp.body_blocks) |b| {
                if (!func.blocks.items[b.toIndex().?].alive) continue;
                const term = lastLive(func, b) orelse continue;
                for ([_]bool{ true, false }) |side| {
                    const e: module_mod.Edge = switch (func.inst_extras.items[term.toIndex().?]) {
                        .jump => |j| if (side) j else continue,
                        .branch => |br| if (side) br.then_edge else br.else_edge,
                        else => continue,
                    };
                    if (!ids.BlockId.eql(e.target, m)) continue;
                    const old = e.args.slice(Operand, func.edge_arg_pool.items)[slot];
                    const new: Operand = if (boolConst(func, old)) |c| .{ .literal = .{ .int = @intFromBool(c) } } else blk: {
                        const v = try asValue(allocator, mod, func, b, old, types.TypePool.bool_id);
                        const one = try asValue(allocator, mod, func, b, .{ .literal = .{ .int = 1 } }, ty);
                        const zero = try asValue(allocator, mod, func, b, .{ .literal = .{ .int = 0 } }, ty);
                        func.workFor(term);
                        defer func.work_loc = 0;
                        const s = try func.appendRichInst(allocator, b, opcodes.info(.select).id, ty, &.{ .{ .value = v }, .{ .value = one }, .{ .value = zero } }, &.{ty}, &.{}, .none, func.span, false, &mod.types, mod.ctx.limits);
                        // In front of the terminator.
                        const list = func.blocks.items[b.toIndex().?].insts.items;
                        const at = std.mem.indexOfScalar(ids.InstId, list, term).?;
                        std.mem.rotate(ids.InstId, list[at..], 1);
                        break :blk .{ .value = func.instResults(s).?[0] };
                    };
                    func.edge_arg_pool.items[e.args.start + slot] = new;
                }
            }
            func.values.items[p.toIndex().?].ty = ty;
            for (ud.usesOf(p)) |u| {
                _ = use_def_mod.replaceAllUses(func, func.instResults(u.inst).?[0], p);
                func.insts.items[u.inst.toIndex().?].alive = false;
            }
        }
    }
}

/// Initializes the simulation for loop `lp`; null when the loop is not a candidate.
fn initSim(func: *const module_mod.Function, cfg: *const cfg_mod.CfgAnalysis, lp: loops_mod.NaturalLoop, limits: Limits) ?Sim {
    if (lp.latches.len != 1 or lp.body_blocks.len < 3) return null;
    if (lp.body_blocks.len - 1 > @min(limits.max_blocks, max_region)) return null;
    var sim: Sim = .{ .func = func, .header = lp.header };
    for (lp.body_blocks) |b| {
        if (ids.BlockId.eql(b, lp.header)) continue;
        sim.blocks[sim.n] = b;
        sim.n += 1;
    }
    for (0..sim.n) |i| {
        const b = sim.blocks[i];
        sim.members[i][0] = @intCast(i);
        sim.n_members[i] = 1;
        const term = lastLive(func, b) orelse return null;
        const extra = func.instExtra(term) orelse return null;
        sim.term[i] = switch (extra) {
            .jump => |j| .{ .jump = through(func, cfg, j.target) },
            .branch => |br| .{ .branch = .{ .t = through(func, cfg, br.then_edge.target), .f = through(func, cfg, br.else_edge.target) } },
            else => return null,
        };
        // Every edge stays inside the body; only the latch returns to the header.
        var sb: [2]ids.BlockId = undefined;
        for (Sim.succsOf(sim.term[i], &sb)) |s| {
            if (ids.BlockId.eql(s, lp.header)) {
                if (!ids.BlockId.eql(b, lp.latches[0]) or sim.term[i] != .jump) return null;
                continue;
            }
            if (sim.local(s) == null) return null;
        }
        for (cfg.preds(b)) |p| {
            const pb: ids.BlockId = @fromBackingInt(p);
            if (ids.BlockId.eql(pb, lp.header)) {
                // The body entry: entered from the header without arguments.
                if (func.blocks.items[b.toIndex().?].params.items.len != 0) return null;
                continue;
            }
            if (sim.local(pb) == null) return null;
        }
        // Looked through: no edge leads here any more.
        if (!ids.BlockId.eql(through(func, cfg, b), b)) sim.alive[i] = false;
    }
    for (0..sim.n) |i| {
        if (!sim.alive[i]) continue;
        var sb: [2]ids.BlockId = undefined;
        for (Sim.succsOf(sim.term[i], &sb)) |s| {
            const to = sim.local(s) orelse continue;
            var dup = false;
            for (sim.preds[to][0..sim.n_preds[to]]) |q| dup = dup or q == i;
            if (dup) continue;
            sim.preds[to][sim.n_preds[to]] = @intCast(i);
            sim.n_preds[to] += 1;
        }
    }
    return sim;
}

/// Simulates the whole collapse; returns the steps when the body becomes one block that jumps to
/// the header and every speculated instruction is safe.
fn plan(func: *const module_mod.Function, cfg: *const cfg_mod.CfgAnalysis, lp: loops_mod.NaturalLoop, limits: Limits, steps: *[2 * max_region]Step, scalar_branches: *bool) ?usize {
    var sim = initSim(func, cfg, lp, limits) orelse return null;
    var n_steps: usize = 0;
    var has_store = false;
    while (nextStep(&sim)) |st| {
        if (n_steps == steps.len) return null;
        steps[n_steps] = st;
        n_steps += 1;
        if (st == .hammock) {
            const h = st.hammock;
            for ([_]?u8{ h.t_arm, h.f_arm }) |arm| {
                const a = arm orelse continue;
                for (sim.members[a][0..sim.n_members[a]]) |m| {
                    if (!hasStore(func, sim.blocks[m])) continue;
                    // One compare decides about it.
                    if (!limits.cond_stores or sim.speculated[m] or !onCompare(func, sim.blocks[sim.members[h.x][sim.n_members[h.x] - 1]])) return null;
                    has_store = true;
                }
            }
        }
        applyToSim(&sim, st);
    }
    var live: usize = 0;
    var last: usize = 0;
    for (0..sim.n) |i| {
        if (sim.alive[i]) {
            live += 1;
            last = i;
        }
    }
    if (live != 1 or n_steps == 0) return null;
    var pos: [max_region]u8 = @splat(max_region);
    for (sim.members[last][0..sim.n_members[last]], 0..) |m, k| pos[m] = @intCast(k);
    var spec_count: u32 = 0;
    for (0..sim.n) |i| {
        if (!sim.speculated[i]) continue;
        const blk = &func.blocks.items[sim.blocks[i].toIndex().?];
        for (blk.insts.items) |iid| {
            if (!func.insts.items[iid.toIndex().?].alive) continue;
            const op = va.opcodeOf(func, iid) orelse return null;
            // Terminators are all consumed by the steps (one block remains).
            if (op == .jump or op == .branch) continue;
            spec_count += 1;
            if (spec_count > limits.max_speculated) return null;
            if (op == .load) {
                if (!loadIsSafe(func, &sim, pos[0..sim.n], i, iid)) return null;
                continue;
            }
            if (op == .store) {
                if (!storeFits(func, iid)) return null;
                continue;
            }
            if (!effects_mod.classifyInst(func, iid).isPure()) return null;
            // A division has no vector form, not even by a constant.
            switch (va.opcodeOf(func, iid) orelse return null) {
                .sdiv, .udiv, .srem, .urem => return null,
                else => {},
            }
        }
    }
    scalar_branches.* = has_store or scalarBranches(func, &sim, lp);
    return n_steps;
}

fn hasStore(func: *const module_mod.Function, b: ids.BlockId) bool {
    for (func.blocks.items[b.toIndex().?].insts.items) |iid| {
        if (func.insts.items[iid.toIndex().?].alive and va.opcodeOf(func, iid) == .store) return true;
    }
    return false;
}

/// Whether the branch at the end of `b` tests the result of a compare.
fn onCompare(func: *const module_mod.Function, b: ids.BlockId) bool {
    var os: [4]Operand = undefined;
    const ops = va.instOps(func, lastLive(func, b) orelse return false, &os) orelse return false;
    if (ops.len == 0 or ops[0] != .value) return false;
    const name = @tagName(va.opcodeOf(func, va.defInst(func, ops[0].value) orelse return false) orelse return false);
    return std.mem.startsWith(u8, name, "icmp_") or std.mem.startsWith(u8, name, "fcmp_");
}

/// Lanes of 32 and 64 bits.
fn storeFits(func: *const module_mod.Function, iid: ids.InstId) bool {
    const ma = va.memAlign(func, iid);
    if (ma.is_volatile or ma.kept != .none) return false;
    var os: [4]Operand = undefined;
    const ops = va.instOps(func, iid, &os) orelse return false;
    if (ops.len != 2 or ops[1] != .value) return false;
    const ty = va.valueType(func, ops[1].value);
    const T = types.TypePool;
    return for ([_]ids.TypeId{ T.i32_id, T.i64_id, T.f32_id, T.f64_id }) |t| {
        if (ids.TypeId.eql(t, ty)) break true;
    } else false;
}

/// Marks the stores of an arm that runs when `cond` is `side`.
fn keepStores(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, arm: ids.BlockId, cond: ids.ValueId, side: bool) !void {
    var k: usize = 0;
    while (k < func.blocks.items[arm.toIndex().?].insts.items.len) : (k += 1) {
        const iid = func.blocks.items[arm.toIndex().?].insts.items[k];
        if (!func.insts.items[iid.toIndex().?].alive or va.opcodeOf(func, iid) != .store) continue;
        var os: [4]Operand = undefined;
        const ops: [2]Operand = va.instOps(func, iid, &os).?[0..2].*;
        var ma = va.memAlign(func, iid);
        ma.kept = if (side) .second else .first;
        func.insts.items[iid.toIndex().?].alive = false;
        func.workFor(iid);
        defer func.work_loc = 0;
        var b: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = arm, .cursor = k + 1 };
        const ty = va.valueType(func, ops[1].value);
        const s = try b.value(.select, ty, &.{ .{ .value = cond }, ops[1], ops[1] }, ty, .none);
        _ = try b.emit(.store, types.TypePool.void_id, &.{ ops[0], .{ .value = s } }, null, .{ .mem_attrs = ma });
        k += 2;
    }
}

/// P6.Z1: whether the scalar form of the loop is better off with its branches: an arm holds a slow
/// operation, or every condition compares the loop counter with a constant, which the CPU predicts.
fn scalarBranches(func: *const module_mod.Function, sim: *const Sim, lp: loops_mod.NaturalLoop) bool {
    const counter: ?ids.ValueId = blk: {
        const t = lastLive(func, lp.header) orelse break :blk null;
        var os: [4]Operand = undefined;
        const ops = va.instOps(func, t, &os) orelse break :blk null;
        if (ops.len == 0 or ops[0] != .value) break :blk null;
        break :blk compared(func, ops[0].value, false);
    };
    var on_counter = counter != null;
    for (0..sim.n) |i| {
        for (func.blocks.items[sim.blocks[i].toIndex().?].insts.items) |iid| {
            if (!func.insts.items[iid.toIndex().?].alive) continue;
            switch (va.opcodeOf(func, iid) orelse continue) {
                .fsqrt, .fdiv => if (sim.speculated[i]) return true,
                .branch => {
                    var os: [4]Operand = undefined;
                    const ops = va.instOps(func, iid, &os) orelse continue;
                    const of = if (ops[0] == .value) compared(func, ops[0].value, true) else null;
                    if (of == null or counter == null or !ids.ValueId.eql(of.?, counter.?)) on_counter = false;
                },
                else => {},
            }
        }
    }
    return on_counter;
}

/// The `x` of `icmp x, y`.
fn compared(func: *const module_mod.Function, cond: ids.ValueId, constant_only: bool) ?ids.ValueId {
    const def = switch (func.values.items[cond.toIndex().?].def) {
        .inst_result => |d| d.inst,
        else => return null,
    };
    const op = va.opcodeOf(func, def) orelse return null;
    if (!std.mem.startsWith(u8, @tagName(op), "icmp_")) return null;
    var os: [4]Operand = undefined;
    const ops = va.instOps(func, def, &os) orelse return null;
    if (ops[0] != .value or (constant_only and va.constIntOperand(func, ops[1]) == null)) return null;
    return ops[0].value;
}

/// Materializes `op` as a value in block `blk` (literals become `const` instructions).
fn asValue(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, blk: ids.BlockId, op: Operand, ty: ids.TypeId) !ids.ValueId {
    switch (op) {
        .value => |v| return v,
        .literal => |lit| {
            const c = try func.appendRichInst(allocator, blk, opcodes.info(.const_op).id, ty, &.{.{ .literal = lit }}, &.{ty}, &.{}, .none, func.span, false, &mod.types, mod.ctx.limits);
            return func.instResults(c).?[0];
        },
    }
}

pub fn killTerm(func: *module_mod.Function, b: ids.BlockId) void {
    const t = lastLive(func, b).?;
    func.insts.items[t.toIndex().?].alive = false;
}

pub fn rehome(allocator: std.mem.Allocator, func: *module_mod.Function, into: ids.BlockId, from: ids.BlockId) !void {
    for (func.blocks.items[from.toIndex().?].insts.items) |iid| {
        const ii = iid.toIndex().?;
        if (!func.insts.items[ii].alive) continue;
        func.insts.items[ii].block = into;
        try func.blocks.items[into.toIndex().?].insts.append(allocator, iid);
    }
    const fb = &func.blocks.items[from.toIndex().?];
    fb.insts.clearRetainingCapacity();
    fb.params.clearRetainingCapacity();
    fb.alive = false;
}

/// Replaces block `m`'s parameters by `select cond, a, b` (or the common value) created in `x`.
pub fn bindParams(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, x: ids.BlockId, m: ids.BlockId, cond: ?ids.ValueId, t_args: []const Operand, f_args: []const Operand) !void {
    const params = func.blocks.items[m.toIndex().?].params.items;
    for (params, 0..) |p, k| {
        const ty = func.values.items[p.toIndex().?].ty;
        const a = t_args[k];
        const b = if (cond != null) f_args[k] else a;
        const v = if (cond == null or va.operandsIdentical(a, b))
            try asValue(allocator, mod, func, x, a, ty)
        else blk: {
            const av = try asValue(allocator, mod, func, x, a, ty);
            const bv = try asValue(allocator, mod, func, x, b, ty);
            const s = try func.appendRichInst(allocator, x, opcodes.info(.select).id, ty, &.{ .{ .value = cond.? }, .{ .value = av }, .{ .value = bv } }, &.{ty}, &.{}, .none, func.span, false, &mod.types, mod.ctx.limits);
            break :blk func.instResults(s).?[0];
        };
        _ = use_def_mod.replaceAllUses(func, p, v);
    }
}

/// Ends `x` with `jump m(select cond, a, b, ...)`.
pub fn jumpWithSelects(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, x: ids.BlockId, m: ids.BlockId, cond: ids.ValueId, t_args: []const Operand, f_args: []const Operand) !void {
    const params = func.blocks.items[m.toIndex().?].params.items;
    var args: std.ArrayList(Operand) = .empty;
    defer args.deinit(allocator);
    for (params, 0..) |p, k| {
        const ty = func.values.items[p.toIndex().?].ty;
        if (va.operandsIdentical(t_args[k], f_args[k])) {
            try args.append(allocator, t_args[k]);
            continue;
        }
        const av = try asValue(allocator, mod, func, x, t_args[k], ty);
        const bv = try asValue(allocator, mod, func, x, f_args[k], ty);
        const s = try func.appendRichInst(allocator, x, opcodes.info(.select).id, ty, &.{ .{ .value = cond }, .{ .value = av }, .{ .value = bv } }, &.{ty}, &.{}, .none, func.span, false, &mod.types, mod.ctx.limits);
        try args.append(allocator, .{ .value = func.instResults(s).?[0] });
    }
    const span = try func.appendEdgeArgs(allocator, args.items);
    _ = try func.appendRichInst(allocator, x, opcodes.info(.jump).id, types.TypePool.void_id, &.{}, &.{}, &.{}, .{ .jump = .{ .target = m, .args = span } }, func.span, false, &mod.types, mod.ctx.limits);
}

/// If-converts the body of `lp` in place. Returns true when the body became a single block; `before`
/// then holds the function as it was if the loop should keep its branches unless it is vectorized.
pub fn convertLoop(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func: *module_mod.Function,
    cfg: *const cfg_mod.CfgAnalysis,
    lp: loops_mod.NaturalLoop,
    limits: Limits,
    before: *?module_mod.Function,
) !bool {
    var steps: [2 * max_region]Step = undefined;
    var scalar_branches: bool = undefined;
    const n_steps = plan(func, cfg, lp, limits, &steps, &scalar_branches) orelse return false;
    var sim = initSim(func, cfg, lp, limits).?;
    if (scalar_branches and before.* == null) before.* = try func.clone(allocator);
    try passEmpty(allocator, func, cfg, lp);
    try castOnEdges(allocator, mod, func, lp);
    for (steps[0..n_steps]) |st| {
        switch (st) {
            .straight => |s| {
                const xb = sim.blocks[s.x];
                const yb = sim.blocks[s.y];
                const term = lastLive(func, xb).?;
                const args = edgeArgs(func, term, null);
                func.workFor(lastLive(func, xb).?);
                defer func.work_loc = 0;
                killTerm(func, xb);
                try bindParams(allocator, mod, func, xb, yb, null, args, args);
                try rehome(allocator, func, xb, yb);
            },
            .hammock => |h| {
                const xb = sim.blocks[h.x];
                const mb = sim.blocks[h.m];
                const term = lastLive(func, xb).?;
                var os: [4]Operand = undefined;
                const cond = (va.instOps(func, term, &os).?)[0].value;
                // Arguments reaching the merge block along each side.
                const t_args = if (h.t_arm) |t| edgeArgs(func, lastLive(func, sim.blocks[t]).?, null) else edgeArgs(func, term, true);
                const f_args = if (h.f_arm) |f| edgeArgs(func, lastLive(func, sim.blocks[f]).?, null) else edgeArgs(func, term, false);
                const t_edge = edgeArgs(func, term, true);
                const f_edge = edgeArgs(func, term, false);
                func.workFor(lastLive(func, xb).?);
                defer func.work_loc = 0;
                killTerm(func, xb);
                if (h.t_arm) |t| {
                    killTerm(func, sim.blocks[t]);
                    try keepStores(allocator, mod, func, sim.blocks[t], cond, true);
                    try bindParams(allocator, mod, func, xb, sim.blocks[t], null, t_edge, t_edge);
                    try rehome(allocator, func, xb, sim.blocks[t]);
                }
                if (h.f_arm) |f| {
                    killTerm(func, sim.blocks[f]);
                    try keepStores(allocator, mod, func, sim.blocks[f], cond, false);
                    try bindParams(allocator, mod, func, xb, sim.blocks[f], null, f_edge, f_edge);
                    try rehome(allocator, func, xb, sim.blocks[f]);
                }
                if (h.shared) {
                    try jumpWithSelects(allocator, mod, func, xb, mb, cond, t_args, f_args);
                } else {
                    try bindParams(allocator, mod, func, xb, mb, cond, t_args, f_args);
                    try rehome(allocator, func, xb, mb);
                }
            },
        }
        applyToSim(&sim, st);
    }
    _ = mod.bumpRevision();
    return true;
}
