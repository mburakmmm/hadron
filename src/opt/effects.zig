const std = @import("std");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const addr_fold = @import("../target/addr_fold.zig");
const module_mod = @import("../hir/module.zig");
const types = @import("../hir/types.zig");

/// Conservative side-effect, memory, trap, and nontermination properties of an HIR instruction.
pub const EffectFlags = struct {
    reads_memory: bool = false,
    writes_memory: bool = false,
    is_volatile: bool = false,
    is_atomic: bool = false,
    may_trap: bool = false,
    may_not_terminate: bool = false,
    is_terminator: bool = false,
    is_allocation: bool = false,

    pub fn isPure(self: EffectFlags) bool {
        return !self.reads_memory and
            !self.writes_memory and
            !self.is_volatile and
            !self.is_atomic and
            !self.may_trap and
            !self.may_not_terminate and
            !self.is_terminator;
    }

    pub fn isSafeToDeleteIfDead(self: EffectFlags) bool {
        return !self.writes_memory and
            !self.is_volatile and
            !self.is_atomic and
            !self.may_trap and
            !self.may_not_terminate and
            !self.is_terminator;
    }

    pub fn isSafeToSpeculate(self: EffectFlags) bool {
        return self.isPure() and !self.is_allocation;
    }
};

/// Derives `EffectFlags` for one instruction directly from the generated opcode schema and instruction extras.
pub fn classifyInst(func: *const module_mod.Function, inst_id: ids.InstId) EffectFlags {
    const idx = inst_id.toIndex() orelse return .{};
    if (idx >= func.insts.items.len) return .{};
    const op = opcodes.fromId(func.insts.items[idx].opcode) orelse return .{
        .reads_memory = true,
        .writes_memory = true,
        .may_trap = true,
        .may_not_terminate = true,
    };
    const meta = opcodes.info(op);
    const mem_volatile = idx < func.inst_extras.items.len and switch (func.inst_extras.items[idx]) {
        .mem_attrs => |ma| ma.is_volatile,
        else => false,
    };

    var flags: EffectFlags = .{
        .may_trap = meta.may_trap,
        .is_terminator = meta.is_terminator,
        .is_volatile = mem_volatile,
    };

    switch (op) {
        .load, .vload_masked, .gather => {
            flags.reads_memory = true;
        },
        .store, .vstore_masked, .scatter => {
            flags.writes_memory = true;
        },
        .memcpy, .memmove => {
            flags.reads_memory = true;
            flags.writes_memory = true;
        },
        .memset => {
            flags.writes_memory = true;
        },
        .stackalloc => {
            flags.is_allocation = true;
        },
        // HIR §4: a shift traps only when its amount is >= the width. An amount that is a
        // constant or masked below the width of a scalar integer cannot trap (M05P/P4.1: lets DCE/LICM treat it as pure).
        .shl, .lshr, .ashr => if (shiftInRange(func, inst_id)) {
            flags.may_trap = false;
        },
        // P6.R15: a division traps for a zero divisor and for the overflow of `min / -1` only.
        .sdiv, .udiv, .srem, .urem => if (safeDivisor(func, inst_id)) {
            flags.may_trap = false;
        },
        // P6.V2: a guard on a constant `true`, as `expand.zig` leaves behind known nonzero divisors.
        .guard => if (alwaysTrue(func, inst_id)) {
            flags.may_trap = false;
        },
        .call, .call_indirect => {
            flags.reads_memory = true;
            flags.writes_memory = true;
            flags.may_not_terminate = true;
        },
        .atomic_load,
        .atomic_store,
        .atomic_rmw_xchg,
        .atomic_rmw_add,
        .atomic_rmw_sub,
        .atomic_rmw_and,
        .atomic_rmw_or,
        .atomic_rmw_xor,
        .atomic_rmw_min_s,
        .atomic_rmw_min_u,
        .atomic_rmw_max_s,
        .atomic_rmw_max_u,
        .atomic_cmpxchg,
        .atomic_cmpxchg_weak,
        .fence,
        => {
            flags.is_atomic = true;
            flags.reads_memory = true;
            flags.writes_memory = true;
        },
        else => {},
    }
    return flags;
}

