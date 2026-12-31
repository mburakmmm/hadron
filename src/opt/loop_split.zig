//! P6.Z3: a counted loop is divided where a condition on its counter changes.
//!
//!   for i in 0..80 { if (i < 20) A else B }      ->  for i in 0..20 { A }  for i in 20..80 { B }
//!   for k in 0..64 { S; if (k != 63) T }         ->  for k in 0..63 { S; T }  S
//!
//! The first loop is a copy of the second with the smaller bound; it always continues in
//! the second one, which has the iterations left. Both run the same iterations in the same order as
//! before, so nothing observable changes. Inside each part the condition is a constant, and so is every
//! other compare of the counter whose answer is the same over the whole part.

const std = @import("std");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const cfg_mod = @import("cfg.zig");
const loops_mod = @import("loops.zig");
const unroll = @import("loop_unroll.zig");
const dce_mod = @import("dce.zig");
const use_def_mod = @import("use_def.zig");
const va = @import("vec_analysis.zig");

const Operand = module_mod.Operand;
/// Per function.
const max_splits = 6;

const Range = struct { lo: i128, hi: i128 };

const Plan = struct {
    lp: loops_mod.NaturalLoop,
    pre: ids.BlockId,
    iv_idx: usize,
    iv_ty: ids.TypeId,
    /// The first loop runs while the counter is below this.
    at: i64,
    /// The counter where the second loop starts, if known.
    next: ?i64,
    first: Range,
    second: Range,
};

/// Returns the number of loops divided.
pub fn run(allocator: std.mem.Allocator, mod: *module_mod.Module, f_idx: usize, max_insts: u32) module_mod.ModuleError!u32 {
    const func = &mod.functions.items[f_idx];
    var n: u32 = 0;
    while (n < max_splits and mayApply(func)) : (n += 1) {
        var cfg = try cfg_mod.CfgAnalysis.compute(allocator, func);
        defer cfg.deinit(allocator);
        if (cfg.is_irreducible or !cfg.has_cycle) break;
        var li = try loops_mod.LoopInfo.compute(allocator, func, &cfg);
        defer li.deinit(allocator);
        if (li.skipped_irreducible) break;
        const plan = for (li.loops) |lp| {
            if (analyze(func, &mod.types, &cfg, lp, max_insts)) |p| break p;
        } else break;
        try split(allocator, mod, func, plan);
        dce_mod.dropDead(func);
        _ = mod.bumpRevision();
    }
    return n;
}

/// Cheap: some block compares a parameter of another block with a constant.
fn mayApply(func: *const module_mod.Function) bool {
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            const c = compareOf(func, iid) orelse continue;
            switch (func.values.items[c.x.toIndex().?].def) {
                .block_param => |bp| if (!ids.BlockId.eql(bp.block, bid)) return true,
                else => {},
            }
        }
    }
    return false;
}

const Compare = struct { op: opcodes.Opcode, x: ids.ValueId, c: i64 };

fn compareOf(func: *const module_mod.Function, iid: ids.InstId) ?Compare {
    if (!func.insts.items[iid.toIndex().?].alive) return null;
    const op = va.opcodeOf(func, iid) orelse return null;
    switch (op) {
        .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => {},
        else => return null,
    }
    var os: [4]Operand = undefined;
    const ops = va.instOps(func, iid, &os) orelse return null;
    if (ops.len != 2 or ops[0] != .value) return null;
    return .{ .op = op, .x = ops[0].value, .c = va.constIntOperand(func, ops[1]) orelse return null };
}

/// The answer of `x op c` for every `x` in `r`, if it is the same.
fn decide(op: opcodes.Opcode, c: i128, r: Range) ?bool {
    const less = r.hi < c;
    const more = r.lo > c;
    const same = r.lo == c and r.hi == c;
    // Numbers that are not negative compare alike in both ways.
    const plain = r.lo >= 0 and c >= 0;
    return switch (op) {
        .icmp_eq => if (same) true else if (less or more) false else null,
        .icmp_ne => if (same) false else if (less or more) true else null,
        .icmp_ult, .icmp_slt => if (op == .icmp_ult and !plain) null else if (less) true else if (r.lo >= c) false else null,
        .icmp_uge, .icmp_sge => if (op == .icmp_uge and !plain) null else if (less) false else if (r.lo >= c) true else null,
        .icmp_ule, .icmp_sle => if (op == .icmp_ule and !plain) null else if (r.hi <= c) true else if (more) false else null,
        .icmp_ugt, .icmp_sgt => if (op == .icmp_ugt and !plain) null else if (r.hi <= c) false else if (more) true else null,
        else => null,
    };
}

