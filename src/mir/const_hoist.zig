//! P6.R8: wide constants leave loops.
//!
//! Instruction selection makes a constant again at every use, which costs nothing where it becomes an
//! immediate operand. A constant that needs its own long instruction (x86-64 `movabs`, ten bytes) or
//! any at all (AArch64 `movz`/`movk`) is made once in front of the loop instead. The register
//! allocator still treats it as rematerializable: when registers run out, it is made at its uses again.
//!
//! P6.W3: so are floating-point constants on x86-64 (`fconst`: a constant and a move between register
//! files), which selection makes for literal operands and for the masks of `fabs` and `fneg`.
//!
//! P6.U1: and constant vectors (`vconst`).
//!
//! A loop is a run of blocks `[header, latch]` in the layout that is entered only at its header and
//! from one block, which then dominates all of it. That block may also go past the loop: making a
//! constant there has no effect anyone can see. Inner loops are handled
//! first, so a constant moves out through every loop around it that qualifies. Loops with calls keep
//! their constants: a value that lives across a call costs a saved register or a spill.
const std = @import("std");
const target_mod = @import("../target/target.zig");
const mir = @import("mir.zig");

const max_loops = 64;
const max_values = 16;
/// In a longer loop the constant is a small part of the work and rarely keeps its register.
const max_loop_insts = 160;

/// Constants kept in registers per loop: a fraction of the registers that hold ordinary values.
fn maxHoisted(arch: target_mod.Arch) usize {
    return switch (arch) {
        .x86_64 => 4,
        .aarch64 => 6,
    };
}

/// True when making `v` in every trip costs more than keeping a register for it: on x86-64 a
/// `movabs`; on AArch64 anything but zero (P6.R16b).
fn worthKeeping(arch: target_mod.Arch, v: i64) bool {
    switch (arch) {
        .x86_64 => return v < std.math.minInt(i32) or v > std.math.maxInt(u32),
        // Immediates are folded before this pass, so what is left needs a register anyway.
        .aarch64 => return v != 0,
    }
}

const Loop = struct { lo: u32, hi: u32 };
const Edge = struct { from: u32, to: u32 };
const Found = struct { c: Const, count: u32, inst: mir.MInstId };
/// `value`, or with `op` the address `base op value`.
const Const = struct {
    value: i64,
    class: mir.RegClass,
    vreg: mir.VReg,
    base: mir.VReg = .invalid,
    op: u16 = 0,
    /// The second immediate of a target's constant.
    form: u64 = 0,

    fn same(a: Const, b: Const) bool {
        return a.value == b.value and a.class == b.class and a.base == b.base and a.op == b.op and a.form == b.form;
    }
};

fn shorterLoop(_: void, a: Loop, b: Loop) bool {
    if (a.hi - a.lo != b.hi - b.lo) return a.hi - a.lo < b.hi - b.lo;
    return a.lo < b.lo;
}

fn moreUses(_: void, a: Found, b: Found) bool {
    if (a.count != b.count) return a.count > b.count;
    return a.inst.toIndex().? < b.inst.toIndex().?;
}

/// A register plus or minus an immediate, by one of the target's instructions `sums`:
/// `[def, use base, imm, imm 0]`.
fn sumOf(mf: *const mir.MFunction, iid: mir.MInstId, sums: []const u16) ?Const {
    const inst = mf.insts.items[iid.toIndex().?];
    if (inst.op != .target_op or std.mem.indexOfScalar(u16, sums, inst.target_opcode) == null) return null;
    const ops = mf.instOperands(iid);
    if (ops.len != 4 or ops[2].kind != .imm_u64 or ops[3].kind != .imm_u64 or ops[3].kind.imm_u64 != 0) return null;
    for (ops[0..2], [_]mir.OperandRole{ .def, .use }) |o, role| {
        if (o.role != role or o.constraint != .any_in_class or o.kind != .reg or o.kind.reg != .vreg) return null;
    }
    return .{ .value = @intCast(ops[2].kind.imm_u64), .class = .gpr64, .vreg = ops[0].kind.reg.vreg, .base = ops[1].kind.reg.vreg, .op = inst.target_opcode };
}

