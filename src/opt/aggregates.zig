//! M06/R01: struct and array values as scalars, and their place at call boundaries (ARCHITECTURE §9).
//!
//! HIR only moves aggregate values: load, store, select, block parameters, calls and returns. Each
//! one becomes the list of its fields, or 8-byte chunks where it has many or misaligned fields.
//! Signatures follow the target's C ABI:
//!   SysV AMD64  up to 16 bytes one value per eightbyte (INTEGER or SSE), else a copy on the stack;
//!   Win64       1, 2, 4 and 8 bytes in one integer register, else the address of a copy;
//!   AAPCS64     1-4 equal floats each in an FP register, up to 16 bytes in integer registers, else
//!               the address of a copy.
//! Results that do not fit into registers go through a hidden pointer. The pieces carry `AbiExt`
//! marks, from which `abi.classifySignature` gives a struct either registers for all pieces or none.
//! Runs before every other pass and at every level; the result is verified HIR.
const std = @import("std");
const ids = @import("../core/ids.zig");
const module_mod = @import("../hir/module.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const target_mod = @import("../target/target.zig");
const layout_mod = @import("../target/layout.zig");
const cfg_mod = @import("cfg.zig");
const Builder = @import("vec_analysis.zig").Builder;

const Operand = module_mod.Operand;
const TP = types.TypePool;
const ValueId = ids.ValueId;
const TypeId = ids.TypeId;
const AbiExt = types.AbiExt;
pub const Error = module_mod.ModuleError || std.mem.Allocator.Error || error{UnsupportedAbiSignature};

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
};

fn isAggregate(pool: *const TP, ty: TypeId) bool {
    return switch (pool.get(ty) orelse return false) {
        .struct_type, .array => true,
        else => false,
    };
}

/// Aggregates, and function pointers with one anywhere in their signature.
fn concerns(pool: *const TP, ty: TypeId) bool {
    return switch (pool.get(ty) orelse return false) {
        .struct_type, .array => true,
        .fnptr => |f| for (pool.listSlice(f.params)) |p| {
            if (concerns(pool, p)) break true;
        } else for (pool.listSlice(f.results)) |r| {
            if (concerns(pool, r)) break true;
        } else false,
        else => false,
    };
}

fn funcConcerned(pool: *const TP, f: *const module_mod.Function) bool {
    for (f.values.items) |v| if (concerns(pool, v.ty)) return true;
    for (f.result_types.items) |r| if (concerns(pool, r)) return true;
    return false;
}

pub fn isNeeded(mod: *const module_mod.Module) bool {
    for (mod.functions.items) |*f| if (funcConcerned(&mod.types, f)) return true;
    return false;
}

/// Returns whether anything changed; the module is left unverified in that case.
pub fn run(allocator: std.mem.Allocator, mod: *module_mod.Module, target: target_mod.Target) Error!bool {
    if (!isNeeded(mod)) return false;
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    var c: Context = .{ .arena = arena_state.allocator(), .mod = mod, .target = target };

    // All signatures before any body: calls name functions in both directions.
    const sigs = try c.arena.alloc(?Sig, mod.functions.items.len);
    for (mod.functions.items, sigs) |*f, *s| {
        const tys = try c.arena.alloc(TypeId, f.params.items.len);
        for (f.params.items, tys) |p, *t| t.* = f.values.items[p.toIndex().?].ty;
        s.* = try c.signature(tys, f.param_exts.items, f.result_types.items, f.result_exts.items, f.cc);
        if (s.* == null and !f.is_declaration) return error.UnsupportedAbiSignature;
        try c.by_name.put(c.arena, f.name.raw(), s);
    }
    for (mod.functions.items, sigs) |*f, *s| if (s.*) |*sig| {
        if (!funcConcerned(&mod.types, f)) continue;
        var b: Body = try .init(&c, f, sig);
        try b.rewrite(allocator);
    };
    _ = mod.bumpRevision();
    return true;
}

pub const limits_text = "not supported yet: i128, f16, vectors, arrays and empty structs";

