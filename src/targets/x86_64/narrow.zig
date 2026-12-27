//! P5.3: 8- and 16-bit values live zero-extended in 32-bit registers, so arithmetic on them ends in
//! a `movzx`. This pass removes those that change nothing anybody sees:
//!  1. an unsigned compare of an 8-bit value with a constant reads the low byte only;
//!  2. an extension whose cleared bits nobody reads is dropped (bits asked for flow backwards);
//!  3. an extension that clears bits known to be zero is dropped (widths flow forwards).
//! Step 3 looks at the function as step 2 left it: a value step 2 changed is no longer known to be
//! narrow. Step 3 changes no value at all.
const std = @import("std");
const mir = @import("../../mir/mir.zig");
const isel = @import("isel.zig");
const encoder = @import("encoder.zig");

const max_rounds = 8;

/// Returns the number of extensions removed.
pub fn run(allocator: std.mem.Allocator, mf: *mir.MFunction) error{OutOfMemory}!u32 {
    var narrow = false;
    for (mf.block_order.items) |bid| for (mf.blocks.items[bid.toIndex().?].insts.items) |iid| {
        if (clearedTo(mf, iid) != null) narrow = true;
    };
    if (!narrow) return 0;
    const bits = try allocator.alloc(u8, mf.vregs.items.len);
    defer allocator.free(bits);
    if (!widths(mf, bits)) return 0;
    shortenCompares(mf, bits);
    var dropped: u32 = 0;
    if (demands(mf, bits)) dropped += apply(mf, bits, .unread);
    if (widths(mf, bits)) dropped += apply(mf, bits, .known);
    return dropped;
}

fn opOf(inst: mir.MInst) ?isel.X86Op {
    return if (inst.op == .target_op) @fromBackingInt(@intCast(inst.target_opcode)) else null;
}

fn imm(o: mir.MOperand) u64 {
    return switch (o.kind) {
        .imm_u64 => |v| v,
        .imm_i64 => |v| @bitCast(v),
        else => 0,
    };
}

fn kindOf(comptime K: type, o: mir.MOperand) K {
    return @fromBackingInt(@intCast(@as(u8, @intCast(imm(o)))));
}

fn len(v: u64) u8 {
    return @intCast(64 - @clz(v));
}

/// Where the operand that holds the width of an operation sits, for those that end in a `movzx` when
/// it is 8 or 16.
fn widthAt(op: isel.X86Op) ?usize {
    return switch (op) {
        .alu => 4,
        .alu_imm, .shift_imm => 3,
        .mul_imm => 2,
        else => null,
    };
}

/// The width (8 or 16) to which the instruction clears its result; null for every other one.
fn clearedTo(mf: *const mir.MFunction, iid: mir.MInstId) ?u8 {
    const op = opOf(mf.insts.items[iid.toIndex().?]) orelse return null;
    const ops = mf.instOperands(iid);
    if (op == .ext) return switch (kindOf(isel.ExtKind, ops[2])) {
        .zx8 => 8,
        .zx16 => 16,
        else => null,
    };
    const w = imm(ops[widthAt(op) orelse return null]);
    if (w != 8 and w != 16) return null;
    if ((op == .alu and bitwise(kindOf(isel.AluKind, ops[3]))) or (op == .alu_imm and bitwise(kindOf(isel.AluKind, ops[2])))) return null;
    // The signed shift first extends its operand by this width.
    if (op == .shift_imm) switch (kindOf(isel.ShiftKind, ops[2])) {
        .shl, .lshr => {},
        else => return null,
    };
    return @intCast(w);
}

fn bitwise(k: isel.AluKind) bool {
    return k == .@"and" or k == .@"or" or k == .xor;
}

fn vregOf(o: mir.MOperand) ?usize {
    return if (o.kind == .reg and o.kind.reg == .vreg) o.kind.reg.vreg.toIndex().? else null;
}

fn raise(bits: []u8, v: usize, w: u8) bool {
    if (w <= bits[v]) return false;
    bits[v] = w;
    return true;
}