/// The constant that `iid` makes, when it is a wide one in an unconstrained virtual register.
fn wideConst(arch: target_mod.Arch, mf: *const mir.MFunction, iid: mir.MInstId, sums: []const u16, consts: []const u16) ?Const {
    if (sumOf(mf, iid, sums)) |c| return c;
    const inst = mf.insts.items[iid.toIndex().?];
    const ops = mf.instOperands(iid);
    if (inst.op == .target_op and std.mem.indexOfScalar(u16, consts, inst.target_opcode) != null) {
        // Zero takes one short instruction.
        if (ops[2].kind.imm_u64 == 0 or ops[0].role != .def or ops[0].constraint != .any_in_class or ops[0].kind != .reg or ops[0].kind.reg != .vreg) return null;
        const v = ops[0].kind.reg.vreg;
        return .{ .value = @bitCast(ops[2].kind.imm_u64), .class = mf.vregs.items[v.toIndex().?], .vreg = v, .op = inst.target_opcode, .form = ops[3].kind.imm_u64 };
    }
    if (inst.op != .const_int) return null;
    if (ops.len != 2 or ops[1].kind != .imm_i64 or !worthKeeping(arch, ops[1].kind.imm_i64)) return null;
    if (ops[0].role != .def or ops[0].constraint != .any_in_class) return null;
    if (ops[0].kind != .reg or ops[0].kind.reg != .vreg) return null;
    const v = ops[0].kind.reg.vreg;
    const class = mf.vregs.items[v.toIndex().?];
    if (class != .gpr64 and class != .gpr32) return null;
    return .{ .value = ops[1].kind.imm_i64, .class = class, .vreg = v };
}

/// Returns the number of constant instructions removed from loops. `sums`: see `sumOf`.
pub fn run(allocator: std.mem.Allocator, arch: target_mod.Arch, mf: *mir.MFunction, sums: []const u16, consts: []const u16) error{OutOfMemory}!u32 {
    const order = mf.block_order.items;
    var any = false;
    for (mf.insts.items, 0..) |inst, i| {
        if ((inst.op == .const_int or inst.op == .target_op) and wideConst(arch, mf, mir.MInstId.fromIndex(i) catch return 0, sums, consts) != null) {
            any = true;
            break;
        }
    }
    if (!any) return 0;

    const pos = try allocator.alloc(u32, mf.blocks.items.len);
    defer allocator.free(pos);
    @memset(pos, std.math.maxInt(u32));
    for (order, 0..) |b, i| pos[b.toIndex().?] = @intCast(i);
    var edges: std.ArrayList(Edge) = .empty;
    defer edges.deinit(allocator);
    var loops: std.ArrayList(Loop) = .empty;
    defer loops.deinit(allocator);
    for (order, 0..) |b, i| {
        const from: u32 = @intCast(i);
        const blk = &mf.blocks.items[b.toIndex().?];
        for (blk.succ_edges.items) |e| {
            const to = pos[e.target.toIndex().?];
            if (to == std.math.maxInt(u32)) return 0;
            try edges.append(allocator, .{ .from = from, .to = to });
            if (to > from or blk.forward_split) continue;
            // Several back edges to one header: the run up to the last of them is the loop.
            for (loops.items) |*l| {
                if (l.lo != to) continue;
                l.hi = from;
                break;
            } else if (loops.items.len < max_loops) try loops.append(allocator, .{ .lo = to, .hi = from });
        }
    }
    if (loops.items.len == 0) return 0;
    std.mem.sort(Loop, loops.items, {}, shorterLoop);

    // Registers written more than once (tied operands) keep their own instruction: 2 stands for that.
    const defs = try allocator.alloc(u8, mf.vregs.items.len);
    defer allocator.free(defs);
    @memset(defs, 0);
    for (order) |b| {
        for (mf.blocks.items[b.toIndex().?].insts.items) |iid| {
            for (mf.instOperands(iid)) |op| {
                if (op.role == .use or op.kind != .reg or op.kind.reg != .vreg) continue;
                defs[op.kind.reg.vreg.toIndex().?] +|= if (op.role == .tied_def_use) 2 else 1;
            }
        }
    }

    // A 32-bit constant that goes to a block parameter costs one instruction either way: the constant
    // or, from a register, a copy.
    for (order) |b| for (mf.blocks.items[b.toIndex().?].succ_edges.items) |e| for (mf.edgeArgs(e)) |v| {
        if (mf.vregs.items[v.toIndex().?] == .gpr32) defs[v.toIndex().?] = 2;
    };

    // `alias[v]` is the register that holds the value of the removed `v`.
    const alias = try allocator.alloc(mir.VReg, mf.vregs.items.len);
    defer allocator.free(alias);
    for (alias, 0..) |*a, i| a.* = mir.VReg.fromIndex(i) catch return 0;
    var removed: u32 = 0;
    for (loops.items) |l| removed += try hoistFrom(arch, mf, l, edges.items, defs, alias, sums, consts);
    if (removed == 0) return 0;

    for (mf.operand_pool.items) |*op| {
        if (op.kind != .reg or op.kind.reg != .vreg or op.role != .use) continue;
        op.kind.reg.vreg = resolve(alias, op.kind.reg.vreg);
    }
    for (mf.edge_arg_pool.items) |*v| v.* = resolve(alias, v.*);
    return removed;
}

