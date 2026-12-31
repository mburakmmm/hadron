//! M06/R01: struct and array values as scalars, and the place of these and of values wider than a
//! register at call boundaries (ARCHITECTURE §9).
//!
//! HIR only moves aggregate values: load, store, select, block parameters, calls and returns. Each
//! one becomes the list of its fields, or 8-byte chunks where it has many or misaligned fields.
//! Signatures follow the target's C ABI:
//!   SysV AMD64  up to 16 bytes one value per eightbyte (INTEGER or SSE), else a copy on the stack;
//!   Win64       1, 2, 4 and 8 bytes in one integer register, else the address of a copy;
//!   AAPCS64     1-4 equal floats each in an FP register, up to 16 bytes in integer registers, else
//!               the address of a copy.
//! `i128` is two integer registers (Win64: the address of a copy, results in `xmm0`); 128-bit vectors
//! are one register (Win64: the address of a copy); 256-bit vectors need AVX2, without which C
//! compilers disagree. Private signatures pass everything else without a register by address.
//! Results that do not fit into registers go through a hidden pointer. The pieces carry `AbiExt`
//! marks, from which `abi.classifySignature` gives a struct either registers for all pieces or none.
//! Runs before every other pass and at every level; the result is verified HIR. `alignSlots` gives
//! stack objects alignments above the 16 bytes that a frame has.
const std = @import("std");
const ids = @import("../core/ids.zig");
const module_mod = @import("../hir/module.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const target_mod = @import("../target/target.zig");
const layout_mod = @import("../target/layout.zig");
const features_mod = @import("../target/features.zig");
const cfg_mod = @import("cfg.zig");
const Builder = @import("vec_analysis.zig").Builder;

const Operand = module_mod.Operand;
const TP = types.TypePool;
const ValueId = ids.ValueId;
const TypeId = ids.TypeId;
const AbiExt = types.AbiExt;
pub const Error = module_mod.ModuleError || std.mem.Allocator.Error || error{ UnsupportedAbiSignature, UnsupportedTailCall };

/// More fields than this are carried as chunks.
const max_fields = 16;
/// Aggregates of private signatures with more pieces than this go by address.
const max_private = 8;

const Piece = struct { ty: TypeId, off: u64, size: u32 };

const Layout = struct {
    /// How values of the type are carried.
    pieces: []const Piece,
    size: u64,
    al: u32,
    /// `pieces` are the fields, each at its natural alignment.
    fields: bool,
};

/// One parameter or result of the original signature.
const Part = struct {
    kind: enum { same, direct, address },
    /// `address`: alignment of the copy.
    al: u32 = frame_align,
    ty: TypeId,
    ext: AbiExt = .none,
    /// `direct`: the values passed instead.
    pieces: []const Piece = &.{},
    exts: []const AbiExt = &.{},
};

const Sig = struct {
    params: []const Part,
    results: []const Part,
    /// Results through hidden pointers, which come before all parameters.
    hidden: u32,
    /// x86-64 C functions return the hidden pointer.
    returns_ptr: bool,
    param_tys: []const TypeId,
    param_exts: []const AbiExt,
    result_tys: []const TypeId,
    result_exts: []const AbiExt,
    /// How many of `param_tys` belong to parameters; the rest are the further arguments of one call.
    fixed: usize,

    fn changed(s: *const Sig) bool {
        for (s.params) |p| if (p.kind != .same) return true;
        for (s.results) |r| if (r.kind != .same) return true;
        return false;
    }
};

fn isAggregate(pool: *const TP, ty: TypeId) bool {
    return switch (pool.get(ty) orelse return false) {
        .struct_type, .array => true,
        else => false,
    };
}

/// Whether a parameter or result of this type may not travel as it is on some target.
fn mayChange(pool: *const TP, ty: TypeId) bool {
    return switch (pool.get(ty) orelse return false) {
        .struct_type, .array, .vec, .i128, .f128, .f16, .bf16 => true,
        // A variadic one: its calls may.
        .fnptr => |f| if (f.variadic) true else for (pool.listSlice(f.params)) |p| {
            if (mayChange(pool, p)) break true;
        } else for (pool.listSlice(f.results)) |r| {
            if (mayChange(pool, r)) break true;
        } else false,
        else => false,
    };
}

fn hasSuchValues(pool: *const TP, f: *const module_mod.Function) bool {
    for (f.values.items) |v| switch (pool.get(v.ty) orelse continue) {
        .struct_type, .array => return true,
        .fnptr => if (mayChange(pool, v.ty)) return true,
        else => {},
    };
    return false;
}

fn signatureMayChange(pool: *const TP, f: *const module_mod.Function) bool {
    if (f.variadic) return true;
    for (f.params.items) |p| if (mayChange(pool, f.values.items[p.toIndex().?].ty)) return true;
    for (f.result_types.items) |r| if (mayChange(pool, r)) return true;
    return false;
}

fn signaturesNeeded(mod: *const module_mod.Module) bool {
    for (mod.functions.items) |*f| if (signatureMayChange(&mod.types, f) or hasSuchValues(&mod.types, f)) return true;
    return false;
}

/// Whether `run` or `alignSlots` may change the module.
pub fn isNeeded(mod: *const module_mod.Module) bool {
    if (signaturesNeeded(mod)) return true;
    for (mod.functions.items) |*f| for (f.insts.items, 0..) |_, i| if (overAligned(f, i) != null) return true;
    return false;
}

/// Alignment of a frame: larger ones are made by hand.
const frame_align = 16;

fn overAligned(f: *const module_mod.Function, i: usize) ?u32 {
    const inst = f.insts.items[i];
    if (!inst.alive or inst.opcode != opcodes.info(.stackalloc).id) return null;
    const extra = f.inst_extras.items[i];
    const al = if (extra == .mem_attrs) extra.mem_attrs.align_bytes orelse return null else return null;
    return if (al > frame_align) al else null;
}

/// Stack objects aligned to more than a frame is: a larger object, and the first aligned address in
/// it. The module is left unverified when this returns true.
pub fn alignSlots(mod: *module_mod.Module, target: target_mod.Target) Error!bool {
    const gpa = mod.ctx.allocator;
    var changed = false;
    for (mod.functions.items) |*f| for (0..f.insts.items.len) |i| {
        const al = overAligned(f, i) orelse continue;
        const inst = f.insts.items[i];
        const iid: ids.InstId = @fromBackingInt(@intCast(i));
        const count = (f.instRichOperands(iid) orelse continue)[0];
        if (count != .literal) continue; // no backend has these yet
        const tl = layout_mod.layoutOf(target, &mod.types, inst.ty) catch return error.ResourceLimitExceeded;
        const n = std.math.cast(u64, count.literal.int) orelse return error.ResourceLimitExceeded;
        const size = std.math.add(u64, std.math.mul(u64, tl.size, n) catch return error.ResourceLimitExceeded, al - frame_align) catch return error.ResourceLimitExceeded;
        const list = &f.blocks.items[inst.block.toIndex().?].insts;
        const at = std.mem.findScalar(ids.InstId, list.items, iid) orelse continue;
        var b: Builder = .{ .allocator = gpa, .mod = mod, .func = f, .block = inst.block, .cursor = at, .span = f.spanAt(i) };
        const raw = try b.value(.stackalloc, TP.i8_id, &.{.{ .literal = .{ .int = size } }}, TP.ptr_host_id, .{ .mem_attrs = .{ .align_bytes = frame_align } });
        const addr = try b.value(.ptrtoint, TP.isize_id, &.{.{ .value = raw }}, TP.isize_id, .none);
        const neg = try b.value(.neg, TP.void_id, &.{.{ .value = addr }}, TP.isize_id, .none);
        const pad = try b.binop(.bit_and, .{ .value = neg }, .{ .literal = .{ .int = al - 1 } }, TP.isize_id);
        // The old instruction becomes the aligned address: its result keeps its name.
        const start: u32 = @intCast(f.rich_operand_pool.items.len);
        try f.rich_operand_pool.appendSlice(gpa, &.{ .{ .value = raw }, .{ .value = pad } });
        f.insts.items[i].opcode = opcodes.info(.ptradd).id;
        f.insts.items[i].ty = TP.void_id;
        f.insts.items[i].operands = .{ .start = start, .len = 2 };
        f.inst_extras.items[i] = .none;
        changed = true;
    };
    if (changed) _ = mod.bumpRevision();
    return changed;
}

/// Returns whether anything changed; the module is left unverified in that case.
pub fn run(allocator: std.mem.Allocator, mod: *module_mod.Module, target: target_mod.Target, features: features_mod.TargetFeatures) Error!bool {
    if (!signaturesNeeded(mod)) return false;
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    var c: Context = .init(arena_state.allocator(), mod, target, features);

    // All signatures before any body: calls name functions in both directions.
    const sigs = try c.arena.alloc(?Sig, mod.functions.items.len);
    for (mod.functions.items, sigs) |*f, *s| {
        s.* = try c.functionSig(f);
        if (s.* == null and !f.is_declaration) return error.UnsupportedAbiSignature;
        try c.by_name.put(c.arena, f.name.raw(), s);
    }
    var changed = false;
    for (mod.functions.items, sigs) |*f, *s| if (s.*) |*sig| {
        if (!sig.changed() and !hasSuchValues(&mod.types, f) and !c.callsChanged(f)) continue;
        var b: Body = try .init(&c, f, sig);
        try b.rewrite(allocator);
        changed = true;
    };
    if (changed) _ = mod.bumpRevision();
    return changed;
}

pub const limits_text = "not supported: f16, vectors other than 128 bits (256 bits with AVX2, outside structs, within the vector registers), arrays and empty structs";

/// Name of the first defined or called function `run` has no C mapping for. For diagnostics.
pub fn unsupported(allocator: std.mem.Allocator, mod: *module_mod.Module, target: target_mod.Target, features: features_mod.TargetFeatures) ?[]const u8 {
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    var c: Context = .init(arena_state.allocator(), mod, target, features);
    // Definitions first: an unused declaration is no error.
    for ([_]bool{ false, true }) |declarations| for (mod.functions.items) |*f| {
        if (f.is_declaration != declarations) continue;
        const s = c.functionSig(f) catch null;
        if (s == null) return mod.symbols.resolve(f.name);
    };
    // Further arguments of a variadic call.
    for (mod.functions.items) |*f| for (f.insts.items, f.inst_extras.items) |inst, extra| {
        if (!inst.alive or inst.opcode != opcodes.info(.call).id or mod.types.varargTypes(inst.ty).len == 0) continue;
        const callee = for (mod.functions.items) |*g| {
            if (ids.SymbolId.eql(g.name, extra.symbol)) break g;
        } else continue;
        const base = (c.functionSig(callee) catch null) orelse continue;
        if ((c.variadicSig(&base, inst.ty) catch null) == null) return mod.symbols.resolve(callee.name);
    };
    return null;
}

const Context = struct {
    arena: std.mem.Allocator,
    mod: *module_mod.Module,
    target: target_mod.Target,
    /// x86-64: 256-bit vectors have registers.
    avx2: bool,
    by_name: std.AutoHashMapUnmanaged(u32, *const ?Sig) = .empty,
    layouts: std.AutoHashMapUnmanaged(TypeId, Layout) = .empty,
    fnptrs: std.AutoHashMapUnmanaged(TypeId, TypeId) = .empty,

    fn init(arena: std.mem.Allocator, mod: *module_mod.Module, target: target_mod.Target, features: features_mod.TargetFeatures) Context {
        return .{ .arena = arena, .mod = mod, .target = target, .avx2 = features == .x86_64 and features.x86_64.avx2 };
    }

    fn functionSig(c: *Context, f: *const module_mod.Function) Error!?Sig {
        const tys = try c.arena.alloc(TypeId, f.params.items.len);
        for (f.params.items, tys) |p, *t| t.* = f.values.items[p.toIndex().?].ty;
        return c.signature(tys, f.param_exts.items, f.result_types.items, f.result_exts.items, f.cc, if (f.variadic) tys.len else null);
    }

    /// `base` for one call with further arguments, whose types `inst_ty` lists.
    fn variadicSig(c: *Context, base: *const Sig, inst_ty: TypeId) Error!?Sig {
        const pool = &c.mod.types;
        const more = pool.varargTypes(inst_ty);
        const n = base.params.len;
        const tys = try c.arena.alloc(TypeId, n + more.len);
        const exts = try c.arena.alloc(AbiExt, n + more.len);
        for (tys, exts, 0..) |*t, *e, i| {
            t.* = if (i < n) base.params[i].ty else more[i - n];
            e.* = if (i < n) base.params[i].ext else pool.varargExt(inst_ty, i - n);
        }
        const rts = try c.arena.alloc(TypeId, base.results.len);
        const res = try c.arena.alloc(AbiExt, base.results.len);
        for (base.results, rts, res) |r, *t, *e| {
            t.* = r.ty;
            e.* = r.ext;
        }
        return c.signature(tys, exts, rts, res, .c, n);
    }

    fn callsChanged(c: *const Context, f: *const module_mod.Function) bool {
        for (f.insts.items, f.inst_extras.items) |inst, extra| {
            if (!inst.alive) continue;
            const direct = inst.opcode == opcodes.info(.call).id;
            if (!direct and inst.opcode != opcodes.info(.call_indirect).id) continue;
            for (c.mod.types.varargTypes(inst.ty)) |t| if (mayChange(&c.mod.types, t)) return true;
            if (!direct) continue;
            // An unsupported callee is reported by the rewrite.
            const s = c.by_name.get(extra.symbol.raw()) orelse continue;
            if (s.* == null or s.*.?.changed()) return true;
        }
        return false;
    }

    fn data(c: *const Context, ty: TypeId) types.TypeData {
        return c.mod.types.get(ty).?;
    }

    /// The type a scalar has afterwards: function pointers take their lowered signature.
    fn scalarTy(c: *Context, ty: TypeId) Error!TypeId {
        if (c.data(ty) != .fnptr or !mayChange(&c.mod.types, ty)) return ty;
        if (c.fnptrs.get(ty)) |t| return t;
        const s = (try c.fnptrSig(ty)) orelse return ty;
        const new = try c.mod.types.internFnPtrExt(s.param_tys, s.param_exts, s.result_tys, s.result_exts, c.data(ty).fnptr.cc, c.data(ty).fnptr.variadic);
        try c.fnptrs.put(c.arena, ty, new);
        return new;
    }

    fn fnptrSig(c: *Context, ty: TypeId) Error!?Sig {
        const pool = &c.mod.types;
        const f = c.data(ty).fnptr;
        // Copies: interning may move the lists.
        const ps = try c.arena.dupe(TypeId, pool.listSlice(f.params));
        const rs = try c.arena.dupe(TypeId, pool.listSlice(f.results));
        const pe = try c.arena.alloc(AbiExt, ps.len);
        for (pe, 0..) |*e, i| e.* = pool.extAt(f.param_exts, i);
        const re = try c.arena.alloc(AbiExt, rs.len);
        for (re, 0..) |*e, i| e.* = pool.extAt(f.result_exts, i);
        return c.signature(ps, pe, rs, re, f.cc, if (f.variadic) ps.len else null);
    }

    /// Appends the scalar fields of `ty`; false when there are too many.
    fn fields(c: *Context, ty: TypeId, base: u64, out: *std.ArrayList(Piece)) Error!bool {
        const pool = &c.mod.types;
        switch (c.data(ty)) {
            .struct_type => |s| for (0..s.fields.len) |i| {
                const off = layout_mod.fieldOffset(c.target, pool, ty, @intCast(i)) catch return error.UnsupportedAbiSignature;
                if (!try c.fields(pool.listSlice(s.fields)[i], base + off, out)) return false;
            },
            .array => |a| {
                const l = layout_mod.layoutOf(c.target, pool, a.elem) catch return error.UnsupportedAbiSignature;
                if (l.size == 0) return true;
                const stride = std.mem.alignForward(u64, l.size, l.@"align");
                for (0..std.math.cast(usize, a.len) orelse return false) |i| {
                    if (!try c.fields(a.elem, base + i * stride, out)) return false;
                }
            },
            else => {
                if (out.items.len == max_fields) return false;
                const l = layout_mod.layoutOf(c.target, pool, ty) catch return error.UnsupportedAbiSignature;
                try out.append(c.arena, .{ .ty = try c.scalarTy(ty), .off = base, .size = @intCast(l.size) });
            },
        }
        return true;
    }

    fn layout(c: *Context, ty: TypeId) Error!Layout {
        if (c.layouts.get(ty)) |l| return l;
        const tl = layout_mod.layoutOf(c.target, &c.mod.types, ty) catch return error.UnsupportedAbiSignature;
        var list: std.ArrayList(Piece) = .empty;
        var whole = try c.fields(ty, 0, &list);
        if (whole) for (list.items) |p| {
            const al = (layout_mod.layoutOf(c.target, &c.mod.types, p.ty) catch return error.UnsupportedAbiSignature).@"align";
            if (p.off % al != 0) whole = false;
        };
        if (!whole) {
            list.clearRetainingCapacity();
            if (tl.size / 8 > c.mod.ctx.limits.max_aggregate_fields) return error.ResourceLimitExceeded;
            var off: u64 = 0;
            inline for (.{ .{ 8, TP.i64_id }, .{ 4, TP.i32_id }, .{ 2, TP.i16_id }, .{ 1, TP.i8_id } }) |k| {
                while (tl.size - off >= k[0]) : (off += k[0]) try list.append(c.arena, .{ .ty = k[1], .off = off, .size = k[0] });
            }
        }
        const l: Layout = .{ .pieces = list.items, .size = tl.size, .al = tl.@"align", .fields = whole };
        try c.layouts.put(c.arena, ty, l);
        return l;
    }

    fn isFp(c: *const Context, ty: TypeId) bool {
        return switch (c.data(ty)) {
            .f32, .f64 => true,
            else => false,
        };
    }

    /// Types that one register of a call holds.
    fn registerSized(c: *const Context, ty: TypeId) bool {
        return switch (c.data(ty)) {
            .bool, .i8, .i16, .i32, .i64, .isize, .ptr, .fnptr, .f32, .f64 => true,
            else => false,
        };
    }

    fn pairTy(c: *Context) Error!TypeId {
        return c.mod.types.internVec(2, TP.i64_id);
    }

    /// Bytes of a vector that fills a register of that size; 0 for all others.
    fn vectorBytes(c: *const Context, ty: TypeId) u32 {
        const d = c.data(ty);
        if (d != .vec) return 0;
        const n: u32 = switch (c.data(d.vec.elem)) {
            .i8 => 1,
            .i16 => 2,
            .i32, .f32 => 4,
            .i64, .f64 => 8,
            else => return 0,
        };
        const total = std.math.mul(u32, n, d.vec.lanes) catch return 0;
        return if (total == 16 or total == 32) total else 0;
    }

    /// Whether every scalar in `ty` has a settled place in the C ABIs here. HIR aligns 256-bit
    /// vectors to 16 bytes and C to 32: structs with them have another layout.
    fn plainFields(c: *Context, ty: TypeId) bool {
        const pool = &c.mod.types;
        return switch (c.data(ty)) {
            .struct_type => |s| for (pool.listSlice(s.fields)) |f| {
                if (!c.plainFields(f)) break false;
            } else true,
            .array => |a| c.plainFields(a.elem),
            else => c.registerSized(ty) or c.data(ty) == .i128 or c.vectorBytes(ty) == 16,
        };
    }

    /// The value for eightbyte `off`: a field that fills it keeps its type.
    fn eightbyte(c: *const Context, l: Layout, off: u64, keep_fp: bool) Piece {
        for (l.pieces) |p| {
            if (p.off == off and p.size == 8 and l.fields and (keep_fp or !c.isFp(p.ty))) return .{ .ty = p.ty, .off = off, .size = 8 };
        }
        return .{ .ty = TP.i64_id, .off = off, .size = 8 };
    }

    fn scalarPart(c: *Context, ty: TypeId, ext: AbiExt, cc: types.CallingConv, is_result: bool) Error!?Part {
        const same: Part = .{ .kind = .same, .ty = try c.scalarTy(ty), .ext = ext };
        if (c.registerSized(ty) or cc == .gpu_kernel) return same;
        const win = c.target.abi == .win64;
        if (c.data(ty) == .i128) {
            if (cc == .c and win) {
                if (!is_result) return .{ .kind = .address, .ty = ty };
                const one = try c.arena.dupe(Piece, &.{.{ .ty = try c.pairTy(), .off = 0, .size = 16 }});
                return .{ .kind = .direct, .ty = ty, .pieces = one, .exts = &.{.part} };
            }
            return .{ .kind = .direct, .ty = ty, .pieces = &.{ .{ .ty = TP.i64_id, .off = 0, .size = 8 }, .{ .ty = TP.i64_id, .off = 8, .size = 8 } }, .exts = if (cc == .c) &.{ .part16, .part_next } else &.{ .none, .none } };
        }
        switch (c.vectorBytes(ty)) {
            16 => return if (win and !is_result) .{ .kind = .address, .ty = ty } else same,
            32 => if (cc == .c) {
                if (c.target.arch != .x86_64 or !c.avx2) return null;
                return if (win and !is_result) .{ .kind = .address, .ty = ty, .al = 32 } else same;
            },
            else => {},
        }
        return if (cc == .c) null else .{ .kind = .address, .ty = ty };
    }

    fn part(c: *Context, ty: TypeId, cc: types.CallingConv, is_result: bool) Error!?Part {
        const l = try c.layout(ty);
        const address: Part = .{ .kind = .address, .ty = ty };
        if (cc != .c) {
            if (l.pieces.len > max_private) return address;
            for (l.pieces) |p| if (!c.registerSized(p.ty)) return address;
            const none = try c.arena.alloc(AbiExt, l.pieces.len);
            @memset(none, .none);
            return .{ .kind = .direct, .ty = ty, .pieces = l.pieces, .exts = none };
        }
        // C has no arrays as values and no agreed rule for empty structs.
        if (c.data(ty) != .struct_type or l.size == 0 or !c.plainFields(ty)) return null;
        var list: std.ArrayList(Piece) = .empty;
        var mark: AbiExt = .part;
        const n = std.mem.alignForward(u64, l.size, 8) / 8;
        switch (c.target.abi) {
            .sysv => if (l.size > 16 or !l.fields) {
                if (is_result) return address;
                if (n > c.mod.ctx.limits.max_aggregate_fields) return error.ResourceLimitExceeded;
                mark = if (l.al >= 16) .on_stack16 else .on_stack;
                var off: u64 = 0;
                while (off < n * 8) : (off += list.items[list.items.len - 1].size) {
                    const wide = for (l.pieces) |p| {
                        if (p.off == off and l.fields and c.vectorBytes(p.ty) == 16) break p;
                    } else null;
                    try list.append(c.arena, wide orelse c.eightbyte(l, off, true));
                }
            } else if (l.pieces.len == 1 and c.vectorBytes(l.pieces[0].ty) == 16) {
                if (l.al >= 16) mark = .part16;
                try list.append(c.arena, l.pieces[0]);
            } else for (0..n) |k| {
                if (l.al >= 16) mark = .part16;
                const off = k * 8;
                var count: u32 = 0;
                var fp = true;
                var only: Piece = undefined;
                for (l.pieces) |p| if (p.off < off + 8 and p.off + p.size > off) {
                    count += 1;
                    fp = fp and c.isFp(p.ty);
                    only = p;
                };
                if (count == 0) return null;
                try list.append(c.arena, if (!fp) c.eightbyte(l, off, false) else if (count == 1 and only.off == off)
                    only
                else
                    .{ .ty = TP.f64_id, .off = off, .size = 8 });
            },
            .win64 => {
                if (l.size != 1 and l.size != 2 and l.size != 4 and l.size != 8) return address;
                try list.append(c.arena, c.eightbyte(l, 0, false));
            },
            .aapcs64, .apple_arm64 => if (c.equalFloats(l)) {
                if (l.al >= 16) mark = .part16;
                try list.appendSlice(c.arena, l.pieces);
            } else {
                if (l.size > 16) return address;
                if (l.al >= 16) mark = .part16;
                for (0..n) |k| try list.append(c.arena, c.eightbyte(l, k * 8, false));
            },
        }
        const exts = try c.arena.alloc(AbiExt, list.items.len);
        @memset(exts, if (mark == .part or mark == .part16) .part_next else .on_stack);
        exts[0] = mark;
        return .{ .kind = .direct, .ty = ty, .pieces = list.items, .exts = exts };
    }

    /// AAPCS64 homogeneous floating-point aggregate.
    fn equalFloats(c: *const Context, l: Layout) bool {
        if (!l.fields or l.pieces.len == 0 or l.pieces.len > 4) return false;
        // Vectors count as equal whatever their lanes are.
        const vectors = c.vectorBytes(l.pieces[0].ty) == 16;
        if (!vectors and !c.isFp(l.pieces[0].ty)) return false;
        for (l.pieces) |p| if (if (vectors) c.vectorBytes(p.ty) != 16 else !TypeId.eql(p.ty, l.pieces[0].ty)) return false;
        return l.size == l.pieces.len * l.pieces[0].size;
    }

    /// SysV: a 256-bit vector on the stack lies at a multiple of 32, which no frame here promises.
    /// For a variadic callee GCC uses registers and LLVM the stack.
    fn wideInRegisters(c: *const Context, ps: []const Part, variadic: bool) bool {
        var used: [2]usize = .{ 0, 0 };
        for (ps) |p| {
            if (variadic and c.vectorBytes(p.ty) == 32) return false;
            var need: [2]usize = .{ 0, 0 };
            switch (p.kind) {
                .same => need[@intFromBool(c.isFp(p.ty) or c.data(p.ty) == .vec)] = 1,
                .direct => if (p.exts[0] == .on_stack or p.exts[0] == .on_stack16) continue else for (p.pieces) |x| {
                    need[@intFromBool(c.isFp(x.ty) or c.data(x.ty) == .vec)] += 1;
                },
                .address => need[0] = 1,
            }
            if (used[0] + need[0] <= 6 and used[1] + need[1] <= 8) {
                used = .{ used[0] + need[0], used[1] + need[1] };
            } else if (c.vectorBytes(p.ty) == 32) return false;
        }
        return true;
    }

    /// Null when the target's C ABI has no mapping for it here.
    fn signature(c: *Context, params: []const TypeId, pexts: []const AbiExt, results: []const TypeId, rexts: []const AbiExt, cc: types.CallingConv, variadic_after: ?usize) Error!?Sig {
        const n_fixed = variadic_after orelse params.len;
        const pool = &c.mod.types;
        const ps = try c.arena.alloc(Part, params.len);
        const rs = try c.arena.alloc(Part, results.len);
        for (params, ps, 0..) |ty, *p, i| {
            p.* = if (isAggregate(pool, ty)) (try c.part(ty, cc, false)) orelse return null else (try c.scalarPart(ty, types.extAtSlice(pexts, i), cc, false)) orelse return null;
        }
        if (cc == .c and c.target.abi == .sysv and !c.wideInRegisters(ps, variadic_after != null)) return null;
        // A private signature with too many results for the registers returns its aggregates in memory.
        var gp: usize = 0;
        var fp: usize = 0;
        for (results, rs, 0..) |ty, *r, i| {
            r.* = if (isAggregate(pool, ty)) (try c.part(ty, cc, true)) orelse return null else (try c.scalarPart(ty, types.extAtSlice(rexts, i), cc, true)) orelse return null;
            if (r.kind == .same) {
                if (c.isFp(r.ty) or c.data(r.ty) == .vec) fp += 1 else gp += 1;
            } else for (r.pieces) |p| {
                if (c.isFp(p.ty)) fp += 1 else gp += 1;
            }
        }
        const have: usize = if (c.target.arch == .x86_64) 2 else 8;
        if (cc != .c and (gp > have or fp > have)) for (rs) |*r| {
            if (r.kind == .direct or !c.registerSized(r.ty)) r.* = .{ .kind = .address, .ty = r.ty };
        };

        var pt: std.ArrayList(TypeId) = .empty;
        var pe: std.ArrayList(AbiExt) = .empty;
        var rt: std.ArrayList(TypeId) = .empty;
        var re: std.ArrayList(AbiExt) = .empty;
        var hidden: u32 = 0;
        for (rs) |r| switch (r.kind) {
            .same => {
                try rt.append(c.arena, r.ty);
                try re.append(c.arena, r.ext);
            },
            .direct => for (r.pieces, r.exts) |p, e| {
                try rt.append(c.arena, p.ty);
                try re.append(c.arena, e);
            },
            .address => {
                hidden += 1;
                try pt.append(c.arena, TP.ptr_host_id);
                try pe.append(c.arena, if (cc == .c) .result_ptr else .none);
            },
        };
        const returns_ptr = hidden > 0 and cc == .c and c.target.arch == .x86_64;
        if (returns_ptr) {
            try rt.append(c.arena, TP.ptr_host_id);
            try re.append(c.arena, .none);
        }
        var fixed: usize = 0;
        for (ps, 0..) |p, i| {
            if (i == n_fixed) fixed = pt.items.len;
            switch (p.kind) {
                .same => {
                    try pt.append(c.arena, p.ty);
                    try pe.append(c.arena, p.ext);
                },
                .direct => for (p.pieces, p.exts) |x, e| {
                    try pt.append(c.arena, x.ty);
                    try pe.append(c.arena, e);
                },
                .address => {
                    try pt.append(c.arena, TP.ptr_host_id);
                    try pe.append(c.arena, .none);
                },
            }
        }
        if (n_fixed == ps.len) fixed = pt.items.len;
        return .{ .params = ps, .results = rs, .hidden = hidden, .returns_ptr = returns_ptr, .param_tys = pt.items, .param_exts = pe.items, .result_tys = rt.items, .result_exts = re.items, .fixed = fixed };
    }
};

const Body = struct {
    c: *Context,
    func: *module_mod.Function,
    sig: *const Sig,
    gpa: std.mem.Allocator,
    b: Builder,
    /// Per original value: what stands for it now, or null for itself.
    now: []?[]const ValueId,
    /// Hidden result pointers of this function.
    out: []ValueId = &.{},
    /// Stack copies, placed at the start of the entry block when the walk is done.
    slots: std.ArrayList(ids.InstId) = .empty,
    /// The `ret` of the `tailcall` just rewritten is written already.
    tail_done: bool = false,

    fn init(c: *Context, func: *module_mod.Function, sig: *const Sig) Error!Body {
        const gpa = c.mod.ctx.allocator;
        // Values made by the rewrite come after these.
        const now = try c.arena.alloc(?[]const ValueId, func.values.items.len);
        @memset(now, null);
        return .{ .c = c, .func = func, .sig = sig, .gpa = gpa, .now = now, .b = .{ .allocator = gpa, .mod = c.mod, .func = func, .block = .invalid } };
    }

    fn tyOf(s: *const Body, v: ValueId) TypeId {
        return s.func.values.items[v.toIndex().?].ty;
    }

    fn aggregate(s: *const Body, o: Operand) bool {
        // Values made here are never aggregates.
        return o == .value and o.value.toIndex().? < s.now.len and isAggregate(&s.c.mod.types, s.tyOf(o.value));
    }

    // ---- emission

    fn un(s: *Body, op: opcodes.Opcode, a: ValueId, ty: TypeId) Error!ValueId {
        return s.b.value(op, if (opcodes.info(op).has_type_param) ty else TP.void_id, &.{.{ .value = a }}, ty, .none);
    }
    fn imm(s: *Body, op: opcodes.Opcode, a: ValueId, k: i128, ty: TypeId) Error!ValueId {
        return s.b.binop(op, .{ .value = a }, .{ .literal = .{ .int = k } }, ty);
    }
    fn at(s: *Body, p: ValueId, off: u64) Error!ValueId {
        return if (off == 0) p else s.imm(.ptradd, p, off, s.tyOf(p));
    }
    fn mem(p: Piece, al: u32) module_mod.InstExtra {
        const here: u32 = if (p.off == 0) al else @intCast(@min(al, @as(u64, 1) << @intCast(@ctz(p.off))));
        return .{ .mem_attrs = .{ .align_bytes = if (here >= p.size) null else here } };
    }
    fn loadAll(s: *Body, l: Layout, p: ValueId, al: u32) Error![]const ValueId {
        const vs = try s.c.arena.alloc(ValueId, l.pieces.len);
        for (l.pieces, vs) |x, *v| v.* = try s.b.value(.load, x.ty, &.{.{ .value = try s.at(p, x.off) }}, x.ty, mem(x, al));
        return vs;
    }
    fn storeAll(s: *Body, l: Layout, p: ValueId, vs: []const ValueId, al: u32) Error!void {
        for (l.pieces, vs) |x, v| _ = try s.b.emit(.store, TP.void_id, &.{ .{ .value = try s.at(p, x.off) }, .{ .value = v } }, null, mem(x, al));
    }
    fn slot(s: *Body, l: Layout, al: u32) Error!ValueId {
        const n = std.mem.alignForward(u64, @max(l.size, 1), 8) / 8;
        const v = try s.b.value(.stackalloc, TP.i64_id, &.{.{ .literal = .{ .int = n } }}, TP.ptr_host_id, .{ .mem_attrs = .{ .align_bytes = al } });
        // Out of the block again: it belongs at the start of the function, once per call.
        const list = &s.func.blocks.items[s.b.block.toIndex().?].insts;
        try s.slots.append(s.c.arena, list.pop().?);
        return v;
    }

    /// `v` as an integer of its own width.
    fn bits(s: *Body, v: ValueId) Error!ValueId {
        return switch (s.c.data(s.tyOf(v))) {
            .bool => s.un(.booltoint, v, TP.i8_id),
            .f32 => s.un(.bitcast, v, TP.i32_id),
            .f64 => s.un(.bitcast, v, TP.i64_id),
            .ptr => s.un(.ptrtoint, v, TP.i64_id),
            .isize => s.un(.sext, v, TP.i64_id),
            else => v,
        };
    }

    /// The pieces `to` of a value that is carried as `l`.
    fn toPieces(s: *Body, l: Layout, vs: []const ValueId, to: []const Piece, out: *std.ArrayList(Operand)) Error!void {
        next: for (to) |t| {
            for (l.pieces, vs) |p, v| if (p.off == t.off and TypeId.eql(p.ty, t.ty)) {
                try out.append(s.c.arena, .{ .value = v });
                continue :next;
            };
            if (s.c.vectorBytes(t.ty) == 16) {
                // An `i128` that C returns in a vector register.
                const lo = try s.un(.trunc, vs[0], TP.i64_id);
                const hi = try s.un(.trunc, try s.imm(.lshr, vs[0], 64, TP.i128_id), TP.i64_id);
                try out.append(s.c.arena, .{ .value = try s.pair(lo, hi) });
                continue :next;
            }
            var acc: ?ValueId = null;
            for (l.pieces, vs) |p, v| if (p.off < t.off + 8 and p.off + p.size > t.off) {
                if (p.size == 16) {
                    acc = if (s.c.data(p.ty) == .vec)
                        try s.imm(.extractlane, try s.un(.bitcast, v, try s.c.pairTy()), (t.off - p.off) / 8, TP.i64_id)
                    else
                        try s.un(.trunc, if (p.off == t.off) v else try s.imm(.lshr, v, 64, TP.i128_id), TP.i64_id);
                    break;
                }
                var x = try s.bits(v);
                if (p.size < 8) x = try s.un(.zext, x, TP.i64_id);
                if (p.off != t.off) x = try s.imm(.shl, x, (p.off - t.off) * 8, TP.i64_id);
                acc = if (acc) |a| try s.b.binop(.bit_or, .{ .value = a }, .{ .value = x }, TP.i64_id) else x;
            };
            const x = acc orelse try s.b.constant(TP.i64_id, .{ .int = 0 });
            try out.append(s.c.arena, .{ .value = if (TypeId.eql(t.ty, TP.f64_id)) try s.un(.bitcast, x, t.ty) else x });
        }
    }

    fn pair(s: *Body, lo: ValueId, hi: ValueId) Error!ValueId {
        const ty = try s.c.pairTy();
        return s.b.value(.insertlane, TP.void_id, &.{ .{ .value = try s.b.splat(ty, lo) }, .{ .value = hi }, .{ .literal = .{ .int = 1 } } }, ty, .none);
    }

    fn fromPieces(s: *Body, l: Layout, from: []const Piece, vs: []const ValueId) Error![]const ValueId {
        const out = try s.c.arena.alloc(ValueId, l.pieces.len);
        next: for (l.pieces, out) |p, *o| {
            for (from, vs) |f, v| {
                if (p.off < f.off or p.off >= f.off + f.size) continue;
                if (p.off == f.off and TypeId.eql(p.ty, f.ty)) {
                    o.* = v;
                    continue :next;
                }
                if (p.size == 16) {
                    const lo = if (f.size == 16) try s.imm(.extractlane, v, 0, TP.i64_id) else v;
                    const hi = if (f.size == 16) try s.imm(.extractlane, v, 1, TP.i64_id) else for (from, vs) |g, w| {
                        if (g.off == p.off + 8) break w;
                    } else unreachable;
                    if (s.c.data(p.ty) == .vec) {
                        o.* = try s.un(.bitcast, try s.pair(lo, hi), p.ty);
                        continue :next;
                    }
                    const high = try s.imm(.shl, try s.un(.zext, hi, TP.i128_id), 64, TP.i128_id);
                    o.* = try s.b.binop(.bit_or, .{ .value = high }, .{ .value = try s.un(.zext, lo, TP.i128_id) }, TP.i128_id);
                    continue :next;
                }
                var x = try s.bits(v);
                if (p.off != f.off) x = try s.imm(.lshr, x, (p.off - f.off) * 8, TP.i64_id);
                o.* = switch (s.c.data(p.ty)) {
                    .bool => try s.imm(.icmp_ne, try s.un(.trunc, x, TP.i8_id), 0, TP.bool_id),
                    .f32 => try s.un(.bitcast, try s.un(.trunc, x, TP.i32_id), p.ty),
                    .f64 => try s.un(.bitcast, x, p.ty),
                    .ptr => try s.un(.inttoptr, x, p.ty),
                    .isize => try s.un(.trunc, x, p.ty),
                    .i64 => x,
                    else => try s.un(.trunc, x, p.ty),
                };
                continue :next;
            }
            unreachable; // the pieces of a signature cover every field
        }
        return out;
    }

    // ---- uses

    fn pieces(s: *Body, v: ValueId) Error![]const ValueId {
        return s.now[v.toIndex().?] orelse error.InvalidValue;
    }

    /// The pieces of an argument or returned value of type `ty`.
    fn passed(s: *Body, o: Operand, ty: TypeId) Error![]const ValueId {
        if (s.aggregate(o)) return s.pieces(o.value);
        const one = try s.c.arena.alloc(ValueId, 1);
        one[0] = switch (s.use(o)) {
            .value => |v| v,
            .literal => |l| try s.b.constant(ty, l),
        };
        return one;
    }

    fn use(s: *const Body, o: Operand) Operand {
        if (o != .value or o.value.toIndex().? >= s.now.len) return o;
        return if (s.now[o.value.toIndex().?]) |n| .{ .value = n[0] } else o;
    }

    fn edge(s: *Body, e: module_mod.Edge) Error!module_mod.Edge {
        if (e.args.len == 0) return e;
        var out: std.ArrayList(Operand) = .empty;
        for (0..e.args.len) |k| {
            const o = s.func.edge_arg_pool.items[e.args.start + k];
            if (s.aggregate(o)) {
                for (try s.pieces(o.value)) |p| try out.append(s.c.arena, .{ .value = p });
            } else try out.append(s.c.arena, s.use(o));
        }
        return .{ .target = e.target, .args = try s.func.appendEdgeArgs(s.gpa, out.items) };
    }

    fn keep(s: *Body, iid: ids.InstId) Error!void {
        const i = iid.toIndex().?;
        const rec = s.func.insts.items[i];
        if (rec.uses_rich_operands) for (s.func.rich_operand_pool.items[rec.operands.start..][0..rec.operands.len]) |*o| {
            o.* = s.use(o.*);
        };
        const now: module_mod.InstExtra = switch (s.func.inst_extras.items[i]) {
            .jump => |e| .{ .jump = try s.edge(e) },
            .branch => |e| .{ .branch = .{ .then_edge = try s.edge(e.then_edge), .else_edge = try s.edge(e.else_edge) } },
            .switch_data => |d| blk: {
                const cases = try s.c.arena.dupe(module_mod.SwitchCase, d.cases.slice(module_mod.SwitchCase, s.func.switch_cases.items));
                for (cases) |*x| x.edge = try s.edge(x.edge);
                break :blk .{ .switch_data = .{ .default_edge = try s.edge(d.default_edge), .cases = try s.func.appendSwitchCases(s.gpa, cases) } };
            },
            else => |x| x,
        };
        s.func.inst_extras.items[i] = now;
        s.func.insts.items[i].ty = if (rec.ty.isValid() and s.c.mod.types.get(rec.ty) != null) try s.c.scalarTy(rec.ty) else rec.ty;
        try s.func.blocks.items[s.b.block.toIndex().?].insts.append(s.gpa, iid);
    }

    /// `args` and `results` end with the roots, if `roots` is not null.
    fn call(s: *Body, op: opcodes.Opcode, tail: bool, roots: ?usize, sig: *const Sig, callee: ?Operand, operands: []const Operand, all_results: []const ValueId, extra: module_mod.InstExtra) Error!void {
        const a = s.c.arena;
        const pool = &s.c.mod.types;
        const n_roots = roots orelse 0;
        const args = operands[0 .. operands.len - n_roots];
        const results = all_results[0 .. all_results.len - n_roots];
        const ty = if (roots) |n| try pool.internSafepoint(sig.param_tys[@min(sig.fixed, sig.param_tys.len)..], sig.param_exts[@min(sig.fixed, sig.param_exts.len)..], n) else if (sig.fixed < sig.param_tys.len) try pool.internVarargs(sig.param_tys[sig.fixed..], sig.param_exts[sig.fixed..], tail) else if (tail) try pool.internVarargs(&.{}, &.{}, true) else TP.void_id;
        // The callee answers to our caller: its hidden pointers are ours. Copies would be in our frame.
        if (tail) for (sig.params) |p| if (p.kind == .address) return s.refuse();
        if (tail and (sig.hidden != s.sig.hidden or !std.mem.eql(TypeId, sig.result_tys, s.sig.result_tys))) return s.refuse();
        var hidden: usize = 0;
        var ops: std.ArrayList(Operand) = .empty;
        if (callee) |x| try ops.append(a, s.use(x));
        const slots = try a.alloc(ValueId, results.len);
        for (sig.results, slots) |r, *p| if (r.kind == .address) {
            p.* = if (tail) s.out[hidden] else try s.slot(try s.c.layout(r.ty), r.al);
            hidden += 1;
            try ops.append(a, .{ .value = p.* });
        };
        for (sig.params, args) |p, arg| switch (p.kind) {
            .same => try ops.append(a, s.use(arg)),
            .direct => try s.toPieces(try s.c.layout(p.ty), try s.passed(arg, p.ty), p.pieces, &ops),
            .address => {
                const l = try s.c.layout(p.ty);
                const copy = try s.slot(l, p.al);
                try s.storeAll(l, copy, try s.passed(arg, p.ty), 16);
                try ops.append(a, .{ .value = copy });
            },
        };
        for (operands[args.len..]) |r| try ops.append(a, s.use(r));
        const res_tys = try a.alloc(TypeId, sig.result_tys.len + n_roots);
        @memcpy(res_tys[0..sig.result_tys.len], sig.result_tys);
        @memset(res_tys[sig.result_tys.len..], TP.ptr_host_id);
        const iid = try s.func.appendRichInst(s.gpa, s.b.block, opcodes.info(op).id, ty, ops.items, res_tys, &.{}, extra, s.b.span, false, &s.c.mod.types, s.c.mod.ctx.limits);
        const got = try a.dupe(ValueId, s.func.instResults(iid).?);
        if (tail) {
            const out = try a.alloc(Operand, got.len);
            for (got, out) |v, *o| o.* = .{ .value = v };
            _ = try s.b.emit(.ret, TP.void_id, out, null, .none);
            s.tail_done = true;
            return;
        }
        var k: usize = 0;
        for (sig.results, results, slots) |r, res, p| {
            s.now[res.toIndex().?] = switch (r.kind) {
                .same => got[k..][0..1],
                .direct => try s.fromPieces(try s.c.layout(r.ty), r.pieces, got[k..][0..r.pieces.len]),
                .address => try s.loadAll(try s.c.layout(r.ty), p, 16),
            };
            k += switch (r.kind) {
                .same => 1,
                .direct => r.pieces.len,
                .address => 0,
            };
        }
        for (all_results[results.len..], sig.result_tys.len..) |res, i| s.now[res.toIndex().?] = got[i..][0..1];
    }

    fn refuse(s: *Body) Error {
        s.c.mod.refused_tail = s.func.name;
        return error.UnsupportedTailCall;
    }

    fn inst(s: *Body, iid: ids.InstId) Error!void {
        const i = iid.toIndex().?;
        const rec = s.func.insts.items[i];
        const op = opcodes.fromId(rec.opcode).?;
        s.b.span = s.func.spanAt(i);
        if (!rec.uses_rich_operands) return s.keep(iid);
        const ops = try s.c.arena.dupe(Operand, s.func.instRichOperands(iid).?);
        const results = try s.c.arena.dupe(ValueId, s.func.instResults(iid).?);
        const extra = s.func.inst_extras.items[i];
        const align_bytes: ?u32 = if (extra == .mem_attrs) extra.mem_attrs.align_bytes else null;
        switch (op) {
            .load => if (isAggregate(&s.c.mod.types, rec.ty)) {
                const l = try s.c.layout(rec.ty);
                s.now[results[0].toIndex().?] = try s.loadAll(l, s.use(ops[0]).value, align_bytes orelse l.al);
                return s.drop(iid);
            },
            .store => if (s.aggregate(ops[1])) {
                const l = try s.c.layout(s.tyOf(ops[1].value));
                try s.storeAll(l, s.use(ops[0]).value, try s.pieces(ops[1].value), align_bytes orelse l.al);
                return s.drop(iid);
            },
            .select => if (s.aggregate(ops[1])) {
                const x = try s.pieces(ops[1].value);
                const y = try s.pieces(ops[2].value);
                const out = try s.c.arena.alloc(ValueId, x.len);
                for (x, y, out) |p, q, *o| o.* = try s.b.value(.select, TP.void_id, &.{ s.use(ops[0]), .{ .value = p }, .{ .value = q } }, s.tyOf(p), .none);
                s.now[results[0].toIndex().?] = out;
                return s.drop(iid);
            },
            .call => {
                const known = s.c.by_name.get(extra.symbol.raw()) orelse return error.InvalidFunction;
                const base = if (known.*) |*x| x else return error.UnsupportedAbiSignature;
                const own = if (s.c.mod.types.varargTypes(rec.ty).len > 0) (try s.c.variadicSig(base, rec.ty)) orelse return error.UnsupportedAbiSignature else null;
                const sig = if (own) |*x| x else base;
                if (!sig.changed()) return s.keep(iid);
                try s.call(op, s.c.mod.types.isTailCall(rec.ty), s.c.mod.types.safepointRoots(rec.ty), sig, null, ops, results, extra);
                return s.drop(iid);
            },
            .call_indirect => {
                // Values keep their old function pointer types until the walk is done.
                const ty = s.tyOf(ops[0].value);
                if (!mayChange(&s.c.mod.types, ty)) return s.keep(iid);
                var sig = (try s.c.fnptrSig(ty)) orelse return error.UnsupportedAbiSignature;
                if (s.c.mod.types.varargTypes(rec.ty).len > 0) sig = (try s.c.variadicSig(&sig, rec.ty)) orelse return error.UnsupportedAbiSignature;
                if (!sig.changed()) return s.keep(iid);
                try s.call(op, s.c.mod.types.isTailCall(rec.ty), s.c.mod.types.safepointRoots(rec.ty), &sig, ops[0], ops[1..], results, extra);
                return s.drop(iid);
            },
            .ret => {
                if (s.tail_done) {
                    s.tail_done = false;
                    return s.drop(iid);
                }
                if (!s.sig.changed()) return s.keep(iid);
                var out: std.ArrayList(Operand) = .empty;
                var hidden: usize = 0;
                for (s.sig.results, ops) |r, o| switch (r.kind) {
                    .same => try out.append(s.c.arena, s.use(o)),
                    .direct => try s.toPieces(try s.c.layout(r.ty), try s.passed(o, r.ty), r.pieces, &out),
                    .address => {
                        const l = try s.c.layout(r.ty);
                        // Another compiler's caller only promises the alignment of the type.
                        try s.storeAll(l, s.out[hidden], try s.passed(o, r.ty), l.al);
                        hidden += 1;
                    },
                };
                if (s.sig.returns_ptr) try out.append(s.c.arena, .{ .value = s.out[0] });
                _ = try s.b.emit(.ret, TP.void_id, out.items, null, .none);
                return s.drop(iid);
            },
            else => {},
        }
        return s.keep(iid);
    }

    fn drop(s: *Body, iid: ids.InstId) void {
        s.func.insts.items[iid.toIndex().?].alive = false;
    }

    fn newParam(s: *Body, ty: TypeId, ext: AbiExt) Error!ValueId {
        const v = try ValueId.fromIndex(s.func.values.items.len);
        try s.func.values.append(s.gpa, .{ .ty = ty, .def = .{ .func_param = @intCast(s.func.params.items.len) } });
        try s.func.value_names.append(s.gpa, .invalid);
        try s.addParam(v, ext);
        return v;
    }

    fn addParam(s: *Body, v: ValueId, ext: AbiExt) Error!void {
        s.func.values.items[v.toIndex().?].def = .{ .func_param = @intCast(s.func.params.items.len) };
        try s.func.params.append(s.gpa, v);
        try s.func.param_exts.append(s.gpa, ext);
    }

    fn signatureOf(s: *Body) Error!void {
        const f = s.func;
        const a = s.c.arena;
        const old = try a.dupe(ValueId, f.params.items);
        f.params.clearRetainingCapacity();
        f.param_exts.clearRetainingCapacity();
        s.out = try a.alloc(ValueId, s.sig.hidden);
        for (s.out, 0..) |*o, k| o.* = try s.newParam(TP.ptr_host_id, s.sig.param_exts[k]);
        for (old, s.sig.params) |v, p| switch (p.kind) {
            .same => try s.addParam(v, p.ext),
            .direct, .address => {
                const n = if (p.kind == .address) 1 else p.pieces.len;
                const vs = try a.alloc(ValueId, n);
                for (vs, 0..) |*x, k| x.* = if (p.kind == .address) try s.newParam(TP.ptr_host_id, .none) else try s.newParam(p.pieces[k].ty, p.exts[k]);
                s.now[v.toIndex().?] = vs;
            },
        };
        f.result_types.clearRetainingCapacity();
        try f.result_types.appendSlice(s.gpa, s.sig.result_tys);
        f.result_exts.clearRetainingCapacity();
        try f.result_exts.appendSlice(s.gpa, s.sig.result_exts);
    }

    fn rewrite(s: *Body, allocator: std.mem.Allocator) Error!void {
        const f = s.func;
        const a = s.c.arena;
        const old_params = try a.dupe(ValueId, f.params.items);
        try s.signatureOf();
        if (!f.is_declaration) {
            var cfg = try cfg_mod.CfgAnalysis.compute(allocator, f);
            defer cfg.deinit(allocator);
            const entry = f.block_order.items[0];

            // Block parameters first: edges into a loop header are rewritten before its body.
            for (0..f.blocks.items.len) |bi| {
                if (!f.blocks.items[bi].alive) continue;
                const bid: ids.BlockId = @fromBackingInt(@intCast(bi));
                const old = try a.dupe(ValueId, f.blocks.items[bi].params.items);
                f.blocks.items[bi].params.clearRetainingCapacity();
                for (old) |p| {
                    if (!isAggregate(&s.c.mod.types, s.tyOf(p))) {
                        f.values.items[p.toIndex().?].def.block_param.index = @intCast(f.blocks.items[bi].params.items.len);
                        try f.blocks.items[bi].params.append(s.gpa, p);
                        continue;
                    }
                    const l = try s.c.layout(s.tyOf(p));
                    const vs = try a.alloc(ValueId, l.pieces.len);
                    for (vs, l.pieces) |*v, x| v.* = try f.addBlockParam(s.gpa, bid, x.ty, &s.c.mod.types, s.c.mod.ctx.limits);
                    s.now[p.toIndex().?] = vs;
                }
            }

            // Reverse post-order visits definitions before uses; unreachable blocks are emptied.
            for (cfg.rpo) |bi| {
                const bid: ids.BlockId = @fromBackingInt(@intCast(bi));
                const old = try a.dupe(ids.InstId, f.blocks.items[bi].insts.items);
                f.blocks.items[bi].insts.clearRetainingCapacity();
                s.b.block = bid;
                if (ids.BlockId.eql(bid, entry)) {
                    s.b.span = f.span;
                    for (old_params, s.sig.params) |v, p| {
                        const k = v.toIndex().?;
                        switch (p.kind) {
                            .same => {},
                            .direct => s.now[k] = try s.fromPieces(try s.c.layout(p.ty), p.pieces, s.now[k].?),
                            .address => {
                                const l = try s.c.layout(p.ty);
                                s.now[k] = try s.loadAll(l, s.now[k].?[0], l.al);
                            },
                        }
                    }
                }
                for (old) |iid| if (f.insts.items[iid.toIndex().?].alive) try s.inst(iid);
            }
            for (0..f.blocks.items.len) |bi| {
                if (!f.blocks.items[bi].alive or cfg.reachable[bi]) continue;
                for (f.blocks.items[bi].insts.items) |iid| s.drop(iid);
                f.blocks.items[bi].insts.clearRetainingCapacity();
                f.blocks.items[bi].params.clearRetainingCapacity();
                f.blocks.items[bi].alive = false;
            }
            var w: usize = 0;
            for (f.block_order.items) |bid| if (f.blocks.items[bid.toIndex().?].alive) {
                f.block_order.items[w] = bid;
                w += 1;
            };
            f.block_order.shrinkRetainingCapacity(w);
            for (s.slots.items) |iid| f.insts.items[iid.toIndex().?].block = entry;
            try f.blocks.items[entry.toIndex().?].insts.insertSlice(s.gpa, 0, s.slots.items);
        }
        // Replaced values have no definition left: give them a type that every target holds.
        for (s.now, f.values.items[0..s.now.len]) |n, *v| if (n != null) {
            v.ty = TP.i8_id;
        };
        for (f.values.items) |*v| v.ty = if (isAggregate(&s.c.mod.types, v.ty)) TP.i8_id else try s.c.scalarTy(v.ty);
    }
};

const Fixture = struct {
    ctx: @import("../core/context.zig").Context,
    diags: @import("../core/diag.zig").DiagnosticBag,

    fn init() Fixture {
        return .{ .ctx = .init(std.testing.allocator, .{}), .diags = .init(std.testing.allocator, 32) };
    }
    fn deinit(f: *Fixture) void {
        f.diags.deinit();
        f.ctx.deinit() catch unreachable;
    }
    fn parse(f: *Fixture, src: []const u8) !module_mod.Module {
        var m = try @import("../hir/parser.zig").parse(&f.ctx, src, &f.diags);
        errdefer m.deinit();
        try @import("../hir/verifier.zig").verify(&m, &f.diags, .{});
        return m;
    }
};

const all_targets = [_]target_mod.Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux, .x86_64_windows };