/// How many low bits of every register can be set. False when it did not settle.
fn widths(mf: *const mir.MFunction, bits: []u8) bool {
    @memset(bits, 0);
    for (mf.blocks.items[mf.block_order.items[0].toIndex().?].params.items) |p| bits[p.toIndex().?] = 64;
    for (0..max_rounds) |_| {
        var changed = false;
        for (mf.block_order.items) |bid| {
            const blk = &mf.blocks.items[bid.toIndex().?];
            for (blk.insts.items) |iid| for (mf.instOperands(iid), 0..) |o, k| {
                if (o.role == .use) continue;
                const v = vregOf(o) orelse continue;
                changed = raise(bits, v, if (k == 0 and o.role != .tied_def_use) @min(resultWidth(mf, iid, bits), clearedTo(mf, iid) orelse 64) else 64) or changed;
            };
            for (blk.succ_edges.items) |e| {
                for (mf.edgeArgs(e), mf.blocks.items[e.target.toIndex().?].params.items) |a, p| changed = raise(bits, p.toIndex().?, bits[a.toIndex().?]) or changed;
            }
        }
        if (!changed) return true;
    }
    return false;
}

/// Width of the first result, before the `movzx` at its end.
fn resultWidth(mf: *const mir.MFunction, iid: mir.MInstId, bits: []const u8) u8 {
    const inst = mf.insts.items[iid.toIndex().?];
    const ops = mf.instOperands(iid);
    const of = struct {
        b: []const u8,
        fn f(s: @This(), o: mir.MOperand) u8 {
            return if (vregOf(o)) |v| s.b[v] else 64;
        }
    }{ .b = bits };
    if (inst.op == .copy) return of.f(ops[1]);
    if (inst.op == .const_int) return if (ops[0].constraint == .any_in_class and ops[0].constraint.any_in_class == .gpr32) len(imm(ops[1]) & 0xffff_ffff) else len(imm(ops[1]));
    const op = opOf(inst) orelse return 64;
    const full: u8 = if (widthAt(op)) |at| (if (imm(ops[at]) == 64) 64 else 32) else 64;
    switch (op) {
        .cmp_set, .cmp_set_imm, .fcmp, .cmp128 => return 1,
        .load => return switch (imm(ops[2])) {
            0 => 8,
            1 => 16,
            2 => 32,
            else => 64,
        },
        .ext => {
            const a = of.f(ops[1]);
            return switch (kindOf(isel.ExtKind, ops[2])) {
                .zx8, .zx16, .mov64 => a,
                .mov32, .clear32 => @min(32, a),
                .to_bool32, .to_bool64 => 1,
                .sx8_16 => if (a < 8) a else 16,
                .sx8_32 => if (a < 8) a else 32,
                .sx16_32 => if (a < 16) a else 32,
                .sx8_64 => if (a < 8) a else 64,
                .sx16_64 => if (a < 16) a else 64,
                .sx32_64 => if (a < 32) a else 64,
            };
        },
        .alu, .alu_imm => {
            const a = @min(full, of.f(ops[1]));
            const b = @min(full, if (op == .alu) of.f(ops[2]) else len(if (full == 32) imm(ops[4]) & 0xffff_ffff else imm(ops[4])));
            return switch (kindOf(isel.AluKind, ops[if (op == .alu) 3 else 2])) {
                .@"and" => @min(a, b),
                .@"or", .xor => @max(a, b),
                .add => @min(full, @max(a, b) + 1),
                .mul => @min(full, a + b),
                .sub => full,
            };
        },
        .mul_imm => {
            const v: i64 = @bitCast(imm(ops[3]));
            return if (v < 0) full else @min(full, @min(full, of.f(ops[1])) + len(@bitCast(v)));
        },
        .shift_imm => {
            const a = @min(full, of.f(ops[1]));
            const n: u8 = @intCast(imm(ops[4]));
            return switch (kindOf(isel.ShiftKind, ops[2])) {
                .shl => @min(full, a + n),
                .lshr => a -| n,
                .ashr => if (a < imm(ops[3])) a -| n else full,
                else => full,
            };
        },
        .select => return @max(of.f(ops[2]), of.f(ops[3])),
        .select_cmp => return @max(of.f(ops[1]), of.f(ops[2])),
        else => return 64,
    }
}

