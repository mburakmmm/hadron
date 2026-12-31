//! Shared analyses and IR construction helpers for the SLP and loop vectorizers (M05/V05).
//!
//! Everything here is conservative: an access/operation that cannot be classified exactly is
//! reported as unknown and callers must treat it as a vectorization barrier.
const std = @import("std");
const ids = @import("../core/ids.zig");
const diag = @import("../core/diag.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const layout_mod = @import("../target/layout.zig");
const cost_mod = @import("../target/cost.zig");
const alias_mod = @import("alias.zig");

pub const Operand = module_mod.Operand;

/// Lane-wise operations the vectorizers may widen. All of them are non-trapping, have no memory
/// effects and are defined lane-wise by HIR §8 with exactly the scalar §5 semantics, so widening
/// never changes rounding, NaN, signed-zero or wrapping behavior.
pub const LaneOp = enum {
    add,
    sub,
    mul,
    bit_and,
    bit_or,
    bit_xor,
    fadd,
    fsub,
    fmul,
    fdiv,
    fcopysign,
    /// Shifts: only by a constant amount below the element width (no trap), which the loop
    /// vectorizer checks; SLP does not form shift groups.
    shl,
    lshr,
    ashr,
    add_sat_s,
    add_sat_u,
    sub_sat_s,
    sub_sat_u,

    pub fn fromOpcode(op: opcodes.Opcode) ?LaneOp {
        return switch (op) {
            .add => .add,
            .sub => .sub,
            .mul => .mul,
            .bit_and => .bit_and,
            .bit_or => .bit_or,
            .bit_xor => .bit_xor,
            .fadd => .fadd,
            .fsub => .fsub,
            .fmul => .fmul,
            .fdiv => .fdiv,
            .fcopysign => .fcopysign,
            .shl => .shl,
            .lshr => .lshr,
            .ashr => .ashr,
            .add_saturating_s => .add_sat_s,
            .add_saturating_u => .add_sat_u,
            .sub_saturating_s => .sub_sat_s,
            .sub_saturating_u => .sub_sat_u,
            else => null,
        };
    }

    pub fn isShift(self: LaneOp) bool {
        return self == .shl or self == .lshr or self == .ashr;
    }

    pub fn opcode(self: LaneOp) opcodes.Opcode {
        return switch (self) {
            .add => .add,
            .sub => .sub,
            .mul => .mul,
            .bit_and => .bit_and,
            .bit_or => .bit_or,
            .bit_xor => .bit_xor,
            .fadd => .fadd,
            .fsub => .fsub,
            .fmul => .fmul,
            .fdiv => .fdiv,
            .fcopysign => .fcopysign,
            .shl => .shl,
            .lshr => .lshr,
            .ashr => .ashr,
            .add_sat_s => .add_saturating_s,
            .add_sat_u => .add_saturating_u,
            .sub_sat_s => .sub_saturating_s,
            .sub_sat_u => .sub_saturating_u,
        };
    }

    pub fn isFloat(self: LaneOp) bool {
        return switch (self) {
            .fadd, .fsub, .fmul, .fdiv, .fcopysign => true,
            else => false,
        };
    }

    pub fn costClass(self: LaneOp) cost_mod.VecOpClass {
        return switch (self) {
            .add, .sub, .bit_and, .bit_or, .bit_xor => .int_alu,
            .mul => .int_mul,
            .fadd, .fsub, .fmul, .fcopysign => .fp_alu,
            .fdiv => .fp_div,
            .shl, .lshr => .shift_imm,
            .ashr => .ashr_imm,
            .add_sat_s, .sub_sat_s => .int_sat_s,
            .add_sat_u, .sub_sat_u => .int_sat_u,
        };
    }
};

/// Scalar element description of a vectorizable value type.
pub const ElemInfo = struct {
    ty: ids.TypeId,
    bits: u16,
    is_float: bool,
};

/// Returns element info for vectorizable lane types: `i8..i64`, `f32`, `f64`. `bool`, `isize`
/// (no portable vector lane mapping in the backends), `i128`, `f16`, `bf16`, `f128`, pointers and
/// aggregates are not vectorized.
pub fn elemInfo(pool: *const types.TypePool, target: target_mod.Target, ty: ids.TypeId) ?ElemInfo {
    _ = target;
    const data = pool.get(ty) orelse return null;
    return switch (data) {
        .i8 => .{ .ty = ty, .bits = 8, .is_float = false },
        .i16 => .{ .ty = ty, .bits = 16, .is_float = false },
        .i32 => .{ .ty = ty, .bits = 32, .is_float = false },
        .i64 => .{ .ty = ty, .bits = 64, .is_float = false },
        .f32 => .{ .ty = ty, .bits = 32, .is_float = true },
        .f64 => .{ .ty = ty, .bits = 64, .is_float = true },
        else => null,
    };
}

/// Returns `(opcode, operands)` of a live instruction, normalizing plain operands to rich ones.
pub fn instOps(func: *const module_mod.Function, iid: ids.InstId, scratch: *[4]Operand) ?[]const Operand {
    if (func.instRichOperands(iid)) |rich| return rich;
    const plain = func.instOperands(iid) orelse return null;
    if (plain.len > scratch.len) return null;
    for (plain, 0..) |v, k| scratch[k] = .{ .value = v };
    return scratch[0..plain.len];
}

pub fn opcodeOf(func: *const module_mod.Function, iid: ids.InstId) ?opcodes.Opcode {
    const inst = func.insts.items[iid.toIndex() orelse return null];
    if (!inst.alive) return null;
    return opcodes.fromId(inst.opcode);
}

/// Defining instruction of `v`, if `v` is a live instruction result.
pub fn defInst(func: *const module_mod.Function, v: ids.ValueId) ?ids.InstId {
    const vd = func.values.items[v.toIndex() orelse return null];
    if (vd.def != .inst_result) return null;
    const iid = vd.def.inst_result.inst;
    if (!func.insts.items[iid.toIndex().?].alive) return null;
    return iid;
}

/// Scalar integer types usable as a loop induction variable (including `isize`).
pub fn isIntType(pool: *const types.TypePool, ty: ids.TypeId) bool {
    const data = pool.get(ty) orelse return false;
    return switch (data) {
        .i8, .i16, .i32, .i64, .isize => true,
        else => false,
    };
}

pub fn valueType(func: *const module_mod.Function, v: ids.ValueId) ids.TypeId {
    return func.values.items[v.toIndex().?].ty;
}

/// Exact integer value of a literal operand or of a value defined by `const.T` with an integer literal.
pub fn constIntOperand(func: *const module_mod.Function, op: Operand) ?i64 {
    const lit: module_mod.Literal = switch (op) {
        .literal => |l| l,
        .value => |v| blk: {
            const iid = defInst(func, v) orelse return null;
            if (opcodeOf(func, iid) != .const_op) return null;
            const rich = func.instRichOperands(iid) orelse return null;
            if (rich.len != 1 or rich[0] != .literal) return null;
            break :blk rich[0].literal;
        },
    };
    return switch (lit) {
        .int => |x| std.math.cast(i64, x),
        else => null,
    };
}

pub fn literalsEqual(a: module_mod.Literal, b: module_mod.Literal) bool {
    return switch (a) {
        .int => |x| b == .int and b.int == x,
        .boolean => |x| b == .boolean and b.boolean == x,
        .float_f64 => |x| b == .float_f64 and @as(u64, @bitCast(b.float_f64)) == @as(u64, @bitCast(x)),
        .float_bits => |x| b == .float_bits and b.float_bits.bits == x.bits and ids.TypeId.eql(b.float_bits.ty, x.ty),
        .null_ptr => b == .null_ptr,
    };
}

pub fn operandsIdentical(a: Operand, b: Operand) bool {
    return switch (a) {
        .value => |va| b == .value and ids.ValueId.eql(va, b.value),
        .literal => |la| b == .literal and literalsEqual(la, b.literal),
    };
}

/// Constant-offset pointer decomposition: `ptr == root + byte_offset` through chains of `ptradd` /
/// `ptrindex.T` with constant offsets. Only the SSA root is returned; no provenance is invented.
pub const PtrDecomp = struct {
    root: ids.ValueId,
    offset: i64,
};

pub fn decomposePtr(
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    target: target_mod.Target,
    ptr: ids.ValueId,
) PtrDecomp {
    var cur = ptr;
    var off: i64 = 0;
    var depth: u32 = 0;
    while (depth < 32) : (depth += 1) {
        const iid = defInst(func, cur) orelse break;
        const op = opcodeOf(func, iid) orelse break;
        var scratch: [4]Operand = undefined;
        const ops = instOps(func, iid, &scratch) orelse break;
        if (ops.len != 2 or ops[0] != .value) break;
        const step: i64 = switch (op) {
            .ptradd => constIntOperand(func, ops[1]) orelse break,
            .ptrindex => blk: {
                const idx = constIntOperand(func, ops[1]) orelse break;
                const elem_ty = func.insts.items[iid.toIndex().?].ty;
                const lay = layout_mod.layoutOf(target, &mod.types, elem_ty) catch break;
                const sz = std.math.cast(i64, lay.size) orelse break;
                break :blk std.math.mul(i64, idx, sz) catch break;
            },
            else => break,
        };
        off = std.math.add(i64, off, step) catch break;
        cur = ops[0].value;
    }
    if (depth == 0) return .{ .root = ptr, .offset = 0 };
    return .{ .root = cur, .offset = off };
}

/// Result of a conservative overlap query between two byte ranges `[p, p+size)`.
pub const Overlap = enum { disjoint, overlap, unknown };

/// Exact for a shared SSA root; otherwise consults provenance-based `AliasAnalysis`
/// (`no_alias` only for distinct allocations / non-escaping stack objects).
pub fn accessOverlap(
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    target: target_mod.Target,
    aa: *const alias_mod.AliasAnalysis,
    p1: ids.ValueId,
    s1: u64,
    p2: ids.ValueId,
    s2: u64,
) Overlap {
    const d1 = decomposePtr(mod, func, target, p1);
    const d2 = decomposePtr(mod, func, target, p2);
    if (ids.ValueId.eql(d1.root, d2.root)) {
        const a0: i128 = d1.offset;
        const b0: i128 = d2.offset;
        if (a0 + @as(i128, s1) <= b0 or b0 + @as(i128, s2) <= a0) return .disjoint;
        return .overlap;
    }
    const l1 = aa.resolveLocation(mod, func, p1, s1);
    const l2 = aa.resolveLocation(mod, func, p2, s2);
    return switch (aa.alias(l1, l2)) {
        .no_alias => .disjoint,
        .must_alias => .overlap,
        .may_alias => .unknown,
    };
}

/// Byte size of a scalar memory element type on `target`.
pub fn elemSize(mod: *const module_mod.Module, target: target_mod.Target, ty: ids.TypeId) ?u64 {
    const lay = layout_mod.layoutOf(target, &mod.types, ty) catch return null;
    return lay.size;
}

pub fn memAlign(func: *const module_mod.Function, iid: ids.InstId) module_mod.MemAttrs {
    const extra = func.instExtra(iid) orelse return .{};
    return switch (extra) {
        .mem_attrs => |ma| ma,
        else => .{},
    };
}

/// Instruction builder that appends to a block and optionally relocates the new instruction to a
/// fixed insertion cursor inside that block (keeping the block's existing order otherwise intact).
pub const Builder = struct {
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    func: *module_mod.Function,
    block: ids.BlockId,
    /// Insert position in `block.insts`; `null` appends at the end.
    cursor: ?usize = null,
    span: diag.SourceSpan = .{},
    /// Without a location of its own an instruction takes that of the one at `cursor`.
    at_cursor: bool = true,

    fn place(self: *Builder, iid: ids.InstId) void {
        const pos = self.cursor orelse return;
        const list = &self.func.blocks.items[self.block.toIndex().?].insts;
        // `appendRichInst` pushed `iid` at the end; rotate it into `pos`.
        std.debug.assert(ids.InstId.eql(list.items[list.items.len - 1], iid));
        var k = list.items.len - 1;
        while (k > pos) : (k -= 1) list.items[k] = list.items[k - 1];
        list.items[pos] = iid;
        self.cursor = pos + 1;
    }

    pub fn emit(
        self: *Builder,
        op: opcodes.Opcode,
        inst_ty: ids.TypeId,
        operands: []const Operand,
        result_ty: ?ids.TypeId,
        extra: module_mod.InstExtra,
    ) module_mod.ModuleError!?ids.ValueId {
        var span = self.span;
        if (span.loc == 0 and self.func.work_loc == 0 and self.at_cursor and self.mod.locs.items.len > 0) if (self.cursor) |c| {
            // For the instruction it goes in front of.
            const list = self.func.blocks.items[self.block.toIndex().?].insts.items;
            if (c < list.len) span.loc = self.func.spanOf(list[c]).loc;
        };
        const iid = try self.func.appendRichInst(
            self.allocator,
            self.block,
            opcodes.info(op).id,
            inst_ty,
            operands,
            if (result_ty) |rt| &.{rt} else &.{},
            &.{},
            extra,
            span,
            false,
            &self.mod.types,
            self.mod.ctx.limits,
        );
        self.place(iid);
        if (result_ty == null) return null;
        return self.func.instResults(iid).?[0];
    }

    pub fn value(
        self: *Builder,
        op: opcodes.Opcode,
        inst_ty: ids.TypeId,
        operands: []const Operand,
        result_ty: ids.TypeId,
        extra: module_mod.InstExtra,
    ) module_mod.ModuleError!ids.ValueId {
        return (try self.emit(op, inst_ty, operands, result_ty, extra)).?;
    }

    pub fn binop(self: *Builder, op: opcodes.Opcode, a: Operand, b: Operand, result_ty: ids.TypeId) module_mod.ModuleError!ids.ValueId {
        return self.value(op, types.TypePool.void_id, &.{ a, b }, result_ty, .none);
    }

    pub fn constant(self: *Builder, ty: ids.TypeId, lit: module_mod.Literal) module_mod.ModuleError!ids.ValueId {
        return self.value(.const_op, ty, &.{.{ .literal = lit }}, ty, .none);
    }

    pub fn splat(self: *Builder, vec_ty: ids.TypeId, scalar: ids.ValueId) module_mod.ModuleError!ids.ValueId {
        return self.value(.splat, vec_ty, &.{.{ .value = scalar }}, vec_ty, .none);
    }

    pub fn jump(self: *Builder, target: ids.BlockId, args: []const Operand) module_mod.ModuleError!void {
        const span = try self.func.appendEdgeArgs(self.allocator, args);
        _ = try self.emit(.jump, types.TypePool.void_id, &.{}, null, .{ .jump = .{ .target = target, .args = span } });
    }

    pub fn branch(
        self: *Builder,
        cond: ids.ValueId,
        then_blk: ids.BlockId,
        then_args: []const Operand,
        else_blk: ids.BlockId,
        else_args: []const Operand,
    ) module_mod.ModuleError!void {
        const t_span = try self.func.appendEdgeArgs(self.allocator, then_args);
        const e_span = try self.func.appendEdgeArgs(self.allocator, else_args);
        _ = try self.emit(.branch, types.TypePool.void_id, &.{.{ .value = cond }}, null, .{ .branch = .{
            .then_edge = .{ .target = then_blk, .args = t_span },
            .else_edge = .{ .target = else_blk, .args = e_span },
        } });
    }
};

/// Removes `iid` from its block's instruction list and marks it dead.
pub fn eraseInst(func: *module_mod.Function, iid: ids.InstId) void {
    const inst = &func.insts.items[iid.toIndex().?];
    if (!inst.alive) return;
    const list = &func.blocks.items[inst.block.toIndex().?].insts;
    for (list.items, 0..) |cur, k| {
        if (ids.InstId.eql(cur, iid)) {
            _ = list.orderedRemove(k);
            break;
        }
    }
    inst.alive = false;
}

/// Identity element of an integer reduction, as a literal of the element type.
pub fn reductionIdentity(op: LaneOp) ?module_mod.Literal {
    return switch (op) {
        .add, .bit_or, .bit_xor => .{ .int = 0 },
        .mul => .{ .int = 1 },
        .bit_and => .{ .int = -1 },
        else => null,
    };
}

test "decomposePtr folds constant ptradd/ptrindex chains and accessOverlap is exact on a shared root" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const use_def_mod = @import("use_def.zig");

    const src =
        \\hir 0.1
        \\module @va
        \\func @f(%p: ptr, %q: ptr) -> void {
        \\entry:
        \\    %a = ptrindex.i32 %p, 3
        \\    %b = ptradd %a, 4
        \\    %c = ptrindex.i64 %p, 2
        \\    %one = const.i32 1
        \\    %two = const.i64 2
        \\    store %b, %one
        \\    store %c, %two
        \\    store %q, %one
        \\    ret
        \\}
    ;
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 8);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    const tgt = target_mod.Target.aarch64_macos;
    const func = &mod.functions.items[0];
    const p = func.params.items[0];
    const q = func.params.items[1];
    const b_val = func.instResults(func.blocks.items[0].insts.items[1]).?[0];
    // insts: a, b, c, one, two, store, store, store, ret
    const c_val = func.instResults(func.blocks.items[0].insts.items[2]).?[0];
    const db = decomposePtr(&mod, func, tgt, b_val);
    try std.testing.expect(ids.ValueId.eql(db.root, p));
    try std.testing.expectEqual(@as(i64, 16), db.offset);
    const dc = decomposePtr(&mod, func, tgt, c_val);
    try std.testing.expectEqual(@as(i64, 16), dc.offset);

    var ud = try use_def_mod.UseDefAnalysis.compute(std.testing.allocator, func);
    defer ud.deinit(std.testing.allocator);
    var aa = try alias_mod.AliasAnalysis.compute(std.testing.allocator, &mod, @fromBackingInt(0), &ud, tgt);
    defer aa.deinit(std.testing.allocator);
    try std.testing.expectEqual(Overlap.overlap, accessOverlap(&mod, func, tgt, &aa, b_val, 4, c_val, 8));
    try std.testing.expectEqual(Overlap.disjoint, accessOverlap(&mod, func, tgt, &aa, b_val, 4, p, 16));
    // Two distinct parameters may alias: never assume otherwise.
    try std.testing.expectEqual(Overlap.unknown, accessOverlap(&mod, func, tgt, &aa, p, 4, q, 4));
}