test "M06/R01 struct classes of the four C ABIs" {
    const E = AbiExt;
    const Case = struct { fields: []const u8, sysv: []const E, win: []const E, arm: []const E };
    const two = [_]E{ .part, .part_next };
    const four = [_]E{ .part, .part_next, .part_next, .part_next };
    const cases = [_]Case{
        .{ .fields = "f32, f32", .sysv = &.{.part}, .win = &.{.part}, .arm = &two },
        .{ .fields = "f64, i32", .sysv = &two, .win = &.{.none}, .arm = &two },
        .{ .fields = "f32, f32, f32", .sysv = &two, .win = &.{.none}, .arm = &.{ .part, .part_next, .part_next } },
        .{ .fields = "f64, f64, f64, f64", .sysv = &@as([4]E, @splat(.on_stack)), .win = &.{.none}, .arm = &four },
        .{ .fields = "i64, i64, i8", .sysv = &@as([3]E, @splat(.on_stack)), .win = &.{.none}, .arm = &.{.none} },
        .{ .fields = "i8, i16, i8", .sysv = &.{.part}, .win = &.{.none}, .arm = &.{.part} },
        .{ .fields = "array<4, i16>", .sysv = &.{.part}, .win = &.{.part}, .arm = &.{.part} },
        .{ .fields = "i128", .sysv = &.{ .part16, .part_next }, .win = &.{.none}, .arm = &.{ .part16, .part_next } },
        .{ .fields = "i128, i8", .sysv = &.{ .on_stack16, .on_stack, .on_stack, .on_stack }, .win = &.{.none}, .arm = &.{.none} },
        .{ .fields = "vec<4, f32>", .sysv = &.{.part16}, .win = &.{.none}, .arm = &.{.part16} },
        .{ .fields = "vec<4, f32>, vec<2, i64>", .sysv = &.{ .on_stack16, .on_stack }, .win = &.{.none}, .arm = &.{ .part16, .part_next } },
    };
    var fx: Fixture = .init();
    defer fx.deinit();
    for (cases) |c| {
        const src = try std.fmt.allocPrint(std.testing.allocator, "hir 0.1\nmodule @t requires [simd]\ntype @S = struct<{s}>\nextern func @f(%s: @S) -> void [cc(c)]\n", .{c.fields});
        defer std.testing.allocator.free(src);
        for (all_targets) |t| {
            var m = try fx.parse(src);
            defer m.deinit();
            try std.testing.expect(try run(std.testing.allocator, &m, t, .baselineFor(t)));
            const want = switch (t.abi) {
                .sysv => c.sysv,
                .win64 => c.win,
                else => c.arm,
            };
            try std.testing.expectEqualSlices(E, want, m.functions.items[0].param_exts.items);
        }
    }
}