/// Narrowest width a scalar integer type can have on any target (`isize` is at least 32 bits).
fn minScalarIntBits(ty: ids.TypeId) ?u64 {
    const P = types.TypePool;
    if (ids.TypeId.eql(ty, P.i8_id)) return 8;
    if (ids.TypeId.eql(ty, P.i16_id)) return 16;
    if (ids.TypeId.eql(ty, P.i32_id)) return 32;
    if (ids.TypeId.eql(ty, P.i64_id)) return 64;
    if (ids.TypeId.eql(ty, P.i128_id)) return 128;
    if (ids.TypeId.eql(ty, P.isize_id)) return 32;
    return null;
}

fn shiftInRange(func: *const module_mod.Function, inst_id: ids.InstId) bool {
    const res = func.instResults(inst_id) orelse return false;
    if (res.len != 1) return false;
    const width = minScalarIntBits(func.values.items[res[0].toIndex() orelse return false].ty) orelse return false;
    var amount_op: module_mod.Operand = undefined;
    if (func.instRichOperands(inst_id)) |rich| {
        if (rich.len != 2) return false;
        amount_op = rich[1];
    } else if (func.instOperands(inst_id)) |plain| {
        if (plain.len != 2) return false;
        amount_op = .{ .value = plain[1] };
    } else return false;
    if (addr_fold.intConstOf(func, amount_op)) |x| return x >= 0 and x < width;
    return addr_fold.maskedAmount(func, amount_op, @intCast(width)) != null;
}

fn alwaysTrue(func: *const module_mod.Function, inst_id: ids.InstId) bool {
    var op: module_mod.Operand = if (func.instRichOperands(inst_id)) |rich| (if (rich.len > 0) rich[0] else return false) else if (func.instOperands(inst_id)) |plain| (if (plain.len > 0) .{ .value = plain[0] } else return false) else return false;
    if (op == .value) {
        const def = func.values.items[op.value.toIndex() orelse return false].def;
        if (def != .inst_result) return false;
        const at = def.inst_result.inst;
        const inst = func.insts.items[at.toIndex() orelse return false];
        if (!inst.alive or opcodes.fromId(inst.opcode) != .const_op) return false;
        const rich = func.instRichOperands(at) orelse return false;
        if (rich.len != 1) return false;
        op = rich[0];
    }
    return op == .literal and op.literal == .boolean and op.literal.boolean;
}

/// Whether the divisor is a constant other than 0 and -1 (all bits of the type set).
fn safeDivisor(func: *const module_mod.Function, inst_id: ids.InstId) bool {
    const res = func.instResults(inst_id) orelse return false;
    if (res.len != 1) return false;
    const width = minScalarIntBits(func.values.items[res[0].toIndex() orelse return false].ty) orelse return false;
    const divisor: module_mod.Operand = if (func.instRichOperands(inst_id)) |rich|
        (if (rich.len == 2) rich[1] else return false)
    else if (func.instOperands(inst_id)) |plain|
        (if (plain.len == 2) .{ .value = plain[1] } else return false)
    else
        return false;
    const c = addr_fold.intConstOf(func, divisor) orelse return false;
    const mask = (@as(u128, 1) << @intCast(width)) - 1;
    const low = @as(u128, @bitCast(@as(i128, c))) & mask;
    return low != 0 and low != mask;
}

test "P6.R15 effects: a division by a constant other than 0 and -1 cannot trap, nor a guard on true" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 8);
    defer diags.deinit();
    var m = try parser.parse(&ctx,
        \\hir 0.1
        \\module @m
        \\func @f(%a: i64, %b: i64, %c: i8) -> i64 {
        \\entry:
        \\    %r0 = sdiv %a, 4
        \\    %r1 = urem %a, 10
        \\    %r2 = sdiv %a, 0
        \\    %r3 = srem %a, -1
        \\    %r4 = udiv %a, %b
        \\    %r5 = sdiv %c, -3
        \\    guard true, DIVISION_BY_ZERO
        \\    guard false, DIVISION_BY_ZERO
        \\    ret %a
        \\}
    , &diags);
    defer m.deinit();
    const func = &m.functions.items[0];
    for ([_]bool{ false, false, true, true, true, false, false, true }, 0..) |w, k| {
        try std.testing.expectEqual(w, classifyInst(func, func.blocks.items[0].insts.items[k]).may_trap);
    }
}

