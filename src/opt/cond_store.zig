//! P6.Z2: conditional stores of vectorized loops.
//!
//!   if (c) a[i] = x      ->      a[i] = c ? x : x      (`MemAttrs.kept`)
//!
//! `if_convert` makes the form on the right, which the loop vectorizer can read. It is no program of
//! its own: taken literally it writes memory that the source leaves alone, which another thread could
//! see. This pass runs right behind the vectorizer and takes every such store apart again, in vectors
//! and in what is left of the scalar loop, so that only the chosen lanes are written.

const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const va = @import("vec_analysis.zig");
const opcodes = @import("../hir/opcodes.zig");
const wide_mask = @import("../target/wide_mask.zig");

const Operand = module_mod.Operand;
const Op = opcodes.Opcode;

/// Returns the number of stores taken apart.
pub fn run(mod: *module_mod.Module, func: *module_mod.Function) module_mod.ModuleError!u32 {
    var n: u32 = 0;
    var bi: usize = 0;
    // New blocks go to the end and are looked at as well.
    while (bi < func.blocks.items.len) : (bi += 1) {
        if (!func.blocks.items[bi].alive) continue;
        var pos: usize = 0;
        // Both the list and its length change on the way.
        while (pos < func.blocks.items[bi].insts.items.len) : (pos += 1) {
            const iid = func.blocks.items[bi].insts.items[pos];
            if (!func.insts.items[iid.toIndex().?].alive or va.opcodeOf(func, iid) != .store) continue;
            const ma = va.memAlign(func, iid);
            if (ma.kept == .none) continue;
            try apart(mod, func, @fromBackingInt(@intCast(bi)), pos, iid, ma);
            n += 1;
        }
    }
    if (n > 0) _ = mod.bumpRevision();
    return n;
}

