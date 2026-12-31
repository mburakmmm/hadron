//! M05P/P5.3: loads and spill reloads as the memory operand of the next instruction.
//!
//!     mov r11, [rbp - 48]                      mov rax, [rdi + 8*rcx]
//!     cmp rbx, r11          =>  cmp rbx, [..]  mov rsi, rax              =>  mov rsi, [rdi + 8*rcx]
//!
//! Runs after register allocation and scheduling. The load must directly precede its only reader,
//! which must be able to take it as its memory operand, and its register must be dead afterwards. The
//! read stays the same single read at the same point of the program. A folded load keeps its place in
//! the block with `MInst.folded` set; the emitter hands its address to the next instruction.
const std = @import("std");
const mir = @import("../../mir/mir.zig");
const abi = @import("../aarch64/abi.zig");
const isel = @import("isel.zig");
const encoder = @import("encoder.zig");

/// How far a later mention of the register is looked for before it counts as live.
const max_scan = 48;

const Load = struct { reg: abi.PReg, bytes: u32 };

fn immOf(o: mir.MOperand) u64 {
    return if (o.kind == .imm_u64) o.kind.imm_u64 else if (o.kind == .imm_i64) @bitCast(o.kind.imm_i64) else 0;
}

fn isReg(o: mir.MOperand, r: abi.PReg) bool {
    return o.kind == .reg and o.kind.reg == .preg and abi.PReg.eql(o.kind.reg.preg, r);
}

fn reads(o: mir.MOperand) bool {
    return o.role == .use or o.role == .tied_def_use;
}

fn loadOf(mf: *const mir.MFunction, iid: mir.MInstId) ?Load {
    const inst = mf.insts.items[iid.toIndex().?];
    const ops = mf.instOperands(iid);
    if (ops.len < 2 or ops[0].kind != .reg or ops[0].kind.reg != .preg) return null;
    const reg = ops[0].kind.reg.preg;
    if (inst.op == .spill_reload) {
        if (ops[0].constraint != .any_in_class) return null;
        return .{ .reg = reg, .bytes = switch (ops[0].constraint.any_in_class) {
            .gpr32, .fp32 => 4,
            .gpr64, .fp64 => 8,
            else => return null,
        } };
    }
    if (inst.op != .target_op or inst.target_opcode != @backingInt(isel.X86Op.load) or ops.len < 3) return null;
    const size = immOf(ops[2]);
    if (size > 3 or (reg.bank == .fp and size < 2)) return null;
    return .{ .reg = reg, .bytes = @as(u32, 1) << @intCast(size) };
}

/// Whether the compare `[a, b, ...]` / `[a, imm...]` of `op` can read its operand in `l.reg` from memory.
fn compareTakes(op: isel.X86Op, ops: []const mir.MOperand, l: Load) bool {
    switch (op) {
        .cmp_set => {
            const bits = immOf(ops[3]);
            if (immOf(ops[4]) != 0 and bits < 32) return false;
            return l.bytes >= @as(u32, if (bits == 64) 8 else 4) and isReg(ops[0], l.reg) != isReg(ops[1], l.reg);
        },
        .cmp_set_imm => {
            if (!isReg(ops[0], l.reg)) return false;
            const bits = immOf(ops[2]);
            if (l.bytes * 8 >= bits) return true;
            return narrowImm(ops, l.bytes) != null;
        },
        .fcmp_set, .fcmp_eq => {
            const kind: isel.FCmpKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[2])))));
            const swapped = op == .fcmp_set and switch (kind) {
                .olt, .ole, .ugt, .uge => true,
                else => false,
            };
            const rhs: usize = if (swapped) 0 else 1;
            return l.bytes == @as(u32, if (immOf(ops[3]) != 0) 8 else 4) and isReg(ops[rhs], l.reg) and !isReg(ops[1 - rhs], l.reg);
        },
        else => return false,
    }
}

/// A value of one or two bytes, extended with zeros, can be compared in memory with a small constant
/// when the condition does not look at the sign.
pub fn narrowImm(cmp: []const mir.MOperand, bytes: u32) ?i8 {
    const cond: encoder.Cond = @fromBackingInt(@intCast(@as(u4, @intCast(immOf(cmp[1])))));
    switch (cond) {
        .e, .ne, .b, .ae, .be, .a => {},
        else => return null,
    }
    const v: i64 = @bitCast(immOf(cmp[3]));
    return if (bytes <= 2 and v >= 0 and v <= 127) @intCast(v) else null;
}