test "M06/R01 lowered struct values give what the interpreter gives for the original" {
    const interp = @import("../interp/interp.zig");
    const src =
        \\hir 0.1
        \\module @t
        \\type @In = struct<i16, bool>
        \\type @A = struct<i32, @In, f32, i64>
        \\type @B = struct<f32, f32>
        \\type @L = struct<i64, array<3, i64>>
        \\type @F = fnptr<(@B, @A)->@L, c>
        \\func @mix(%b: @B, %a: @A) -> @L [cc(c)] {
        \\entry:
        \\    %s = stackalloc.@A 1
        \\    store %s, %a
        \\    %q = stackalloc.@B 1
        \\    store %q, %b
        \\    %p0 = fieldaddr.@A %s, 0
        \\    %v0 = load.i32 %p0
        \\    %p3 = fieldaddr.@A %s, 3
        \\    %v3 = load.i64 %p3
        \\    %b0 = load.i64 %q
        \\    %w0 = zext.i64 %v0
        \\    %o = stackalloc.i64 4
        \\    store %o, %w0
        \\    %o1 = ptradd %o, 8
        \\    store %o1, %v3
        \\    %o2 = ptradd %o, 16
        \\    store %o2, %b0
        \\    %o3 = ptradd %o, 24
        \\    store %o3, %b0
        \\    %r = load.@L %o
        \\    ret %r
        \\}
        \\func @two(%x: @A, %n: i64) -> (@A, i64, @L) {
        \\entry:
        \\    %o = stackalloc.i64 4
        \\    store %o, %n
        \\    %o1 = ptradd %o, 8
        \\    store %o1, %n
        \\    %o2 = ptradd %o, 16
        \\    store %o2, %n
        \\    %o3 = ptradd %o, 24
        \\    store %o3, %n
        \\    %l = load.@L %o
        \\    ret %x, %n, %l
        \\}
        \\func @go(%k: i64, %c: bool) -> i64 {
        \\entry:
        \\    %m = stackalloc.@A 2 [align(8)]
        \\    %i = trunc.i32 %k
        \\    %h = trunc.i16 %k
        \\    %f = const.f32 1.5
        \\    %z = const.i64 0
        \\    jump fill(%m, %z)
        \\fill(%p: ptr, %j: i64):
        \\    store %p, %i
        \\    %in = fieldaddr.@A %p, 1
        \\    store %in, %h
        \\    %in1 = fieldaddr.@In %in, 1
        \\    store %in1, %c
        \\    %p2 = fieldaddr.@A %p, 2
        \\    store %p2, %f
        \\    %p3 = fieldaddr.@A %p, 3
        \\    %u = add %k, %j
        \\    store %p3, %u
        \\    %j1 = add %j, 1
        \\    %pn = ptrindex.@A %p, 1
        \\    %more = icmp.slt %j1, 2
        \\    branch %more, fill(%pn, %j1), use
        \\use:
        \\    %a0 = load.@A %m
        \\    %m1 = ptrindex.@A %m, 1
        \\    %a1 = load.@A %m1
        \\    %b = load.@B %p3
        \\    jump swap(%z, %a0, %a1)
        \\swap(%t: i64, %x: @A, %y: @A):
        \\    %t1 = add %t, 1
        \\    %on = icmp.slt %t1, 4
        \\    branch %on, swap(%t1, %y, %x), out
        \\out:
        \\    %s = select %c, %x, %y
        \\    %fp = addr @mix
        \\    %r = call.indirect %fp(%b, %s)
        \\    %q, %n, %l = call @two(%s, %k)
        \\    %r2 = call @mix(%b, %q)
        \\    %d = stackalloc.@L 3
        \\    store %d, %r
        \\    %d1 = ptrindex.@L %d, 1
        \\    store %d1, %r2
        \\    %d2 = ptrindex.@L %d, 2
        \\    store %d2, %l
        \\    jump sum(%d, %z, %n)
        \\sum(%e: ptr, %g: i64, %acc: i64):
        \\    %w = load.i64 %e
        \\    %x3 = mul %acc, 31
        \\    %x4 = add %x3, %w
        \\    %e1 = ptradd %e, 8
        \\    %g1 = add %g, 1
        \\    %again = icmp.slt %g1, 12
        \\    branch %again, sum(%e1, %g1, %x4), end
        \\end:
        \\    ret %x4
        \\}
    ;
    var fx: Fixture = .init();
    defer fx.deinit();
    errdefer for (fx.diags.items.items) |d| std.debug.print("{s}\n", .{d.message});
    for (all_targets) |t| for ([_]bool{ false, true }) |c| {
        var m = try fx.parse(src);
        defer m.deinit();
        const args = [_]interp.RuntimeValue{ .{ .i64_val = 0x1234_5678_9abc_def0 }, .{ .bool_val = c } };
        var before = try interp.runFunction(std.testing.allocator, &m, "go", &args, .{ .target = t });
        defer before.deinit();
        try std.testing.expect(try run(std.testing.allocator, &m, t, .baselineFor(t)));
        try @import("../hir/verifier.zig").verify(&m, &fx.diags, .{});
        try std.testing.expect(!try run(std.testing.allocator, &m, t, .baselineFor(t)));
        var after = try interp.runFunction(std.testing.allocator, &m, "go", &args, .{ .target = t });
        defer after.deinit();
        try std.testing.expect(before.status == .returned);
        try std.testing.expect(before.status.returned[0].eqlBits(after.status.returned[0]));
    };
}