fn apart(mod: *module_mod.Module, func: *module_mod.Function, bid: ids.BlockId, pos: usize, iid: ids.InstId, ma: module_mod.MemAttrs) module_mod.ModuleError!void {
    const gpa = mod.ctx.allocator;
    const limits = mod.ctx.limits;
    func.workFor(iid);
    defer func.work_loc = 0;
    var ss: [4]Operand = undefined;
    const st: [2]Operand = va.instOps(func, iid, &ss).?[0..2].*;
    const sel = va.defInst(func, st[1].value).?;
    var vs: [4]Operand = undefined;
    const choice: [3]Operand = va.instOps(func, sel, &vs).?[0..3].*;
    // `if_convert` accepts one compare as the condition, so the arms are still where it put them.
    const old_first = ma.kept == .first;
    const new = choice[if (old_first) 2 else 1];
    const vty = va.valueType(func, st[1].value);

    // AVX2 stores under a mask.
    if (mod.types.get(vty).? == .vec and wide_mask.vecBits(&mod.types, vty) == 256) {
        var b: va.Builder = .{ .allocator = gpa, .mod = mod, .func = func, .block = bid, .cursor = pos + 1 };
        const mask = if (old_first) try inverse(&b, choice[0].value) else choice[0].value;
        func.insts.items[iid.toIndex().?].alive = false;
        _ = try b.emit(.vstore_masked, types.TypePool.void_id, &.{ st[0], new, .{ .value = mask } }, null, .{ .mem_attrs = .{ .align_bytes = ma.align_bytes } });
        return;
    }
    const rest = try func.createBlock(gpa, limits);
    const tail = func.blocks.items[bid.toIndex().?].insts.items[pos + 1 ..];
    try func.blocks.items[rest.toIndex().?].insts.ensureUnusedCapacity(gpa, tail.len);
    for (tail) |t| {
        func.insts.items[t.toIndex().?].block = rest;
        func.blocks.items[rest.toIndex().?].insts.appendAssumeCapacity(t);
    }
    func.insts.items[iid.toIndex().?].alive = false;
    func.blocks.items[bid.toIndex().?].insts.shrinkRetainingCapacity(pos);

    var b: va.Builder = .{ .allocator = gpa, .mod = mod, .func = func, .block = bid };
    const write = try func.createBlock(gpa, limits);
    var w: va.Builder = .{ .allocator = gpa, .mod = mod, .func = func, .block = write };
    const vec = switch (mod.types.get(vty).?) {
        .vec => |v| v,
        else => {
            try either(&b, choice[0].value, old_first, write, rest);
            _ = try w.emit(.store, types.TypePool.void_id, &.{ st[0], new }, null, .{ .mem_attrs = .{ .align_bytes = ma.align_bytes } });
            return w.jump(rest, &.{});
        },
    };
    const lanes: u32 = @intCast(vec.lanes);
    const eb: u32 = if (ids.TypeId.eql(vec.elem, types.TypePool.i64_id) or ids.TypeId.eql(vec.elem, types.TypePool.f64_id)) 64 else 32;
    const it: ids.TypeId = if (eb == 64) types.TypePool.i64_id else types.TypePool.i32_id;
    const ivt = try mod.types.internVec(lanes, it);
    const ones = try b.splat(ivt, try b.constant(it, .{ .int = -1 }));
    const zero = try b.splat(ivt, try b.constant(it, .{ .int = 0 }));
    // All ones where the program stores.
    const bits = try b.value(.vselect, types.TypePool.void_id, &.{ choice[0], .{ .value = if (old_first) zero else ones }, .{ .value = if (old_first) ones else zero } }, ivt, .none);
    const some = try b.value(if (old_first) .reduce_all else .reduce_any, types.TypePool.void_id, &.{choice[0]}, types.TypePool.bool_id, .none);
    try either(&b, some, old_first, write, rest);
    for (0..lanes) |k| {
        const lane: Operand = .{ .literal = .{ .int = @intCast(k) } };
        const bit = try w.value(.extractlane, types.TypePool.void_id, &.{ .{ .value = bits }, lane }, it, .none);
        const on = try w.binop(.icmp_ne, .{ .value = bit }, .{ .literal = .{ .int = 0 } }, types.TypePool.bool_id);
        const one = try func.createBlock(gpa, limits);
        const next = if (k + 1 < lanes) try func.createBlock(gpa, limits) else rest;
        try w.branch(on, one, &.{}, next, &.{});
        var o: va.Builder = .{ .allocator = gpa, .mod = mod, .func = func, .block = one };
        const x = try o.value(.extractlane, types.TypePool.void_id, &.{ new, lane }, vec.elem, .none);
        const at: Operand = if (k == 0) st[0] else .{ .value = try o.value(.ptradd, types.TypePool.void_id, &.{ st[0], .{ .literal = .{ .int = @intCast(k * eb / 8) } } }, va.valueType(func, st[0].value), .none) };
        // Lane 0 may be aligned better; every lane has the alignment of an element access.
        _ = try o.emit(.store, types.TypePool.void_id, &.{ at, .{ .value = x } }, null, .{ .mem_attrs = .{ .align_bytes = if (ma.align_bytes) |a| @min(a, eb / 8) else null } });
        try o.jump(next, &.{});
        w.block = next;
    }
}

/// Goes to `write` when `c` holds, or when it does not (`inverted`).
fn either(b: *va.Builder, c: ids.ValueId, inverted: bool, write: ids.BlockId, rest: ids.BlockId) module_mod.ModuleError!void {
    if (inverted) try b.branch(c, rest, &.{}, write, &.{}) else try b.branch(c, write, &.{}, rest, &.{});
}