fn analyze(func: *const module_mod.Function, pool: *const types.TypePool, cfg: *const cfg_mod.CfgAnalysis, lp: loops_mod.NaturalLoop, max_insts: u32) ?Plan {
    const pre = lp.preheader orelse return null;
    if (lp.latches.len != 1 or lp.body_blocks.len < 2) return null;
    const h = lp.header;
    const latch = lp.latches[0];
    if (ids.BlockId.eql(latch, h)) return null;
    const pre_args = unroll.jumpArgs(func, unroll.terminator(func, pre) orelse return null, h) orelse return null;
    const latch_args = unroll.jumpArgs(func, unroll.terminator(func, latch) orelse return null, h) orelse return null;
    const h_blk = &func.blocks.items[h.toIndex().?];
    if (h_blk.insts.items.len != 2) return null;
    const br = switch (func.instExtra(h_blk.insts.items[1]) orelse return null) {
        .branch => |x| x,
        else => return null,
    };
    if (!unroll.contains(lp.body_blocks, br.then_edge.target) or unroll.contains(lp.body_blocks, br.else_edge.target)) return null;
    const cmp = h_blk.insts.items[0];
    if (va.opcodeOf(func, cmp) != .icmp_slt) return null;
    var cs: [4]Operand = undefined;
    const cops = va.instOps(func, cmp, &cs) orelse return null;
    if (cops[0] != .value) return null;
    const iv = cops[0].value;
    const ivk = for (h_blk.params.items, 0..) |p, k| {
        if (ids.ValueId.eql(p, iv)) break k;
    } else return null;
    const iv_ty = va.valueType(func, iv);
    const max: i128 = switch (pool.get(iv_ty) orelse return null) {
        .i32 => std.math.maxInt(i32),
        .i64 => std.math.maxInt(i64),
        // The width is the target's.
        .isize => std.math.maxInt(i32),
        else => return null,
    };
    // `iv + step`, which may not wrap: it stays at or below the bound plus the step.
    if (latch_args[ivk] != .value) return null;
    const inc = va.defInst(func, latch_args[ivk].value) orelse return null;
    if (va.opcodeOf(func, inc) != .add) return null;
    var is: [4]Operand = undefined;
    const iops = va.instOps(func, inc, &is) orelse return null;
    if (iops[0] != .value or !ids.ValueId.eql(iops[0].value, iv)) return null;
    const step = va.constIntOperand(func, iops[1]) orelse return null;
    if (step < 1 or step > 1 << 20) return null;
    // With a bound that is not known the code grows as much and nothing got faster (`chunker`).
    const bound = va.constIntOperand(func, cops[1]) orelse return null;
    if (bound > max - step) return null;
    const start = va.constIntOperand(func, pre_args[ivk]);
    // Loops this short unroll completely.
    if (start) |s| if (@divFloor(@as(i128, bound) - s + step - 1, step) <= 16) return null;

    var n: u32 = 0;
    var leaves = false;
    for (lp.body_blocks) |b| {
        for (func.blocks.items[b.toIndex().?].insts.items) |iid| {
            if (!func.insts.items[iid.toIndex().?].alive) continue;
            if (va.opcodeOf(func, iid) == .stackalloc) return null;
            n += 1;
        }
        if (!ids.BlockId.eql(b, h)) for (cfg.succs(b)) |t| {
            leaves = leaves or !unroll.contains(lp.body_blocks, @fromBackingInt(t));
        };
    }
    if (n > max_insts) return null;

    // The counter inside the body.
    const lo: i128 = start orelse std.math.minInt(i64);
    const hi: i128 = @as(i128, bound) - 1;
    const last: ?i128 = if (start) |s| s + @divFloor(hi - s, step) * step else null;
    var at: ?i128 = null;
    for (lp.body_blocks) |b| {
        if (ids.BlockId.eql(b, h)) continue;
        for (func.blocks.items[b.toIndex().?].insts.items) |iid| {
            const c = compareOf(func, iid) orelse continue;
            if (!ids.ValueId.eql(c.x, iv) or decide(c.op, c.c, .{ .lo = lo, .hi = last orelse hi }) != null) continue;
            const t: i128 = switch (c.op) {
                .icmp_slt, .icmp_sge => c.c,
                .icmp_sle, .icmp_sgt => @as(i128, c.c) + 1,
                .icmp_ult, .icmp_uge => if (lo >= 0 and c.c >= 0) c.c else continue,
                .icmp_ule, .icmp_ugt => if (lo >= 0 and c.c >= 0) @as(i128, c.c) + 1 else continue,
                // One iteration at either end.
                else => if (start != null and c.c == start.?) @as(i128, c.c) + 1 else if (last != null and c.c == last.?) c.c else continue,
            };
            if (t <= lo or t > hi or t > max - step) continue;
            if (at == null or t < at.?) at = t;
        }
    }
    const t = at orelse return null;
    if (leaves and unroll.readOutside(func, cfg, lp.body_blocks)) return null;
    const next: ?i64 = if (last != null) @intCast(start.? + @divFloor(t - start.? + step - 1, step) * step) else null;
    return .{
        .lp = lp,
        .pre = pre,
        .iv_idx = ivk,
        .iv_ty = iv_ty,
        .at = @intCast(t),
        .next = next,
        .first = .{ .lo = lo, .hi = t - 1 },
        .second = .{ .lo = next orelse t, .hi = last orelse hi },
    };
}