test "M06/R01 i128 in registers: a pair on Linux ARM64 starts at an even one" {
    const a64 = @import("../targets/aarch64/abi.zig");
    var fx: Fixture = .init();
    defer fx.deinit();
    for ([_]target_mod.Target{ .aarch64_macos, .aarch64_linux }) |t| {
        var m = try fx.parse("hir 0.1\nmodule @t\nextern func @f(%n: i64, %x: i128, %k: i64) -> i128 [cc(c)]\n");
        defer m.deinit();
        try std.testing.expect(try run(std.testing.allocator, &m, t, .baselineFor(t)));
        const f = &m.functions.items[0];
        try std.testing.expectEqual(@as(usize, 2), f.result_types.items.len);
        var tys: [4]TypeId = undefined;
        for (f.params.items, &tys) |p, *ty| ty.* = f.values.items[p.toIndex().?].ty;
        var sig = try a64.classifySignature(std.testing.allocator, t, &m.types, &tys, f.result_types.items, .c, f.param_exts.items, f.result_exts.items);
        defer sig.deinit();
        const want: [4]u8 = if (t.abi == .apple_arm64) .{ 0, 1, 2, 3 } else .{ 0, 2, 3, 4 };
        for (want, sig.params) |w, loc| try std.testing.expectEqual(a64.PReg.gpr(w), loc.reg);
    }
}

