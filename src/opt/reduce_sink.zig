//! P6.Z2: sums of vectorized inner loops stay in a vector register across the loop around them.
//!
//!   outer(%s):  .. %e = reduce.add %v .. %s1 = add %s, %e .. jump outer(%s1)
//!
//! becomes a sum of vectors that is folded once, where the outer loop ends:
//!
//!   outer(%w):  .. %w1 = add %w, %v .. jump outer(%w1)       with %w = 0 at the start
//!   exit:       %s = add %start, (reduce.add %w)
//!
//! Integer addition is associative and wraps, so the result is the same for every trip count, zero
//! included. The value must have no other reader inside the loop, and the loop ends in its header
//! only, in a block nothing else reaches.

const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const cfg_mod = @import("cfg.zig");
const loops_mod = @import("loops.zig");
const lsr = @import("lsr.zig");
const use_def_mod = @import("use_def.zig");
const va = @import("vec_analysis.zig");

const Operand = module_mod.Operand;

/// Returns the number of sums that became vectors.
pub fn run(allocator: std.mem.Allocator, mod: *module_mod.Module, f_idx: usize) module_mod.ModuleError!u32 {
    const func = &mod.functions.items[f_idx];
    const any = for (func.insts.items, 0..) |inst, i| {
        if (inst.alive and va.opcodeOf(func, @fromBackingInt(@intCast(i))) == .reduce_add) break true;
    } else false;
    if (!any) return 0;
    var cfg = try cfg_mod.CfgAnalysis.compute(allocator, func);
    defer cfg.deinit(allocator);
    if (cfg.is_irreducible or !cfg.has_cycle) return 0;
    var li = try loops_mod.LoopInfo.compute(allocator, func, &cfg);
    defer li.deinit(allocator);
    if (li.skipped_irreducible) return 0;
    const in_loop = try allocator.alloc(bool, cfg.num_blocks);
    defer allocator.free(in_loop);

    // No block appears or goes away, so the loops stay valid.
    var n: u32 = 0;
    for (li.loops) |lp| {
        const pre = lp.preheader orelse continue;
        if (lp.latches.len != 1) continue;
        @memset(in_loop, false);
        for (lp.body_blocks) |b| in_loop[b.toIndex().?] = true;
        const exit = onlyExit(&cfg, lp, in_loop) orelse continue;
        var k: usize = 0;
        while (k < func.blocks.items[lp.header.toIndex().?].params.items.len) : (k += 1) {
            if (try sink(allocator, mod, func, lp, pre, exit, in_loop, k)) n += 1;
        }
    }
    return n;
}

fn onlyExit(cfg: *const cfg_mod.CfgAnalysis, lp: loops_mod.NaturalLoop, in_loop: []const bool) ?ids.BlockId {
    var exit: ?ids.BlockId = null;
    for (lp.body_blocks) |b| for (cfg.succs(b)) |s| {
        if (in_loop[s]) continue;
        if (exit != null or !ids.BlockId.eql(b, lp.header)) return null;
        exit = @fromBackingInt(s);
    };
    const x = exit orelse return null;
    return if (cfg.preds(x).len == 1) x else null;
}

