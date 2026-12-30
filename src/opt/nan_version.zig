//! P6.V3 (O3, AArch64): long floating-point loops run in a copy of their function that lets the
//! hardware make NaNs canonical.
//!
//! HIR 5.2 wants one NaN; the check and select behind each result cost up to a third of a short loop.
//! With FPCR.DN set they go, but setting and restoring it costs about 17 ns, too much for few trips. O2
//! therefore sets it only around nested loops. Here the function asks for the number of trips first:
//!
//!     entry: ...; jump lp(0)        =>    entry: ...; branch (%n >= limit), long, short
//!                                         long:  %r = call @__hadron_long_f(...); ret %r
//!                                         short: jump lp(0)
//!
//! `@__hadron_long_f` is the function as it was, marked `default_nan` for the selector; the mark never
//! changes a result. A known, large number of trips needs no copy: the function gets the mark itself.
//! The copy runs `entry` again, so nobody may notice what that block does.
const std = @import("std");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const fp_canon = @import("../target/fp_canon.zig");
const layout = @import("../target/layout.zig");
const target_mod = @import("../target/target.zig");
const cfg_mod = @import("cfg.zig");
const loops_mod = @import("loops.zig");
const effects_mod = @import("effects.zig");
const ifc = @import("if_convert.zig");
const va = @import("vec_analysis.zig");

const Operand = module_mod.Operand;

pub const prefix = "__hadron_long_";

pub const Options = struct {
    /// Results the hardware must make canonical, lanes counted, before the switch pays.
    min_results: u32 = 2048,
    max_insts: u32 = 256,
    /// Bytes of local arrays: while the copy runs, those of the function that called it stay allocated.
    max_stack: u64 = 4096,
};

/// Returns the number of functions copied or marked. Copies go to the end of the module.
pub fn run(allocator: std.mem.Allocator, mod: *module_mod.Module, target: target_mod.Target, opts: Options) !u32 {
    var n: u32 = 0;
    for (0..mod.functions.items.len) |f_idx| {
        if (mod.functions.items[f_idx].is_declaration) continue;
        const trips = try longLoop(allocator, mod, target, f_idx, opts) orelse continue;
        switch (trips) {
            .known => mod.functions.items[f_idx].default_nan = true,
            .value => |v| if (!try split(mod, f_idx, v.end, v.limit)) continue,
        }
        n += 1;
    }
    if (n > 0) _ = mod.bumpRevision();
    return n;
}

const Trips = union(enum) {
    known,
    /// The loop is long when `end >= limit`, signed.
    value: struct { end: ids.ValueId, limit: i64 },
};