/// The compare with the opposite result of the compare that defines `mask`.
fn inverse(b: *va.Builder, mask: ids.ValueId) module_mod.ModuleError!ids.ValueId {
    const d = va.defInst(b.func, mask).?;
    var os: [4]Operand = undefined;
    const ops: [2]Operand = va.instOps(b.func, d, &os).?[0..2].*;
    const op: Op = switch (va.opcodeOf(b.func, d).?) {
        .icmp_eq => .icmp_ne,
        .icmp_ne => .icmp_eq,
        .icmp_slt => .icmp_sge,
        .icmp_sge => .icmp_slt,
        .icmp_sle => .icmp_sgt,
        .icmp_sgt => .icmp_sle,
        .icmp_ult => .icmp_uge,
        .icmp_uge => .icmp_ult,
        .icmp_ule => .icmp_ugt,
        .icmp_ugt => .icmp_ule,
        .fcmp_oeq => .fcmp_une,
        .fcmp_une => .fcmp_oeq,
        .fcmp_one => .fcmp_ueq,
        .fcmp_ueq => .fcmp_one,
        .fcmp_olt => .fcmp_uge,
        .fcmp_uge => .fcmp_olt,
        .fcmp_ole => .fcmp_ugt,
        .fcmp_ugt => .fcmp_ole,
        .fcmp_ogt => .fcmp_ule,
        .fcmp_ule => .fcmp_ogt,
        .fcmp_oge => .fcmp_ult,
        .fcmp_ult => .fcmp_oge,
        .fcmp_ord => .fcmp_uno,
        .fcmp_uno => .fcmp_ord,
        else => unreachable, // `if_convert` accepts compares only
    };
    return b.value(op, types.TypePool.void_id, &ops, va.valueType(b.func, mask), .none);
}