fn sink(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func: *module_mod.Function,
    lp: loops_mod.NaturalLoop,
    pre: ids.BlockId,
    exit: ids.BlockId,
    in_loop: []const bool,
    k: usize,
) module_mod.ModuleError!bool {
    const latch = lp.latches[0];
    const p = func.blocks.items[lp.header.toIndex().?].params.items[k];
    const ty = va.valueType(func, p);
    if (!va.isIntType(&mod.types, ty)) return false;
    const next = (lsr.edgeArgs(func, latch, lp.header) orelse return false)[k];
    const start = (lsr.edgeArgs(func, pre, lp.header) orelse return false)[k];
    if (next != .value) return false;
    const add = defIn(func, next.value, in_loop, .add) orelse return false;
    var as: [4]Operand = undefined;
    const aops = va.instOps(func, add, &as) orelse return false;
    const p_first = aops[0] == .value and ids.ValueId.eql(aops[0].value, p);
    const other = if (p_first) aops[1] else aops[0];
    if (!p_first and !(aops[1] == .value and ids.ValueId.eql(aops[1].value, p))) return false;
    if (other != .value or ids.ValueId.eql(other.value, p)) return false;
    const red = defIn(func, other.value, in_loop, .reduce_add) orelse return false;
    var rs: [4]Operand = undefined;
    const rops = va.instOps(func, red, &rs) orelse return false;
    if (rops[0] != .value) return false;

    var ud = try use_def_mod.UseDefAnalysis.compute(allocator, func);
    defer ud.deinit(allocator);
    if (ud.useCount(next.value) != 1) return false;
    const exit_args = lsr.edgeArgs(func, lp.header, exit) orelse return false;
    const h_term = func.blocks.items[lp.header.toIndex().?].insts.getLast();
    for (ud.usesOf(p)) |u| {
        if (ids.InstId.eql(u.inst, add)) continue;
        // The way out: the only arguments the terminator of the header may pass on.
        if (ids.InstId.eql(u.inst, h_term)) {
            if (u.slot >= exit_args.len or exit_args[u.slot] != .value or !ids.ValueId.eql(exit_args[u.slot].value, p)) return false;
            if (u.kind != .branch_then_arg and u.kind != .branch_else_arg) return false;
            continue;
        }
        if (in_loop[func.insts.items[u.inst.toIndex().?].block.toIndex().?]) return false;
    }

    const vt = va.valueType(func, rops[0].value);
    // The accumulator of the inner loop started at zero.
    var term = rops[0].value;
    if (defIn(func, term, in_loop, .add)) |d| {
        var ts: [4]Operand = undefined;
        const t = va.instOps(func, d, &ts).?;
        for (0..2) |i| if (t[i] == .value and t[1 - i] == .value and isZeroSplat(func, t[i].value)) {
            term = t[1 - i].value;
            break;
        };
    }
    const zero = zero: {
        var b = before(allocator, mod, func, pre, null);
        break :zero try b.splat(vt, try b.constant(mod.types.get(vt).?.vec.elem, .{ .int = 0 }));
    };
    const w = try func.addBlockParam(allocator, lp.header, vt, &mod.types, mod.ctx.limits);
    const w1 = w1: {
        var b = before(allocator, mod, func, func.insts.items[add.toIndex().?].block, add);
        break :w1 try b.binop(.add, .{ .value = w }, .{ .value = term }, vt);
    };
    const sum = sum: {
        const list = func.blocks.items[exit.toIndex().?].insts.items;
        var b = before(allocator, mod, func, exit, list[0]);
        const r = try b.value(.reduce_add, types.TypePool.void_id, &.{.{ .value = w }}, ty, .none);
        if (va.constIntOperand(func, start) == 0) break :sum r;
        break :sum try b.binop(.add, start, .{ .value = r }, ty);
    };

    // The old sum: its parameter has no reader left and goes with the dead ones.
    const none: Operand = .{ .literal = .{ .int = 0 } };
    var args: std.ArrayList(Operand) = .empty;
    defer args.deinit(allocator);
    try args.appendSlice(allocator, lsr.edgeArgs(func, lp.header, exit).?);
    const params = func.blocks.items[exit.toIndex().?].params.items;
    for (args.items, params) |*a, q| {
        if (a.* != .value or !ids.ValueId.eql(a.value, p)) continue;
        a.* = none;
        _ = use_def_mod.replaceAllUses(func, q, sum);
    }
    try lsr.setEdgeArgs(allocator, func, lp.header, exit, args.items);
    args.clearRetainingCapacity();
    try args.appendSlice(allocator, lsr.edgeArgs(func, latch, lp.header).?);
    args.items[k] = none;
    try args.append(allocator, .{ .value = w1 });
    try lsr.setEdgeArgs(allocator, func, latch, lp.header, args.items);
    try lsr.extendEdge(allocator, func, pre, lp.header, &.{.{ .value = zero }});
    va.eraseInst(func, add);
    if (ud.useCount(other.value) == 1) va.eraseInst(func, red);
    _ = use_def_mod.replaceAllUses(func, p, sum);
    _ = mod.bumpRevision();
    return true;
}

