//! Type and operation expansion (ARCHITECTURE §6, "legalize"): rewrites vector values and operations
//! without a native lowering on the target into equivalent HIR that has one. The result is verified
//! HIR with the same semantics, so the reference interpreter checks it directly.
//!
//! A vector whose type has a register form is left alone. Any other vector is carried as equal
//! chunks: 128-bit vectors when the lanes fill them, single lanes otherwise. An operation runs per
//! chunk when the target has it for the chunk type and lane by lane when it does not. Masks follow
//! the chunks of the comparison that made them. Lanes run in ascending order, so traps keep it.
//!
//! The pass runs first in the pipeline: later passes simplify what it wrote, and nothing the
//! vectorizers form afterwards is touched. A module without such operations is not changed.
//! `aggregates.zig` runs before it and settles what crosses a call; such vectors keep their types.
const std = @import("std");
const ids = @import("../core/ids.zig");
const module_mod = @import("../hir/module.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const target_mod = @import("../target/target.zig");
const features_mod = @import("../target/features.zig");
const layout_mod = @import("../target/layout.zig");
const wide_mask = @import("../target/wide_mask.zig");
const addr_fold = @import("../target/addr_fold.zig");
const cfg_mod = @import("cfg.zig");
const aggregates = @import("aggregates.zig");
const Builder = @import("vec_analysis.zig").Builder;
const scalar_mod = @import("expand_scalar.zig");
const pair_fold = @import("../target/pair_fold.zig");

const Operand = module_mod.Operand;
const Op = opcodes.Opcode;
const TP = types.TypePool;
const ValueId = ids.ValueId;
pub const Error = aggregates.Error;

/// Shape of a vector type. `bits` is 0 for masks (`vec<N, bool>`), which have no lane width.
const Shape = struct {
    lanes: u32,
    elem: ids.TypeId,
    data: types.TypeData,
    bits: u32,

    fn total(s: Shape) u32 {
        return s.lanes * s.bits;
    }
    fn isMask(s: Shape) bool {
        return s.data == .bool;
    }
    fn isFp(s: Shape) bool {
        return s.data == .f32 or s.data == .f64;
    }
    /// Lane types that vector registers hold as such.
    fn plain(s: Shape) bool {
        return switch (s.data) {
            .i8, .i16, .i32, .i64, .f32, .f64 => true,
            else => false,
        };
    }
};

fn shapeOf(pool: *const types.TypePool, ty: ids.TypeId) ?Shape {
    const d = pool.get(ty) orelse return null;
    if (d != .vec) return null;
    const e = pool.get(d.vec.elem) orelse return null;
    return .{ .lanes = d.vec.lanes, .elem = d.vec.elem, .data = e, .bits = switch (e) {
        .bool => 0,
        .i8 => 8,
        .i16, .f16, .bf16 => 16,
        .i32, .f32 => 32,
        .i64, .isize, .f64 => 64,
        else => 128,
    } };
}

/// What the instruction selectors accept, for operations on register-sized vectors.
const Native = struct {
    x86: bool,
    fma: bool,
    avx2: bool,
    /// Whole vectors round to whole numbers (`roundps`).
    round: bool = false,
    caps: scalar_mod.Caps,
    /// 256-bit values stay whole in this function (x86-64: one `ymm` or two `xmm`).
    wide: bool = true,

    fn init(target: target_mod.Target, features: features_mod.TargetFeatures) Native {
        return switch (features) {
            .aarch64 => .{ .x86 = false, .fma = true, .avx2 = false, .caps = .init(features), .wide = false },
            .x86_64 => |f| .{ .x86 = target.arch == .x86_64, .fma = f.fma, .avx2 = f.avx2, .round = f.sse4_1, .caps = .init(features) },
        };
    }

    fn holds(n: Native, s: Shape) bool {
        if (s.isMask()) return s.lanes == 2 or s.lanes == 4 or s.lanes == 8 or s.lanes == 16;
        return s.plain() and (s.total() == 128 or (n.wide and s.total() == 256));
    }

    /// Lane-wise operation with operands and result of shape `s` (comparisons: a mask result).
    fn laneOp(n: Native, op: Op, s: Shape) bool {
        if (s.isMask() or !n.holds(s)) return false;
        const narrow = s.total() == 128;
        return switch (op) {
            .add, .sub, .mul, .bit_and, .bit_or, .bit_xor, .bit_not, .neg => !s.isFp(),
            .add_saturating_s, .add_saturating_u, .sub_saturating_s, .sub_saturating_u => !s.isFp(),
            .fadd, .fsub, .fmul, .fdiv, .fmin, .fmax, .fcopysign, .fsqrt, .fneg, .fabs => s.isFp(),
            .fma => s.isFp() and n.fma,
            .ffloor, .fceil, .ftrunc, .froundeven => s.isFp() and n.round and (narrow or n.avx2),
            else => narrow and (isCompare(op)),
        };
    }

    fn convert(n: Native, op: Op, from: Shape, to: Shape) bool {
        if (!n.holds(from) or !n.holds(to) or from.isMask() or to.isMask() or from.lanes != to.lanes) return false;
        return switch (op) {
            .sitofp => (from.data == .i32 and to.data == .f32 and (from.lanes == 4 or n.avx2)) or (!n.x86 and from.data == .i64 and to.data == .f64),
            .uitofp => !n.x86 and ((from.data == .i32 and to.data == .f32) or (from.data == .i64 and to.data == .f64)),
            .fptosi_saturating, .fptoui_saturating => if (n.x86)
                op == .fptosi_saturating and from.data == .f32 and to.data == .i32 and (from.lanes == 4 or n.avx2)
            else
                (from.data == .f32 and to.data == .i32) or (from.data == .f64 and to.data == .i64),
            .fpext => n.avx2 and from.data == .f32 and to.data == .f64 and from.lanes == 4,
            .fptrunc => n.avx2 and from.data == .f64 and to.data == .f32 and from.lanes == 4,
            else => false,
        };
    }
};

const isCompare = wide_mask.isCompare;

fn isConversion(op: Op) bool {
    return switch (op) {
        .trunc, .zext, .sext, .booltoint, .inttobool, .sitofp, .uitofp, .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating, .fpext, .fptrunc, .fpconvert => true,
        else => false,
    };
}

/// A vector carried as `lanes / chunk` parts: vectors of `chunk` lanes, or the lanes themselves
/// (`chunk == 1`). `again` is a second form, valid in the block that computed it.
const Split = struct {
    chunk: u32,
    parts: []const ValueId,
    again: ?struct { chunk: u32, parts: []const ValueId, block: ids.BlockId } = null,
};

/// Runs on every function of a verified module; returns whether anything changed. The module is left
/// unverified in that case.
pub fn run(allocator: std.mem.Allocator, mod: *module_mod.Module, target: target_mod.Target, features: features_mod.TargetFeatures) Error!bool {
    var changed = try aggregates.run(allocator, mod, target, features);
    changed = try aggregates.alignSlots(mod, target) or changed;
    var helpers: scalar_mod.Helpers = .{};
    for (0..mod.functions.items.len) |k| {
        const func = &mod.functions.items[k];
        const n = needs(mod, func, target, features) orelse continue;
        // The selectors match some conversions through half registers (`pair_fold`).
        var folds = try pair_fold.compute(allocator, func, &mod.types, switch (features) {
            .aarch64 => |f| .{ .aarch64 = .{ .dotprod = f.dotprod } },
            .x86_64 => .x86_64,
        });
        defer folds.deinit(allocator);
        if (allNative(mod, func, n, &folds)) continue;
        try rewrite(allocator, mod, &mod.functions.items[k], target, n, &helpers);
        changed = true;
    }
    try scalar_mod.addHelpers(allocator, mod, helpers);
    if (changed) _ = mod.bumpRevision();
    return changed;
}

/// Whether `run` may change the module (callers that hold it read-only copy it first).
pub fn isNeeded(mod: *const module_mod.Module, target: target_mod.Target, features: features_mod.TargetFeatures) bool {
    if (aggregates.isNeeded(mod)) return true;
    for (mod.functions.items) |*f| if (needs(mod, f, target, features) != null) return true;
    return false;
}

fn valueTy(func: *const module_mod.Function, v: ValueId) ids.TypeId {
    return func.values.items[v.toIndex().?].ty;
}

/// Null when every operation of `func` has a lowering, or when a vector crosses its ABI boundary.
fn needs(mod: *const module_mod.Module, func: *const module_mod.Function, target: target_mod.Target, features: features_mod.TargetFeatures) ?Native {
    if (func.is_declaration) return null;
    const pool = &mod.types;
    var n = Native.init(target, features);
    const unusual = for (func.values.items) |v| switch (pool.get(v.ty).?) {
        .vec, .i128, .f16, .bf16 => break true,
        else => {},
    } else false;
    if (!unusual) {
        if (!n.x86) return null;
        // Without wide or narrow types only single operations can lack a lowering.
        for (func.insts.items) |i| switch (opcodes.fromId(i.opcode) orelse continue) {
            .ffloor, .fceil, .ftrunc, .froundeven, .fma, .addrspacecast => if (i.alive) break,
            else => {},
        } else return null;
    }
    if (allNative(mod, func, n, null)) return null;
    // One 256-bit operation without a lowering splits all of them: chunks then agree.
    if (n.wide) n.wide = for (func.blocks.items) |b| {
        const split_here = for (if (b.alive) b.insts.items else &.{}) |iid| {
            if (!func.insts.items[iid.toIndex().?].alive) continue;
            if (!instNative(mod, func, n, iid) and (touchesWide(pool, func, iid) or readsWideMask(pool, func, iid))) break true;
        } else false;
        if (split_here) break false;
    } else true;
    // What crosses a call stays whole even when the function splits its 256-bit values.
    var abi = n;
    abi.wide = n.avx2;
    for (func.params.items) |p| if (shapeOf(pool, valueTy(func, p))) |s| if (!abi.holds(s)) return null;
    for (func.result_types.items) |r| if (shapeOf(pool, r)) |s| if (!abi.holds(s)) return null;
    for (func.insts.items, 0..) |inst, k| {
        if (!inst.alive) continue;
        switch (opcodes.fromId(inst.opcode) orelse return null) {
            .call, .call_indirect => {},
            else => continue,
        }
        const iid: ids.InstId = @fromBackingInt(@intCast(k));
        for (func.instRichOperands(iid) orelse &.{}) |o| if (o == .value) if (shapeOf(pool, valueTy(func, o.value))) |s| if (!abi.holds(s)) return null;
        for (func.instResults(iid) orelse &.{}) |r| if (shapeOf(pool, valueTy(func, r))) |s| if (!abi.holds(s)) return null;
    }
    return n;
}

fn touchesWide(pool: *const types.TypePool, func: *const module_mod.Function, iid: ids.InstId) bool {
    for (func.instRichOperands(iid) orelse &.{}) |o| if (o == .value) if (shapeOf(pool, valueTy(func, o.value))) |s| if (s.plain() and s.total() == 256) return true;
    for (func.instResults(iid) orelse &.{}) |r| if (shapeOf(pool, valueTy(func, r))) |s| if (s.plain() and s.total() == 256) return true;
    return false;
}

/// P6.R5: whether `iid` reads the mask of a 256-bit compare, as an operand or on an edge.
fn readsWideMask(pool: *const types.TypePool, func: *const module_mod.Function, iid: ids.InstId) bool {
    for (func.instRichOperands(iid) orelse &.{}) |o| if (o == .value and wide_mask.is(pool, func, o.value)) return true;
    return switch (func.instExtra(iid) orelse return false) {
        .jump => |e| edgeWideMask(pool, func, e),
        .branch => |br| edgeWideMask(pool, func, br.then_edge) or edgeWideMask(pool, func, br.else_edge),
        .switch_data => |sw| edgeWideMask(pool, func, sw.default_edge) or for (sw.cases.slice(module_mod.SwitchCase, func.switch_cases.items)) |c| {
            if (edgeWideMask(pool, func, c.edge)) break true;
        } else false,
        else => false,
    };
}

fn edgeWideMask(pool: *const types.TypePool, func: *const module_mod.Function, e: module_mod.Edge) bool {
    for (e.args.slice(Operand, func.edge_arg_pool.items)) |a| if (a == .value and wide_mask.is(pool, func, a.value)) return true;
    return false;
}

fn allNative(mod: *const module_mod.Module, func: *const module_mod.Function, n: Native, folds: ?*const pair_fold.Folds) bool {
    for (func.values.items) |v| if (v.def != .inst_result) if (shapeOf(&mod.types, v.ty)) |s| if (!n.holds(s)) return false;
    for (func.blocks.items) |b| if (b.alive) for (b.insts.items) |iid| {
        const i: u32 = @intCast(iid.toIndex().?);
        if (!func.insts.items[i].alive) continue;
        if (folds) |f| if (f.skip.contains(i) or f.roots.contains(i)) continue;
        if (!instNative(mod, func, n, iid)) return false;
    };
    return true;
}

fn instNative(mod: *const module_mod.Module, func: *const module_mod.Function, n: Native, iid: ids.InstId) bool {
    const pool = &mod.types;
    const op = opcodes.fromId(func.insts.items[iid.toIndex().?].opcode) orelse return true;
    const ops = func.instRichOperands(iid) orelse return true;
    const results = func.instResults(iid) orelse &.{};
    const rs: ?Shape = if (results.len > 0) shapeOf(pool, valueTy(func, results[0])) else null;
    var first: ?Shape = null;
    var masks = false;
    // 256-bit compares keep their mask in one `ymm`, which only a 256-bit `vselect` reads.
    const ymm = n.avx2 and n.wide;
    if (ymm and readsWideMask(pool, func, iid)) return if (op == .reduce_any or op == .reduce_all)
        n.holds(shapeOf(pool, valueTy(func, ops[0].value)).?)
    else
        op == .vselect and rs.?.plain() and rs.?.total() == 256;
    if (ymm and isCompare(op) and results.len == 1 and wide_mask.is(pool, func, results[0])) return true;
    for (ops) |o| if (o == .value) if (shapeOf(pool, valueTy(func, o.value))) |s| {
        if (!n.holds(s)) return false;
        if (first == null) first = s;
        masks = masks or s.isMask();
    };
    if (rs) |r| if (!n.holds(r)) return false;
    const s = first orelse rs orelse {
        // Scalars. Literals take the type of the other operand or of the result.
        if (results.len == 0) return true;
        const to = pool.get(valueTy(func, results[0])).?;
        return scalar_mod.native(n.caps, op, pool.get(operandTy(func, ops, valueTy(func, results[0]))).?, to);
    };
    switch (op) {
        .call, .call_indirect, .ret, .jump, .branch, .switch_term => return true,
        .load, .store => return !s.isMask(),
        .splat, .extractlane, .insertlane => return !s.isMask(),
        .select => return s.isMask() or s.total() == 128 or n.x86,
        .vselect => return first.?.isMask() and rs.?.total() == 128,
        .reduce_any, .reduce_all => return true,
        .reduce_add, .reduce_mul, .reduce_and, .reduce_or, .reduce_xor, .reduce_min_s, .reduce_min_u, .reduce_max_s, .reduce_max_u => return !masks,
        .reduce_fadd, .reduce_fmul, .reduce_fmin, .reduce_fmax => return true,
        .shuffle => return !masks and rs.?.lanes == s.lanes,
        .bitcast => return first != null and rs != null and rs.?.total() == s.total(),
        .shl, .lshr, .ashr => return shiftNative(func, n, op, s, ops[1]),
        else => {},
    }
    if (isConversion(op)) return first != null and rs != null and n.convert(op, s, rs.?);
    if (results.len != 1) return false;
    return n.laneOp(op, s);
}

/// Type of the first typed operand, else `other`.
fn operandTy(func: *const module_mod.Function, ops: []const Operand, other: ids.TypeId) ids.TypeId {
    for (ops) |o| if (o == .value) return valueTy(func, o.value);
    return other;
}

/// Vector shifts by one constant (`splat` of a literal below the lane width), or by amounts that are
/// masked below it where the target has such shifts.
fn shiftNative(func: *const module_mod.Function, n: Native, op: Op, s: Shape, amount: Operand) bool {
    if (addr_fold.laneShiftNative(n.x86, n.avx2, op, s.bits) and s.bits <= 64 and addr_fold.lanesBelow(func, amount, @intCast(s.bits))) return true;
    return shiftConst(n, op, s, addr_fold.splatIntConstOf(func, amount));
}

fn shiftConst(n: Native, op: Op, s: Shape, amount: ?i128) bool {
    const c = amount orelse return false;
    if (c < 0 or c >= s.bits) return false;
    if (n.x86 and (s.bits == 8 or (s.bits == 64 and op == .ashr))) return false;
    return true;
}

const Rewriter = struct {
    /// Function storage; `arena` only lives for this rewrite.
    gpa: std.mem.Allocator,
    arena: std.mem.Allocator,
    mod: *module_mod.Module,
    func: *module_mod.Function,
    target: target_mod.Target,
    n: Native,
    b: Builder,
    /// Per original value: its split form, or null when the value itself is kept.
    split: []?Split,
    /// Constants behind splats that were rewritten, by original value.
    splats: std.AutoHashMapUnmanaged(usize, i128) = .empty,
    /// Scratch slot that inactive lanes of masked loads and stores access instead of memory.
    slot: ?ValueId = null,
    helpers: *scalar_mod.Helpers,

    fn emitScalar(r: *Rewriter, op: Op, args: []const ValueId, from: ids.TypeId, to: ids.TypeId) Error![2]ValueId {
        var s: scalar_mod.Scalar = .{ .b = &r.b, .caps = r.n.caps, .slot = r.slot, .helpers = r.helpers };
        return s.emit(op, args, from, to);
    }

    fn shape(r: *const Rewriter, v: ValueId) Shape {
        return shapeOf(&r.mod.types, valueTy(r.func, v)).?;
    }

    fn vecTy(r: *Rewriter, lanes: u32, elem: ids.TypeId) Error!ids.TypeId {
        return r.mod.types.internVec(lanes, elem);
    }

    /// Lanes per part of a vector of shape `s`.
    fn chunkOf(r: *const Rewriter, s: Shape) u32 {
        if (r.n.holds(s)) return s.lanes;
        if (s.isMask()) return if (s.lanes % 16 == 0) 16 else 1;
        if (s.bits > 64) return 1;
        const c = 128 / s.bits;
        return if (s.lanes % c == 0) c else 1;
    }

    /// Lane type inside vector registers: `isize` as `i64`, half floats as their 16-bit patterns.
    fn heldElem(s: Shape) ids.TypeId {
        return switch (s.data) {
            .isize => TP.i64_id,
            .f16, .bf16 => TP.i16_id,
            else => s.elem,
        };
    }

    fn partTy(r: *Rewriter, s: Shape, chunk: u32) Error!ids.TypeId {
        return if (chunk == 1) s.elem else r.vecTy(chunk, heldElem(s));
    }

    /// Integer lanes that select like a mask of `chunk` lanes.
    fn maskInt(chunk: u32) ids.TypeId {
        return switch (chunk) {
            16 => TP.i8_id,
            8 => TP.i16_id,
            4 => TP.i32_id,
            else => TP.i64_id,
        };
    }

    // ---- emission helpers

    fn un(r: *Rewriter, op: Op, a: ValueId, ty: ids.TypeId) Error!ValueId {
        return r.b.value(op, if (opcodes.info(op).has_type_param) ty else TP.void_id, &.{.{ .value = a }}, ty, .none);
    }
    fn bin(r: *Rewriter, op: Op, a: ValueId, b: ValueId, ty: ids.TypeId) Error!ValueId {
        return r.b.binop(op, .{ .value = a }, .{ .value = b }, ty);
    }
    fn binImm(r: *Rewriter, op: Op, a: ValueId, c: i128, ty: ids.TypeId) Error!ValueId {
        return r.b.binop(op, .{ .value = a }, .{ .literal = .{ .int = c } }, ty);
    }
    fn tern(r: *Rewriter, op: Op, a: ValueId, b: ValueId, c: ValueId, ty: ids.TypeId) Error!ValueId {
        return r.b.value(op, TP.void_id, &.{ .{ .value = a }, .{ .value = b }, .{ .value = c } }, ty, .none);
    }
    fn int(r: *Rewriter, ty: ids.TypeId, c: i128) Error!ValueId {
        return r.b.constant(ty, .{ .int = c });
    }
    fn asValue(r: *Rewriter, o: Operand, ty: ids.TypeId) Error!ValueId {
        return switch (o) {
            .value => |v| v,
            .literal => |l| r.b.constant(ty, l),
        };
    }
    fn toHeld(r: *Rewriter, s: Shape, lane: ValueId) Error!ValueId {
        return switch (s.data) {
            .isize => r.un(.sext, lane, TP.i64_id),
            .f16, .bf16 => r.un(.bitcast, lane, TP.i16_id),
            else => lane,
        };
    }
    fn fromHeld(r: *Rewriter, s: Shape, lane: ValueId) Error!ValueId {
        return switch (s.data) {
            .isize => r.un(.trunc, lane, TP.isize_id),
            .f16, .bf16 => r.un(.bitcast, lane, s.elem),
            else => lane,
        };
    }
    fn guard(r: *Rewriter, cond: ValueId, code: []const u8) Error!void {
        const sym = r.mod.internSymbol(code) catch |e| switch (e) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return error.ResourceLimitExceeded,
        };
        _ = try r.b.emit(.guard, TP.void_id, &.{.{ .value = cond }}, null, .{ .trap_code = sym });
    }

    // ---- masks as integer vectors

    fn maskToInt(r: *Rewriter, mask: ValueId, chunk: u32) Error!ValueId {
        const e = maskInt(chunk);
        const vt = try r.vecTy(chunk, e);
        return r.tern(.vselect, mask, try r.b.splat(vt, try r.int(e, -1)), try r.b.splat(vt, try r.int(e, 0)), vt);
    }
    fn intToMask(r: *Rewriter, v: ValueId, chunk: u32) Error!ValueId {
        const e = maskInt(chunk);
        const zero = try r.b.splat(try r.vecTy(chunk, e), try r.int(e, 0));
        return r.bin(.icmp_ne, v, zero, try r.vecTy(chunk, TP.bool_id));
    }

    // ---- forms

    /// `v` as parts of `chunk` lanes.
    fn parts(r: *Rewriter, v: ValueId, chunk: u32) Error![]const ValueId {
        const s = r.shape(v);
        const k = v.toIndex().?;
        // Only unreachable code uses a value before its definition was rewritten.
        if (r.split[k] == null) {
            const one = try r.arena.alloc(ValueId, 1);
            one[0] = v;
            r.split[k] = .{ .chunk = s.lanes, .parts = one };
        }
        const have = r.split[k].?;
        if (have.chunk == chunk) return have.parts;
        if (have.again) |a| if (a.chunk == chunk and ids.BlockId.eql(a.block, r.b.block)) return a.parts;
        const lanes = if (have.chunk == 1) have.parts else try r.unpack(s, have.chunk, have.parts);
        const out = if (chunk == 1) lanes else try r.pack(s, chunk, lanes);
        r.split[k].?.again = .{ .chunk = chunk, .parts = out, .block = r.b.block };
        return out;
    }

    fn unpack(r: *Rewriter, s: Shape, chunk: u32, ps: []const ValueId) Error![]const ValueId {
        const out = try r.arena.alloc(ValueId, s.lanes);
        for (ps, 0..) |p, k| {
            const src = if (s.isMask()) try r.maskToInt(p, chunk) else p;
            for (0..chunk) |i| out[k * chunk + i] = try r.partLane(s, chunk, src, @intCast(i));
        }
        return out;
    }

    /// Lane `i` of one part; masks come as `maskToInt` made them.
    fn partLane(r: *Rewriter, s: Shape, chunk: u32, part: ValueId, i: u32) Error!ValueId {
        const e = if (s.isMask()) maskInt(chunk) else heldElem(s);
        const x = try r.binImm(.extractlane, part, i, e);
        return if (s.isMask()) r.binImm(.icmp_ne, x, 0, TP.bool_id) else r.fromHeld(s, x);
    }

    fn pack(r: *Rewriter, s: Shape, chunk: u32, lanes: []const ValueId) Error![]const ValueId {
        const out = try r.arena.alloc(ValueId, s.lanes / chunk);
        const e = if (s.isMask()) maskInt(chunk) else heldElem(s);
        const vt = try r.vecTy(chunk, e);
        for (out, 0..) |*o, k| {
            const src = lanes[k * chunk ..][0..chunk];
            var acc: ValueId = undefined;
            for (src, 0..) |lane, i| {
                const x = if (s.isMask()) try r.tern(.select, lane, try r.int(e, -1), try r.int(e, 0), e) else try r.toHeld(s, lane);
                acc = if (i == 0) try r.b.splat(vt, x) else blk: {
                    if (ValueId.eql(lane, src[0])) break :blk acc;
                    break :blk try r.b.value(.insertlane, TP.void_id, &.{ .{ .value = acc }, .{ .value = x }, .{ .literal = .{ .int = @intCast(i) } } }, vt, .none);
                };
            }
            o.* = if (s.isMask()) try r.intToMask(acc, chunk) else acc;
        }
        return out;
    }

    /// Current form of `v` without converting it.
    fn formOf(r: *const Rewriter, v: ValueId) u32 {
        return if (r.split[v.toIndex().?]) |x| x.chunk else r.shape(v).lanes;
    }

    fn define(r: *Rewriter, res: ValueId, chunk: u32, ps: []const ValueId) void {
        r.split[res.toIndex().?] = .{ .chunk = chunk, .parts = ps };
    }

    fn single(r: *Rewriter, v: ValueId) Error!ValueId {
        if (r.split[v.toIndex().?] == null) return v;
        return (try r.parts(v, r.shape(v).lanes))[0];
    }

    /// Operand of a kept instruction: the value under its present name.
    fn kept(r: *Rewriter, o: Operand) Error!Operand {
        if (o != .value) return o;
        if (o.value.toIndex().? >= r.split.len) return o;
        const x = r.split[o.value.toIndex().?] orelse return o;
        if (shapeOf(&r.mod.types, valueTy(r.func, o.value)) == null) return .{ .value = x.parts[0] };
        return .{ .value = try r.single(o.value) };
    }

    // ---- instructions

    fn edge(r: *Rewriter, e: module_mod.Edge) Error!module_mod.Edge {
        if (e.args.len == 0) return e;
        const old = try r.arena.dupe(Operand, e.args.slice(Operand, r.func.edge_arg_pool.items));
        var out: std.ArrayList(Operand) = .empty;
        for (old) |o| {
            if (o == .value) if (shapeOf(&r.mod.types, valueTy(r.func, o.value))) |s| {
                for (try r.parts(o.value, r.chunkOf(s))) |p| try out.append(r.arena, .{ .value = p });
                continue;
            };
            try out.append(r.arena, try r.kept(o));
        }
        return .{ .target = e.target, .args = try r.func.appendEdgeArgs(r.gpa, out.items) };
    }

    fn keep(r: *Rewriter, iid: ids.InstId) Error!void {
        const i = iid.toIndex().?;
        const extra = r.func.inst_extras.items[i];
        // The operand pool may grow while a form is built: index it anew for every operand.
        if (r.func.insts.items[i].uses_rich_operands) {
            const span = r.func.insts.items[i].operands;
            for (0..span.len) |k| {
                const o = try r.kept(r.func.rich_operand_pool.items[span.start + k]);
                r.func.rich_operand_pool.items[span.start + k] = o;
            }
        }
        const now: module_mod.InstExtra = switch (extra) {
            .jump => |e| .{ .jump = try r.edge(e) },
            .branch => |e| .{ .branch = .{ .then_edge = try r.edge(e.then_edge), .else_edge = try r.edge(e.else_edge) } },
            .switch_data => |d| blk: {
                const old = try r.arena.dupe(module_mod.SwitchCase, d.cases.slice(module_mod.SwitchCase, r.func.switch_cases.items));
                for (old) |*c| c.edge = try r.edge(c.edge);
                break :blk .{ .switch_data = .{ .default_edge = try r.edge(d.default_edge), .cases = try r.func.appendSwitchCases(r.gpa, old) } };
            },
            else => extra,
        };
        r.func.inst_extras.items[i] = now;
        try r.func.blocks.items[r.b.block.toIndex().?].insts.append(r.gpa, iid);
    }

    fn drop(r: *Rewriter, iid: ids.InstId) void {
        r.func.insts.items[iid.toIndex().?].alive = false;
    }

    fn inst(r: *Rewriter, iid: ids.InstId) Error!void {
        const i = iid.toIndex().?;
        const rec = r.func.insts.items[i];
        const op = opcodes.fromId(rec.opcode).?;
        r.b.span = r.func.inst_spans.items[i];
        if (rec.uses_rich_operands == false or instNative(r.mod, r.func, r.n, iid)) return r.keep(iid);
        switch (op) {
            .jump, .branch, .switch_term, .ret, .call, .call_indirect => return r.keep(iid),
            else => {},
        }
        const ops = try r.arena.dupe(Operand, r.func.instRichOperands(iid).?);
        const results = try r.arena.dupe(ValueId, r.func.instResults(iid).?);
        const extra = r.func.inst_extras.items[i];
        if (op == .splat) if (addr_fold.splatIntConstOf(r.func, .{ .value = results[0] })) |k| try r.splats.put(r.arena, results[0].toIndex().?, k);
        r.drop(iid);
        const res: ?ValueId = if (results.len > 0) results[0] else null;
        const vectors = for (ops) |o| {
            if (o == .value and shapeOf(&r.mod.types, valueTy(r.func, o.value)) != null) break true;
        } else res != null and shapeOf(&r.mod.types, valueTy(r.func, res.?)) != null;
        if (!vectors) {
            const to = valueTy(r.func, res.?);
            const from = operandTy(r.func, ops, to);
            var args: [3]ValueId = undefined;
            for (ops, 0..) |o, k| args[k] = try r.asValue(try r.kept(o), from);
            const out = try r.emitScalar(op, args[0..ops.len], from, to);
            for (results, 0..) |v, k| try r.scalar(v, out[k]);
            return;
        }
        switch (op) {
            .splat => {
                const s = r.shape(res.?);
                const x = try r.asValue(try r.kept(ops[0]), s.elem);
                const c = r.chunkOf(s);
                const same = try r.arena.alloc(ValueId, s.lanes);
                @memset(same, x);
                const one = if (c == 1) same[0..1] else try r.pack(.{ .lanes = c, .elem = s.elem, .data = s.data, .bits = s.bits }, c, same[0..c]);
                const ps = try r.arena.alloc(ValueId, s.lanes / c);
                @memset(ps, one[0]);
                r.define(res.?, c, ps);
            },
            .extractlane => try r.scalar(res.?, try r.extract(ops)),
            .insertlane => try r.insert(ops, res.?),
            .shuffle => try r.shuffle(ops, res.?, extra.shuffle_mask),
            .select => {
                const s = r.shape(res.?);
                const c = r.chunkOf(s);
                const cond = try r.asValue(try r.kept(ops[0]), TP.bool_id);
                try r.zip(.select, cond, ops[1].value, ops[2].value, res.?, c);
            },
            .vselect => {
                const s = r.shape(res.?);
                if (s.isMask()) return r.maskSelect(ops, res.?);
                const c = r.chunkOf(s);
                const m = try r.parts(ops[0].value, c);
                const x = try r.parts(ops[1].value, c);
                const y = try r.parts(ops[2].value, c);
                const out = try r.arena.alloc(ValueId, x.len);
                const pt = try r.partTy(s, c);
                for (out, m, x, y) |*o, pm, px, py| o.* = try r.tern(if (c == 1) .select else .vselect, pm, px, py, pt);
                r.define(res.?, c, out);
            },
            .load => try r.load(ops, res.?, extra),
            .store => try r.store(ops, extra),
            .vload_masked, .gather => try r.maskedLoad(op, ops, res.?, extra),
            .vstore_masked, .scatter => try r.maskedStore(op, ops, extra),
            .bitcast => try r.bitcast(ops[0].value, res.?),
            .reduce_any, .reduce_all, .reduce_add, .reduce_mul, .reduce_and, .reduce_or, .reduce_xor, .reduce_min_s, .reduce_min_u, .reduce_max_s, .reduce_max_u, .reduce_fadd, .reduce_fmul, .reduce_fmin, .reduce_fmax => try r.scalar(res.?, try r.reduce(op, ops[0].value)),
            else => try r.lanewise(op, ops, results),
        }
    }

    /// Records the new name of a scalar result.
    fn scalar(r: *Rewriter, res: ValueId, v: ValueId) Error!void {
        const one = try r.arena.alloc(ValueId, 1);
        one[0] = v;
        r.split[res.toIndex().?] = .{ .chunk = 1, .parts = one };
    }

    fn zip(r: *Rewriter, op: Op, cond: ValueId, a: ValueId, b: ValueId, res: ValueId, c: u32) Error!void {
        const pt = try r.partTy(r.shape(res), c);
        const x = try r.parts(a, c);
        const y = try r.parts(b, c);
        const out = try r.arena.alloc(ValueId, x.len);
        for (out, x, y) |*o, px, py| o.* = try r.tern(op, cond, px, py, pt);
        r.define(res, c, out);
    }

    fn maskSelect(r: *Rewriter, ops: []const Operand, res: ValueId) Error!void {
        const m = try r.parts(ops[0].value, 1);
        const x = try r.parts(ops[1].value, 1);
        const y = try r.parts(ops[2].value, 1);
        const out = try r.arena.alloc(ValueId, m.len);
        for (out, m, x, y) |*o, pm, px, py| o.* = try r.tern(.select, pm, px, py, TP.bool_id);
        r.define(res, 1, out);
    }

    /// Any operation defined per lane: whole parts where the target has it, single lanes elsewhere.
    fn lanewise(r: *Rewriter, op: Op, ops: []const Operand, results: []const ValueId) Error!void {
        const from = r.shape(ops[0].value);
        const to = r.shape(results[0]);
        const conv = opcodes.info(op).has_type_param;
        // Masks combine as integers of the width their comparison had.
        if (from.isMask() and (op == .bit_and or op == .bit_or or op == .bit_xor or op == .bit_not)) {
            const c = r.formOf(ops[0].value);
            if (c > 1) {
                const it = try r.vecTy(c, maskInt(c));
                const out = try r.arena.alloc(ValueId, from.lanes / c);
                for (out, 0..) |*o, k| {
                    const x = try r.maskToInt((try r.parts(ops[0].value, c))[k], c);
                    const y = if (op == .bit_not) try r.un(op, x, it) else try r.bin(op, x, try r.maskToInt((try r.parts(ops[1].value, c))[k], c), it);
                    o.* = try r.intToMask(y, c);
                }
                return r.define(results[0], c, out);
            }
        }
        // Per part, on the type the registers hold.
        const c: u32 = if (from.bits == 0 or from.bits > 64) 1 else 128 / from.bits;
        if (c > 1 and from.lanes % c == 0 and results.len == 1) {
            const held: Shape = shapeOf(&r.mod.types, try r.vecTy(c, heldElem(from))).?;
            const half = from.data == .f16 or from.data == .bf16;
            const ok = if (half) false else if (conv) blk: {
                if (to.bits == 0 or to.bits > 64 or from.data == .isize or to.data == .isize) break :blk false;
                const pt = shapeOf(&r.mod.types, try r.vecTy(c, to.elem)).?;
                break :blk r.n.convert(op, held, pt);
            } else if (op == .shl or op == .lshr or op == .ashr) shiftConst(r.n, op, held, r.splats.get(ops[1].value.toIndex().?) orelse addr_fold.splatIntConstOf(r.func, ops[1])) else r.n.laneOp(op, held);
            if (ok) {
                const pt = try r.vecTy(c, if (conv) to.elem else if (isCompare(op)) TP.bool_id else held.elem);
                const out = try r.arena.alloc(ValueId, from.lanes / c);
                for (out, 0..) |*o, k| {
                    var args: [3]Operand = undefined;
                    for (ops, 0..) |a, j| args[j] = .{ .value = (try r.parts(a.value, c))[k] };
                    o.* = try r.b.value(op, if (conv) pt else TP.void_id, args[0..ops.len], pt, .none);
                }
                return r.define(results[0], c, out);
            }
        }
        var lanes: [3][]const ValueId = undefined;
        for (ops, 0..) |a, j| lanes[j] = try r.parts(a.value, 1);
        const outs = [2][]ValueId{ try r.arena.alloc(ValueId, from.lanes), try r.arena.alloc(ValueId, if (results.len > 1) from.lanes else 0) };
        for (0..from.lanes) |k| {
            var args: [3]ValueId = undefined;
            for (0..ops.len) |j| args[j] = lanes[j][k];
            const out = try r.emitScalar(op, args[0..ops.len], from.elem, to.elem);
            for (results, 0..) |_, j| outs[j][k] = out[j];
        }
        for (results, 0..) |res, j| r.define(res, 1, outs[j]);
    }

    fn extract(r: *Rewriter, ops: []const Operand) Error!ValueId {
        const v = ops[0].value;
        const s = r.shape(v);
        if (ops[1] == .literal) {
            const i = ops[1].literal.int;
            if (i >= s.lanes) {
                try r.guard(try r.b.constant(TP.bool_id, .{ .boolean = false }), "invalid_lane");
                return (try r.parts(v, 1))[0];
            }
            const c = r.formOf(v);
            const p = (try r.parts(v, c))[@intCast(@divFloor(i, c))];
            if (c == 1) return p;
            return r.partLane(s, c, if (s.isMask()) try r.maskToInt(p, c) else p, @intCast(@mod(i, c)));
        }
        const idx = (try r.kept(ops[1])).value;
        try r.boundLane(idx, s.lanes);
        const lanes = try r.parts(v, 1);
        var acc = lanes[0];
        for (lanes[1..], 1..) |x, i| acc = try r.tern(.select, try r.binImm(.icmp_eq, idx, @intCast(i), TP.bool_id), x, acc, s.elem);
        return acc;
    }

    fn boundLane(r: *Rewriter, idx: ValueId, lanes: u32) Error!void {
        const bits: u32 = switch (r.mod.types.get(valueTy(r.func, idx)).?) {
            .i8 => 8,
            .i16 => 16,
            else => 32,
        };
        if (bits < 32 and lanes >= @as(u32, 1) << @intCast(bits)) return;
        try r.guard(try r.binImm(.icmp_ule, idx, signedLiteral(lanes - 1, bits), TP.bool_id), "invalid_lane");
    }

    fn insert(r: *Rewriter, ops: []const Operand, res: ValueId) Error!void {
        const v = ops[0].value;
        const s = r.shape(v);
        const x = try r.asValue(try r.kept(ops[1]), s.elem);
        if (ops[2] == .literal) {
            const i = ops[2].literal.int;
            if (i >= s.lanes) try r.guard(try r.b.constant(TP.bool_id, .{ .boolean = false }), "invalid_lane");
            const at: usize = if (i >= s.lanes) 0 else @intCast(i);
            const c = if (s.isMask()) 1 else r.formOf(v);
            const out = try r.arena.dupe(ValueId, try r.parts(v, c));
            out[at / c] = if (c == 1) x else try r.b.value(.insertlane, TP.void_id, &.{ .{ .value = out[at / c] }, .{ .value = try r.toHeld(s, x) }, .{ .literal = .{ .int = @intCast(at % c) } } }, try r.partTy(s, c), .none);
            return r.define(res, c, out);
        }
        const idx = (try r.kept(ops[2])).value;
        try r.boundLane(idx, s.lanes);
        const out = try r.arena.dupe(ValueId, try r.parts(v, 1));
        for (out, 0..) |*o, i| o.* = try r.tern(.select, try r.binImm(.icmp_eq, idx, @intCast(i), TP.bool_id), x, o.*, s.elem);
        r.define(res, 1, out);
    }

    fn shuffle(r: *Rewriter, ops: []const Operand, res: ValueId, span: ids.IndexSpan) Error!void {
        const from = r.shape(ops[0].value);
        const mask = try r.arena.dupe(u32, span.slice(u32, r.func.shuffle_indices.items));
        const c = if (from.isMask()) 1 else r.formOf(ops[0].value);
        // An output part that draws on at most two source parts is one native shuffle.
        if (c > 1 and c * from.bits == 128 and mask.len % c == 0 and r.formOf(ops[1].value) == c) native: {
            const out = try r.arena.alloc(ValueId, mask.len / c);
            const picks = try r.arena.alloc([2]u32, out.len);
            for (picks, 0..) |*p, k| {
                var n: usize = 0;
                for (mask[k * c ..][0..c]) |m| {
                    const part = m / c;
                    if (std.mem.indexOfScalar(u32, p[0..n], part) != null) continue;
                    if (n == 2) break :native;
                    p[n] = part;
                    n += 1;
                }
                if (n == 1) p[1] = p[0];
            }
            const a = try r.parts(ops[0].value, c);
            const b = try r.parts(ops[1].value, c);
            const vt = try r.partTy(from, c);
            for (out, picks, 0..) |*o, p, k| {
                const start: u32 = @intCast(r.func.shuffle_indices.items.len);
                for (mask[k * c ..][0..c]) |m| try r.func.shuffle_indices.append(r.gpa, m % c + if (m / c == p[0]) 0 else c);
                const x = if (p[0] < a.len) a[p[0]] else b[p[0] - a.len];
                const y = if (p[1] < a.len) a[p[1]] else b[p[1] - a.len];
                o.* = try r.b.value(.shuffle, TP.void_id, &.{ .{ .value = x }, .{ .value = y } }, vt, .{ .shuffle_mask = .{ .start = start, .len = c } });
            }
            return r.define(res, c, out);
        }
        const a = try r.parts(ops[0].value, 1);
        const b = try r.parts(ops[1].value, 1);
        const out = try r.arena.alloc(ValueId, mask.len);
        for (out, mask) |*o, m| o.* = if (m < a.len) a[m] else b[m - a.len];
        r.define(res, 1, out);
    }

    // ---- memory

    fn offset(r: *Rewriter, base: ValueId, bytes: u64) Error!ValueId {
        if (bytes == 0) return base;
        return r.b.value(.ptradd, TP.void_id, &.{ .{ .value = base }, .{ .literal = .{ .int = bytes } } }, valueTy(r.func, base), .none);
    }

    fn laneBytes(r: *const Rewriter, s: Shape) u64 {
        return if (s.isMask()) 1 else (layout_mod.layoutOf(r.target, &r.mod.types, s.elem) catch unreachable).size;
    }

    /// Alignment known at byte `off` of an access of alignment `a`.
    fn alignAt(a: u32, off: u64) module_mod.InstExtra {
        const al: u32 = if (off == 0) a else @intCast(@min(a, @as(u64, 1) << @intCast(@ctz(off))));
        return .{ .mem_attrs = .{ .align_bytes = al } };
    }

    fn accessAlign(r: *const Rewriter, ty: ids.TypeId, extra: module_mod.InstExtra) u32 {
        if (extra == .mem_attrs) if (extra.mem_attrs.align_bytes) |a| return a;
        return (layout_mod.layoutOf(r.target, &r.mod.types, ty) catch return 1).@"align";
    }

    fn load(r: *Rewriter, ops: []const Operand, res: ValueId, extra: module_mod.InstExtra) Error!void {
        const base = (try r.kept(ops[0])).value;
        const s = r.shape(res);
        const c = if (s.isMask()) 1 else r.chunkOf(s);
        const pt = try r.partTy(s, c);
        const out = try r.arena.alloc(ValueId, s.lanes / c);
        const al = r.accessAlign(valueTy(r.func, res), extra);
        for (out, 0..) |*o, k| {
            const off = k * c * r.laneBytes(s);
            o.* = try r.b.value(.load, pt, &.{.{ .value = try r.offset(base, off) }}, pt, alignAt(al, off));
        }
        r.define(res, c, out);
    }

    fn store(r: *Rewriter, ops: []const Operand, extra: module_mod.InstExtra) Error!void {
        const base = (try r.kept(ops[0])).value;
        const v = ops[1].value;
        const s = r.shape(v);
        const c = if (s.isMask()) 1 else r.formOf(v);
        const al = r.accessAlign(valueTy(r.func, v), extra);
        for (try r.parts(v, c), 0..) |p, k| {
            const off = k * c * r.laneBytes(s);
            _ = try r.b.emit(.store, TP.void_id, &.{ .{ .value = try r.offset(base, off) }, .{ .value = p } }, null, alignAt(al, off));
        }
    }

    /// Address of lane `k`, or the scratch slot when the lane is inactive.
    fn laneAddr(r: *Rewriter, base: ValueId, offs: ?[]const ValueId, s: Shape, k: usize, active: ValueId) Error!ValueId {
        const at = if (offs) |o| try r.b.value(.ptradd, TP.void_id, &.{ .{ .value = base }, .{ .value = o[k] } }, valueTy(r.func, base), .none) else try r.offset(base, k * r.laneBytes(s));
        return r.tern(.select, active, at, r.slot.?, valueTy(r.func, base));
    }

    fn laneAlign(op: Op, s_bytes: u64, extra: module_mod.InstExtra, k: usize) module_mod.InstExtra {
        const a: u32 = if (extra == .mem_attrs) extra.mem_attrs.align_bytes orelse 1 else 1;
        // The slot is aligned to 16 bytes.
        const al = @min(a, 16);
        return alignAt(al, if (op == .vload_masked or op == .vstore_masked) k * s_bytes else 0);
    }

    fn maskedLoad(r: *Rewriter, op: Op, ops: []const Operand, res: ValueId, extra: module_mod.InstExtra) Error!void {
        const s = r.shape(res);
        const base = (try r.kept(ops[0])).value;
        const offs: ?[]const ValueId = if (op == .gather) try r.parts(ops[1].value, 1) else null;
        const m = try r.parts(ops[if (op == .gather) 2 else 1].value, 1);
        const pass = try r.parts(ops[if (op == .gather) 3 else 2].value, 1);
        const out = try r.arena.alloc(ValueId, s.lanes);
        for (out, m, pass, 0..) |*o, active, other, k| {
            const x = try r.b.value(.load, s.elem, &.{.{ .value = try r.laneAddr(base, offs, s, k, active) }}, s.elem, laneAlign(op, r.laneBytes(s), extra, k));
            o.* = try r.tern(.select, active, x, other, s.elem);
        }
        r.define(res, 1, out);
    }

    fn maskedStore(r: *Rewriter, op: Op, ops: []const Operand, extra: module_mod.InstExtra) Error!void {
        const scatter = op == .scatter;
        const v = ops[if (scatter) 2 else 1].value;
        const s = r.shape(v);
        const base = (try r.kept(ops[0])).value;
        const offs: ?[]const ValueId = if (scatter) try r.parts(ops[1].value, 1) else null;
        const m = try r.parts(ops[if (scatter) 3 else 2].value, 1);
        for (try r.parts(v, 1), m, 0..) |x, active, k| {
            _ = try r.b.emit(.store, TP.void_id, &.{ .{ .value = try r.laneAddr(base, offs, s, k, active) }, .{ .value = x } }, null, laneAlign(op, r.laneBytes(s), extra, k));
        }
    }

    // ---- bit casts and reductions

    fn uintTy(bits: u32) ids.TypeId {
        return switch (bits) {
            8 => TP.i8_id,
            16 => TP.i16_id,
            32 => TP.i32_id,
            64 => TP.i64_id,
            else => TP.i128_id,
        };
    }

    fn scalarBits(r: *const Rewriter, ty: ids.TypeId) u32 {
        return @intCast((layout_mod.layoutOf(r.target, &r.mod.types, ty) catch unreachable).size * 8);
    }

    fn bitcast(r: *Rewriter, v: ValueId, res: ValueId) Error!void {
        const from = shapeOf(&r.mod.types, valueTy(r.func, v));
        const to = shapeOf(&r.mod.types, valueTy(r.func, res));
        if (from) |f| if (to) |t| if (f.bits <= 64 and t.bits <= 64) {
            // Full registers on both sides: only the lane type changes.
            const cf = 128 / f.bits;
            const ct = 128 / t.bits;
            if (r.formOf(v) == cf and t.lanes % ct == 0) {
                const pt = try r.partTy(t, ct);
                const out = try r.arena.alloc(ValueId, t.lanes / ct);
                for (out, try r.parts(v, cf)) |*o, p| o.* = if (ids.TypeId.eql(valueTy(r.func, p), pt)) p else try r.un(.bitcast, p, pt);
                return r.define(res, ct, out);
            }
        };
        const fe = if (from) |f| f.elem else valueTy(r.func, v);
        const te = if (to) |t| t.elem else valueTy(r.func, res);
        const fb = r.scalarBits(fe);
        const tb = r.scalarBits(te);
        const src = if (from != null) try r.parts(v, 1) else blk: {
            const one = try r.arena.alloc(ValueId, 1);
            one[0] = (try r.kept(.{ .value = v })).value;
            break :blk one;
        };
        // Lanes as integers, lowest first (both supported targets are little-endian).
        const raw = try r.arena.alloc(ValueId, src.len);
        for (raw, src) |*o, x| o.* = if (ids.TypeId.eql(fe, uintTy(fb))) x else try r.un(.bitcast, x, uintTy(fb));
        const out = try r.arena.alloc(ValueId, src.len * fb / tb);
        const it = uintTy(tb);
        for (out, 0..) |*o, k| {
            var x: ValueId = undefined;
            if (tb == fb) {
                x = raw[k];
            } else if (tb < fb) {
                const per = fb / tb;
                const w = raw[k / per];
                const sh = (k % per) * tb;
                x = try r.un(.trunc, if (sh == 0) w else try r.binImm(.lshr, w, sh, uintTy(fb)), it);
            } else {
                const per = tb / fb;
                x = try r.un(.zext, raw[k * per], it);
                for (1..per) |j| x = try r.bin(.bit_or, x, try r.binImm(.shl, try r.un(.zext, raw[k * per + j], it), j * fb, it), it);
            }
            o.* = if (ids.TypeId.eql(te, it)) x else try r.un(.bitcast, x, te);
        }
        if (to != null) r.define(res, 1, out) else try r.scalar(res, out[0]);
    }

    fn reduce(r: *Rewriter, op: Op, v: ValueId) Error!ValueId {
        const s = r.shape(v);
        const c = r.formOf(v);
        if (s.isMask()) {
            // Any/all of the parts; and/or of a mask are all/any, xor counts lanes.
            const whole: ?Op = switch (op) {
                .reduce_any, .reduce_or => .reduce_any,
                .reduce_all, .reduce_and => .reduce_all,
                else => null,
            };
            const join: Op = if (whole == .reduce_all) .bit_and else if (whole == .reduce_any) .bit_or else .bit_xor;
            const form = if (whole != null) c else 1;
            var acc: ?ValueId = null;
            for (try r.parts(v, form)) |p| {
                const x = if (form == 1) p else try r.un(whole.?, p, TP.bool_id);
                acc = if (acc) |a| try r.bin(join, a, x, TP.bool_id) else x;
            }
            return acc.?;
        }
        const fold: Op = switch (op) {
            .reduce_add => .add,
            .reduce_mul => .mul,
            .reduce_and => .bit_and,
            .reduce_or => .bit_or,
            .reduce_xor => .bit_xor,
            .reduce_min_s => .icmp_slt,
            .reduce_min_u => .icmp_ult,
            .reduce_max_s => .icmp_sgt,
            .reduce_max_u => .icmp_ugt,
            .reduce_fadd => .fadd,
            .reduce_fmul => .fmul,
            .reduce_fmin => .fmin,
            else => .fmax,
        };
        // Integer folds may start inside the parts; FP folds go strictly from lane 0.
        const strict = op == .reduce_fadd or op == .reduce_fmul or op == .reduce_fmin or op == .reduce_fmax;
        const form = if (strict) 1 else c;
        var acc: ?ValueId = null;
        for (try r.parts(v, form)) |p| {
            const x = if (form == 1) p else try r.fromHeld(s, try r.un(op, p, heldElem(s)));
            const a = acc orelse {
                acc = x;
                continue;
            };
            acc = if (isCompare(fold)) try r.tern(.select, try r.bin(fold, a, x, TP.bool_id), a, x, s.elem) else (try r.emitScalar(fold, &.{ a, x }, s.elem, s.elem))[0];
        }
        return acc.?;
    }
};