test "P6.Z2 conditional stores and downward loops: chosen lanes only, rows at a distance known at run time" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const diag = @import("../core/diag.zig");
    const interp = @import("../interp/interp.zig");
    const target_mod = @import("../target/target.zig");
    const features_mod = @import("../target/features.zig");
    const budget_mod = @import("budget.zig");
    const vectorize = @import("vectorize.zig");
    const alloc = std.testing.allocator;
    // `down` is the knapsack loop: b[c] = max(b[c], b[c - w] + v) from high to low. `up` stores twice,
    // under a compare and under its opposite.
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%n: isize, %w: isize) -> i64 [cc(c), export] {
        \\entry:
        \\    %b = stackalloc.i32 80 [align(16)]
        \\    %b2 = stackalloc.i32 32 [align(16)]
        \\    %b4 = ptrindex.i32 %b2, 31
        \\    %none = const.i32 0
        \\    store %b4, %none [align(4)]
        \\    %wide = icmp.sgt %w, 20
        \\    jump fill(0, 7)
        \\fill(%i: isize, %x: i32):
        \\    %fg = icmp.slt %i, 80
        \\    branch %fg, fb, start
        \\fb:
        \\    %fp = ptrindex.i32 %b, %i
        \\    %x1 = mul %x, 1103515245
        \\    %x2 = add %x1, 12345
        \\    %x3 = and %x2, 1023
        \\    store %fp, %x3 [align(4)]
        \\    %i1 = add %i, 1
        \\    jump fill(%i1, %x2)
        \\start:
        \\    jump down(%n)
        \\down(%c: isize):
        \\    %dg = icmp.sge %c, %w
        \\    branch %dg, db, mid
        \\db:
        \\    %from = sub %c, %w
        \\    %q = ptrindex.i32 %b, %from
        \\    %y = load.i32 %q [align(4)]
        \\    %t = add %y, 77
        \\    %p = ptrindex.i32 %b, %c
        \\    %o = load.i32 %p [align(4)]
        \\    %gt = icmp.ugt %t, %o
        \\    branch %gt, dw, dj
        \\dw:
        \\    store %p, %t [align(4)]
        \\    jump dj
        \\dj:
        \\    %c1 = sub %c, 1
        \\    jump down(%c1)
        \\mid:
        \\    jump up(0)
        \\up(%k: isize):
        \\    %ug = icmp.slt %k, %n
        \\    branch %ug, ub, sum0
        \\ub:
        \\    %kp = ptrindex.i32 %b, %k
        \\    %kx = load.i32 %kp [align(4)]
        \\    %small = icmp.slt %kx, 500
        \\    branch %small, ut, ue
        \\ut:
        \\    %kt = add %kx, 3
        \\    store %kp, %kt [align(4)]
        \\    jump uj
        \\ue:
        \\    %ke = xor %kx, 85
        \\    store %kp, %ke [align(4)]
        \\    jump uj
        \\uj:
        \\    %k1 = add %k, 1
        \\    jump up(%k1)
        \\sum0:
        \\    %d = ptrindex.i32 %b, %w
        \\    %e = select %wide, %b2, %d
        \\    jump turn(0)
        \\turn(%m: isize):
        \\    %mg = icmp.slt %m, 32
        \\    branch %mg, tb, sum1
        \\tb:
        \\    %back = sub 71, %m
        \\    %mp = ptrindex.i32 %b, %back
        \\    %mx = load.i32 %mp [align(4)]
        \\    %mq = ptrindex.i32 %e, %m
        \\    store %mq, %mx [align(4)]
        \\    %m1 = add %m, 1
        \\    jump turn(%m1)
        \\sum1:
        \\    %b3 = ptrindex.i32 %b2, 31
        \\    %last = load.i32 %b3 [align(4)]
        \\    %h0 = zext.i64 %last
        \\    jump sum(0, %h0)
        \\sum(%s: isize, %h: i64):
        \\    %sg = icmp.slt %s, 80
        \\    branch %sg, sb, out
        \\sb:
        \\    %sp = ptrindex.i32 %b, %s
        \\    %sx = load.i32 %sp [align(4)]
        \\    %sz = zext.i64 %sx
        \\    %h1 = mul %h, 31
        \\    %h2 = add %h1, %sz
        \\    %s1 = add %s, 1
        \\    jump sum(%s1, %h2)
        \\out:
        \\    ret %h
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var base = try parser.parse(&ctx, src, &diags);
    defer base.deinit();
    try verifier.verify(&base, &diags, .{});
    const v3 = try features_mod.parseCpuAndFeatures(.x86_64_linux, "x86-64-v3", null);
    for ([_]struct { t: target_mod.Target, f: features_mod.TargetFeatures, masked: bool }{
        .{ .t = .aarch64_macos, .f = .baselineFor(.aarch64_macos), .masked = false },
        .{ .t = .x86_64_linux, .f = .baselineFor(.x86_64_linux), .masked = false },
        .{ .t = .x86_64_linux, .f = v3, .masked = true },
    }) |c| {
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        try verifier.verify(&m, &diags, .{});
        var budget = budget_mod.WorkBudget.forOptLevel(2);
        const stats = try vectorize.run(alloc, &m, c.t, c.f, .{}, &budget, null);
        // The verifier inside `run` refuses a store that is still marked.
        try std.testing.expect(stats.loops_vectorized >= 3);
        var masked: u32 = 0;
        for (m.functions.items[0].insts.items) |inst| masked += @intFromBool(inst.alive and opcodes.fromId(inst.opcode) == .vstore_masked);
        try std.testing.expectEqual(c.masked, masked > 0);
        for ([_]i64{ 0, 1, 3, 4, 7, 8, 15, 16, 33, 64, 79 }) |n| for ([_]i64{ 0, 1, 2, 3, 4, 5, 8, 9, 40 }) |w| {
            const args = [_]interp.RuntimeValue{ .{ .isize_val = @bitCast(n) }, .{ .isize_val = @bitCast(w) } };
            var want = try interp.runFunction(alloc, &base, "f", &args, .{ .target = c.t });
            defer want.deinit();
            var got = try interp.runFunction(alloc, &m, "f", &args, .{ .target = c.t });
            defer got.deinit();
            errdefer std.debug.print("{t} masked={} n={d} w={d}\n", .{ c.t.arch, c.masked, n, w });
            try std.testing.expectEqual(want.status.returned[0].i64_val, got.status.returned[0].i64_val);
        };
    }
}