fn defIn(func: *const module_mod.Function, v: ids.ValueId, in_loop: []const bool, op: anytype) ?ids.InstId {
    const d = va.defInst(func, v) orelse return null;
    if (va.opcodeOf(func, d) != op or !in_loop[func.insts.items[d.toIndex().?].block.toIndex().?]) return null;
    return d;
}

fn isZeroSplat(func: *const module_mod.Function, v: ids.ValueId) bool {
    const d = va.defInst(func, v) orelse return false;
    if (va.opcodeOf(func, d) != .splat) return false;
    var os: [4]Operand = undefined;
    const ops = va.instOps(func, d, &os) orelse return false;
    return va.constIntOperand(func, ops[0]) == 0;
}

/// Builds in front of `at`, or of the terminator.
fn before(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, block: ids.BlockId, at: ?ids.InstId) va.Builder {
    const list = func.blocks.items[block.toIndex().?].insts.items;
    const pos = if (at) |i| std.mem.indexOfScalar(ids.InstId, list, i).? else list.len - 1;
    return .{ .allocator = allocator, .mod = mod, .func = func, .block = block, .cursor = pos };
}

test "P6.Z2 a sum over two loops folds its vector once; one that is read inside or subtracted stays" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    const target_mod = @import("../target/target.zig");
    const alloc = std.testing.allocator;
    const Case = struct { start: []const u8 = "%k", next: []const u8 = "add %s, %e", more: []const u8 = "", exit: []const u8 = "done(%s)", n: u32 };
    for ([_]Case{
        .{ .n = 1 },
        .{ .start = "0", .n = 1 },
        .{ .next = "add %e, %s", .n = 1 },
        .{ .next = "sub %s, %e", .n = 0 },
        .{ .next = "mul %s, %e", .n = 0 },
        .{ .more = "    %z = xor %q, %s\n", .n = 0 },
        .{ .more = "    %z = xor %q, %s1\n", .n = 0 },
        .{ .more = "    %z = xor %q, %e\n", .n = 1 },
    }, 0..) |c, ci| {
        errdefer std.debug.print("case {d}\n", .{ci});
        const src = try std.fmt.allocPrint(alloc,
            \\hir 0.1
            \\module @m
            \\func @f(%n: isize, %k: i32) -> i32 {{
            \\entry:
            \\    jump h(0, {s}, 0)
            \\h(%i: isize, %s: i32, %q: i32):
            \\    %go = icmp.slt %i, %n
            \\    branch %go, b, {s}
            \\b:
            \\    %t = trunc.i32 %i
            \\    %u = add %t, %k
            \\    %x = splat.vec<4, i32> %u
            \\    %v = insertlane %x, %t, 2
            \\    %e = reduce.add %v
            \\    %s1 = {s}
            \\{s}    %q1 = add {s}, 1
            \\    %i1 = add %i, 1
            \\    jump h(%i1, %s1, %q1)
            \\done(%r: i32):
            \\    %o = mul %q, 77
            \\    %w = add %r, %o
            \\    ret %w
            \\}}
        , .{ c.start, c.exit, c.next, c.more, if (c.more.len > 0) "%z" else "%q" });
        defer alloc.free(src);
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 16);
        defer diags.deinit();
        var base = try parser.parse(&ctx, src, &diags);
        defer base.deinit();
        try verifier.verify(&base, &diags, .{});
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        try verifier.verify(&m, &diags, .{});
        try std.testing.expectEqual(c.n, try run(alloc, &m, 0));
        try verifier.verify(&m, &diags, .{});
        for ([_]i64{ -1, 0, 1, 2, 9 }) |n| {
            const args = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .i32_val = 0x7ffffff0 } };
            var a = try interp.runFunction(alloc, &base, "f", &args, .{ .target = target_mod.Target.x86_64_linux });
            defer a.deinit();
            var b = try interp.runFunction(alloc, &m, "f", &args, .{ .target = target_mod.Target.x86_64_linux });
            defer b.deinit();
            try std.testing.expectEqual(a.status.returned[0].i32_val, b.status.returned[0].i32_val);
        }
    }
}
