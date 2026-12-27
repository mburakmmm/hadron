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
//!     scanner is mostly predicted. Tests of overflow flags stay branches too: overflow is rare.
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
    var st: State = .{ .allocator = allocator, .func = func, .pool = &mod.types, .arch = target.arch, .opts = opts, .preds = preds, .loop_of = loop_of, .loops = li.loops };
    defer allocator.free(st.marked);

    // Inner branches first: the arms of an outer one are then straight-line code.
    var n: u32 = 0;
    var k = cfg.rpo.len;
    while (k > 0) {
        k -= 1;
        const x: ids.BlockId = @fromBackingInt(cfg.rpo[k]);
        if (!budget.consumeVisit(1)) break;
        const p = try plan(&st, x) orelse continue;
        if (!budget.consumeRewrite(1)) break;
        try apply(allocator, mod, &st, x, p);
        n += 1;
    }
    if (n > 0) _ = mod.bumpRevision();
    return n;
}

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
    if (w.overflow or !(w.loaded or (w.varying and p.t != null and p.f != null))) return null;
    if (w.loaded) {
        if (!try freeOfAddresses(st, st.loops[lp], p.m, a, b)) return null;
        if (!st.opts.compared and st.compared and comparedLater(st, st.loops[lp])) return null;
    }
    return p;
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
        for (w.lp.latches) |l| {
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
                    .switch_data => return false,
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