/// Name of the first defined or called function `run` has no C mapping for. For diagnostics.
pub fn unsupported(allocator: std.mem.Allocator, mod: *module_mod.Module, target: target_mod.Target) ?[]const u8 {
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    var c: Context = .{ .arena = arena_state.allocator(), .mod = mod, .target = target };
    // Definitions first: an unused declaration is no error.
    for ([_]bool{ false, true }) |declarations| for (mod.functions.items) |*f| {
        if (f.is_declaration != declarations) continue;
        const tys = c.arena.alloc(TypeId, f.params.items.len) catch return null;
        for (f.params.items, tys) |p, *t| t.* = f.values.items[p.toIndex().?].ty;
        const s = c.signature(tys, f.param_exts.items, f.result_types.items, f.result_exts.items, f.cc) catch null;
        if (s == null) return mod.symbols.resolve(f.name);
    };
    return null;
}

const Context = struct {
    arena: std.mem.Allocator,
    mod: *module_mod.Module,
    target: target_mod.Target,
    by_name: std.AutoHashMapUnmanaged(u32, *const ?Sig) = .empty,
    layouts: std.AutoHashMapUnmanaged(TypeId, Layout) = .empty,
    fnptrs: std.AutoHashMapUnmanaged(TypeId, TypeId) = .empty,

    fn data(c: *const Context, ty: TypeId) types.TypeData {
        return c.mod.types.get(ty).?;
    }

    /// The type a scalar has afterwards: function pointers take their lowered signature.
    fn scalarTy(c: *Context, ty: TypeId) Error!TypeId {
        if (c.data(ty) != .fnptr or !concerns(&c.mod.types, ty)) return ty;
        if (c.fnptrs.get(ty)) |t| return t;
        const s = (try c.fnptrSig(ty)) orelse return ty;
        const new = try c.mod.types.internFnPtrExt(s.param_tys, s.param_exts, s.result_tys, s.result_exts, c.data(ty).fnptr.cc);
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
        return c.signature(ps, pe, rs, re, f.cc);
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

    /// Whether every scalar in `ty` has a settled place in the C ABIs here. Larger ones (`i128`,
    /// vectors) have their own rules and come with the slice that passes them on their own.
    fn plainFields(c: *Context, ty: TypeId) bool {
        const pool = &c.mod.types;
        return switch (c.data(ty)) {
            .struct_type => |s| for (pool.listSlice(s.fields)) |f| {
                if (!c.plainFields(f)) break false;
            } else true,
            .array => |a| c.plainFields(a.elem),
            else => c.registerSized(ty),
        };
    }

    /// The value for eightbyte `off`: a field that fills it keeps its type.
    fn eightbyte(c: *const Context, l: Layout, off: u64, keep_fp: bool) Piece {
        for (l.pieces) |p| {
            if (p.off == off and p.size == 8 and l.fields and (keep_fp or !c.isFp(p.ty))) return .{ .ty = p.ty, .off = off, .size = 8 };
        }
        return .{ .ty = TP.i64_id, .off = off, .size = 8 };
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
                mark = .on_stack;
                for (0..n) |k| try list.append(c.arena, c.eightbyte(l, k * 8, true));
            } else for (0..n) |k| {
                const off = k * 8;
                var count: u32 = 0;
                var fp = true;
                var only: Piece = undefined;
                for (l.pieces) |p| if (p.off >= off and p.off < off + 8) {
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
                try list.appendSlice(c.arena, l.pieces);
            } else {
                if (l.size > 16) return address;
                for (0..n) |k| try list.append(c.arena, c.eightbyte(l, k * 8, false));
            },
        }
        const exts = try c.arena.alloc(AbiExt, list.items.len);
        @memset(exts, if (mark == .part) .part_next else mark);
        exts[0] = mark;
        return .{ .kind = .direct, .ty = ty, .pieces = list.items, .exts = exts };
    }

    /// AAPCS64 homogeneous floating-point aggregate.
    fn equalFloats(c: *const Context, l: Layout) bool {
        if (!l.fields or l.pieces.len == 0 or l.pieces.len > 4 or !c.isFp(l.pieces[0].ty)) return false;
        for (l.pieces) |p| if (!TypeId.eql(p.ty, l.pieces[0].ty)) return false;
        return l.size == l.pieces.len * l.pieces[0].size;
    }

    /// Null when the target's C ABI has no mapping for it here.
    fn signature(c: *Context, params: []const TypeId, pexts: []const AbiExt, results: []const TypeId, rexts: []const AbiExt, cc: types.CallingConv) Error!?Sig {
        const pool = &c.mod.types;
        const ps = try c.arena.alloc(Part, params.len);
        const rs = try c.arena.alloc(Part, results.len);
        for (params, ps, 0..) |ty, *p, i| {
            p.* = if (isAggregate(pool, ty)) (try c.part(ty, cc, false)) orelse return null else .{ .kind = .same, .ty = try c.scalarTy(ty), .ext = types.extAtSlice(pexts, i) };
        }
        // A private signature with too many results for the registers returns its aggregates in memory.
        var gp: usize = 0;
        var fp: usize = 0;
        for (results, rs, 0..) |ty, *r, i| {
            r.* = if (isAggregate(pool, ty)) (try c.part(ty, cc, true)) orelse return null else .{ .kind = .same, .ty = try c.scalarTy(ty), .ext = types.extAtSlice(rexts, i) };
            if (r.kind == .same) {
                if (c.isFp(r.ty) or c.data(r.ty) == .vec) fp += 1 else gp += 1;
            } else for (r.pieces) |p| {
                if (c.isFp(p.ty)) fp += 1 else gp += 1;
            }
        }
        const have: usize = if (c.target.arch == .x86_64) 2 else 8;
        if (cc != .c and (gp > have or fp > have)) for (rs) |*r| {
            if (r.kind == .direct) r.* = .{ .kind = .address, .ty = r.ty };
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
        for (ps) |p| switch (p.kind) {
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
        };
        return .{ .params = ps, .results = rs, .hidden = hidden, .returns_ptr = returns_ptr, .param_tys = pt.items, .param_exts = pe.items, .result_tys = rt.items, .result_exts = re.items };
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

    fn init(c: *Context, func: *module_mod.Function, sig: *const Sig) Error!Body {
        const gpa = c.mod.ctx.allocator;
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
    fn slot(s: *Body, l: Layout) Error!ValueId {
        const n = std.mem.alignForward(u64, @max(l.size, 1), 8) / 8;
        const v = try s.b.value(.stackalloc, TP.i64_id, &.{.{ .literal = .{ .int = n } }}, TP.ptr_host_id, .{ .mem_attrs = .{ .align_bytes = 16 } });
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
            var acc: ?ValueId = null;
            for (l.pieces, vs) |p, v| if (p.off >= t.off and p.off < t.off + 8) {
                var x = try s.bits(v);
                if (p.size < 8) x = try s.un(.zext, x, TP.i64_id);
                if (p.off != t.off) x = try s.imm(.shl, x, (p.off - t.off) * 8, TP.i64_id);
                acc = if (acc) |a| try s.b.binop(.bit_or, .{ .value = a }, .{ .value = x }, TP.i64_id) else x;
            };
            const x = acc orelse try s.b.constant(TP.i64_id, .{ .int = 0 });
            try out.append(s.c.arena, .{ .value = if (TypeId.eql(t.ty, TP.f64_id)) try s.un(.bitcast, x, t.ty) else x });
        }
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

    fn call(s: *Body, op: opcodes.Opcode, sig: *const Sig, callee: ?Operand, args: []const Operand, results: []const ValueId, extra: module_mod.InstExtra) Error!void {
        const a = s.c.arena;
        var ops: std.ArrayList(Operand) = .empty;
        if (callee) |x| try ops.append(a, s.use(x));
        const slots = try a.alloc(ValueId, results.len);
        for (sig.results, slots) |r, *p| if (r.kind == .address) {
            p.* = try s.slot(try s.c.layout(r.ty));
            try ops.append(a, .{ .value = p.* });
        };
        for (sig.params, args) |p, arg| switch (p.kind) {
            .same => try ops.append(a, s.use(arg)),
            .direct => try s.toPieces(try s.c.layout(p.ty), try s.pieces(arg.value), p.pieces, &ops),
            .address => {
                const l = try s.c.layout(p.ty);
                const copy = try s.slot(l);
                try s.storeAll(l, copy, try s.pieces(arg.value), 16);
                try ops.append(a, .{ .value = copy });
            },
        };
        const iid = try s.func.appendRichInst(s.gpa, s.b.block, opcodes.info(op).id, TP.void_id, ops.items, sig.result_tys, &.{}, extra, s.b.span, false, &s.c.mod.types, s.c.mod.ctx.limits);
        const got = try a.dupe(ValueId, s.func.instResults(iid).?);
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
    }

    fn inst(s: *Body, iid: ids.InstId) Error!void {
        const i = iid.toIndex().?;
        const rec = s.func.insts.items[i];
        const op = opcodes.fromId(rec.opcode).?;
        s.b.span = s.func.inst_spans.items[i];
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
                const sig = if (known.*) |*x| x else return error.UnsupportedAbiSignature;
                if (!changes(sig)) return s.keep(iid);
                try s.call(op, sig, null, ops, results, extra);
                return s.drop(iid);
            },
            .call_indirect => {
                // Values keep their old function pointer types until the walk is done.
                const ty = s.tyOf(ops[0].value);
                if (!concerns(&s.c.mod.types, ty)) return s.keep(iid);
                const sig = (try s.c.fnptrSig(ty)) orelse return error.UnsupportedAbiSignature;
                if (!changes(&sig)) return s.keep(iid);
                try s.call(op, &sig, ops[0], ops[1..], results, extra);
                return s.drop(iid);
            },
            .ret => {
                if (!changes(s.sig)) return s.keep(iid);
                var out: std.ArrayList(Operand) = .empty;
                var hidden: usize = 0;
                for (s.sig.results, ops) |r, o| switch (r.kind) {
                    .same => try out.append(s.c.arena, s.use(o)),
                    .direct => try s.toPieces(try s.c.layout(r.ty), try s.pieces(o.value), r.pieces, &out),
                    .address => {
                        const l = try s.c.layout(r.ty);
                        // Another compiler's caller only promises the alignment of the type.
                        try s.storeAll(l, s.out[hidden], try s.pieces(o.value), l.al);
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

    fn changes(sig: *const Sig) bool {
        for (sig.params) |p| if (p.kind != .same) return true;
        for (sig.results) |r| if (r.kind != .same) return true;
        return false;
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
        // Rewritten aggregates have no definition left: give them a type that every target holds.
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
    };
    var fx: Fixture = .init();
    defer fx.deinit();
    for (cases) |c| {
        const src = try std.fmt.allocPrint(std.testing.allocator, "hir 0.1\nmodule @t\ntype @S = struct<{s}>\nextern func @f(%s: @S) -> void [cc(c)]\n", .{c.fields});
        defer std.testing.allocator.free(src);
        for (all_targets) |t| {
            var m = try fx.parse(src);
            defer m.deinit();
            try std.testing.expect(try run(std.testing.allocator, &m, t));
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
        try std.testing.expect(try run(std.testing.allocator, &m, t));
        try @import("../hir/verifier.zig").verify(&m, &fx.diags, .{});
        try std.testing.expect(!isNeeded(&m));
        var after = try interp.runFunction(std.testing.allocator, &m, "go", &args, .{ .target = t });
        defer after.deinit();
        try std.testing.expect(before.status == .returned);
        try std.testing.expect(before.status.returned[0].eqlBits(after.status.returned[0]));
    };
}

test "M06/R01 struct signatures without a C mapping are refused by name" {
    var fx: Fixture = .init();
    defer fx.deinit();
    for ([_][]const u8{ "struct<i128>", "struct<vec<4, f32>, i32>", "struct<i32, f16>", "struct<>", "array<2, i32>" }) |ty| {
        const src = try std.fmt.allocPrint(std.testing.allocator, "hir 0.1\nmodule @t requires [simd]\ntype @S = {s}\nextern func @f(%s: @S) -> void [cc(c)]\nfunc @g(%p: ptr) -> void {{\nentry:\n    %v = load.@S %p\n    call @f(%v)\n    ret\n}}\n", .{ty});
        defer std.testing.allocator.free(src);
        for (all_targets) |t| {
            var m = try fx.parse(src);
            defer m.deinit();
            try std.testing.expectError(error.UnsupportedAbiSignature, run(std.testing.allocator, &m, t));
            try std.testing.expectEqualStrings("f", unsupported(std.testing.allocator, &m, t).?);
        }
    }
}