fn takes(inst: mir.MInst, ops: []const mir.MOperand, l: Load) bool {
    if (inst.op != .cmp_branch and inst.op != .target_op) return false;
    const op: isel.X86Op = @fromBackingInt(@intCast(inst.target_opcode));
    if (inst.op == .cmp_branch) return compareTakes(op, ops[2..], l);
    switch (op) {
        .cmp_set, .cmp_set_imm, .fcmp_set => return compareTakes(op, ops[1..], l),
        .alu => {
            if (l.bytes < @as(u32, if (immOf(ops[4]) == 64) 8 else 4)) return false;
            return inPlace(ops, l.reg, immOf(ops[3]) != @backingInt(isel.AluKind.sub));
        },
        .fbin => {
            if (l.bytes != @as(u32, if (immOf(ops[4]) != 0) 8 else 4)) return false;
            const kind: isel.FBinKind = @fromBackingInt(@intCast(@as(u8, @intCast(immOf(ops[3])))));
            return inPlace(ops, l.reg, kind == .add or kind == .mul);
        },
        .fcvt => return l.bytes == @as(u32, if (immOf(ops[2]) != 0) 4 else 8) and isReg(ops[1], l.reg),
        else => return false,
    }
}

/// `dst op= [mem]`: the result already sits in the register of the other operand.
fn inPlace(ops: []const mir.MOperand, r: abi.PReg, commutes: bool) bool {
    if (isReg(ops[0], r)) return false;
    const dst = ops[0].kind.reg.preg;
    if (isReg(ops[1], dst) and isReg(ops[2], r)) return true;
    return commutes and isReg(ops[2], dst) and isReg(ops[1], r);
}

fn bit(r: abi.PReg) u64 {
    return @as(u64, 1) << @intCast((@as(u32, r.index) & 31) + @as(u32, if (r.bank == .fp) 32 else 0));
}

const Live = struct {
    /// Registers read in or after a block before they are written, by block.
    in: []u64,

    fn init(allocator: std.mem.Allocator, mf: *const mir.MFunction) !Live {
        const n = mf.blocks.items.len;
        const in = try allocator.alloc(u64, n);
        errdefer allocator.free(in);
        const defs = try allocator.alloc(u64, n);
        defer allocator.free(defs);
        @memset(in, 0);
        @memset(defs, 0);
        for (mf.blocks.items, 0..) |blk, b| for (blk.insts.items) |iid| {
            if (!iid.isValid()) continue;
            const ops = mf.instOperands(iid);
            for (ops) |o| if (o.kind == .reg and o.kind.reg == .preg and reads(o)) {
                in[b] |= bit(o.kind.reg.preg) & ~defs[b];
            };
            for (ops) |o| if (o.kind == .reg and o.kind.reg == .preg and o.role != .use) {
                defs[b] |= bit(o.kind.reg.preg);
            };
        };
        var changed = true;
        while (changed) {
            changed = false;
            var k = mf.block_order.items.len;
            while (k > 0) {
                k -= 1;
                const b = mf.block_order.items[k].toIndex().?;
                var out: u64 = 0;
                for (mf.blocks.items[b].succ_edges.items) |e| out |= in[e.target.toIndex().?];
                const now = in[b] | (out & ~defs[b]);
                if (now != in[b]) {
                    in[b] = now;
                    changed = true;
                }
            }
        }
        return .{ .in = in };
    }
};

/// Folds what it can and returns how many loads that were.
pub fn run(allocator: std.mem.Allocator, mf: *mir.MFunction) error{OutOfMemory}!u32 {
    var live: ?Live = null;
    defer if (live) |l| allocator.free(l.in);
    var folded: u32 = 0;
    for (mf.block_order.items) |bid| {
        const blk = &mf.blocks.items[bid.toIndex().?];
        const insts = blk.insts.items;
        var k: usize = 0;
        while (k + 1 < insts.len) : (k += 1) {
            if (!insts[k].isValid() or !insts[k + 1].isValid()) continue;
            const l = loadOf(mf, insts[k]) orelse continue;
            const next = mf.insts.items[insts[k + 1].toIndex().?];
            const ops = mf.instOperands(insts[k + 1]);
            const moves = next.op == .copy and isReg(ops[1], l.reg) and !isReg(ops[0], l.reg) and ops[0].kind.reg.preg.bank == l.reg.bank;
            if (!moves and !takes(next, ops, l)) continue;
            const dead = for (ops) |o| {
                if (o.role != .use and isReg(o, l.reg)) break true;
            } else for (insts[k + 2 .. @min(insts.len, k + 2 + max_scan)]) |iid| {
                if (!iid.isValid()) continue;
                var written = false;
                var read = false;
                for (mf.instOperands(iid)) |o| if (isReg(o, l.reg)) {
                    if (reads(o)) read = true else written = true;
                };
                if (read) break false;
                if (written) break true;
            } else end: {
                if (insts.len > k + 2 + max_scan) break :end false;
                if (live == null) live = try Live.init(allocator, mf);
                for (blk.succ_edges.items) |e| {
                    if (live.?.in[e.target.toIndex().?] & bit(l.reg) != 0) break :end false;
                }
                break :end true;
            };
            if (!dead) continue;
            if (moves) {
                const start = mf.insts.items[insts[k].toIndex().?].operands.start;
                mf.operand_pool.items[start].kind = ops[0].kind;
                mf.insts.items[insts[k + 1].toIndex().?].op = .nop;
            } else mf.insts.items[insts[k].toIndex().?].folded = true;
            folded += 1;
        }
    }
    return folded;
}