fn longLoop(allocator: std.mem.Allocator, mod: *const module_mod.Module, target: target_mod.Target, f_idx: usize, opts: Options) !?Trips {
    const func = &mod.functions.items[f_idx];
    var live: u32 = 0;
    var stack: u64 = 0;
    var makes = false;
    for (func.block_order.items) |bid| for (func.blocks.items[bid.toIndex().?].insts.items) |iid| {
        const op = va.opcodeOf(func, iid) orelse continue;
        switch (op) {
            .call, .call_indirect, .memcpy, .memmove, .memset => return null,
            .stackalloc => {
                var buf: [4]Operand = undefined;
                const count = std.math.cast(u64, va.constIntOperand(func, (va.instOps(func, iid, &buf) orelse return null)[0]) orelse return null) orelse return null;
                const size = (layout.layoutOf(target, &mod.types, func.insts.items[iid.toIndex().?].ty) catch return null).size;
                stack +|= count *| size;
            },
            else => {},
        }
        live += 1;
        makes = makes or fp_canon.producesArithNan(op);
    };
    if (!makes or live > opts.max_insts or stack > opts.max_stack) return null;

    var cfg = try cfg_mod.CfgAnalysis.compute(allocator, func);
    defer cfg.deinit(allocator);
    if (!cfg.has_cycle or cfg.is_irreducible) return null;
    var li = try loops_mod.LoopInfo.compute(allocator, func, &cfg);
    defer li.deinit(allocator);
    if (li.skipped_irreducible) return null;

    const entry = func.block_order.items[0];
    for (func.blocks.items[entry.toIndex().?].insts.items) |iid| switch (va.opcodeOf(func, iid) orelse continue) {
        .stackalloc, .jump, .branch, .switch_term => {},
        else => if (!effects_mod.classifyInst(func, iid).isSafeToSpeculate()) return null,
    };
    // Loops around others get the switch from the selector, unless the inner ones will be unrolled.
    for (li.loops) |a| {
        if (a.header == entry) return null;
        for (li.loops) |b| if (a.header != b.header and inLoop(a, b.header) and !isShort(func, b, entry)) return null;
    }

    const plan = try fp_canon.planUses(allocator, mod, func, .{ .raw = true });
    defer allocator.free(plan.need);
    defer allocator.free(plan.observed);
    var best: ?Trips = null;
    for (li.loops) |lp| {
        var results: u32 = 0;
        for (plan.need, func.values.items[0..plan.need.len]) |need, v| {
            if (!need) continue;
            const b = switch (v.def) {
                .block_param => |p| p.block,
                .inst_result => |r| func.insts.items[r.inst.toIndex().?].block,
                .func_param => continue,
            };
            if (!inLoop(lp, b)) continue;
            results += switch (mod.types.get(v.ty) orelse continue) {
                .vec => |x| x.lanes,
                else => 1,
            };
        }
        if (results == 0) continue;
        const t = tripsOf(func, lp, entry, (opts.min_results + results - 1) / results) orelse continue;
        if (t == .known) return t;
        if (best == null) best = t;
    }
    return best;
}

fn inLoop(lp: loops_mod.NaturalLoop, b: ids.BlockId) bool {
    for (lp.body_blocks) |x| if (x == b) return true;
    return false;
}

/// At most 16 trips, a constant number: `loop_unroll` makes straight code of these.
fn isShort(func: *const module_mod.Function, lp: loops_mod.NaturalLoop, entry: ids.BlockId) bool {
    const one = tripsOf(func, lp, entry, 1) orelse return false;
    return one == .known and tripsOf(func, lp, entry, 17) == null;
}

/// When `lp` makes at least `trips` trips: a counter that starts at a constant and ends at a value
/// known in `entry`, or the other way round, tested in the header.
fn tripsOf(func: *const module_mod.Function, lp: loops_mod.NaturalLoop, entry: ids.BlockId, trips: u32) ?Trips {
    if (lp.latches.len != 1) return null;
    const pre = lp.preheader orelse return null;
    const term = ifc.lastLive(func, lp.header) orelse return null;
    if ((func.instExtra(term) orelse return null) != .branch) return null;
    var buf: [4]Operand = undefined;
    const cond = (va.instOps(func, term, &buf) orelse return null)[0];
    if (cond != .value) return null;
    const cmp = va.defInst(func, cond.value) orelse return null;
    const up = switch (va.opcodeOf(func, cmp) orelse return null) {
        .icmp_slt, .icmp_sle, .icmp_ne => true,
        .icmp_sgt, .icmp_sge => false,
        else => return null,
    };
    var cmp_buf: [4]Operand = undefined;
    const ends = va.instOps(func, cmp, &cmp_buf) orelse return null;
    if (ends.len != 2 or ends[0] != .value) return null;
    const p = switch (func.values.items[ends[0].value.toIndex().?].def) {
        .block_param => |b| b,
        else => return null,
    };
    if (p.block != lp.header) return null;
    const start = edgeArg(func, pre, lp.header, p.index) orelse return null;
    const next = edgeArg(func, lp.latches[0], lp.header, p.index) orelse return null;
    const step = stepOf(func, ends[0].value, next) orelse return null;
    if ((step > 0) != up) return null;
    const span = std.math.mul(i64, @intCast(@abs(step)), trips) catch return null;
    const low, const high = if (up) .{ start, ends[1] } else .{ ends[1], start };
    const base = std.math.cast(i64, va.constIntOperand(func, low) orelse return null) orelse return null;
    const limit = std.math.add(i64, base, span) catch return null;
    if (va.constIntOperand(func, high)) |k| return if (k >= limit) .known else null;
    if (high != .value) return null;
    const known = switch (func.values.items[high.value.toIndex().?].def) {
        .func_param => true,
        .inst_result => |r| func.insts.items[r.inst.toIndex().?].block == entry,
        .block_param => false,
    };
    return if (known) .{ .value = .{ .end = high.value, .limit = limit } } else null;
}