fn resolve(alias: []const mir.VReg, v: mir.VReg) mir.VReg {
    var r = v;
    while (alias[r.toIndex().?] != r) r = alias[r.toIndex().?];
    return r;
}

fn hoistFrom(
    arch: target_mod.Arch,
    mf: *mir.MFunction,
    l: Loop,
    edges: []const Edge,
    defs: []const u8,
    alias: []mir.VReg,
    sums: []const u16,
    consts: []const u16,
) error{OutOfMemory}!u32 {
    const order = mf.block_order.items;
    var entry: ?u32 = null;
    for (edges) |e| {
        if (e.to < l.lo or e.to > l.hi) continue;
        if (e.from >= l.lo and e.from <= l.hi) continue;
        if (e.to != l.lo or entry != null) return 0;
        entry = e.from;
    }
    const pre = &mf.blocks.items[order[entry orelse return 0].toIndex().?];
    if (pre.succ_edges.items.len > 2 or pre.insts.items.len == 0) return 0;
    if (!mf.insts.items[pre.insts.getLast().toIndex().?].is_terminator) return 0;

    var insts_in_loop: usize = 0;
    for (order[l.lo .. l.hi + 1]) |b| insts_in_loop += mf.blocks.items[b.toIndex().?].insts.items.len;
    if (insts_in_loop > max_loop_insts) return 0;

    var buf: [max_values]Found = undefined;
    var n: usize = 0;
    for (order[l.lo .. l.hi + 1]) |b| {
        for (mf.blocks.items[b.toIndex().?].insts.items) |iid| {
            if (mf.insts.items[iid.toIndex().?].is_call) return 0;
            const c = wideConst(arch, mf, iid, sums, consts) orelse continue;
            if (defs[c.vreg.toIndex().?] != 1) continue;
            if (c.base != .invalid and (defs[c.base.toIndex().?] > 1 or madeIn(mf, order[l.lo .. l.hi + 1], c.base))) continue;
            for (buf[0..n]) |*f| {
                if (!f.c.same(c)) continue;
                f.count += 1;
                break;
            } else if (n < max_values) {
                buf[n] = .{ .c = c, .count = 1, .inst = iid };
                n += 1;
            }
        }
    }
    if (n == 0) return 0;
    std.mem.sort(Found, buf[0..n], {}, moreUses);
    const taken = buf[0..@min(n, maxHoisted(arch))];

    var removed: u32 = 0;
    for (order[l.lo .. l.hi + 1]) |b| {
        const insts = &mf.blocks.items[b.toIndex().?].insts;
        var w: usize = 0;
        for (insts.items) |iid| {
            const drop = if (wideConst(arch, mf, iid, sums, consts)) |c| blk: {
                if (defs[c.vreg.toIndex().?] != 1) break :blk false;
                for (taken) |f| {
                    if (!f.c.same(c)) continue;
                    if (c.vreg != f.c.vreg) alias[c.vreg.toIndex().?] = f.c.vreg;
                    break :blk true;
                }
                break :blk false;
            } else false;
            if (drop) {
                removed += 1;
                continue;
            }
            insts.items[w] = iid;
            w += 1;
        }
        insts.items.len = w;
    }
    for (taken) |f| try pre.insts.insert(mf.allocator, pre.insts.items.len - 1, f.inst);
    return removed;
}