test "M06/R01 i128, vectors and over-aligned stack objects give what they gave before" {
    const interp = @import("../interp/interp.zig");
    const src =
        \\hir 0.1
        \\module @t requires [simd]
        \\type @P = struct<i128, i32>
        \\type @V = packed<i8, vec<4, i32>, i128>
        \\func @c(%x: i128, %v: vec<4, i32>, %p: @P, %q: @V) -> i128 [cc(c)] {
        \\entry:
        \\    %s = stackalloc.@P 1 [align(64)]
        \\    store %s, %p
        \\    %a = load.i128 %s
        \\    %t = stackalloc.@V 1
        \\    store %t, %q
        \\    %t1 = ptradd %t, 1
        \\    %b = load.i128 %t1 [align(1)]
        \\    %i = ptrtoint.i64 %s
        \\    %low = and %i, 63
        \\    %w = zext.i128 %low
        \\    %l = extractlane %v, 2
        \\    %e = zext.i128 %l
        \\    %r0 = add %x, %a
        \\    %r1 = xor %r0, %b
        \\    %r2 = add %r1, %w
        \\    %r3 = sub %r2, %e
        \\    ret %r3
        \\}
        \\func @two(%v: vec<8, i32>, %x: i128) -> (i128, vec<8, i32>) {
        \\entry:
        \\    ret %x, %v
        \\}
        \\func @go(%n: i64) -> i64 {
        \\entry:
        \\    %x = zext.i128 %n
        \\    %y = mul %x, %x
        \\    %k = trunc.i32 %n
        \\    %v = splat.vec<8, i32> %k
        \\    %z, %u = call @two(%v, %y)
        \\    %m = stackalloc.i128 4
        \\    store %m, %u [align(16)]
        \\    %m2 = ptradd %m, 32
        \\    store %m2, %u [align(16)]
        \\    %o = load.vec<4, i32> %m
        \\    %p = load.@P %m
        \\    %q = load.@V %m
        \\    %r = call @c(%z, %o, %p, %q)
        \\    %h = lshr %r, 64
        \\    %f = xor %h, %r
        \\    %g = trunc.i64 %f
        \\    ret %g
        \\}
    ;
    var fx: Fixture = .init();
    defer fx.deinit();
    errdefer for (fx.diags.items.items) |d| std.debug.print("{s}\n", .{d.message});
    for (all_targets) |t| {
        var m = try fx.parse(src);
        defer m.deinit();
        const args = [_]interp.RuntimeValue{.{ .i64_val = 0x1234_5678_9abc_def0 }};
        var before = try interp.runFunction(std.testing.allocator, &m, "go", &args, .{ .target = t });
        defer before.deinit();
        try std.testing.expect(try run(std.testing.allocator, &m, t, .baselineFor(t)));
        try std.testing.expect(try alignSlots(&m, t));
        try std.testing.expect(!try alignSlots(&m, t));
        try @import("../hir/verifier.zig").verify(&m, &fx.diags, .{});
        try std.testing.expect(!try run(std.testing.allocator, &m, t, .baselineFor(t)));
        var after = try interp.runFunction(std.testing.allocator, &m, "go", &args, .{ .target = t });
        defer after.deinit();
        try std.testing.expect(before.status == .returned and after.status == .returned);
        try std.testing.expect(before.status.returned[0].eqlBits(after.status.returned[0]));
    }
}

