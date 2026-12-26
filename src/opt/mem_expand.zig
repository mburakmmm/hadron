//! P6.R14: `memset`, `memcpy` and `memmove` of a small constant size become loads and stores.
//!
//! From 16 bytes on the pieces are `vec<2, i64>`, below that integers. The last piece may overlap
//! the one before it. A copy loads everything before it stores anything, so overlapping operands of
//! `memmove` behave like a snapshot. Every byte touched belongs to the original operation, which
//! touches each of them as well; accesses keep an alignment of 1.
const std = @import("std");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const types = @import("../hir/types.zig");
const module_mod = @import("../hir/module.zig");
const budget_mod = @import("budget.zig");
const va = @import("vec_analysis.zig");

const Operand = module_mod.Operand;
const T = types.TypePool;

pub const pass_id = "O1-MEMX";

pub const Limits = struct {
    set: u32 = 128,
    copy: u32 = 64,

    /// A call takes about four instructions.
    pub const size: Limits = .{ .set = 32, .copy = 16 };
};

const Piece = struct { at: u32, size: u32 };

/// The pieces of `n` bytes, the largest first.
fn split(n: u32, out: *[8]Piece) []const Piece {
    const step: u32 = if (n > 16) 16 else if (n >= 8) 8 else if (n >= 4) 4 else if (n >= 2) 2 else 1;
    var k: usize = 0;
    var at: u32 = 0;
    while (at + step <= n) : (at += step) {
        out[k] = .{ .at = at, .size = step };
        k += 1;
    }
    if (at < n) {
        out[k] = .{ .at = n - step, .size = step };
        k += 1;
    }
    return out[0..k];
}

fn pieceTy(mod: *module_mod.Module, size: u32) !ids.TypeId {
    return switch (size) {
        16 => try mod.types.internVec(2, T.i64_id),
        8 => T.i64_id,
        4 => T.i32_id,
        2 => T.i16_id,
        else => T.i8_id,
    };
}

fn address(b: *va.Builder, p: Operand, at: u32) !Operand {
    if (at == 0) return p;
    return .{ .value = try b.value(.ptradd, T.void_id, &.{ p, .{ .literal = .{ .int = at } } }, va.valueType(b.func, p.value), .none) };
}

/// Returns whether anything changed.
pub fn run(allocator: std.mem.Allocator, mod: *module_mod.Module, func_id: ids.FuncId, limits: Limits, budget: *budget_mod.WorkBudget, remarks: ?*budget_mod.RemarkLog) module_mod.ModuleError!bool {
    const func = &mod.functions.items[func_id.toIndex() orelse return error.InvalidFunction];
    if (func.is_declaration) return false;
    var changed = false;
    // The instructions made here are at the end of the list.
    const n_insts = func.insts.items.len;
    for (0..n_insts) |ii| {
        const inst = func.insts.items[ii];
        if (!inst.alive) continue;
        const op = opcodes.fromId(inst.opcode) orelse continue;
        if (op != .memset and op != .memcpy and op != .memmove) continue;
        const iid: ids.InstId = @fromBackingInt(@intCast(ii));
        var scratch: [4]Operand = undefined;
        const seen = va.instOps(func, iid, &scratch) orelse continue;
        if (seen.len != 3 or seen[0] != .value) continue;
        const ops: [3]Operand = seen[0..3].*;
        const len = va.constIntOperand(func, ops[2]) orelse continue;
        const limit: u32 = if (op == .memset) limits.set else limits.copy;
        if (len < 0 or len > limit) continue;
        const byte: u64 = if (op == .memset) @as(u8, @truncate(@as(u128, @bitCast(@as(i128, va.constIntOperand(func, ops[1]) orelse continue))))) else 0;
        if (op != .memset and ops[1] != .value) continue;
        if (!budget.consumeRewrite(1)) break;

        const pos = std.mem.indexOfScalar(ids.InstId, func.blocks.items[inst.block.toIndex().?].insts.items, iid) orelse continue;
        var b: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = inst.block, .cursor = pos };
        var buf: [8]Piece = undefined;
        const pieces = split(@intCast(len), &buf);
        const ty = if (pieces.len > 0) try pieceTy(mod, pieces[0].size) else T.void_id;
        const attrs: module_mod.InstExtra = .{ .mem_attrs = .{ .align_bytes = 1 } };
        if (pieces.len > 0 and pieces[0].size == 16) mod.requires_simd = true;
        if (op == .memset) {
            if (pieces.len > 0) {
                const word = byte * 0x0101010101010101;
                const v = switch (pieces[0].size) {
                    16 => try b.splat(ty, try b.constant(T.i64_id, .{ .int = @as(i64, @bitCast(word)) })),
                    8 => try b.constant(ty, .{ .int = @as(i64, @bitCast(word)) }),
                    4 => try b.constant(ty, .{ .int = @as(i32, @bitCast(@as(u32, @truncate(word)))) }),
                    2 => try b.constant(ty, .{ .int = @as(i16, @bitCast(@as(u16, @truncate(word)))) }),
                    else => try b.constant(ty, .{ .int = @as(i8, @bitCast(@as(u8, @truncate(word)))) }),
                };
                for (pieces) |p| _ = try b.emit(.store, T.void_id, &.{ try address(&b, ops[0], p.at), .{ .value = v } }, null, attrs);
            }
        } else {
            var vals: [8]ids.ValueId = undefined;
            for (pieces, 0..) |p, k| vals[k] = try b.value(.load, ty, &.{try address(&b, ops[1], p.at)}, ty, attrs);
            for (pieces, 0..) |p, k| _ = try b.emit(.store, T.void_id, &.{ try address(&b, ops[0], p.at), .{ .value = vals[k] } }, null, attrs);
        }
        va.eraseInst(func, iid);
        changed = true;
        if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = func_id, .kind = .applied, .reason = "small memory operation became loads and stores" });
    }
    if (changed) _ = mod.bumpRevision();
    return changed;
}

test "P6.R14 mem_expand: pieces cover exactly the bytes" {
    for (0..129) |n| {
        var hit: [129]bool = @splat(false);
        var buf: [8]Piece = undefined;
        for (split(@intCast(n), &buf)) |p| for (p.at..p.at + p.size) |k| {
            hit[k] = true;
        };
        for (hit, 0..) |h, k| try std.testing.expectEqual(k < n, h);
    }
}