/// Whether an instruction or a parameter of these blocks makes `v`.
fn madeIn(mf: *const mir.MFunction, blocks: []const mir.MBlockId, v: mir.VReg) bool {
    for (blocks) |b| {
        const blk = &mf.blocks.items[b.toIndex().?];
        for (blk.params.items) |p| if (p == v) return true;
        for (blk.insts.items) |iid| for (mf.instOperands(iid)) |o| {
            if (o.role != .use and o.kind == .reg and o.kind.reg == .vreg and o.kind.reg.vreg == v) return true;
        };
    }
    return false;
}

fn testConst(mf: *mir.MFunction, b: mir.MBlockId, v: i64) !mir.VReg {
    const r = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = r } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = v }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    return r;
}

fn testUse(mf: *mir.MFunction, b: mir.MBlockId, r: mir.VReg, role: @FieldType(mir.MOperand, "role")) !mir.MInstId {
    return mf.appendInst(b, .{ .op = .target_op, .has_side_effects = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = r } }, .role = role, .constraint = .{ .any_in_class = .gpr64 } },
    });
}

test "P6.R8 wide constants move in front of loops without calls, once per value" {
    const alloc = std.testing.allocator;
    const wide: i64 = 0x5555_5555_5555_5555;
    for ([_]bool{ false, true }) |call| {
        var mf: mir.MFunction = .init(alloc, @fromBackingInt(@as(u32, 0)));
        defer mf.deinit();
        const pre = try mf.createBlock();
        const body = try mf.createBlock();
        const exit = try mf.createBlock();
        _ = try mf.appendInst(pre, .{ .op = .jump, .is_terminator = true }, &.{});
        try mf.addEdge(pre, body, &.{});
        const a = try testConst(&mf, body, wide);
        _ = try testUse(&mf, body, a, .use);
        const b = try testConst(&mf, body, wide);
        const use_b = try testUse(&mf, body, b, .use);
        const narrow = try testConst(&mf, body, 7);
        _ = try testUse(&mf, body, narrow, .use);
        const tied = try testConst(&mf, body, wide + 1);
        _ = try testUse(&mf, body, tied, .tied_def_use);
        if (call) _ = try mf.appendInst(body, .{ .op = .call, .is_call = true }, &.{});
        _ = try mf.appendInst(body, .{ .op = .branch_cond, .is_terminator = true }, &.{});
        try mf.addEdge(body, body, &.{});
        try mf.addEdge(body, exit, &.{});
        _ = try mf.appendInst(exit, .{ .op = .ret, .is_terminator = true }, &.{});

        const before = mf.blocks.items[body.toIndex().?].insts.items.len;
        const removed = try run(alloc, .x86_64, &mf, &.{}, &.{});
        try std.testing.expectEqual(@as(u32, if (call) 0 else 2), removed);
        try std.testing.expectEqual(before - removed, mf.blocks.items[body.toIndex().?].insts.items.len);
        try std.testing.expectEqual(@as(usize, if (call) 1 else 2), mf.blocks.items[pre.toIndex().?].insts.items.len);
        try std.testing.expectEqual(if (call) b else a, mf.instOperands(use_b)[0].kind.reg.vreg);
    }
}