test "M06/R01 256-bit vectors cross C calls in registers of AVX2 only" {
    var fx: Fixture = .init();
    defer fx.deinit();
    const v3 = try features_mod.parseCpuAndFeatures(.x86_64_linux, "x86-64-v3", null);
    for ([_]usize{ 8, 9 }) |n| {
        var src: std.ArrayList(u8) = .empty;
        defer src.deinit(std.testing.allocator);
        try src.appendSlice(std.testing.allocator, "hir 0.1\nmodule @t requires [simd]\nextern func @f(%n: i64");
        for (0..n) |k| try src.print(std.testing.allocator, ", %v{d}: vec<8, f32>", .{k});
        try src.appendSlice(std.testing.allocator, ") -> vec<8, f32> [cc(c)]\n");
        var m = try fx.parse(src.items);
        defer m.deinit();
        try std.testing.expectEqual(n == 9, unsupported(std.testing.allocator, &m, .x86_64_linux, v3) != null);
        try std.testing.expectEqual(null, unsupported(std.testing.allocator, &m, .x86_64_windows, v3));
        try std.testing.expect(unsupported(std.testing.allocator, &m, .x86_64_linux, .baselineFor(.x86_64_linux)) != null);
    }
}

test "M06/R01 struct signatures without a C mapping are refused by name" {
    var fx: Fixture = .init();
    defer fx.deinit();
    for ([_][]const u8{ "struct<vec<8, f32>, i32>", "struct<vec<2, f32>>", "vec<8, f32>", "f16", "struct<i32, f16>", "struct<>", "array<2, i32>" }) |ty| {
        const src = try std.fmt.allocPrint(std.testing.allocator, "hir 0.1\nmodule @t requires [simd]\ntype @S = {s}\nextern func @f(%s: @S) -> void [cc(c)]\nfunc @g(%p: ptr) -> void {{\nentry:\n    %v = load.@S %p\n    call @f(%v)\n    ret\n}}\n", .{ty});
        defer std.testing.allocator.free(src);
        for (all_targets) |t| {
            var m = try fx.parse(src);
            defer m.deinit();
            try std.testing.expectError(error.UnsupportedAbiSignature, run(std.testing.allocator, &m, t, .baselineFor(t)));
            try std.testing.expectEqualStrings("f", unsupported(std.testing.allocator, &m, t, .baselineFor(t)).?);
        }
    }
}