/// `v` as a literal of a `bits`-wide integer type.
fn signedLiteral(v: u32, bits: u32) i128 {
    const lim = @as(i128, 1) << @intCast(bits - 1);
    return if (bits < 32 and v >= lim) @as(i128, v) - 2 * lim else v;
}

fn rewrite(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, target: target_mod.Target, n: Native, helpers: *scalar_mod.Helpers) Error!void {
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const gpa = mod.ctx.allocator;
    var cfg = try cfg_mod.CfgAnalysis.compute(allocator, func);
    defer cfg.deinit(allocator);

    const split = try arena.alloc(?Split, func.values.items.len);
    @memset(split, null);
    const entry = func.block_order.items[0];
    var r: Rewriter = .{ .gpa = gpa, .arena = arena, .mod = mod, .func = func, .target = target, .n = n, .split = split, .helpers = helpers, .b = .{ .allocator = gpa, .mod = mod, .func = func, .block = entry } };

    var masked = false;
    for (func.insts.items) |i| switch (opcodes.fromId(i.opcode).?) {
        .vload_masked, .vstore_masked, .gather, .scatter => masked = masked or i.alive,
        // The high half of a 128-bit quotient comes back through the slot.
        .sdiv, .udiv, .srem, .urem => masked = masked or i.alive,
        else => {},
    };

    // Block parameters first: edges into a loop header are rewritten before its body.
    for (0..func.blocks.items.len) |bi| {
        const bid: ids.BlockId = @fromBackingInt(@intCast(bi));
        if (!func.blocks.items[bi].alive) continue;
        const old = try arena.dupe(ValueId, func.blocks.items[bi].params.items);
        for (old) |p| {
            const s = shapeOf(&mod.types, valueTy(func, p)) orelse continue;
            if (!n.holds(s)) break;
        } else continue;
        func.blocks.items[bi].params.clearRetainingCapacity();
        for (old) |p| {
            const s = shapeOf(&mod.types, valueTy(func, p));
            if (s == null or n.holds(s.?)) {
                func.values.items[p.toIndex().?].def.block_param.index = @intCast(func.blocks.items[bi].params.items.len);
                try func.blocks.items[bi].params.append(gpa, p);
                continue;
            }
            const c = r.chunkOf(s.?);
            const ps = try arena.alloc(ValueId, s.?.lanes / c);
            const pt = try r.partTy(s.?, c);
            for (ps) |*o| o.* = try func.addBlockParam(gpa, bid, pt, &mod.types, mod.ctx.limits);
            r.define(p, c, ps);
        }
    }

    // Reverse post-order visits definitions before uses; unreachable blocks are emptied.
    for (cfg.rpo) |bi| {
        const bid: ids.BlockId = @fromBackingInt(@intCast(bi));
        const old = try arena.dupe(ids.InstId, func.blocks.items[bi].insts.items);
        func.blocks.items[bi].insts.clearRetainingCapacity();
        r.b.block = bid;
        if (masked and ids.BlockId.eql(bid, entry)) {
            r.b.span = func.span;
            const slot = try r.b.value(.stackalloc, TP.i64_id, &.{.{ .literal = .{ .int = 2 } }}, TP.ptr_host_id, .{ .mem_attrs = .{ .align_bytes = 16 } });
            const zero = try r.int(TP.i64_id, 0);
            _ = try r.b.emit(.store, TP.void_id, &.{ .{ .value = slot }, .{ .value = zero } }, null, .{ .mem_attrs = .{} });
            _ = try r.b.emit(.store, TP.void_id, &.{ .{ .value = try r.offset(slot, 8) }, .{ .value = zero } }, null, .{ .mem_attrs = .{} });
            r.slot = slot;
        }
        for (old) |iid| if (func.insts.items[iid.toIndex().?].alive) try r.inst(iid);
    }
    for (0..func.blocks.items.len) |bi| {
        if (!func.blocks.items[bi].alive or cfg.reachable[bi]) continue;
        for (func.blocks.items[bi].insts.items) |iid| r.drop(iid);
        func.blocks.items[bi].insts.clearRetainingCapacity();
        func.blocks.items[bi].params.clearRetainingCapacity();
        func.blocks.items[bi].alive = false;
    }
    // Rewritten values have no definition left: give them a type that every target holds.
    for (split, func.values.items[0..split.len]) |x, *v| {
        const s = shapeOf(&mod.types, v.ty) orelse continue;
        const defined = switch (v.def) {
            .func_param => true,
            .inst_result => |d| func.insts.items[d.inst.toIndex().?].alive,
            .block_param => false,
        };
        if (x != null and !defined and !n.holds(s)) v.ty = TP.i8_id;
    }
    var w: usize = 0;
    for (func.block_order.items) |bid| if (func.blocks.items[bid.toIndex().?].alive) {
        func.block_order.items[w] = bid;
        w += 1;
    };
    func.block_order.shrinkRetainingCapacity(w);
}