test "P6.R8 a loop with a second way in keeps its constants" {
    const alloc = std.testing.allocator;
    var mf: mir.MFunction = .init(alloc, @fromBackingInt(@as(u32, 0)));
    defer mf.deinit();
    const pre = try mf.createBlock();
    const head = try mf.createBlock();
    const latch = try mf.createBlock();
    _ = try mf.appendInst(pre, .{ .op = .branch_cond, .is_terminator = true }, &.{});
    try mf.addEdge(pre, head, &.{});
    try mf.addEdge(pre, latch, &.{});
    _ = try mf.appendInst(head, .{ .op = .jump, .is_terminator = true }, &.{});
    try mf.addEdge(head, latch, &.{});
    const a = try testConst(&mf, latch, std.math.maxInt(i64) - 5);
    _ = try testUse(&mf, latch, a, .use);
    _ = try mf.appendInst(latch, .{ .op = .jump, .is_terminator = true }, &.{});
    try mf.addEdge(latch, head, &.{});
    try std.testing.expectEqual(@as(u32, 0), try run(alloc, .x86_64, &mf, &.{}, &.{}));
}

test "P6.V2 32-bit constants leave loops on AArch64, those for block parameters stay" {
    const alloc = std.testing.allocator;
    for ([_]target_mod.Arch{ .aarch64, .x86_64 }) |arch| {
        var mf: mir.MFunction = .init(alloc, @fromBackingInt(@as(u32, 0)));
        defer mf.deinit();
        const pre = try mf.createBlock();
        const body = try mf.createBlock();
        const exit = try mf.createBlock();
        const p = try mf.addBlockParam(body, .gpr32);
        const first = try mf.newVReg(.gpr32);
        _ = try mf.appendInst(pre, .{ .op = .jump, .is_terminator = true }, &.{});
        try mf.addEdge(pre, body, &.{first});
        _ = try testUse(&mf, body, p, .use);
        // The same number in both widths needs two registers.
        const wide = try testConst(&mf, body, 10);
        const use_wide = try testUse(&mf, body, wide, .use);
        var c: [2]mir.VReg = undefined;
        for (&c, [_]i64{ 10, 5 }) |*r, v| {
            r.* = try mf.newVReg(.gpr32);
            _ = try mf.appendInst(body, .{ .op = .const_int }, &.{
                .{ .kind = .{ .reg = .{ .vreg = r.* } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                .{ .kind = .{ .imm_i64 = v }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
            });
        }
        const use_c = try testUse(&mf, body, c[0], .use);
        _ = try mf.appendInst(body, .{ .op = .branch_cond, .is_terminator = true }, &.{});
        try mf.addEdge(body, body, &.{c[1]});
        try mf.addEdge(body, exit, &.{});
        _ = try mf.appendInst(exit, .{ .op = .ret, .is_terminator = true }, &.{});
        try std.testing.expectEqual(@as(u32, if (arch == .aarch64) 2 else 0), try run(alloc, arch, &mf, &.{}, &.{}));
        try std.testing.expectEqual(wide, mf.instOperands(use_wide)[0].kind.reg.vreg);
        try std.testing.expectEqual(c[0], mf.instOperands(use_c)[0].kind.reg.vreg);
    }
}

test "P6.V2 a base plus a constant leaves the loop once, unless the loop makes the base" {
    const alloc = std.testing.allocator;
    const sum_op: u16 = 7;
    for ([_]bool{ false, true }) |inside| {
        var mf: mir.MFunction = .init(alloc, @fromBackingInt(@as(u32, 0)));
        defer mf.deinit();
        const pre = try mf.createBlock();
        const body = try mf.createBlock();
        const exit = try mf.createBlock();
        const base = try mf.addBlockParam(if (inside) body else pre, .gpr64);
        _ = try mf.appendInst(pre, .{ .op = .jump, .is_terminator = true }, &.{});
        try mf.addEdge(pre, body, if (inside) &.{base} else &.{});
        var use: [3]mir.MInstId = undefined;
        for (&use, [_]u64{ 32, 32, 28 }) |*u, off| {
            const r = try mf.newVReg(.gpr64);
            _ = try mf.appendInst(body, .{ .op = .target_op, .target_opcode = sum_op }, &.{
                .{ .kind = .{ .reg = .{ .vreg = r } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                .{ .kind = .{ .reg = .{ .vreg = base } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                .{ .kind = .{ .imm_u64 = off }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                .{ .kind = .{ .imm_u64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
            });
            u.* = try testUse(&mf, body, r, .use);
        }
        _ = try mf.appendInst(body, .{ .op = .branch_cond, .is_terminator = true }, &.{});
        try mf.addEdge(body, body, if (inside) &.{base} else &.{});
        try mf.addEdge(body, exit, &.{});
        _ = try mf.appendInst(exit, .{ .op = .ret, .is_terminator = true }, &.{});
        try std.testing.expectEqual(@as(u32, if (inside) 0 else 3), try run(alloc, .aarch64, &mf, &.{sum_op}, &.{}));
        if (inside) continue;
        try std.testing.expectEqual(@as(usize, 3), mf.blocks.items[pre.toIndex().?].insts.items.len);
        try std.testing.expectEqual(mf.instOperands(use[0])[0].kind.reg.vreg, mf.instOperands(use[1])[0].kind.reg.vreg);
        try std.testing.expect(mf.instOperands(use[0])[0].kind.reg.vreg != mf.instOperands(use[2])[0].kind.reg.vreg);
    }
}

test "P6.W3 floating-point constants leave loops when the target names their instruction" {
    const alloc = std.testing.allocator;
    const fconst: u16 = 77;
    for ([_][]const u16{ &.{fconst}, &.{} }) |named| {
        var mf: mir.MFunction = .init(alloc, @fromBackingInt(@as(u32, 0)));
        defer mf.deinit();
        const pre = try mf.createBlock();
        const body = try mf.createBlock();
        const exit = try mf.createBlock();
        _ = try mf.appendInst(pre, .{ .op = .jump, .is_terminator = true }, &.{});
        try mf.addEdge(pre, body, &.{});
        // The same mask twice, zero, and the same bits as a number of the other width.
        for ([_]u64{ 5, 5, 0, 5 }, [_]mir.RegClass{ .fp64, .fp64, .fp64, .fp32 }) |bits, class| {
            const d = try mf.newVReg(class);
            _ = try mf.appendInst(body, .{ .op = .target_op, .target_opcode = fconst }, &.{
                .{ .kind = .{ .reg = .{ .vreg = d } }, .role = .def, .constraint = .{ .any_in_class = class } },
                .{ .kind = .{ .reg = .{ .vreg = try mf.newVReg(.gpr64) } }, .role = .early_clobber_def, .constraint = .{ .any_in_class = .gpr64 } },
                .{ .kind = .{ .imm_u64 = bits }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                .{ .kind = .{ .imm_u64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            });
            _ = try testUse(&mf, body, d, .use);
        }
        _ = try mf.appendInst(body, .{ .op = .branch_cond, .is_terminator = true }, &.{});
        try mf.addEdge(body, body, &.{});
        try mf.addEdge(body, exit, &.{});
        _ = try mf.appendInst(exit, .{ .op = .ret, .is_terminator = true }, &.{});
        try std.testing.expectEqual(@as(u32, if (named.len != 0) 3 else 0), try run(alloc, .x86_64, &mf, &.{}, named));
        try std.testing.expectEqual(@as(usize, if (named.len != 0) 3 else 1), mf.blocks.items[pre.toIndex().?].insts.items.len);
    }
}