test "M05P/P4.1 effects: constant in-range shifts cannot trap; out-of-range, variable and i8-wide ones may" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const src =
        \\hir 0.1
        \\module @shift_effects
        \\func @f(%a: i64, %b: i64, %c: i8, %d: isize) -> i64 {
        \\entry:
        \\    %s0 = shl %a, 3
        \\    %s1 = lshr %a, 63
        \\    %s2 = ashr %a, 64
        \\    %s3 = shl %a, %b
        \\    %s4 = shl %c, 7
        \\    %s5 = shl %c, 8
        \\    %s6 = shl %d, 31
        \\    %s7 = shl %d, 32
        \\    ret %s0
        \\}
    ;
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 8);
    defer diags.deinit();
    var m = try parser.parse(&ctx, src, &diags);
    defer m.deinit();
    try verifier.verify(&m, &diags, .{});
    const func = &m.functions.items[0];
    const want = [_]bool{ false, false, true, true, false, true, false, true };
    for (want, 0..) |w, k| {
        try std.testing.expectEqual(w, classifyInst(func, func.blocks.items[0].insts.items[k]).may_trap);
    }
}

test "effects classification distinguishes pure, trapping, volatile, memory, and call barriers" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @effects_test
        \\extern func @ext(%x: i64) -> i64 [cc(c)]
        \\func @f(%a: i64, %b: i64) -> i64 [cc(c)] {
        \\entry:
        \\    %sum = add %a, %b
        \\    %q = sdiv %sum, %b
        \\    %slot = stackalloc.i64 1 [align(8)]
        \\    store %slot, %q [align(8)]
        \\    %ld = load.i64 %slot [align(8)]
        \\    %c = call @ext(%ld)
        \\    ret %c
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    const f = &mod.functions.items[1];
    const blk = &f.blocks.items[0];
    // 0: add, 1: sdiv, 2: stackalloc, 3: store, 4: load, 5: call, 6: ret
    const e_add = classifyInst(f, blk.insts.items[0]);
    try std.testing.expect(e_add.isPure());
    try std.testing.expect(e_add.isSafeToSpeculate());
    try std.testing.expect(e_add.isSafeToDeleteIfDead());

    const e_sdiv = classifyInst(f, blk.insts.items[1]);
    try std.testing.expect(e_sdiv.may_trap);
    try std.testing.expect(!e_sdiv.isPure());
    try std.testing.expect(!e_sdiv.isSafeToDeleteIfDead());

    const e_sa = classifyInst(f, blk.insts.items[2]);
    try std.testing.expect(e_sa.is_allocation);
    try std.testing.expect(e_sa.may_trap);
    try std.testing.expect(!e_sa.isSafeToDeleteIfDead());
    try std.testing.expect(!e_sa.isSafeToSpeculate());

    const e_store = classifyInst(f, blk.insts.items[3]);
    try std.testing.expect(e_store.writes_memory and e_store.may_trap);
    try std.testing.expect(!e_store.isSafeToDeleteIfDead());

    const e_load = classifyInst(f, blk.insts.items[4]);
    try std.testing.expect(e_load.reads_memory and e_load.may_trap and !e_load.writes_memory);

    const e_call = classifyInst(f, blk.insts.items[5]);
    try std.testing.expect(e_call.reads_memory and e_call.writes_memory and e_call.may_not_terminate and e_call.may_trap);

    const e_ret = classifyInst(f, blk.insts.items[6]);
    try std.testing.expect(e_ret.is_terminator);
}