/// `cmp r32, 1..255` of a value below 256 for equality or unsigned order becomes `cmp r8, imm8`.
fn shortenCompares(mf: *mir.MFunction, bits: []const u8) void {
    for (mf.block_order.items) |bid| for (mf.blocks.items[bid.toIndex().?].insts.items) |iid| {
        const inst = mf.insts.items[iid.toIndex().?];
        if (opOf(inst) != .cmp_set_imm) continue;
        const ops = mf.operand_pool.items[inst.operands.start..][0..inst.operands.len];
        const v = imm(ops[4]);
        if (imm(ops[3]) != 32 or v == 0 or v > 255 or bits[vregOf(ops[1]) orelse continue] > 8) continue;
        switch (@as(encoder.Cond, @fromBackingInt(@intCast(@as(u4, @intCast(imm(ops[2]))))))) {
            .e, .ne, .b, .ae, .be, .a => {},
            else => continue,
        }
        ops[3].kind = .{ .imm_u64 = 8 };
        ops[4].kind = .{ .imm_i64 = @as(i8, @bitCast(@as(u8, @intCast(v)))) };
    };
}

/// How many low bits of every register anybody reads. False when it did not settle.
fn demands(mf: *const mir.MFunction, bits: []u8) bool {
    @memset(bits, 0);
    for (0..max_rounds) |_| {
        var changed = false;
        var bi = mf.block_order.items.len;
        while (bi > 0) {
            bi -= 1;
            const blk = &mf.blocks.items[mf.block_order.items[bi].toIndex().?];
            for (blk.succ_edges.items) |e| {
                for (mf.edgeArgs(e), mf.blocks.items[e.target.toIndex().?].params.items) |a, p| changed = raise(bits, a.toIndex().?, bits[p.toIndex().?]) or changed;
            }
            var i = blk.insts.items.len;
            while (i > 0) {
                i -= 1;
                const iid = blk.insts.items[i];
                for (mf.instOperands(iid), 0..) |o, k| {
                    if (o.role == .def or o.role == .early_clobber_def) continue;
                    const v = vregOf(o) orelse continue;
                    changed = raise(bits, v, if (o.role == .use and o.constraint == .any_in_class) asked(mf, iid, k, bits) else 64) or changed;
                }
            }
        }
        if (!changed) return true;
    }
    return false;
}

/// How many low bits of operand `k` decide what the instruction does.
fn asked(mf: *const mir.MFunction, iid: mir.MInstId, k: usize, bits: []const u8) u8 {
    const inst = mf.insts.items[iid.toIndex().?];
    const ops = mf.instOperands(iid);
    const result: u8 = if (ops[0].role == .def and vregOf(ops[0]) != null) bits[vregOf(ops[0]).?] else 64;
    if (inst.op == .copy) return result;
    switch (opOf(inst) orelse return 64) {
        .ext => return switch (kindOf(isel.ExtKind, ops[2])) {
            .zx8 => @min(8, result),
            .zx16 => @min(16, result),
            .mov32, .clear32 => @min(32, result),
            .mov64 => result,
            .sx8_16, .sx8_32, .sx8_64 => 8,
            .sx16_32, .sx16_64 => 16,
            .sx32_64 => 32,
            .to_bool32, .to_bool64 => 64,
        },
        .alu, .mul_imm => return result,
        .alu_imm => {
            const v: i64 = @bitCast(imm(ops[4]));
            return if (kindOf(isel.AluKind, ops[2]) == .@"and" and v >= 0) @min(result, len(@bitCast(v))) else result;
        },
        .shift_imm => return switch (kindOf(isel.ShiftKind, ops[2])) {
            .shl => result,
            .lshr => @intCast(@min(64, @as(u64, result) + imm(ops[4]))),
            .ashr => if (imm(ops[3]) < 32) @intCast(imm(ops[3])) else 64,
            else => 64,
        },
        .select => return if (k == 2 or k == 3) result else 64,
        .select_cmp => return if (k == 1 or k == 2) result else 64,
        .store => return if (k == 1) switch (imm(ops[2])) {
            0 => 8,
            1 => 16,
            2 => 32,
            else => 64,
        } else 64,
        .cmp_set_imm => return if (imm(ops[3]) < 64) @intCast(imm(ops[3])) else 64,
        .cmp_set => return if (imm(ops[5]) != 0 and imm(ops[4]) < 32) @intCast(imm(ops[4])) else 64,
        else => return 64,
    }
}