fn split(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, p: Plan) module_mod.ModuleError!void {
    const gpa = mod.ctx.allocator;
    const limits = mod.ctx.limits;
    const h = p.lp.header;
    const blocks = p.lp.body_blocks;
    const iv = func.blocks.items[h.toIndex().?].params.items[p.iv_idx];
    const pre_term = unroll.terminator(func, p.pre).?;
    var bp: va.Builder = .{ .allocator = gpa, .mod = mod, .func = func, .block = p.pre, .cursor = func.blocks.items[p.pre.toIndex().?].insts.items.len - 1 };
    const at = try bp.constant(p.iv_ty, .{ .int = p.at });
    const yes = try bp.constant(types.TypePool.bool_id, .{ .boolean = true });
    const no = try bp.constant(types.TypePool.bool_id, .{ .boolean = false });

    var map: std.AutoHashMapUnmanaged(u32, Operand) = .empty;
    defer map.deinit(allocator);
    const new = try allocator.alloc(ids.BlockId, blocks.len);
    defer allocator.free(new);
    for (blocks, new) |b, *nb| {
        nb.* = try func.createBlock(gpa, limits);
        for (0..func.blocks.items[b.toIndex().?].params.items.len) |k| {
            const q = func.blocks.items[b.toIndex().?].params.items[k];
            const v = try func.addBlockParam(gpa, nb.*, va.valueType(func, q), &mod.types, limits);
            try map.put(allocator, @intCast(q.toIndex().?), .{ .value = v });
        }
    }
    const nh = for (blocks, new) |b, nb| {
        if (ids.BlockId.eql(b, h)) break nb;
    } else unreachable;
    // Continues with what is left.
    const rest = try func.createBlock(gpa, limits);

    var ops: std.ArrayList(Operand) = .empty;
    defer ops.deinit(allocator);
    var tys: std.ArrayList(ids.TypeId) = .empty;
    defer tys.deinit(allocator);
    // `blocks` is in reverse post-order: definitions come before their uses.
    for (blocks, new) |b, nb| {
        var k: usize = 0;
        while (k < func.blocks.items[b.toIndex().?].insts.items.len) : (k += 1) {
            const iid = func.blocks.items[b.toIndex().?].insts.items[k];
            const inst = func.insts.items[iid.toIndex().?];
            if (!inst.alive) continue;
            const in_header = ids.BlockId.eql(b, h);
            if (!in_header) if (compareOf(func, iid)) |c| if (ids.ValueId.eql(c.x, iv)) if (decide(c.op, c.c, p.first)) |a| {
                try map.put(allocator, @intCast(func.instResults(iid).?[0].toIndex().?), .{ .value = if (a) yes else no });
                continue;
            };
            ops.clearRetainingCapacity();
            if (func.instRichOperands(iid)) |rich| {
                for (rich) |o| try ops.append(allocator, unroll.mapOperand(&map, o));
            } else if (func.instOperands(iid)) |vals| {
                for (vals) |v| try ops.append(allocator, unroll.mapOperand(&map, .{ .value = v }));
            }
            if (in_header and k == 0) ops.items[1] = .{ .value = at };
            tys.clearRetainingCapacity();
            for (func.instResults(iid) orelse &.{}) |r| try tys.append(allocator, va.valueType(func, r));
            const extra: module_mod.InstExtra = switch (func.instExtra(iid) orelse .none) {
                .jump => |e| .{ .jump = try unroll.copyEdge(allocator, gpa, func, e, blocks, new, &map) },
                .branch => |x| .{ .branch = .{
                    .then_edge = try unroll.copyEdge(allocator, gpa, func, x.then_edge, blocks, new, &map),
                    .else_edge = if (in_header) .{ .target = rest, .args = .empty } else try unroll.copyEdge(allocator, gpa, func, x.else_edge, blocks, new, &map),
                } },
                .switch_data => |sw| sw: {
                    const cases = try allocator.dupe(module_mod.SwitchCase, sw.cases.slice(module_mod.SwitchCase, func.switch_cases.items));
                    defer allocator.free(cases);
                    for (cases) |*x| x.edge = try unroll.copyEdge(allocator, gpa, func, x.edge, blocks, new, &map);
                    const default = try unroll.copyEdge(allocator, gpa, func, sw.default_edge, blocks, new, &map);
                    break :sw .{ .switch_data = .{ .default_edge = default, .cases = try func.appendSwitchCases(gpa, cases) } };
                },
                else => |e| e,
            };
            const made = try func.appendRichInst(gpa, nb, inst.opcode, inst.ty, ops.items, tys.items, &.{}, extra, func.spanOf(iid), false, &mod.types, limits);
            for (func.instResults(iid) orelse &.{}, func.instResults(made) orelse &.{}) |o, v| try map.put(allocator, @intCast(o.toIndex().?), .{ .value = v });
        }
    }
    {
        ops.clearRetainingCapacity();
        for (func.blocks.items[nh.toIndex().?].params.items) |v| try ops.append(allocator, .{ .value = v });
        func.workFor(unroll.terminator(func, h).?);
        defer func.work_loc = 0;
        var br: va.Builder = .{ .allocator = gpa, .mod = mod, .func = func, .block = rest };
        if (p.next) |x| ops.items[p.iv_idx] = .{ .value = try br.constant(p.iv_ty, .{ .int = x }) };
        try br.jump(h, ops.items);
    }
    const old = func.instExtra(pre_term).?.jump;
    func.inst_extras.items[pre_term.toIndex().?] = .{ .jump = .{ .target = nh, .args = old.args } };

    // The second loop.
    for (blocks) |b| {
        if (ids.BlockId.eql(b, h)) continue;
        for (func.blocks.items[b.toIndex().?].insts.items) |iid| {
            const c = compareOf(func, iid) orelse continue;
            if (!ids.ValueId.eql(c.x, iv)) continue;
            const a = decide(c.op, c.c, p.second) orelse continue;
            _ = use_def_mod.replaceAllUses(func, func.instResults(iid).?[0], if (a) yes else no);
            // Else the same place would be found again.
            func.insts.items[iid.toIndex().?].alive = false;
        }
    }
}