fn edgeArg(func: *const module_mod.Function, from: ids.BlockId, to: ids.BlockId, slot: usize) ?Operand {
    const term = ifc.lastLive(func, from) orelse return null;
    const args = switch (func.instExtra(term) orelse return null) {
        .jump => ifc.edgeArgs(func, term, null),
        .branch => |b| ifc.edgeArgs(func, term, b.then_edge.target == to),
        else => return null,
    };
    return args[slot];
}

fn stepOf(func: *const module_mod.Function, p: ids.ValueId, next: Operand) ?i64 {
    if (next != .value) return null;
    const def = va.defInst(func, next.value) orelse return null;
    const op = va.opcodeOf(func, def) orelse return null;
    if (op != .add and op != .sub) return null;
    var buf: [4]Operand = undefined;
    const ops = va.instOps(func, def, &buf) orelse return null;
    if (ops[0] != .value or ops[0].value != p) return null;
    const k = std.math.cast(i32, va.constIntOperand(func, ops[1]) orelse return null) orelse return null;
    if (k == 0) return null;
    return if (op == .add) k else -@as(i64, k);
}

/// Adds the copy and the test in front of the rest. False when its name is taken.
fn split(mod: *module_mod.Module, f_idx: usize, end: ids.ValueId, limit: i64) !bool {
    const gpa = mod.ctx.allocator;
    const limits = mod.ctx.limits;
    const text = try std.mem.concat(gpa, u8, &.{ prefix, mod.symbols.resolve(mod.functions.items[f_idx].name).? });
    defer gpa.free(text);
    const name = try mod.internSymbol(text);
    for (mod.functions.items) |f| if (f.name == name) return false;
    for (mod.globals.items) |g| if (g.name == name) return false;
    if (mod.functions.items.len >= limits.max_functions) return false;
    {
        var copy = try mod.functions.items[f_idx].clone(gpa);
        errdefer copy.deinit(gpa);
        copy.name = name;
        copy.attrs.is_export = false;
        copy.default_nan = true;
        try mod.functions.append(gpa, copy);
    }
    const func = &mod.functions.items[f_idx];
    const entry = func.block_order.items[0];
    const void_id = types.TypePool.void_id;
    const long = try func.createBlock(gpa, limits);
    const short = try func.createBlock(gpa, limits);
    const term = ifc.lastLive(func, entry).?;
    _ = func.blocks.items[entry.toIndex().?].insts.swapRemove(std.mem.indexOfScalar(ids.InstId, func.blocks.items[entry.toIndex().?].insts.items, term).?);
    try func.blocks.items[short.toIndex().?].insts.append(gpa, term);
    func.insts.items[term.toIndex().?].block = short;

    const test_inst = try func.appendRichInst(gpa, entry, opcodes.info(.icmp_sge).id, func.values.items[end.toIndex().?].ty, &.{ .{ .value = end }, .{ .literal = .{ .int = limit } } }, &.{types.TypePool.bool_id}, &.{}, .none, func.span, false, &mod.types, limits);
    _ = try func.appendRichInst(gpa, entry, opcodes.info(.branch).id, void_id, &.{.{ .value = func.instResults(test_inst).?[0] }}, &.{}, &.{}, .{ .branch = .{
        .then_edge = .{ .target = long, .args = .empty },
        .else_edge = .{ .target = short, .args = .empty },
    } }, func.span, false, &mod.types, limits);

    const args = try gpa.alloc(Operand, func.params.items.len);
    defer gpa.free(args);
    for (args, func.params.items) |*a, p| a.* = .{ .value = p };
    const ret_ty = if (func.result_types.items.len == 0) void_id else func.result_types.items[0];
    const call = try func.appendRichInst(gpa, long, opcodes.info(.call).id, ret_ty, args, func.result_types.items, &.{}, .{ .symbol = name }, func.span, false, &mod.types, limits);
    const results = func.instResults(call) orelse &.{};
    const back = try gpa.alloc(Operand, results.len);
    defer gpa.free(back);
    for (back, results) |*o, r| o.* = .{ .value = r };
    _ = try func.appendRichInst(gpa, long, opcodes.info(.ret).id, void_id, back, &.{}, &.{}, .none, func.span, false, &mod.types, limits);
    return true;
}

