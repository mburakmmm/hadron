//! P6.R9: `select` that steers a loop becomes a branch.
//!
//! `pc = cond ? target : pc + 1`, where `cond` compares values loaded through `pc`, makes every trip
//! wait for the loads and the compare of the trip before. As a branch the processor predicts the next
//! `pc` and runs the trips side by side. Interpreters, parsers and list walks have this shape.
//!
//! The rule is narrow on purpose, because a `select` is the better choice where the outcome is hard to
//! predict: one arm steps the loop value by a constant other than zero (the usual way on), the other
//! is not computed from it by arithmetic (a jump elsewhere; the halves of a binary search are), and
//! the condition is at least two dependent loads behind the loop value, about the cost of a
//! misprediction shared by a few trips.
const std = @import("std");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const addr_fold = @import("../target/addr_fold.zig");

const Operand = module_mod.Operand;
const min_loads = 2;

/// How a value depends on the loop value.
const Reach = struct {
    /// By arithmetic alone.
    direct: bool = false,
    /// The longest chain of loads between them; 0 = none.
    loads: u8 = 0,
};

const Walk = struct {
    func: *const module_mod.Function,
    root: ids.ValueId,
    /// Visits left; running out means "unknown".
    fuel: u32 = 48,

    fn reach(w: *Walk, op: Operand) ?Reach {
        if (op != .value) return .{};
        if (ids.ValueId.eql(op.value, w.root)) return .{ .direct = true };
        if (w.fuel == 0) return null;
        w.fuel -= 1;
        const def = defOf(w.func, op) orelse return .{};
        var r: Reach = .{};
        var buf: [4]Operand = undefined;
        for (operandsOf(w.func, def, &buf) orelse return null) |o| {
            const x = w.reach(o) orelse return null;
            r.direct = r.direct or x.direct;
            r.loads = @max(r.loads, x.loads);
        }
        return switch (opcodes.fromId(w.func.insts.items[def.toIndex().?].opcode) orelse return null) {
            .load => .{ .loads = if (r.direct or r.loads > 0) r.loads +| 1 else 0 },
            .call, .call_indirect => null,
            else => r,
        };
    }
};

fn defOf(func: *const module_mod.Function, op: Operand) ?ids.InstId {
    if (op != .value) return null;
    const def = func.values.items[op.value.toIndex() orelse return null].def;
    return if (def == .inst_result) def.inst_result.inst else null;
}

fn operandsOf(func: *const module_mod.Function, iid: ids.InstId, buf: *[4]Operand) ?[]const Operand {
    if (func.instRichOperands(iid)) |ops| return ops;
    const vals = func.instOperands(iid) orelse return null;
    if (vals.len > buf.len) return null;
    for (vals, buf[0..vals.len]) |v, *o| o.* = .{ .value = v };
    return buf[0..vals.len];
}

/// `root + c` with a constant `c` other than zero.
fn isStep(func: *const module_mod.Function, op: Operand, root: ids.ValueId) bool {
    const def = defOf(func, op) orelse return false;
    const hop = opcodes.fromId(func.insts.items[def.toIndex().?].opcode) orelse return false;
    if (hop != .add and hop != .sub) return false;
    var buf: [4]Operand = undefined;
    const ops = operandsOf(func, def, &buf) orelse return false;
    if (ops.len != 2 or ops[0] != .value or !ids.ValueId.eql(ops[0].value, root)) return false;
    return (addr_fold.intConstOf(func, ops[1]) orelse return false) != 0;
}

fn steersLoop(func: *const module_mod.Function, sel: []const Operand, root: ids.ValueId) bool {
    const other = if (isStep(func, sel[1], root)) sel[2] else if (isStep(func, sel[2], root)) sel[1] else return false;
    var w: Walk = .{ .func = func, .root = root };
    if ((w.reach(other) orelse return false).direct) return false;
    return (w.reach(sel[0]) orelse return false).loads >= min_loads;
}