fn expectSame(src: []const u8, want: u32, comptime pass: anytype, inputs: []const [2]i64) !void {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    const target_mod = @import("../target/target.zig");
    const alloc = std.testing.allocator;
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
    try std.testing.expectEqual(want, try pass(alloc, &m));
    try verifier.verify(&m, &diags, .{});
    for (inputs) |in| {
        const args = [_]interp.RuntimeValue{ .{ .i64_val = @bitCast(in[0]) }, .{ .i64_val = @bitCast(in[1]) } };
        var a = try interp.runFunction(alloc, &base, "f", &args, .{ .target = target_mod.Target.x86_64_linux });
        defer a.deinit();
        var b = try interp.runFunction(alloc, &m, "f", &args, .{ .target = target_mod.Target.x86_64_linux });
        defer b.deinit();
        try std.testing.expectEqual(a.status.returned[0].i64_val, b.status.returned[0].i64_val);
    }
}

test "P6.Z3 a loop is divided where a condition on its counter changes" {
    const alloc = std.testing.allocator;
    const Case = struct { cond: []const u8, start: []const u8 = "0", bound: []const u8 = "40", step: u32 = 1, exit: []const u8 = "done(%s)", n: u32 };
    for ([_]Case{
        .{ .cond = "icmp.slt %i, 20", .n = 1 },
        .{ .cond = "icmp.sge %i, 20", .n = 1 },
        .{ .cond = "icmp.sle %i, 20", .n = 1 },
        .{ .cond = "icmp.sgt %i, 20", .n = 1 },
        .{ .cond = "icmp.ult %i, 20", .n = 1 },
        .{ .cond = "icmp.uge %i, 20", .step = 3, .bound = "100", .n = 1 },
        .{ .cond = "icmp.ugt %i, 20", .step = 2, .n = 1 },
        .{ .cond = "icmp.slt %i, 20", .step = 7, .bound = "200", .n = 1 },
        // One iteration at an end; not in the middle, nor a number the counter never has.
        .{ .cond = "icmp.eq %i, 0", .n = 1 },
        .{ .cond = "icmp.ne %i, 39", .n = 1 },
        .{ .cond = "icmp.ne %i, 39", .step = 2, .n = 0 },
        .{ .cond = "icmp.eq %i, 20", .n = 0 },
        // Below zero an unsigned compare changes twice.
        .{ .cond = "icmp.ult %i, 20", .start = "-9", .n = 0 },
        .{ .cond = "icmp.slt %i, -3", .start = "-9", .n = 1 },
        // A start that is not known: also past the place, and past the bound.
        .{ .cond = "icmp.slt %i, 20", .start = "%a", .n = 1 },
        .{ .cond = "icmp.eq %i, 39", .start = "%a", .n = 0 },
        .{ .cond = "icmp.slt %i, 20", .bound = "%a", .n = 0 },
        .{ .cond = "icmp.slt %i, 50", .n = 0 },
        .{ .cond = "icmp.slt %i, 5", .bound = "12", .n = 0 },
        .{ .cond = "icmp.slt %i, 9223372036854775806", .bound = "9223372036854775807", .start = "9223372036854775780", .n = 0 },
    }, 0..) |c, ci| {
        errdefer std.debug.print("case {d}\n", .{ci});
        const src = try std.fmt.allocPrint(alloc,
            \\hir 0.1
            \\module @m
            \\func @f(%a: i64, %b: i64) -> i64 {{
            \\entry:
            \\    jump h({s}, %b)
            \\h(%i: i64, %s: i64):
            \\    %go = icmp.slt %i, {s}
            \\    branch %go, body, {s}
            \\body:
            \\    %c = {s}
            \\    branch %c, t, e
            \\t:
            \\    %x = mul %s, 31
            \\    %y = add %x, %i
            \\    jump l(%y)
            \\e:
            \\    %z = xor %s, %i
            \\    %q = icmp.eq %z, 77
            \\    branch %q, done(%i), l(%z)
            \\l(%w: i64):
            \\    %i1 = add %i, {d}
            \\    jump h(%i1, %w)
            \\done(%r: i64):
            \\    ret %r
            \\}}
        , .{ c.start, c.bound, c.exit, c.cond, c.step });
        defer alloc.free(src);
        try expectSame(src, c.n, struct {
            fn pass(a: std.mem.Allocator, m: *module_mod.Module) !u32 {
                return run(a, m, 0, 96);
            }
        }.pass, &.{ .{ 0, 5 }, .{ 19, 1 }, .{ 20, 90 }, .{ 39, -7 }, .{ 41, 3 }, .{ -5, 77 }, .{ 25, 86 } });
    }
}

