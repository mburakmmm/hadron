//! P6.Z3: a compare stands next to the branch or select that reads it.
//!
//! The selectors join a compare and a branch only inside one block. LICM and GVN leave one compare in
//! front of several blocks; its result then has to become a number, live in a register or a stack slot,
//! and be tested again. Every block that branches or selects by it gets a copy instead, which costs
//! nothing beyond the test. Only compares against a constant move: one operand takes the place of the
//! result in the registers. A compare that something else reads as well stays where it is.

const std = @import("std");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const dce_mod = @import("dce.zig");
const use_def_mod = @import("use_def.zig");
const va = @import("vec_analysis.zig");

/// Returns the number of copies made.
pub fn run(allocator: std.mem.Allocator, mod: *module_mod.Module, f_idx: usize) module_mod.ModuleError!u32 {
    const func = &mod.functions.items[f_idx];
    var ud: ?use_def_mod.UseDefAnalysis = null;
    defer if (ud) |*u| u.deinit(allocator);
    var n: u32 = 0;
    for (func.block_order.items) |bid| {
        if (!func.blocks.items[bid.toIndex().?].alive) continue;
        var pos: usize = 0;
        while (pos < func.blocks.items[bid.toIndex().?].insts.items.len) : (pos += 1) {
            const user = func.blocks.items[bid.toIndex().?].insts.items[pos];
            const c = conditionOf(func, user) orelse continue;
            const cmp = va.defInst(func, c) orelse continue;
            if (ids.BlockId.eql(func.insts.items[cmp.toIndex().?].block, bid) or !movable(func, cmp)) continue;
            // Compares are not changed here except for the operand below, and copies have uses in
            // their own block only: the first analysis stays good enough.
            if (ud == null) ud = try use_def_mod.UseDefAnalysis.compute(allocator, func);
            const all = for (ud.?.usesOf(c)) |u| {
                const by = conditionOf(func, u.inst) orelse break false;
                if (u.slot != 0 or (u.kind != .inst_operand and u.kind != .rich_operand)) break false;
                // Users already moved to a copy read that one.
                if (!ids.ValueId.eql(by, c) and va.defInst(func, by) == null) break false;
            } else true;
            if (!all) continue;
            var os: [4]module_mod.Operand = undefined;
            // By value: the lists of operands grow below.
            const ops: [2]module_mod.Operand = (va.instOps(func, cmp, &os) orelse continue)[0..2].*;
            var b: va.Builder = .{ .allocator = mod.ctx.allocator, .mod = mod, .func = func, .block = bid, .cursor = pos };
            const copy = try b.value(va.opcodeOf(func, cmp).?, func.insts.items[cmp.toIndex().?].ty, &ops, types.TypePool.bool_id, func.instExtra(cmp) orelse .none);
            // Every reader in this block takes the copy.
            for (func.blocks.items[bid.toIndex().?].insts.items[pos + 1 ..]) |iid| {
                if (conditionOf(func, iid)) |x| if (ids.ValueId.eql(x, c)) setCondition(func, iid, copy);
            }
            n += 1;
        }
    }
    if (n > 0) {
        var dead = false;
        var after = try use_def_mod.UseDefAnalysis.compute(allocator, func);
        defer after.deinit(allocator);
        for (func.insts.items, 0..) |*inst, i| {
            const iid: ids.InstId = @fromBackingInt(@intCast(i));
            if (!inst.alive or !movable(func, iid) or after.useCount(func.instResults(iid).?[0]) != 0) continue;
            inst.alive = false;
            dead = true;
        }
        if (dead) dce_mod.dropDead(func);
    }
    return n;
}

/// The condition of a `branch` or scalar `select`.
fn conditionOf(func: *const module_mod.Function, iid: ids.InstId) ?ids.ValueId {
    if (!func.insts.items[iid.toIndex().?].alive) return null;
    const op = va.opcodeOf(func, iid) orelse return null;
    if (op != .branch and op != .select) return null;
    if (func.instRichOperands(iid)) |r| return if (r.len > 0 and r[0] == .value) r[0].value else null;
    const o = func.instOperands(iid) orelse return null;
    return if (o.len > 0) o[0] else null;
}

fn setCondition(func: *module_mod.Function, iid: ids.InstId, v: ids.ValueId) void {
    const inst = func.insts.items[iid.toIndex().?];
    if (inst.uses_rich_operands) func.rich_operand_pool.items[inst.operands.start] = .{ .value = v } else func.operand_pool.items[inst.operands.start] = v;
}

/// A scalar compare of at most 64 bits against a constant.
fn movable(func: *const module_mod.Function, iid: ids.InstId) bool {
    const op = va.opcodeOf(func, iid) orelse return false;
    switch (op) {
        .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => {},
        else => return false,
    }
    if (!ids.TypeId.eql(va.valueType(func, func.instResults(iid).?[0]), types.TypePool.bool_id)) return false;
    var os: [4]module_mod.Operand = undefined;
    const ops = va.instOps(func, iid, &os) orelse return false;
    if (ops[0] != .value or ids.TypeId.eql(va.valueType(func, ops[0].value), types.TypePool.i128_id)) return false;
    return va.constIntOperand(func, ops[1]) != null;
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

test "P6.Z3 a compare against a constant stands at each branch and select that reads it" {
    const alloc = std.testing.allocator;
    const Case = struct { cmp: []const u8 = "icmp.slt %a, 7", last: []const u8 = "select %c, %x, %b", n: u32 };
    for ([_]Case{
        .{ .n = 2 },
        .{ .cmp = "icmp.ne %b, 0", .n = 2 },
        // Two operands would have to stay in registers.
        .{ .cmp = "icmp.slt %a, %b", .n = 0 },
        // The number itself is needed.
        .{ .last = "booltoint.i64 %c", .n = 0 },
    }, 0..) |c, ci| {
        errdefer std.debug.print("case {d}\n", .{ci});
        const src = try std.fmt.allocPrint(alloc,
            \\hir 0.1
            \\module @m
            \\func @f(%a: i64, %b: i64) -> i64 {{
            \\entry:
            \\    %c = {s}
            \\    jump h(0, %b)
            \\h(%i: i64, %s: i64):
            \\    %go = icmp.slt %i, 5
            \\    branch %go, body, done
            \\body:
            \\    %m = mul %s, 31
            \\    branch %c, t, l(%m)
            \\t:
            \\    %y = add %m, %i
            \\    jump l(%y)
            \\l(%w: i64):
            \\    %i1 = add %i, 1
            \\    jump h(%i1, %w)
            \\done:
            \\    %x = add %s, 1
            \\    %r = {s}
            \\    %u = add %r, %s
            \\    ret %u
            \\}}
        , .{ c.cmp, c.last });
        defer alloc.free(src);
        try expectSame(src, c.n, struct {
            fn pass(a: std.mem.Allocator, m: *module_mod.Module) !u32 {
                return run(a, m, 0);
            }
        }.pass, &.{ .{ 6, 5 }, .{ 7, 0 }, .{ -1, -9 } });
    }
}