fn apply(mf: *mir.MFunction, bits: []const u8, why: enum { unread, known }) u32 {
    var n: u32 = 0;
    for (mf.block_order.items) |bid| for (mf.blocks.items[bid.toIndex().?].insts.items) |iid| {
        const w = clearedTo(mf, iid) orelse continue;
        const inst = &mf.insts.items[iid.toIndex().?];
        const ops = mf.instOperands(iid);
        const have = switch (why) {
            .unread => bits[vregOf(ops[0]) orelse continue],
            .known => resultWidth(mf, iid, bits),
        };
        if (have > w) continue;
        if (opOf(inst.*).? == .ext) {
            if (ops[0].constraint != .any_in_class or ops[1].constraint != .any_in_class) continue;
            inst.* = .{ .op = .copy, .operands = .{ .start = inst.operands.start, .len = 2 } };
        } else mf.operand_pool.items[inst.operands.start + widthAt(opOf(inst.*).?).?].kind = .{ .imm_u64 = 32 };
        n += 1;
    };
    return n;
}

test "P5.3 extensions nobody sees disappear, the others stay" {
    const alloc = std.testing.allocator;
    const reg = struct {
        fn f(v: mir.VReg, role: mir.OperandRole, rc: mir.RegClass) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = role, .constraint = .{ .any_in_class = rc } };
        }
    }.f;
    const num = struct {
        fn f(v: u64) mir.MOperand {
            return .{ .kind = .{ .imm_u64 = v }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } };
        }
    }.f;
    // t = load of 1 << size bytes; s = t + 200 cut to 8 bits; read by a store of `store` bytes or a full compare.
    const Case = struct { size: u64, store: ?u64, ext_goes: bool, add_goes: bool };
    for ([_]Case{
        .{ .size = 0, .store = null, .ext_goes = true, .add_goes = false }, // t is narrow, the sum is not
        .{ .size = 1, .store = null, .ext_goes = false, .add_goes = false },
        .{ .size = 1, .store = 0, .ext_goes = true, .add_goes = true }, // only the low byte is read
        .{ .size = 1, .store = 1, .ext_goes = false, .add_goes = false },
    }) |c| {
        var mf = mir.MFunction.init(alloc, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b = try mf.createBlock();
        const p = try mf.addBlockParam(b, .gpr64);
        const t = try mf.newVReg(.gpr32);
        const z = try mf.newVReg(.gpr32);
        const s = try mf.newVReg(.gpr32);
        const op = struct {
            fn f(o: isel.X86Op) mir.MInst {
                return .{ .op = .target_op, .target_opcode = @backingInt(o) };
            }
        }.f;
        _ = try mf.appendInst(b, op(.load), &.{ reg(t, .def, .gpr32), reg(p, .use, .gpr64), num(c.size), num(0) });
        const ext = try mf.appendInst(b, op(.ext), &.{ reg(z, .def, .gpr32), reg(t, .use, .gpr32), num(@backingInt(isel.ExtKind.zx8)) });
        const add = try mf.appendInst(b, op(.alu_imm), &.{ reg(s, .def, .gpr32), reg(z, .use, .gpr32), num(@backingInt(isel.AluKind.add)), num(8), num(200) });
        if (c.store) |bytes| {
            _ = try mf.appendInst(b, op(.store), &.{ reg(p, .use, .gpr64), reg(s, .use, .gpr32), num(bytes), num(0) });
        } else {
            _ = try mf.appendInst(b, .{ .op = .ret, .is_terminator = true }, &.{reg(s, .use, .gpr32)});
        }
        _ = try run(alloc, &mf);
        try std.testing.expectEqual(@as(mir.MOp, if (c.ext_goes) .copy else .target_op), mf.insts.items[ext.toIndex().?].op);
        try std.testing.expectEqual(@as(u64, if (c.add_goes) 32 else 8), mf.instOperands(add)[3].kind.imm_u64);
    }
}