test "P6.V3 a long float loop gets a copy, a known one the mark, others stay" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @t
        \\ANDfunc @f(%a: ptr, %n: isize, %x: f64) -> f64 [cc(c), export] {
        \\entry:
        \\    FIRST
        \\    jump lp(0, 0.0)
        \\lp(%i: isize, %s: f64):
        \\    %go = icmp.slt %i, END
        \\    branch %go, body, done
        \\body:
        \\    %p = ptrindex.f64 %a, %i
        \\    %v = load.f64 %p [align(8)]
        \\    %m = OP %v, %x
        \\    store %p, %m [align(8)]
        \\    %i1 = add %i, 2
        \\    jump lp(%i1, %m)
        \\done:
        \\    ret %s
        \\}
    ;
    const Case = struct { end: []const u8 = "%n", first: []const u8 = "%z = add %n, 1", op: []const u8 = "fmul", taken: bool = false, copy: bool = false, mark: bool = false };
    for ([_]Case{
        .{ .copy = true },
        .{ .end = "%z", .copy = true },
        .{ .end = "4096", .mark = true },
        .{ .end = "4095" },
        // Running this block twice would be seen.
        .{ .first = "store %a, %x [align(8)]" },
        .{ .first = "%z = load.f64 %a [align(8), volatile]" },
        .{ .first = "%z = stackalloc.f64 512", .copy = true },
        .{ .first = "%z = stackalloc.f64 513" },
        // Copies bits: nothing to make canonical.
        .{ .op = "fcopysign" },
        .{ .taken = true },
    }) |c| {
        errdefer std.debug.print("{s} {s} {s} {}\n", .{ c.end, c.first, c.op, c.taken });
        const taken = "func @__hadron_long_f() -> void {\nentry:\n    ret\n}\n";
        var text = try alloc.dupe(u8, src);
        defer alloc.free(text);
        for ([_][2][]const u8{ .{ "AND", if (c.taken) taken else "" }, .{ "FIRST", c.first }, .{ "END", c.end }, .{ "OP", c.op } }) |r| {
            const next = try std.mem.replaceOwned(u8, alloc, text, r[0], r[1]);
            alloc.free(text);
            text = next;
        }
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, text, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        const before = mod.functions.items.len;
        try std.testing.expectEqual(@as(u32, @intFromBool(c.copy or c.mark)), try run(alloc, &mod, .aarch64_macos, .{}));
        try verifier.verify(&mod, &diags, .{});
        try std.testing.expectEqual(before + @intFromBool(c.copy), mod.functions.items.len);
        try std.testing.expectEqual(c.mark, mod.functions.items[before - 1].default_nan);
        if (!c.copy) continue;
        const copy = &mod.functions.items[before];
        try std.testing.expect(copy.default_nan and !copy.attrs.is_export);
        try std.testing.expectEqualStrings("__hadron_long_f", mod.symbols.resolve(copy.name).?);
        try std.testing.expect(mod.functions.items[before - 1].attrs.is_export);
    }
}