/// Returns the number of `select`s turned into branches. Blocks stay as they are; a `jump` becomes a
/// `branch` with both edges to the same block.
pub fn run(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function) module_mod.ModuleError!u32 {
    var n: u32 = 0;
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive or blk.insts.items.len == 0) continue;
        const term = blk.insts.items[blk.insts.items.len - 1];
        if (!func.insts.items[term.toIndex().?].alive) continue;
        const extra = func.instExtra(term) orelse continue;
        if (extra != .jump) continue;
        const edge = extra.jump;
        const params = func.blocks.items[edge.target.toIndex().?].params.items;
        const slot, const cond = for (params, 0..) |p, k| {
            const arg = func.edge_arg_pool.items[edge.args.start + k];
            const def = defOf(func, arg) orelse continue;
            const inst = func.insts.items[def.toIndex().?];
            if (opcodes.fromId(inst.opcode) != .select or !ids.BlockId.eql(inst.block, bid)) continue;
            var buf: [4]Operand = undefined;
            const sel = operandsOf(func, def, &buf) orelse continue;
            if (sel.len != 3 or sel[0] != .value or !steersLoop(func, sel, p)) continue;
            break .{ k, sel[0] };
        } else continue;

        const def = defOf(func, func.edge_arg_pool.items[edge.args.start + slot]).?;
        var buf: [4]Operand = undefined;
        const sel = operandsOf(func, def, &buf).?;
        const arms = [2]Operand{ sel[1], sel[2] };
        var edges: [2]module_mod.Edge = undefined;
        for (arms, &edges) |arm, *e| {
            const old = edge.args.slice(Operand, func.edge_arg_pool.items);
            const args = try allocator.dupe(Operand, old);
            defer allocator.free(args);
            args[slot] = arm;
            e.* = .{ .target = edge.target, .args = try func.appendEdgeArgs(mod.ctx.allocator, args) };
        }
        const span = func.inst_spans.items[term.toIndex().?];
        func.insts.items[term.toIndex().?].alive = false;
        _ = func.blocks.items[bid.toIndex().?].insts.pop();
        const ty = func.insts.items[term.toIndex().?].ty;
        _ = try func.appendRichInst(mod.ctx.allocator, bid, opcodes.info(.branch).id, ty, &.{cond}, &.{}, &.{}, .{ .branch = .{ .then_edge = edges[0], .else_edge = edges[1] } }, span, false, &mod.types, mod.ctx.limits);
        n += 1;
    }
    return n;
}

test "P6.R9 select_branch: a loaded condition that steers the loop is branched on, a search is not" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    // `%pc` walks a table of jumps; @walk qualifies. @search: both arms come from `%pc`. @near: only
    // one load. @hold: the usual way on does not move. @fixed: the condition does not wait for `%pc`.
    const head =
        \\(%a: ptr, %b: ptr, %k: i64) -> isize {
        \\entry:
        \\    jump lp(0, 64)
        \\lp(%pc: isize, %left: i64):
        \\    %go = icmp.ne %left, 0
        \\    branch %go, body, done
        \\body:
        \\    %l1 = sub %left, 1
        \\    %p = ptrindex.i64 %a, %pc
        \\    %w = load.i64 %p [align(8)]
        \\    %at = trunc.isize %w
        \\    %q = ptrindex.i64 %b, %at
        \\    %v = load.i64 %q [align(8)]
        \\    %next = add %pc, 1
        \\    %half = lshr %pc, 1
        \\
    ;
    const tail =
        \\
        \\    jump lp(%n, %l1)
        \\done:
        \\    ret %pc
        \\}
        \\
    ;
    const Case = struct { name: []const u8, body: []const u8, want: u32 };
    const cases = [_]Case{
        .{ .name = "walk", .body = "    %c = icmp.eq %v, %k\n    %n = select %c, %at, %next", .want = 1 },
        .{ .name = "swapped", .body = "    %c = icmp.eq %v, %k\n    %n = select %c, %next, 0", .want = 1 },
        .{ .name = "search", .body = "    %c = icmp.eq %v, %k\n    %n = select %c, %half, %next", .want = 0 },
        .{ .name = "near", .body = "    %c = icmp.eq %w, %k\n    %n = select %c, 0, %next", .want = 0 },
        .{ .name = "hold", .body = "    %c = icmp.eq %v, %k\n    %n = select %c, %at, %pc", .want = 0 },
        .{ .name = "fixed", .body = "    %c = icmp.eq %k, 3\n    %n = select %c, %at, %next", .want = 0 },
    };
    for (cases) |c| {
        const src = try std.mem.concat(alloc, u8, &.{ "hir 0.1\nmodule @t\nfunc @", c.name, head, c.body, tail });
        defer alloc.free(src);
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 8);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        try std.testing.expectEqual(c.want, try run(alloc, &mod, &mod.functions.items[0]));
        _ = mod.bumpRevision();
        try verifier.verify(&mod, &diags, .{});
    }
}