test "M06/R01 further arguments of a variadic call become what the ABI passes" {
    var fx: Fixture = .init();
    defer fx.deinit();
    errdefer for (fx.diags.items.items) |d| std.debug.print("{s}\n", .{d.message});
    const src =
        \\hir 0.1
        \\module @t requires [simd]
        \\extern func @p(%f: ptr, ...) -> i32 [cc(c)]
        \\func @f(%s: ptr, %c: bool) -> i32 {
        \\entry:
        \\    %v = load.struct<i32, f32> %s
        \\    %x = load.TYPE %s
        \\    %g = addr @p
        \\    branch %c, a, b
        \\a:
        \\    %m = call @p(%s, i32:1, i128:7, struct<i32, f32>:%v, TYPE:%x)
        \\    ret %m
        \\b:
        \\    %n = call.indirect %g(%s, i32:1, i128:7, struct<i32, f32>:%v, TYPE:%x)
        \\    ret %n
        \\}
    ;
    for ([_][]const u8{ "i64", "vec<4, i64>" }, [_]bool{ true, false }) |ty, ok| for (all_targets) |t| {
        const text = try std.mem.replaceOwned(u8, std.testing.allocator, src, "TYPE", ty);
        defer std.testing.allocator.free(text);
        var m = try fx.parse(text);
        defer m.deinit();
        if (!ok and t.abi != .win64) {
            try std.testing.expectError(error.UnsupportedAbiSignature, run(std.testing.allocator, &m, t, .baselineFor(t)));
            try std.testing.expectEqualStrings("p", unsupported(std.testing.allocator, &m, t, .baselineFor(t)).?);
            continue;
        } else if (!ok) continue;
        try std.testing.expect(try run(std.testing.allocator, &m, t, .baselineFor(t)));
        try @import("../hir/verifier.zig").verify(&m, &fx.diags, .{});
        var seen: usize = 0;
        for (m.functions.items[1].insts.items) |inst| {
            const tys = m.types.varargTypes(inst.ty);
            const op = opcodes.fromId(inst.opcode).?;
            if (!inst.alive or (op != .call and op != .call_indirect)) continue;
            seen += 1;
            const want: []const TypeId = if (t.abi == .win64)
                &.{ TP.i32_id, TP.ptr_host_id, TP.i64_id, TP.i64_id }
            else
                &.{ TP.i32_id, TP.i64_id, TP.i64_id, TP.i64_id, TP.i64_id };
            try std.testing.expectEqualSlices(TypeId, want, tys);
        }
        try std.testing.expectEqual(2, seen);
    };
}