test "P6.Z3 one loop is divided at several places; a value read behind an early exit keeps it whole" {
    const several =
        \\hir 0.1
        \\module @m
        \\func @f(%a: i64, %b: i64) -> i64 {
        \\entry:
        \\    jump h(0, %b)
        \\h(%i: i64, %s: i64):
        \\    %go = icmp.slt %i, 80
        \\    branch %go, body, done
        \\body:
        \\    %c = icmp.slt %i, 20
        \\    branch %c, l(%i), e
        \\e:
        \\    %d = icmp.slt %i, 40
        \\    branch %d, l(%a), g
        \\g:
        \\    %k = icmp.slt %i, 60
        \\    branch %k, l(3), l(%s)
        \\l(%w: i64):
        \\    %x = mul %s, 31
        \\    %y = add %x, %w
        \\    %i1 = add %i, 1
        \\    jump h(%i1, %y)
        \\done:
        \\    ret %s
        \\}
    ;
    const early =
        \\hir 0.1
        \\module @m
        \\func @f(%a: i64, %b: i64) -> i64 {
        \\entry:
        \\    jump h(0, %b)
        \\h(%i: i64, %s: i64):
        \\    %go = icmp.slt %i, 80
        \\    branch %go, body, done
        \\body:
        \\    %y = mul %s, 31
        \\    %c = icmp.slt %i, 20
        \\    branch %c, l, e
        \\e:
        \\    %d = icmp.sgt %y, %a
        \\    branch %d, out, l
        \\l:
        \\    %i1 = add %i, 1
        \\    jump h(%i1, %y)
        \\out:
        \\    ret %y
        \\done:
        \\    ret %s
        \\}
    ;
    const P = struct {
        fn pass(a: std.mem.Allocator, m: *module_mod.Module) !u32 {
            return run(a, m, 0, 96);
        }
    };
    try expectSame(several, 3, P.pass, &.{ .{ 0, 5 }, .{ -8, 1 } });
    try expectSame(early, 0, P.pass, &.{ .{ 0, 5 }, .{ -8, 1 } });
}