test "P5.3 a load is folded into its only reader, not when the value lives on or the operand is the wrong one" {
    const alloc = std.testing.allocator;
    const reg = struct {
        fn f(r: abi.PReg, role: mir.OperandRole, rc: mir.RegClass) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .preg = r } }, .role = role, .constraint = .{ .any_in_class = rc } };
        }
    }.f;
    const num = struct {
        fn f(v: u64) mir.MOperand {
            return .{ .kind = .{ .imm_u64 = v }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } };
        }
    }.f;
    const a = abi.PReg.gpr(0);
    const t = abi.PReg.gpr(6);
    const p = abi.PReg.gpr(7);
    const Case = struct { kind: isel.AluKind, lhs: abi.PReg, rhs: abi.PReg, dst: abi.PReg = abi.PReg.gpr(0), size: u64 = 3, later: ?mir.OperandRole = null, folded: u32 };
    for ([_]Case{
        .{ .kind = .add, .lhs = a, .rhs = t, .folded = 1 },
        .{ .kind = .add, .lhs = t, .rhs = a, .folded = 1 },
        .{ .kind = .sub, .lhs = a, .rhs = t, .folded = 1 },
        .{ .kind = .sub, .lhs = t, .rhs = a, .folded = 0 }, // mem - a
        .{ .kind = .add, .lhs = t, .rhs = t, .dst = t, .folded = 0 }, // read twice
        .{ .kind = .add, .lhs = a, .rhs = t, .dst = t, .folded = 0 }, // the result takes its place
        .{ .kind = .add, .lhs = a, .rhs = t, .size = 2, .folded = 0 }, // reads four bytes too many
        .{ .kind = .add, .lhs = a, .rhs = t, .later = .use, .folded = 0 },
        .{ .kind = .add, .lhs = a, .rhs = t, .later = .def, .folded = 1 },
    }) |c| for ([_]bool{ false, true }) |next_block| {
        var mf = mir.MFunction.init(alloc, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b = try mf.createBlock();
        const b2 = try mf.createBlock();
        const load = try mf.appendInst(b, .{ .op = .target_op, .target_opcode = @backingInt(isel.X86Op.load) }, &.{ reg(t, .def, .gpr64), reg(p, .use, .gpr64), num(c.size), num(0) });
        _ = try mf.appendInst(b, .{ .op = .target_op, .target_opcode = @backingInt(isel.X86Op.alu) }, &.{ reg(c.dst, .def, .gpr64), reg(c.lhs, .use, .gpr64), reg(c.rhs, .use, .gpr64), num(@backingInt(c.kind)), num(64) });
        if (!next_block) if (c.later) |role| {
            _ = try mf.appendInst(b, .{ .op = .target_op, .target_opcode = 0 }, &.{reg(t, role, .gpr64)});
        };
        _ = try mf.appendInst(b, .{ .op = .jump, .is_terminator = true }, &.{});
        try mf.addEdge(b, b2, &.{});
        if (next_block) if (c.later) |role| {
            _ = try mf.appendInst(b2, .{ .op = .target_op, .target_opcode = 0 }, &.{reg(t, role, .gpr64)});
        };
        _ = try mf.appendInst(b2, .{ .op = .ret, .is_terminator = true }, &.{});
        try std.testing.expectEqual(c.folded, try run(alloc, &mf));
        try std.testing.expectEqual(c.folded == 1, mf.insts.items[load.toIndex().?].folded);
    };
}
