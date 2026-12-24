//! M05P/P6.R3: cheap integer operations move behind the calls they are not needed before.
//!
//! `%m = sub %n, 1` that is used once, after a call, occupies a call-preserved register (or a spill
//! slot) across that call. When `%n` is live at that use anyway, computing `%m` right before the use
//! removes one live value and adds none. Only wrapping add/sub and bitwise operations move: they
//! have no effects and cannot trap, so their order against the call is not observable.
const std = @import("std");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const use_def_mod = @import("use_def.zig");

fn cheap(op: opcodes.Opcode) bool {
    return switch (op) {
        .add, .sub, .bit_and, .bit_or, .bit_xor => true,
        else => false,
    };
}

fn isCall(op: ?opcodes.Opcode) bool {
    return op == .call or op == .call_indirect;
}

const Sunk = struct { inst: ids.InstId, before: u32 };

/// Returns the number of moved instructions. Block contents are reordered; nothing is created.
pub fn run(allocator: std.mem.Allocator, func: *module_mod.Function) error{OutOfMemory}!u32 {
    var moved: u32 = 0;
    var ud: ?use_def_mod.UseDefAnalysis = null;
    defer if (ud) |*u| u.deinit(allocator);
    // Position of an instruction in the current block; `none` elsewhere.
    var pos_of: []u32 = &.{};
    defer allocator.free(pos_of);
    // Position of the last call before each position of the current block, plus one (0 = no call).
    var prev_call: std.ArrayList(u32) = .empty;
    defer prev_call.deinit(allocator);
    var sunk: std.ArrayList(Sunk) = .empty;
    defer sunk.deinit(allocator);
    const none = std.math.maxInt(u32);

    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        var last_call: u32 = none;
        prev_call.clearRetainingCapacity();
        try prev_call.ensureTotalCapacity(allocator, blk.insts.items.len);
        for (blk.insts.items, 0..) |iid, p| {
            prev_call.appendAssumeCapacity(if (last_call == none) 0 else last_call + 1);
            const inst = func.insts.items[iid.toIndex().?];
            if (inst.alive and isCall(opcodes.fromId(inst.opcode))) last_call = @intCast(p);
        }
        if (last_call == none) continue;
        if (ud == null) {
            ud = try use_def_mod.UseDefAnalysis.compute(allocator, func);
            pos_of = try allocator.alloc(u32, func.insts.items.len);
            @memset(pos_of, none);
        }
        const insts = blk.insts.items;
        for (insts, 0..) |iid, p| pos_of[iid.toIndex().?] = @intCast(p);
        defer for (blk.insts.items) |iid| {
            pos_of[iid.toIndex().?] = none;
        };

        sunk.clearRetainingCapacity();
        for (insts[0..last_call], 0..) |iid, p| {
            const inst = func.insts.items[iid.toIndex().?];
            if (!inst.alive or !cheap(opcodes.fromId(inst.opcode) orelse continue)) continue;
            const results = func.instResults(iid) orelse continue;
            if (results.len != 1) continue;
            const uses = ud.?.usesOf(results[0]);
            if (uses.len != 1) continue;
            const at = pos_of[uses[0].inst.toIndex().?];
            if (at == none or prev_call.items[at] <= p + 1) continue; // no call strictly between
            const live = if (func.instRichOperands(iid)) |ops| for (ops) |o| {
                if (o == .value and !liveAt(&ud.?, pos_of, o.value, at)) break false;
            } else true else for (func.instOperands(iid) orelse continue) |v| {
                if (!liveAt(&ud.?, pos_of, v, at)) break false;
            } else true;
            if (live) try sunk.append(allocator, .{ .inst = iid, .before = at });
        }
        if (sunk.items.len == 0) continue;
        moved += @intCast(sunk.items.len);

        const old = try allocator.dupe(ids.InstId, insts);
        defer allocator.free(old);
        for (sunk.items) |m| pos_of[m.inst.toIndex().?] = none; // left out of the old order below
        std.mem.sort(Sunk, sunk.items, {}, struct {
            fn lessThan(_: void, a: Sunk, b: Sunk) bool {
                return if (a.before != b.before) a.before < b.before else a.inst.raw() < b.inst.raw();
            }
        }.lessThan);
        var w: usize = 0;
        var s: usize = 0;
        for (old, 0..) |iid, p| {
            while (s < sunk.items.len and sunk.items[s].before == p) : (s += 1) {
                insts[w] = sunk.items[s].inst;
                w += 1;
            }
            if (pos_of[iid.toIndex().?] == none) continue;
            insts[w] = iid;
            w += 1;
        }
        std.debug.assert(w == old.len);
    }
    return moved;
}

/// Whether `v` has a use in the current block at or after position `at`. Values with many uses are
/// not searched (bounded work); their users stay in place.
fn liveAt(ud: *const use_def_mod.UseDefAnalysis, pos_of: []const u32, v: ids.ValueId, at: u32) bool {
    const uses = ud.usesOf(v);
    if (uses.len > 32) return false;
    for (uses) |u| {
        const p = pos_of[u.inst.toIndex().?];
        if (p != std.math.maxInt(u32) and p >= at) return true;
    }
    return false;
}

test "P6.R3 call_sink: moves an operation behind a call only when its operands live there anyway" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @t
        \\func @g(%a: i64) -> i64 {
        \\entry:
        \\    %r = mul %a, 3
        \\    ret %r
        \\}
        \\func @f(%x: i64, %y: i64) -> i64 {
        \\entry:
        \\    %both = sub %x, 1
        \\    %pair = xor %x, 5
        \\    %dies = sub %y, 1
        \\    %twice = add %x, 7
        \\    %trap = add.trap.s %x, 9
        \\    %early = add %x, 11
        \\    %c1 = call @g(%early)
        \\    %c2 = call @g(%both)
        \\    %s1 = add %c1, %pair
        \\    %s2 = add %s1, %dies
        \\    %s3 = add %s2, %twice
        \\    %s4 = add %s3, %twice
        \\    %s5 = add %s4, %trap
        \\    %s6 = add %s5, %c2
        \\    %s7 = mul %s6, %x
        \\    ret %s7
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 8);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    const args = [_]interp.RuntimeValue{ .{ .i64_val = 1234 }, .{ .i64_val = 77 } };
    var before = try interp.runFunction(alloc, &mod, "f", &args, .{});
    defer before.deinit();

    const func = &mod.functions.items[1];
    try std.testing.expectEqual(@as(u32, 0), try run(alloc, &mod.functions.items[0]));
    try std.testing.expectEqual(@as(u32, 2), try run(alloc, func));
    _ = mod.bumpRevision();
    try verifier.verify(&mod, &diags, .{});
    // %dies: %y ends there. %twice: two uses. %trap: may trap. %early: no call before its use.
    const want = [_][]const u8{ "dies", "twice", "trap", "early", "c1", "both", "c2", "pair", "s1" };
    for (want, func.blocks.items[0].insts.items[0..want.len]) |w, iid| {
        const v = func.instResults(iid).?[0];
        try std.testing.expectEqualStrings(w, mod.symbols.resolve(func.value_names.items[v.toIndex().?]).?);
    }
    try std.testing.expectEqual(@as(u32, 0), try run(alloc, func)); // stable
    var after = try interp.runFunction(alloc, &mod, "f", &args, .{});
    defer after.deinit();
    try std.testing.expectEqual(before.status.returned[0].i64_val, after.status.returned[0].i64_val);
}
