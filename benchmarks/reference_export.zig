//! M05P/P1.4 reference exporter (benchmark tooling, not part of libhadron): translates verified
//! HIR into LLVM IR, Cranelift CLIF (plus a symbol manifest for `cranelift_ref`) or QBE IL so the
//! same runtime-suite kernels can be compiled by external reference compilers.
//!
//! Semantics are preserved strictly for everything exported: HIR traps (oversized shifts, zero
//! divisors, signed MIN/-1) become explicit checks unless the backend instruction traps by itself
//! (Cranelift `sdiv`/`udiv`/`urem`); `rotl`/`rotr` keep modulo-W amounts; no fast-math flags, no
//! `inbounds`/`nsw`/`nuw` facts. Differences that remain are stated, not hidden: the external
//! backends do not canonicalize NaN payloads (the runtime suite checks every result against the C
//! reference, so a NaN-dependent difference would surface as a mismatch).
//!
//! A function is omitted, with a reason, when it uses an operation, type or form the backend
//! cannot express (for example QBE has no vector types and no bit-count instructions); every
//! function that calls or takes the address of an omitted function is omitted with it.

const std = @import("std");
const hadron = @import("hadron");

const ids = hadron.ids;
const module_mod = hadron.hir.module;
const types = hadron.hir.types;
const opcodes = hadron.hir.opcodes;
const layout = hadron.target.layout;
const Target = hadron.target.descriptor.Target;
const Module = module_mod.Module;
const Function = module_mod.Function;
const Operand = module_mod.Operand;
const Literal = module_mod.Literal;
const Op = opcodes.Opcode;

pub const Backend = enum { llvm, clif, qbe };

pub const Omitted = struct { name: []const u8, reason: []const u8 };

pub const Result = struct {
    text: []const u8,
    /// CLIF only: symbol manifest consumed by `cranelift_ref`.
    manifest: []const u8,
    omitted: []const Omitted,
};

const Error = error{ Unsupported, OutOfMemory, WriteFailed, LayoutFailed };

const Ctx = struct {
    a: std.mem.Allocator,
    mod: *const Module,
    tgt: Target,
    be: Backend,
    keep_fn: []bool,
    keep_gl: []bool,
    fn_idx: []u32, // dense index among kept functions (CLIF u0:N)
    gl_idx: []u32, // dense index among kept globals (CLIF u1:N)

    fn name(c: *const Ctx, sym: ids.SymbolId) []const u8 {
        return c.mod.symbols.resolve(sym) orelse "?";
    }
    fn funcBySym(c: *const Ctx, sym: ids.SymbolId) ?usize {
        for (c.mod.functions.items, 0..) |*f, i| if (f.name == sym) return i;
        return null;
    }
    fn globalBySym(c: *const Ctx, sym: ids.SymbolId) ?usize {
        for (c.mod.globals.items, 0..) |*g, i| if (g.name == sym) return i;
        return null;
    }
    fn td(c: *const Ctx, ty: ids.TypeId) types.TypeData {
        return c.mod.types.get(ty).?;
    }
    fn layoutOf(c: *const Ctx, ty: ids.TypeId) Error!layout.TypeLayout {
        return layout.layoutOf(c.tgt, &c.mod.types, ty) catch error.LayoutFailed;
    }
    fn stride(c: *const Ctx, ty: ids.TypeId) Error!u64 {
        const l = try c.layoutOf(ty);
        const m: u64 = l.@"align" - 1;
        return (l.size + m) & ~m;
    }
};

// ---------------------------------------------------------------------------------------------
// Shared helpers

fn opsOf(a: std.mem.Allocator, func: *const Function, inst_id: ids.InstId) ![]const Operand {
    if (func.instRichOperands(inst_id)) |r| return r;
    const vs = func.instOperands(inst_id) orelse return &.{};
    const out = try a.alloc(Operand, vs.len);
    for (vs, 0..) |v, i| out[i] = .{ .value = v };
    return out;
}

fn valTy(func: *const Function, v: ids.ValueId) ids.TypeId {
    return func.values.items[v.toIndex().?].ty;
}

/// Integer width in bits for integer-like scalars (bool = 1), null otherwise.
fn intBits(c: *const Ctx, ty: ids.TypeId) ?u32 {
    return switch (c.td(ty)) {
        .bool => 1,
        .i8 => 8,
        .i16 => 16,
        .i32 => 32,
        .i64 => 64,
        .i128 => 128,
        .isize => c.tgt.pointer_bits,
        else => null,
    };
}

fn isFloat(c: *const Ctx, ty: ids.TypeId) bool {
    return switch (c.td(ty)) {
        .f32, .f64 => true,
        else => false,
    };
}

fn isVec(c: *const Ctx, ty: ids.TypeId) bool {
    return c.td(ty) == .vec;
}

/// Scalar element type of a vector, or the type itself.
fn scalarOf(c: *const Ctx, ty: ids.TypeId) ids.TypeId {
    return switch (c.td(ty)) {
        .vec => |v| v.elem,
        else => ty,
    };
}

fn litInt(l: Literal) ?i128 {
    return switch (l) {
        .int => |v| v,
        .boolean => |b| @intFromBool(b),
        .null_ptr => 0,
        else => null,
    };
}

fn litF64(c: *const Ctx, l: Literal) ?f64 {
    return switch (l) {
        .float_f64 => |f| f,
        .int => |v| @floatFromInt(v),
        .float_bits => |fb| switch (c.td(fb.ty)) {
            .f64 => @bitCast(fb.bits),
            .f32 => @floatCast(@as(f32, @bitCast(@as(u32, @truncate(fb.bits))))),
            else => null,
        },
        else => null,
    };
}

/// Bits of a float literal in the format of `ty` (f32 or f64).
fn floatBits(c: *const Ctx, ty: ids.TypeId, l: Literal) Error!u64 {
    if (l == .float_bits) return l.float_bits.bits;
    const f = litF64(c, l) orelse return error.Unsupported;
    return switch (c.td(ty)) {
        .f64 => @bitCast(f),
        .f32 => @as(u32, @bitCast(@as(f32, @floatCast(f)))),
        else => error.Unsupported,
    };
}

fn wrapInt(v: i128, bits: u32) u64 {
    const u: u128 = @bitCast(v);
    if (bits >= 64) return @truncate(u);
    return @as(u64, @truncate(u)) & ((@as(u64, 1) << @intCast(bits)) - 1);
}

fn signedMin(bits: u32) i128 {
    return -(@as(i128, 1) << @intCast(bits - 1));
}

/// Literal type for operand `i` of an instruction whose value types are known.
fn operandTy(func: *const Function, ops: []const Operand, i: usize, fallback: ids.TypeId) ids.TypeId {
    if (ops[i] == .value) return valTy(func, ops[i].value);
    for (ops) |o| if (o == .value) return valTy(func, o.value);
    return fallback;
}

// ---------------------------------------------------------------------------------------------
// Support analysis

fn typeOk(c: *const Ctx, ty: ids.TypeId) bool {
    return switch (c.td(ty)) {
        .void, .bool, .i8, .i16, .i32, .i64, .isize, .f32, .f64, .ptr, .fnptr => true,
        // LLVM and Cranelift have a native i128; QBE does not (the kernel is omitted there).
        .i128 => c.be != .qbe,
        .vec => |v| switch (c.be) {
            .qbe => false,
            .llvm => typeOk(c, v.elem) and c.td(v.elem) != .bool,
            .clif => blk: {
                const eb: u32 = switch (c.td(v.elem)) {
                    .i8 => 8,
                    .i16 => 16,
                    .i32, .f32 => 32,
                    .i64, .f64 => 64,
                    else => break :blk false,
                };
                break :blk eb * v.lanes == 128;
            },
        },
        else => false,
    };
}

fn checkFunc(c: *const Ctx, func: *const Function) Error!?[]const u8 {
    if (func.result_types.items.len > 1) return "multiple results";
    for (func.result_types.items) |rt| if (!typeOk(c, rt)) return "result type";
    for (func.params.items) |p| {
        if (!typeOk(c, valTy(func, p))) return "parameter type";
        if (c.be == .qbe and (intBits(c, valTy(func, p)) orelse 64) < 32) return "sub-word parameter (QBE ABI types not modelled)";
    }
    if (c.be == .qbe) {
        for (func.result_types.items) |rt| if ((intBits(c, rt) orelse 64) < 32) return "sub-word result";
    }
    const entry = func.block_order.items[0];
    if (func.blocks.items[entry.toIndex().?].params.items.len != 0) return "entry block parameters";
    for (func.values.items) |v| if (!typeOk(c, v.ty)) return "value type";
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            const inst = func.insts.items[iid.toIndex().?];
            if (!inst.alive) continue;
            const op = opcodes.fromId(inst.opcode) orelse return "unknown opcode";
            if (try checkInst(c, func, bid, entry, iid, op)) |r| return r;
        }
    }
    return null;
}

fn checkInst(c: *const Ctx, func: *const Function, bid: ids.BlockId, entry: ids.BlockId, iid: ids.InstId, op: Op) Error!?[]const u8 {
    const inst = func.insts.items[iid.toIndex().?];
    const ops = try opsOf(c.a, func, iid);
    const res = func.instResults(iid).?;
    if (res.len > 1) return "multi-result instruction";
    const extra = func.instExtra(iid) orelse .none;
    switch (op) {
        .const_op, .add, .sub, .mul, .bit_and, .bit_or, .bit_xor, .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge, .select, .fadd, .fsub, .fmul, .fdiv, .fneg, .zext, .trunc, .bitcast, .sitofp, .uitofp, .ptrindex, .fieldaddr, .addr, .call, .call_indirect, .jump, .branch, .switch_term, .ret => {},
        .sext => if (c.td(operandTy(func, ops, 0, inst.ty)) == .bool) return "sext from bool",
        // M05P/P6.0b (held-out set): plain scalar forms LLVM IR and CLIF express directly.
        .neg, .bit_not, .booltoint, .ptradd, .ptrcmp_eq, .ptrcmp_ne => {
            if (isVec(c, res_ty(func, res, inst.ty))) return "vector form";
            if (c.be == .qbe) return @tagName(op);
            if (op == .booltoint and ops[0] == .literal) return "conversion of literal";
        },
        .add_saturating_s, .add_saturating_u, .sub_saturating_s, .sub_saturating_u => {
            const t = res_ty(func, res, inst.ty);
            if (isVec(c, t)) return "vector saturating arithmetic";
            if (c.be == .qbe) return @tagName(op);
            const signed = op == .add_saturating_s or op == .sub_saturating_s;
            if (c.be == .clif and signed and intBits(c, t).? > 32) return "64-bit signed saturating arithmetic on CLIF";
        },
        .rotl, .rotr, .sdiv, .udiv, .srem, .urem, .shl, .lshr, .ashr => {
            if (isVec(c, res_ty(func, res, inst.ty))) return "vector integer division/shift";
            if ((op == .shl or op == .lshr or op == .ashr) and ops[1] == .literal) {
                const w = intBits(c, res_ty(func, res, inst.ty)).?;
                if (litInt(ops[1].literal).? >= w or litInt(ops[1].literal).? < 0) return "literal shift amount >= width (always traps)";
            }
        },
        .popcnt, .clz, .ctz, .bswap, .bitrev => if (c.be == .qbe) return "QBE has no bit-count/byte-swap/bit-reverse instruction",
        .fsqrt, .fabs => if (c.be == .qbe) return "QBE has no sqrt/fabs instruction",
        .splat => if (c.be == .qbe) return "vector",
        .fcmp_oeq, .fcmp_olt, .fcmp_ole, .fcmp_ogt, .fcmp_oge => {},
        .fcmp_one, .fcmp_ord, .fcmp_ueq, .fcmp_une, .fcmp_ult, .fcmp_ule, .fcmp_ugt, .fcmp_uge, .fcmp_uno => if (c.be == .qbe) return "unordered/one FP predicate on QBE",
        .load, .store => {
            if (extra == .mem_attrs and extra.mem_attrs.is_volatile and c.be != .llvm) return "volatile access";
            if (op == .store and ops[1] == .literal) return "store of literal";
        },
        .stackalloc => {
            if (bid != entry) return "stackalloc outside the entry block";
            if (ops[0] != .literal) return "dynamic stackalloc";
        },
        else => return @tagName(op),
    }
    switch (op) {
        .zext, .sext, .trunc, .bitcast, .sitofp, .uitofp => if (ops[0] == .literal) return "conversion of literal",
        .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => if (ops[0] == .literal and ops[1] == .literal) return "literal comparison",
        .switch_term => {
            const cases = extra.switch_data.cases.slice(module_mod.SwitchCase, func.switch_cases.items);
            for (cases) |cs| if (litInt(cs.value) == null) return "switch case literal";
        },
        else => {},
    }
    return null;
}

fn res_ty(func: *const Function, res: []const ids.ValueId, fallback: ids.TypeId) ids.TypeId {
    return if (res.len > 0) valTy(func, res[0]) else fallback;
}

/// Symbols referenced by a function (callees and `addr` targets).
fn forEachRef(c: *const Ctx, func: *const Function, out: *std.ArrayList(ids.SymbolId)) !void {
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            const inst = func.insts.items[iid.toIndex().?];
            if (!inst.alive) continue;
            const op = opcodes.fromId(inst.opcode) orelse continue;
            if (op == .call or op == .addr) try out.append(c.a, func.instExtra(iid).?.symbol);
        }
    }
}

fn globalRefs(c: *const Ctx, gi: module_mod.GlobalInit, out: *std.ArrayList(ids.SymbolId)) !void {
    switch (gi) {
        .zero, .scalar => {},
        .addr_sym => |a| try out.append(c.a, a.sym),
        .aggregate => |agg| for (agg.elements.slice(module_mod.GlobalInit, c.mod.global_init_pool.items)) |e| try globalRefs(c, e, out),
    }
}

// ---------------------------------------------------------------------------------------------
// Global data (bytes + relocations), shared by every backend

const Reloc = struct { off: u64, sym: ids.SymbolId };
const Data = struct { bytes: ?[]u8, size: u64, @"align": u32, relocs: []Reloc };

fn globalData(c: *const Ctx, g: *const module_mod.Global) Error!Data {
    const l = try c.layoutOf(g.ty);
    const al = @max(l.@"align", g.attrs.align_bytes orelse 1);
    const init = g.init orelse return .{ .bytes = null, .size = l.size, .@"align" = al, .relocs = &.{} };
    if (init == .zero) return .{ .bytes = null, .size = l.size, .@"align" = al, .relocs = &.{} };
    const buf = try c.a.alloc(u8, @intCast(l.size));
    @memset(buf, 0);
    var relocs: std.ArrayList(Reloc) = .empty;
    try writeInit(c, buf, 0, g.ty, init, &relocs);
    return .{ .bytes = buf, .size = l.size, .@"align" = al, .relocs = relocs.items };
}

fn writeInit(c: *const Ctx, buf: []u8, off: u64, ty: ids.TypeId, gi: module_mod.GlobalInit, relocs: *std.ArrayList(Reloc)) Error!void {
    switch (gi) {
        .zero => {},
        .addr_sym => |a| {
            if (a.offset != 0) return error.Unsupported;
            try relocs.append(c.a, .{ .off = off, .sym = a.sym });
        },
        .scalar => |lit| {
            const l = try c.layoutOf(ty);
            const bits: u64 = if (isFloat(c, ty)) try floatBits(c, ty, lit) else wrapInt(litInt(lit) orelse return error.Unsupported, 64);
            var k: usize = 0;
            while (k < l.size) : (k += 1) buf[@intCast(off + k)] = @truncate(bits >> @intCast(8 * k));
        },
        .aggregate => |agg| {
            const elems = agg.elements.slice(module_mod.GlobalInit, c.mod.global_init_pool.items);
            switch (c.td(ty)) {
                .array => |arr| {
                    const s = try c.stride(arr.elem);
                    for (elems, 0..) |e, i| try writeInit(c, buf, off + s * i, arr.elem, e, relocs);
                },
                .struct_type => |st| {
                    const fields = c.mod.types.listSlice(st.fields);
                    for (elems, 0..) |e, i| {
                        const fo = layout.fieldOffset(c.tgt, &c.mod.types, ty, @intCast(i)) catch return error.LayoutFailed;
                        try writeInit(c, buf, off + fo, fields[i], e, relocs);
                    }
                },
                else => return error.Unsupported,
            }
        },
    }
}

// ---------------------------------------------------------------------------------------------
// Entry point

pub fn exportModule(a: std.mem.Allocator, mod: *const Module, tgt: Target, be: Backend) Error!Result {
    if (tgt.pointer_bits != 64) return error.Unsupported;
    const nf = mod.functions.items.len;
    const ng = mod.globals.items.len;
    var c: Ctx = .{
        .a = a,
        .mod = mod,
        .tgt = tgt,
        .be = be,
        .keep_fn = try a.alloc(bool, nf),
        .keep_gl = try a.alloc(bool, ng),
        .fn_idx = try a.alloc(u32, nf),
        .gl_idx = try a.alloc(u32, ng),
    };
    var omitted: std.ArrayList(Omitted) = .empty;
    const reason = try a.alloc(?[]const u8, nf);
    for (mod.functions.items, 0..) |*f, i| {
        reason[i] = if (f.is_declaration) "external declaration" else try checkFunc(&c, f);
        c.keep_fn[i] = reason[i] == null;
    }
    for (mod.globals.items, 0..) |*g, i| c.keep_gl[i] = !g.is_extern;
    // Fixpoint: drop functions and globals that reference dropped symbols.
    var changed = true;
    while (changed) {
        changed = false;
        for (mod.globals.items, 0..) |*g, i| {
            if (!c.keep_gl[i] or g.init == null) continue;
            var refs: std.ArrayList(ids.SymbolId) = .empty;
            try globalRefs(&c, g.init.?, &refs);
            for (refs.items) |s| {
                if (symKept(&c, s)) continue;
                c.keep_gl[i] = false;
                changed = true;
                break;
            }
        }
        for (mod.functions.items, 0..) |*f, i| {
            if (!c.keep_fn[i]) continue;
            var refs: std.ArrayList(ids.SymbolId) = .empty;
            try forEachRef(&c, f, &refs);
            for (refs.items) |s| {
                if (symKept(&c, s)) continue;
                c.keep_fn[i] = false;
                reason[i] = try std.fmt.allocPrint(a, "references omitted @{s}", .{c.name(s)});
                changed = true;
                break;
            }
        }
    }
    var k: u32 = 0;
    for (0..nf) |i| {
        c.fn_idx[i] = k;
        if (c.keep_fn[i]) k += 1 else if (!mod.functions.items[i].is_declaration) try omitted.append(a, .{ .name = c.name(mod.functions.items[i].name), .reason = reason[i].? });
    }
    k = 0;
    for (0..ng) |i| {
        c.gl_idx[i] = k;
        if (c.keep_gl[i]) k += 1;
    }

    var out: std.Io.Writer.Allocating = .init(a);
    var man: std.Io.Writer.Allocating = .init(a);
    switch (be) {
        .llvm => try llvmModule(&c, &out.writer),
        .clif => try clifModule(&c, &out.writer, &man.writer),
        .qbe => try qbeModule(&c, &out.writer),
    }
    return .{ .text = out.written(), .manifest = man.written(), .omitted = omitted.items };
}

fn symKept(c: *const Ctx, s: ids.SymbolId) bool {
    if (c.funcBySym(s)) |fi| return c.keep_fn[fi];
    if (c.globalBySym(s)) |gi| return c.keep_gl[gi];
    return false;
}

// ---------------------------------------------------------------------------------------------
// Edge bookkeeping shared by the LLVM and QBE emitters (block parameters on conditional edges go
// through per-edge trampoline blocks; LLVM turns incoming values into phis, QBE into copies).

const Incoming = struct { args: []const Operand, from: []const u8 };

// ---------------------------------------------------------------------------------------------
// LLVM IR

fn llvmTy(c: *const Ctx, ty: ids.TypeId) Error![]const u8 {
    return switch (c.td(ty)) {
        .void => "void",
        .bool => "i1",
        .i8 => "i8",
        .i16 => "i16",
        .i32 => "i32",
        .i64, .isize => "i64",
        .i128 => "i128",
        .f32 => "float",
        .f64 => "double",
        .ptr, .fnptr => "ptr",
        .vec => |v| try std.fmt.allocPrint(c.a, "<{d} x {s}>", .{ v.lanes, try llvmTy(c, v.elem) }),
        else => error.Unsupported,
    };
}

fn llvmLit(c: *const Ctx, ty: ids.TypeId, l: Literal) Error![]const u8 {
    if (isVec(c, ty)) return error.Unsupported;
    return switch (c.td(ty)) {
        .bool => if ((litInt(l) orelse return error.Unsupported) != 0) "true" else "false",
        .f64 => try std.fmt.allocPrint(c.a, "0x{X:0>16}", .{try floatBits(c, ty, l)}),
        .f32 => blk: {
            const b: u32 = @intCast(try floatBits(c, ty, l));
            const d: f64 = @as(f32, @bitCast(b));
            break :blk try std.fmt.allocPrint(c.a, "0x{X:0>16}", .{@as(u64, @bitCast(d))});
        },
        .ptr, .fnptr => if ((litInt(l) orelse return error.Unsupported) == 0) "null" else error.Unsupported,
        .i128 => try std.fmt.allocPrint(c.a, "{d}", .{litInt(l) orelse return error.Unsupported}),
        else => try std.fmt.allocPrint(c.a, "{d}", .{signedRepr(litInt(l) orelse return error.Unsupported, intBits(c, ty) orelse 64)}),
    };
}

fn signedRepr(v: i128, bits: u32) i64 {
    const u = wrapInt(v, bits);
    if (bits >= 64) return @bitCast(u);
    const sh: u6 = @intCast(64 - bits);
    return @as(i64, @bitCast(u << sh)) >> sh;
}

const LFn = struct {
    c: *const Ctx,
    func: *const Function,
    vtext: [][]const u8,
    tmp: u32 = 0,
    bodies: [][]const u8 = &.{},
    incoming: []std.ArrayList(Incoming),
    extra_blocks: std.Io.Writer.Allocating,
    allocas: std.Io.Writer.Allocating,
    intrinsics: *std.StringArrayHashMapUnmanaged(void),
    uses_trap: bool = false,

    fn fresh(s: *LFn, prefix: []const u8) ![]const u8 {
        s.tmp += 1;
        return std.fmt.allocPrint(s.c.a, "{s}{d}", .{ prefix, s.tmp });
    }
    fn opnd(s: *LFn, o: Operand, ty: ids.TypeId) Error![]const u8 {
        return switch (o) {
            .value => |v| s.vtext[v.toIndex().?],
            .literal => |l| llvmLit(s.c, ty, l),
        };
    }
    fn intrinsic(s: *LFn, decl: []const u8) !void {
        try s.intrinsics.put(s.c.a, decl, {});
    }
};

fn llvmModule(c: *const Ctx, w: *std.Io.Writer) Error!void {
    const triple = switch (c.tgt.os) {
        .macos => "arm64-apple-macosx11.0.0",
        else => c.tgt.canonical_triple,
    };
    try w.print("; generated by Hadron bench-reference (M05P/P1.4) from runtime_suite.hir\ntarget triple = \"{s}\"\n\n", .{triple});
    for (c.mod.globals.items, 0..) |*g, i| {
        if (!c.keep_gl[i]) continue;
        const d = try globalData(c, g);
        try w.print("@\"{s}\" = {s}{s} ", .{ c.name(g.name), if (g.attrs.is_export) "" else "internal ", if (g.attrs.is_readonly) "constant" else "global" });
        if (d.bytes == null) {
            try w.print("[{d} x i8] zeroinitializer", .{d.size});
        } else {
            // Packed struct of byte runs and pointers.
            try w.writeAll("<{ ");
            var parts: std.Io.Writer.Allocating = .init(c.a);
            var vals: std.Io.Writer.Allocating = .init(c.a);
            var pos: u64 = 0;
            var first = true;
            const relocs = d.relocs;
            std.mem.sort(Reloc, relocs, {}, struct {
                fn lt(_: void, x: Reloc, y: Reloc) bool {
                    return x.off < y.off;
                }
            }.lt);
            var ri: usize = 0;
            while (pos < d.size) {
                const next = if (ri < relocs.len) relocs[ri].off else d.size;
                if (next > pos) {
                    if (!first) {
                        try parts.writer.writeAll(", ");
                        try vals.writer.writeAll(", ");
                    }
                    first = false;
                    try parts.writer.print("[{d} x i8]", .{next - pos});
                    try vals.writer.print("[{d} x i8] [", .{next - pos});
                    for (d.bytes.?[@intCast(pos)..@intCast(next)], 0..) |b, bi| try vals.writer.print("{s}i8 {d}", .{ if (bi > 0) ", " else "", b });
                    try vals.writer.writeAll("]");
                    pos = next;
                } else {
                    if (!first) {
                        try parts.writer.writeAll(", ");
                        try vals.writer.writeAll(", ");
                    }
                    first = false;
                    try parts.writer.writeAll("ptr");
                    try vals.writer.print("ptr @\"{s}\"", .{c.name(relocs[ri].sym)});
                    pos += 8;
                    ri += 1;
                }
            }
            try w.print("{s} }}> <{{ {s} }}>", .{ parts.written(), vals.written() });
        }
        try w.print(", align {d}\n", .{d.@"align"});
    }
    var intrinsics: std.StringArrayHashMapUnmanaged(void) = .empty;
    for (c.mod.functions.items, 0..) |*f, i| {
        if (!c.keep_fn[i]) continue;
        try llvmFunc(c, f, w, &intrinsics);
    }
    for (intrinsics.keys()) |d| try w.print("{s}\n", .{d});
    try w.writeAll("declare void @llvm.trap() cold noreturn nounwind\n");
}

fn llvmFunc(c: *const Ctx, func: *const Function, w: *std.Io.Writer, intrinsics: *std.StringArrayHashMapUnmanaged(void)) Error!void {
    const nb = func.blocks.items.len;
    var s: LFn = .{
        .c = c,
        .func = func,
        .vtext = try c.a.alloc([]const u8, func.values.items.len),
        .incoming = try c.a.alloc(std.ArrayList(Incoming), nb),
        .extra_blocks = .init(c.a),
        .allocas = .init(c.a),
        .intrinsics = intrinsics,
    };
    for (s.vtext, 0..) |*t, i| t.* = try std.fmt.allocPrint(c.a, "%v{d}", .{i});
    for (s.incoming) |*l| l.* = .empty;
    s.bodies = try c.a.alloc([]const u8, nb);
    @memset(s.bodies, "");

    // Pass 1: bodies (records incoming edges); pass 2 prints blocks with phis.
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        var body: std.Io.Writer.Allocating = .init(c.a);
        var cur: []const u8 = try std.fmt.allocPrint(c.a, "b{d}", .{bid.toIndex().?});
        for (blk.insts.items) |iid| {
            if (!func.insts.items[iid.toIndex().?].alive) continue;
            try llvmInst(&s, &body.writer, iid, &cur);
        }
        s.bodies[bid.toIndex().?] = body.written();
    }

    const rt = if (func.result_types.items.len == 0) "void" else try llvmTy(c, func.result_types.items[0]);
    try w.print("\ndefine {s}{s} @\"{s}\"(", .{ if (func.attrs.is_export) "" else "internal ", rt, c.name(func.name) });
    for (func.params.items, 0..) |p, i| try w.print("{s}{s} {s}", .{ if (i > 0) ", " else "", try llvmTy(c, valTy(func, p)), s.vtext[p.toIndex().?] });
    try w.print(") nounwind {{\nentry:\n{s}  br label %b{d}\n", .{ s.allocas.written(), func.block_order.items[0].toIndex().? });
    for (func.block_order.items) |bid| {
        const bi = bid.toIndex().?;
        const blk = &func.blocks.items[bi];
        if (!blk.alive) continue;
        try w.print("b{d}:\n", .{bi});
        for (blk.params.items, 0..) |p, pi| {
            const ty = valTy(func, p);
            if (s.incoming[bi].items.len == 0) {
                try w.print("  {s} = freeze {s} poison\n", .{ s.vtext[p.toIndex().?], try llvmTy(c, ty) });
                continue;
            }
            try w.print("  {s} = phi {s} ", .{ s.vtext[p.toIndex().?], try llvmTy(c, ty) });
            for (s.incoming[bi].items, 0..) |inc, ii| try w.print("{s}[ {s}, %{s} ]", .{ if (ii > 0) ", " else "", try s.opnd(inc.args[pi], ty), inc.from });
            try w.writeAll("\n");
        }
        try w.writeAll(s.bodies[bi]);
    }
    try w.writeAll(s.extra_blocks.written());
    if (s.uses_trap) try w.writeAll("trap:\n  call void @llvm.trap()\n  unreachable\n");
    try w.writeAll("}\n");
}

/// Records an edge; returns the label to branch to (a trampoline when `tramp` and args exist).
fn llvmEdge(s: *LFn, edge: module_mod.Edge, from: []const u8, tramp: bool) Error![]const u8 {
    const args = edge.args.slice(Operand, s.func.edge_arg_pool.items);
    const ti = edge.target.toIndex().?;
    const tl = try std.fmt.allocPrint(s.c.a, "b{d}", .{ti});
    if (args.len == 0) return tl;
    if (!tramp) {
        try s.incoming[ti].append(s.c.a, .{ .args = args, .from = from });
        return tl;
    }
    const t = try s.fresh("t");
    try s.extra_blocks.writer.print("{s}:\n  br label %{s}\n", .{ t, tl });
    try s.incoming[ti].append(s.c.a, .{ .args = args, .from = t });
    return t;
}

fn llvmTrapIf(s: *LFn, w: *std.Io.Writer, cond: []const u8, cur: *[]const u8) Error!void {
    s.uses_trap = true;
    const k = try s.fresh("k");
    try w.print("  br i1 {s}, label %trap, label %{s}\n{s}:\n", .{ cond, k, k });
    cur.* = k;
}

fn llvmInst(s: *LFn, w: *std.Io.Writer, iid: ids.InstId, cur: *[]const u8) Error!void {
    const c = s.c;
    const func = s.func;
    const inst = func.insts.items[iid.toIndex().?];
    const op = opcodes.fromId(inst.opcode).?;
    const ops = try opsOf(c.a, func, iid);
    const res = func.instResults(iid).?;
    const extra = func.instExtra(iid) orelse .none;
    const rty = res_ty(func, res, inst.ty);
    const r = if (res.len > 0) s.vtext[res[0].toIndex().?] else "";
    switch (op) {
        .const_op => {
            const t = try llvmTy(c, rty);
            const lit = try llvmLit(c, rty, ops[0].literal);
            switch (c.td(rty)) {
                .f32, .f64 => try w.print("  {s} = fadd {s} -0.0, {s}\n", .{ r, t, lit }), // x + -0.0 == x exactly
                .ptr, .fnptr => try w.print("  {s} = getelementptr i8, ptr {s}, i64 0\n", .{ r, lit }),
                else => try w.print("  {s} = or {s} {s}, {s}\n", .{ r, t, lit, if (c.td(rty) == .bool) "false" else "0" }),
            }
        },
        .add, .sub, .mul, .bit_and, .bit_or, .bit_xor, .fadd, .fsub, .fmul, .fdiv => {
            const name = switch (op) {
                .add => "add",
                .sub => "sub",
                .mul => "mul",
                .bit_and => "and",
                .bit_or => "or",
                .bit_xor => "xor",
                .fadd => "fadd",
                .fsub => "fsub",
                .fmul => "fmul",
                else => "fdiv",
            };
            try w.print("  {s} = {s} {s} {s}, {s}\n", .{ r, name, try llvmTy(c, rty), try s.opnd(ops[0], rty), try s.opnd(ops[1], rty) });
        },
        .shl, .lshr, .ashr => {
            const t = try llvmTy(c, rty);
            const bits = intBits(c, rty).?;
            if (ops[1] == .value) {
                const cnd = try s.fresh("%c");
                try w.print("  {s} = icmp uge {s} {s}, {d}\n", .{ cnd, t, try s.opnd(ops[1], rty), bits });
                try llvmTrapIf(s, w, cnd, cur);
            }
            try w.print("  {s} = {s} {s} {s}, {s}\n", .{ r, @tagName(op), t, try s.opnd(ops[0], rty), try s.opnd(ops[1], rty) });
        },
        .sdiv, .srem, .udiv, .urem => {
            const t = try llvmTy(c, rty);
            const bits = intBits(c, rty).?;
            const b = try s.opnd(ops[1], rty);
            const b_lit: ?i128 = if (ops[1] == .literal) litInt(ops[1].literal) else null;
            if (b_lit == null or b_lit.? == 0) {
                const cnd = try s.fresh("%c");
                try w.print("  {s} = icmp eq {s} {s}, 0\n", .{ cnd, t, b });
                try llvmTrapIf(s, w, cnd, cur);
            }
            if ((op == .sdiv or op == .srem) and (b_lit == null or b_lit.? == -1)) {
                const c1 = try s.fresh("%c");
                const c2 = try s.fresh("%c");
                const c3 = try s.fresh("%c");
                try w.print("  {s} = icmp eq {s} {s}, {d}\n  {s} = icmp eq {s} {s}, -1\n  {s} = and i1 {s}, {s}\n", .{ c1, t, try s.opnd(ops[0], rty), signedMin(bits), c2, t, b, c3, c1, c2 });
                try llvmTrapIf(s, w, c3, cur);
            }
            try w.print("  {s} = {s} {s} {s}, {s}\n", .{ r, @tagName(op), t, try s.opnd(ops[0], rty), b });
        },
        .rotl, .rotr => {
            const t = try llvmTy(c, rty);
            const fname = if (op == .rotl) "fshl" else "fshr";
            try s.intrinsic(try std.fmt.allocPrint(c.a, "declare {s} @llvm.{s}.{s}({s}, {s}, {s})", .{ t, fname, t, t, t, t }));
            const x = try s.opnd(ops[0], rty);
            try w.print("  {s} = call {s} @llvm.{s}.{s}({s} {s}, {s} {s}, {s} {s})\n", .{ r, t, fname, t, t, x, t, x, t, try s.opnd(ops[1], rty) });
        },
        .popcnt, .bswap, .bitrev, .fsqrt, .fabs => {
            const t = try llvmTy(c, rty);
            if (op == .bswap and intBits(c, rty).? == 8) {
                try w.print("  {s} = bitcast i8 {s} to i8\n", .{ r, try s.opnd(ops[0], rty) });
                return;
            }
            const name = switch (op) {
                .popcnt => "ctpop",
                .bswap => "bswap",
                .bitrev => "bitreverse",
                .fsqrt => "sqrt",
                else => "fabs",
            };
            const suffix = if (isFloat(c, scalarOf(c, rty)) and isVec(c, rty)) try std.fmt.allocPrint(c.a, "v{d}{s}", .{ c.td(rty).vec.lanes, if (c.td(c.td(rty).vec.elem) == .f32) "f32" else "f64" }) else if (isFloat(c, rty)) (if (c.td(rty) == .f32) "f32" else "f64") else t;
            try s.intrinsic(try std.fmt.allocPrint(c.a, "declare {s} @llvm.{s}.{s}({s})", .{ t, name, suffix, t }));
            try w.print("  {s} = call {s} @llvm.{s}.{s}({s} {s})\n", .{ r, t, name, suffix, t, try s.opnd(ops[0], rty) });
        },
        .clz, .ctz => {
            const t = try llvmTy(c, rty);
            const name = if (op == .clz) "ctlz" else "cttz";
            try s.intrinsic(try std.fmt.allocPrint(c.a, "declare {s} @llvm.{s}.{s}({s}, i1)", .{ t, name, t, t }));
            try w.print("  {s} = call {s} @llvm.{s}.{s}({s} {s}, i1 false)\n", .{ r, t, name, t, t, try s.opnd(ops[0], rty) });
        },
        .fneg => try w.print("  {s} = fneg {s} {s}\n", .{ r, try llvmTy(c, rty), try s.opnd(ops[0], rty) }),
        .neg => try w.print("  {s} = sub {s} 0, {s}\n", .{ r, try llvmTy(c, rty), try s.opnd(ops[0], rty) }),
        .bit_not => try w.print("  {s} = xor {s} {s}, {s}\n", .{ r, try llvmTy(c, rty), try s.opnd(ops[0], rty), if (c.td(rty) == .bool) "true" else "-1" }),
        .booltoint => try w.print("  {s} = zext i1 {s} to {s}\n", .{ r, s.vtext[ops[0].value.toIndex().?], try llvmTy(c, rty) }),
        .ptradd => try w.print("  {s} = getelementptr i8, ptr {s}, i64 {s}\n", .{ r, try s.opnd(ops[0], rty), try s.opnd(ops[1], types.TypePool.isize_id) }),
        .ptrcmp_eq, .ptrcmp_ne => {
            const oty = operandTy(func, ops, 0, rty);
            try w.print("  {s} = icmp {s} ptr {s}, {s}\n", .{ r, if (op == .ptrcmp_eq) "eq" else "ne", try s.opnd(ops[0], oty), try s.opnd(ops[1], oty) });
        },
        .add_saturating_s, .add_saturating_u, .sub_saturating_s, .sub_saturating_u => {
            const t = try llvmTy(c, rty);
            const name = switch (op) {
                .add_saturating_s => "sadd.sat",
                .add_saturating_u => "uadd.sat",
                .sub_saturating_s => "ssub.sat",
                else => "usub.sat",
            };
            try s.intrinsic(try std.fmt.allocPrint(c.a, "declare {s} @llvm.{s}.{s}({s}, {s})", .{ t, name, t, t, t }));
            try w.print("  {s} = call {s} @llvm.{s}.{s}({s} {s}, {s} {s})\n", .{ r, t, name, t, t, try s.opnd(ops[0], rty), t, try s.opnd(ops[1], rty) });
        },
        .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => {
            const oty = operandTy(func, ops, 0, rty);
            try w.print("  {s} = icmp {s} {s} {s}, {s}\n", .{ r, @tagName(op)[5..], try llvmTy(c, oty), try s.opnd(ops[0], oty), try s.opnd(ops[1], oty) });
        },
        .fcmp_oeq, .fcmp_one, .fcmp_olt, .fcmp_ole, .fcmp_ogt, .fcmp_oge, .fcmp_ord, .fcmp_ueq, .fcmp_une, .fcmp_ult, .fcmp_ule, .fcmp_ugt, .fcmp_uge, .fcmp_uno => {
            const oty = operandTy(func, ops, 0, rty);
            try w.print("  {s} = fcmp {s} {s} {s}, {s}\n", .{ r, @tagName(op)[5..], try llvmTy(c, oty), try s.opnd(ops[0], oty), try s.opnd(ops[1], oty) });
        },
        .select => {
            const t = try llvmTy(c, rty);
            try w.print("  {s} = select i1 {s}, {s} {s}, {s} {s}\n", .{ r, try s.opnd(ops[0], types.TypePool.isize_id), t, try s.opnd(ops[1], rty), t, try s.opnd(ops[2], rty) });
        },
        .zext, .sext, .trunc, .bitcast, .sitofp, .uitofp => {
            const sty = valTy(func, ops[0].value);
            const st = try llvmTy(c, sty);
            const t = try llvmTy(c, rty);
            if (op != .bitcast and op != .sitofp and op != .uitofp and std.mem.eql(u8, st, t)) {
                try w.print("  {s} = bitcast {s} {s} to {s}\n", .{ r, st, s.vtext[ops[0].value.toIndex().?], t });
                return;
            }
            try w.print("  {s} = {s} {s} {s} to {s}\n", .{ r, @tagName(op), st, s.vtext[ops[0].value.toIndex().?], t });
        },
        .ptrindex => {
            const st = try c.stride(inst.ty);
            const p = try s.opnd(ops[0], rty);
            if (ops[1] == .literal) {
                try w.print("  {s} = getelementptr i8, ptr {s}, i64 {d}\n", .{ r, p, litInt(ops[1].literal).? * st });
            } else {
                const o = try s.fresh("%o");
                try w.print("  {s} = mul i64 {s}, {d}\n  {s} = getelementptr i8, ptr {s}, i64 {s}\n", .{ o, s.vtext[ops[1].value.toIndex().?], st, r, p, o });
            }
        },
        .fieldaddr => {
            const fo = layout.fieldOffset(c.tgt, &c.mod.types, inst.ty, extra.field_index) catch return error.LayoutFailed;
            try w.print("  {s} = getelementptr i8, ptr {s}, i64 {d}\n", .{ r, try s.opnd(ops[0], rty), fo });
        },
        .load => {
            const al = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null) extra.mem_attrs.align_bytes.? else (try c.layoutOf(rty)).@"align";
            const vol = extra == .mem_attrs and extra.mem_attrs.is_volatile;
            try w.print("  {s} = load {s}{s}, ptr {s}, align {d}\n", .{ r, if (vol) "volatile " else "", try llvmTy(c, rty), try s.opnd(ops[0], rty), al });
        },
        .store => {
            const vty = valTy(func, ops[1].value);
            const al = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null) extra.mem_attrs.align_bytes.? else (try c.layoutOf(vty)).@"align";
            const vol = extra == .mem_attrs and extra.mem_attrs.is_volatile;
            try w.print("  store {s}{s} {s}, ptr {s}, align {d}\n", .{ if (vol) "volatile " else "", try llvmTy(c, vty), s.vtext[ops[1].value.toIndex().?], try s.opnd(ops[0], rty), al });
        },
        .stackalloc => {
            const st = try c.stride(inst.ty);
            const n: u64 = @intCast(litInt(ops[0].literal).?);
            const al = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null) extra.mem_attrs.align_bytes.? else (try c.layoutOf(inst.ty)).@"align";
            try s.allocas.writer.print("  {s} = alloca i8, i64 {d}, align {d}\n", .{ r, st * n, al });
        },
        .addr => try w.print("  {s} = getelementptr i8, ptr @\"{s}\", i64 0\n", .{ r, c.name(extra.symbol) }),
        .call, .call_indirect => {
            var param_tys: []const ids.TypeId = undefined;
            var callee: []const u8 = undefined;
            var args = ops;
            if (op == .call) {
                const cf = &c.mod.functions.items[c.funcBySym(extra.symbol).?];
                const pt = try c.a.alloc(ids.TypeId, cf.params.items.len);
                for (cf.params.items, 0..) |p, i| pt[i] = valTy(cf, p);
                param_tys = pt;
                callee = try std.fmt.allocPrint(c.a, "@\"{s}\"", .{c.name(extra.symbol)});
            } else {
                param_tys = c.mod.types.listSlice(c.td(valTy(func, ops[0].value)).fnptr.params);
                callee = s.vtext[ops[0].value.toIndex().?];
                args = ops[1..];
            }
            if (res.len > 0) try w.print("  {s} = call {s} {s}(", .{ r, try llvmTy(c, rty), callee }) else try w.print("  call void {s}(", .{callee});
            for (args, 0..) |arg, i| try w.print("{s}{s} {s}", .{ if (i > 0) ", " else "", try llvmTy(c, param_tys[i]), try s.opnd(arg, param_tys[i]) });
            try w.writeAll(")\n");
        },
        .splat => {
            const t = try llvmTy(c, rty);
            const et = try llvmTy(c, c.td(rty).vec.elem);
            const tmp = try s.fresh("%s");
            try w.print("  {s} = insertelement {s} poison, {s} {s}, i64 0\n  {s} = shufflevector {s} {s}, {s} poison, <{d} x i32> zeroinitializer\n", .{ tmp, t, et, try s.opnd(ops[0], c.td(rty).vec.elem), r, t, tmp, t, c.td(rty).vec.lanes });
        },
        .jump => try w.print("  br label %{s}\n", .{try llvmEdge(s, extra.jump, cur.*, false)}),
        .branch => {
            const t = try llvmEdge(s, extra.branch.then_edge, cur.*, true);
            const e = try llvmEdge(s, extra.branch.else_edge, cur.*, true);
            try w.print("  br i1 {s}, label %{s}, label %{s}\n", .{ try s.opnd(ops[0], rty), t, e });
        },
        .switch_term => {
            const sty = valTy(func, ops[0].value);
            const t = try llvmTy(c, sty);
            const d = try llvmEdge(s, extra.switch_data.default_edge, cur.*, true);
            try w.print("  switch {s} {s}, label %{s} [", .{ t, s.vtext[ops[0].value.toIndex().?], d });
            for (extra.switch_data.cases.slice(module_mod.SwitchCase, func.switch_cases.items)) |cs| {
                try w.print(" {s} {d}, label %{s}", .{ t, litInt(cs.value).?, try llvmEdge(s, cs.edge, cur.*, true) });
            }
            try w.writeAll(" ]\n");
        },
        .ret => {
            if (ops.len == 0) try w.writeAll("  ret void\n") else {
                const t = func.result_types.items[0];
                try w.print("  ret {s} {s}\n", .{ try llvmTy(c, t), try s.opnd(ops[0], t) });
            }
        },
        else => return error.Unsupported,
    }
}

// ---------------------------------------------------------------------------------------------
// Cranelift CLIF

fn clifTy(c: *const Ctx, ty: ids.TypeId) Error![]const u8 {
    return switch (c.td(ty)) {
        .bool, .i8 => "i8",
        .i16 => "i16",
        .i32 => "i32",
        .i64, .isize, .ptr, .fnptr => "i64",
        .i128 => "i128",
        .f32 => "f32",
        .f64 => "f64",
        .vec => |v| try std.fmt.allocPrint(c.a, "{s}x{d}", .{ try clifTy(c, v.elem), v.lanes }),
        else => error.Unsupported,
    };
}

fn clifCC(c: *const Ctx) []const u8 {
    return switch (c.tgt.os) {
        .macos => if (c.tgt.arch == .aarch64) "apple_aarch64" else "system_v",
        .windows => "windows_fastcall",
        else => "system_v",
    };
}

fn hexFloat(a: std.mem.Allocator, bits: u64, is_f32: bool) Error![]const u8 {
    const sign: []const u8 = if (is_f32) (if (bits >> 31 & 1 == 1) "-" else "") else (if (bits >> 63 == 1) "-" else "");
    if (is_f32) {
        const e: u32 = @intCast(bits >> 23 & 0xff);
        const m: u32 = @intCast(bits & 0x7fffff);
        if (e == 0xff) return error.Unsupported;
        if (e == 0 and m == 0) return std.fmt.allocPrint(a, "{s}0x0.0", .{sign});
        if (e == 0) return std.fmt.allocPrint(a, "{s}0x0.{x:0>6}p-126", .{ sign, m << 1 });
        return std.fmt.allocPrint(a, "{s}0x1.{x:0>6}p{d}", .{ sign, m << 1, @as(i32, @intCast(e)) - 127 });
    }
    const e: u32 = @intCast(bits >> 52 & 0x7ff);
    const m: u64 = bits & 0xfffffffffffff;
    if (e == 0x7ff) return error.Unsupported;
    if (e == 0 and m == 0) return std.fmt.allocPrint(a, "{s}0x0.0", .{sign});
    if (e == 0) return std.fmt.allocPrint(a, "{s}0x0.{x:0>13}p-1022", .{ sign, m });
    return std.fmt.allocPrint(a, "{s}0x1.{x:0>13}p{d}", .{ sign, m, @as(i32, @intCast(e)) - 1023 });
}

const CFn = struct {
    c: *const Ctx,
    func: *const Function,
    vtext: [][]const u8,
    next_val: u32,
    next_blk: u32,
    pre: std.Io.Writer.Allocating, // stack slots, global values, signatures, function refs
    n_ss: u32 = 0,
    n_gv: u32 = 0,
    n_sig: u32 = 0,
    n_fn: u32 = 0,
    gv_of: std.AutoHashMapUnmanaged(u32, u32) = .empty, // global index -> gv
    fn_of: std.AutoHashMapUnmanaged(u32, u32) = .empty, // function index -> fn ref

    fn val(s: *CFn) ![]const u8 {
        defer s.next_val += 1;
        return std.fmt.allocPrint(s.c.a, "v{d}", .{s.next_val});
    }
    fn blk(s: *CFn) ![]const u8 {
        defer s.next_blk += 1;
        return std.fmt.allocPrint(s.c.a, "block{d}", .{s.next_blk});
    }
    /// Materializes a literal (CLIF has no immediate operands on most instructions).
    fn opnd(s: *CFn, w: *std.Io.Writer, o: Operand, ty: ids.TypeId) Error![]const u8 {
        if (o == .value) return s.vtext[o.value.toIndex().?];
        return s.konst(w, ty, o.literal);
    }
    fn konst(s: *CFn, w: *std.Io.Writer, ty: ids.TypeId, l: Literal) Error![]const u8 {
        return s.konstInto(w, try s.val(), ty, l);
    }
    fn konstInto(s: *CFn, w: *std.Io.Writer, v: []const u8, ty: ids.TypeId, l: Literal) Error![]const u8 {
        const c = s.c;
        switch (c.td(ty)) {
            .f32 => try w.print("    {s} = f32const {s}\n", .{ v, try hexFloat(c.a, try floatBits(c, ty, l), true) }),
            .f64 => try w.print("    {s} = f64const {s}\n", .{ v, try hexFloat(c.a, try floatBits(c, ty, l), false) }),
            .vec => return error.Unsupported,
            .i128 => return s.iconst128Into(w, v, litInt(l) orelse return error.Unsupported),
            else => try w.print("    {s} = iconst.{s} 0x{x}\n", .{ v, try clifTy(c, ty), wrapInt(litInt(l) orelse return error.Unsupported, intBits(c, ty) orelse 64) }),
        }
        return v;
    }
    /// Cranelift's `iconst` stops at i64: an i128 constant is `iconcat` of its two halves.
    fn iconst128Into(s: *CFn, w: *std.Io.Writer, r: []const u8, v: i128) ![]const u8 {
        const u: u128 = @bitCast(v);
        const lo = try s.val();
        const hi = try s.val();
        try w.print("    {s} = iconst.i64 0x{x}\n    {s} = iconst.i64 0x{x}\n    {s} = iconcat {s}, {s}\n", .{ lo, @as(u64, @truncate(u)), hi, @as(u64, @truncate(u >> 64)), r, lo, hi });
        return r;
    }
    fn iconst(s: *CFn, w: *std.Io.Writer, ty: []const u8, v: i128, bits: u32) ![]const u8 {
        if (std.mem.eql(u8, ty, "i128")) return s.iconst128Into(w, try s.val(), v);
        const r = try s.val();
        try w.print("    {s} = iconst.{s} 0x{x}\n", .{ r, ty, wrapInt(v, bits) });
        return r;
    }
    fn sig(s: *CFn, params: []const ids.TypeId, results: []const ids.TypeId) Error!u32 {
        const c = s.c;
        try s.pre.writer.print("    sig{d} = (", .{s.n_sig});
        for (params, 0..) |p, i| try s.pre.writer.print("{s}{s}", .{ if (i > 0) ", " else "", try clifTy(c, p) });
        try s.pre.writer.writeAll(")");
        if (results.len > 0) try s.pre.writer.print(" -> {s}", .{try clifTy(c, results[0])});
        try s.pre.writer.print(" {s}\n", .{clifCC(c)});
        s.n_sig += 1;
        return s.n_sig - 1;
    }
    fn fnRef(s: *CFn, fi: usize) Error!u32 {
        if (s.fn_of.get(@intCast(fi))) |r| return r;
        const c = s.c;
        const cf = &c.mod.functions.items[fi];
        const pt = try c.a.alloc(ids.TypeId, cf.params.items.len);
        for (cf.params.items, 0..) |p, i| pt[i] = valTy(cf, p);
        const sg = try s.sig(pt, cf.result_types.items);
        try s.pre.writer.print("    fn{d} = colocated u0:{d} sig{d}\n", .{ s.n_fn, c.fn_idx[fi], sg });
        try s.fn_of.put(c.a, @intCast(fi), s.n_fn);
        s.n_fn += 1;
        return s.n_fn - 1;
    }
};

fn clifModule(c: *const Ctx, w: *std.Io.Writer, man: *std.Io.Writer) Error!void {
    try w.writeAll("; generated by Hadron bench-reference (M05P/P1.4) from runtime_suite.hir\n");
    for (c.mod.functions.items, 0..) |*f, i| {
        if (!c.keep_fn[i]) continue;
        try man.print("func {s} {s}\n", .{ c.name(f.name), if (f.attrs.is_export) "export" else "local" });
        try clifFunc(c, f, i, w);
    }
    for (c.mod.globals.items, 0..) |*g, i| {
        if (!c.keep_gl[i]) continue;
        const d = try globalData(c, g);
        try man.print("data {s} {s} {s} {d} {d} ", .{ c.name(g.name), if (g.attrs.is_export) "export" else "local", if (g.attrs.is_readonly) "ro" else "rw", d.@"align", d.size });
        if (d.bytes) |b| {
            for (b) |x| try man.print("{x:0>2}", .{x});
            try man.writeAll("\n");
        } else try man.writeAll("-\n");
        for (d.relocs) |rl| {
            if (c.funcBySym(rl.sym)) |fi| {
                try man.print("reloc {d} {d} func {d}\n", .{ c.gl_idx[i], rl.off, c.fn_idx[fi] });
            } else {
                try man.print("reloc {d} {d} data {d}\n", .{ c.gl_idx[i], rl.off, c.gl_idx[c.globalBySym(rl.sym).?] });
            }
        }
    }
}

fn clifFunc(c: *const Ctx, func: *const Function, fi: usize, w: *std.Io.Writer) Error!void {
    var s: CFn = .{
        .c = c,
        .func = func,
        .vtext = try c.a.alloc([]const u8, func.values.items.len),
        .next_val = @intCast(func.values.items.len),
        .next_blk = @intCast(func.blocks.items.len + 1),
        .pre = .init(c.a),
    };
    for (s.vtext, 0..) |*t, i| t.* = try std.fmt.allocPrint(c.a, "v{d}", .{i});
    var body: std.Io.Writer.Allocating = .init(c.a);
    const bw = &body.writer;
    const entry_blk = func.blocks.items.len; // synthetic entry holding the function parameters
    try bw.print("block{d}(", .{entry_blk});
    for (func.params.items, 0..) |p, i| try bw.print("{s}{s}: {s}", .{ if (i > 0) ", " else "", s.vtext[p.toIndex().?], try clifTy(c, valTy(func, p)) });
    try bw.print("):\n    jump block{d}\n", .{func.block_order.items[0].toIndex().?});
    for (func.block_order.items) |bid| {
        const bi = bid.toIndex().?;
        const blk = &func.blocks.items[bi];
        if (!blk.alive) continue;
        try bw.print("\nblock{d}", .{bi});
        if (blk.params.items.len > 0) {
            try bw.writeAll("(");
            for (blk.params.items, 0..) |p, i| try bw.print("{s}{s}: {s}", .{ if (i > 0) ", " else "", s.vtext[p.toIndex().?], try clifTy(c, valTy(func, p)) });
            try bw.writeAll(")");
        }
        try bw.writeAll(":\n");
        for (blk.insts.items) |iid| {
            if (!func.insts.items[iid.toIndex().?].alive) continue;
            try clifInst(&s, bw, iid);
        }
    }
    try w.print("\nfunction u0:{d}(", .{c.fn_idx[fi]});
    for (func.params.items, 0..) |p, i| try w.print("{s}{s}", .{ if (i > 0) ", " else "", try clifTy(c, valTy(func, p)) });
    try w.writeAll(")");
    if (func.result_types.items.len > 0) try w.print(" -> {s}", .{try clifTy(c, func.result_types.items[0])});
    try w.print(" {s} {{\n{s}\n{s}}}\n", .{ clifCC(c), s.pre.written(), body.written() });
}

fn clifEdge(s: *CFn, w: *std.Io.Writer, edge: module_mod.Edge) Error![]const u8 {
    const c = s.c;
    const args = edge.args.slice(Operand, s.func.edge_arg_pool.items);
    const ti = edge.target.toIndex().?;
    if (args.len == 0) return std.fmt.allocPrint(c.a, "block{d}", .{ti});
    const params = s.func.blocks.items[ti].params.items;
    var out: std.Io.Writer.Allocating = .init(c.a);
    try out.writer.print("block{d}(", .{ti});
    for (args, 0..) |arg, i| try out.writer.print("{s}{s}", .{ if (i > 0) ", " else "", try s.opnd(w, arg, valTy(s.func, params[i])) });
    try out.writer.writeAll(")");
    return out.written();
}

fn clifInst(s: *CFn, w: *std.Io.Writer, iid: ids.InstId) Error!void {
    const c = s.c;
    const func = s.func;
    const inst = func.insts.items[iid.toIndex().?];
    const op = opcodes.fromId(inst.opcode).?;
    const ops = try opsOf(c.a, func, iid);
    const res = func.instResults(iid).?;
    const extra = func.instExtra(iid) orelse .none;
    const rty = res_ty(func, res, inst.ty);
    const r = if (res.len > 0) s.vtext[res[0].toIndex().?] else "";
    switch (op) {
        .const_op => _ = try s.konstInto(w, r, rty, ops[0].literal),
        .add, .sub, .mul, .bit_and, .bit_or, .bit_xor, .fadd, .fsub, .fmul, .fdiv, .rotl, .rotr, .udiv, .urem, .sdiv => {
            const name = switch (op) {
                .add => "iadd",
                .sub => "isub",
                .mul => "imul",
                .bit_and => "band",
                .bit_or => "bor",
                .bit_xor => "bxor",
                .fadd => "fadd",
                .fsub => "fsub",
                .fmul => "fmul",
                .fdiv => "fdiv",
                .rotl => "rotl",
                .rotr => "rotr",
                .udiv => "udiv",
                .urem => "urem",
                else => "sdiv", // traps on zero divisor and MIN / -1 itself
            };
            const a = try s.opnd(w, ops[0], rty);
            const b = try s.opnd(w, ops[1], rty);
            try w.print("    {s} = {s} {s}, {s}\n", .{ r, name, a, b });
        },
        .srem => {
            // Cranelift `srem` yields 0 for MIN % -1; HIR traps (`integer_overflow`).
            const t = try clifTy(c, rty);
            const bits = intBits(c, rty).?;
            const a = try s.opnd(w, ops[0], rty);
            const b = try s.opnd(w, ops[1], rty);
            const mn = try s.iconst(w, t, signedMin(bits), bits);
            const m1 = try s.iconst(w, t, -1, bits);
            const c1 = try s.val();
            const c2 = try s.val();
            const c3 = try s.val();
            try w.print("    {s} = icmp eq {s}, {s}\n    {s} = icmp eq {s}, {s}\n    {s} = band {s}, {s}\n    trapnz {s}, user1\n    {s} = srem {s}, {s}\n", .{ c1, a, mn, c2, b, m1, c3, c1, c2, c3, r, a, b });
        },
        .shl, .lshr, .ashr => {
            const t = try clifTy(c, rty);
            const a = try s.opnd(w, ops[0], rty);
            const b = try s.opnd(w, ops[1], rty);
            if (ops[1] == .value) {
                const wv = try s.iconst(w, t, intBits(c, rty).?, 64);
                const cnd = try s.val();
                try w.print("    {s} = icmp uge {s}, {s}\n    trapnz {s}, user1\n", .{ cnd, b, wv, cnd });
            }
            const name = switch (op) {
                .shl => "ishl",
                .lshr => "ushr",
                else => "sshr",
            };
            try w.print("    {s} = {s} {s}, {s}\n", .{ r, name, a, b });
        },
        .popcnt, .clz, .ctz, .bswap, .bitrev, .fneg, .fsqrt, .fabs => {
            if (op == .bswap and intBits(c, rty).? == 8) {
                const x = try s.opnd(w, ops[0], rty);
                try w.print("    {s} = bor {s}, {s}\n", .{ r, x, x });
                return;
            }
            const name = switch (op) {
                .fsqrt => "sqrt",
                else => @tagName(op),
            };
            try w.print("    {s} = {s} {s}\n", .{ r, name, try s.opnd(w, ops[0], rty) });
        },
        .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => {
            const oty = operandTy(func, ops, 0, rty);
            const a = try s.opnd(w, ops[0], oty);
            const b = try s.opnd(w, ops[1], oty);
            try w.print("    {s} = icmp {s} {s}, {s}\n", .{ r, @tagName(op)[5..], a, b });
        },
        .fcmp_oeq, .fcmp_one, .fcmp_olt, .fcmp_ole, .fcmp_ogt, .fcmp_oge, .fcmp_ord, .fcmp_ueq, .fcmp_une, .fcmp_ult, .fcmp_ule, .fcmp_ugt, .fcmp_uge, .fcmp_uno => {
            const oty = operandTy(func, ops, 0, rty);
            const a = try s.opnd(w, ops[0], oty);
            const b = try s.opnd(w, ops[1], oty);
            const cc = switch (op) {
                .fcmp_oeq => "eq",
                .fcmp_one => "one",
                .fcmp_olt => "lt",
                .fcmp_ole => "le",
                .fcmp_ogt => "gt",
                .fcmp_oge => "ge",
                .fcmp_ord => "ord",
                .fcmp_ueq => "ueq",
                .fcmp_une => "ne",
                .fcmp_ult => "ult",
                .fcmp_ule => "ule",
                .fcmp_ugt => "ugt",
                .fcmp_uge => "uge",
                else => "uno",
            };
            try w.print("    {s} = fcmp {s} {s}, {s}\n", .{ r, cc, a, b });
        },
        .select => {
            const cnd = try s.opnd(w, ops[0], types.TypePool.isize_id);
            const a = try s.opnd(w, ops[1], rty);
            const b = try s.opnd(w, ops[2], rty);
            try w.print("    {s} = select {s}, {s}, {s}\n", .{ r, cnd, a, b });
        },
        .zext, .sext, .trunc => {
            const sty = valTy(func, ops[0].value);
            const src = s.vtext[ops[0].value.toIndex().?];
            const st = try clifTy(c, sty);
            const t = try clifTy(c, rty);
            if (std.mem.eql(u8, st, t)) {
                try w.print("    {s} = bor {s}, {s}\n", .{ r, src, src });
                return;
            }
            const name = switch (op) {
                .zext => "uextend",
                .sext => "sextend",
                else => "ireduce",
            };
            try w.print("    {s} = {s}.{s} {s}\n", .{ r, name, t, src });
        },
        .bitcast => try w.print("    {s} = bitcast.{s} {s}\n", .{ r, try clifTy(c, rty), s.vtext[ops[0].value.toIndex().?] }),
        .neg => try w.print("    {s} = ineg {s}\n", .{ r, try s.opnd(w, ops[0], rty) }),
        .bit_not => {
            const x = try s.opnd(w, ops[0], rty);
            if (c.td(rty) == .bool) {
                const one = try s.iconst(w, "i8", 1, 8);
                try w.print("    {s} = bxor {s}, {s}\n", .{ r, x, one });
            } else try w.print("    {s} = bnot {s}\n", .{ r, x });
        },
        .booltoint => {
            const x = s.vtext[ops[0].value.toIndex().?];
            const t = try clifTy(c, rty);
            if (std.mem.eql(u8, t, "i8")) try w.print("    {s} = bor {s}, {s}\n", .{ r, x, x }) else try w.print("    {s} = uextend.{s} {s}\n", .{ r, t, x });
        },
        .ptradd => {
            const p = try s.opnd(w, ops[0], rty);
            const o = try s.opnd(w, ops[1], types.TypePool.isize_id);
            try w.print("    {s} = iadd {s}, {s}\n", .{ r, p, o });
        },
        .ptrcmp_eq, .ptrcmp_ne => {
            const oty = operandTy(func, ops, 0, rty);
            const a = try s.opnd(w, ops[0], oty);
            const b = try s.opnd(w, ops[1], oty);
            try w.print("    {s} = icmp {s} {s}, {s}\n", .{ r, if (op == .ptrcmp_eq) "eq" else "ne", a, b });
        },
        .add_saturating_u, .sub_saturating_u => {
            // Scalar CLIF has no saturating instructions: wrap, detect the carry/borrow, select.
            const t = try clifTy(c, rty);
            const bits = intBits(c, rty).?;
            const a = try s.opnd(w, ops[0], rty);
            const b = try s.opnd(w, ops[1], rty);
            const v = try s.val();
            const ov = try s.val();
            if (op == .add_saturating_u) {
                try w.print("    {s} = iadd {s}, {s}\n    {s} = icmp ult {s}, {s}\n", .{ v, a, b, ov, v, a });
                const m = try s.iconst(w, t, -1, bits);
                try w.print("    {s} = select {s}, {s}, {s}\n", .{ r, ov, m, v });
            } else {
                try w.print("    {s} = isub {s}, {s}\n    {s} = icmp ult {s}, {s}\n", .{ v, a, b, ov, a, b });
                const z = try s.iconst(w, t, 0, bits);
                try w.print("    {s} = select {s}, {s}, {s}\n", .{ r, ov, z, v });
            }
        },
        .add_saturating_s, .sub_saturating_s => {
            // Widths <= 32 (checked): exact in i64, clamp, narrow.
            const t = try clifTy(c, rty);
            const bits = intBits(c, rty).?;
            const a = try s.opnd(w, ops[0], rty);
            const b = try s.opnd(w, ops[1], rty);
            const wa = try s.val();
            const wb = try s.val();
            const ws = try s.val();
            try w.print("    {s} = sextend.i64 {s}\n    {s} = sextend.i64 {s}\n    {s} = {s} {s}, {s}\n", .{ wa, a, wb, b, ws, if (op == .add_saturating_s) "iadd" else "isub", wa, wb });
            const shift: u6 = @intCast(bits - 1);
            const lo = try s.iconst(w, "i64", -(@as(i128, 1) << shift), 64);
            const hi = try s.iconst(w, "i64", (@as(i128, 1) << shift) - 1, 64);
            const c1 = try s.val();
            const c2 = try s.val();
            try w.print("    {s} = smax {s}, {s}\n    {s} = smin {s}, {s}\n", .{ c1, ws, lo, c2, c1, hi });
            if (bits == 64) try w.print("    {s} = bor {s}, {s}\n", .{ r, c2, c2 }) else try w.print("    {s} = ireduce.{s} {s}\n", .{ r, t, c2 });
        },
        .sitofp, .uitofp => try w.print("    {s} = {s}.{s} {s}\n", .{ r, if (op == .sitofp) "fcvt_from_sint" else "fcvt_from_uint", try clifTy(c, rty), s.vtext[ops[0].value.toIndex().?] }),
        .ptrindex => {
            const st = try c.stride(inst.ty);
            const p = try s.opnd(w, ops[0], rty);
            if (ops[1] == .literal) {
                const o = try s.iconst(w, "i64", litInt(ops[1].literal).? * st, 64);
                try w.print("    {s} = iadd {s}, {s}\n", .{ r, p, o });
            } else {
                const sv = try s.iconst(w, "i64", st, 64);
                const o = try s.val();
                try w.print("    {s} = imul {s}, {s}\n    {s} = iadd {s}, {s}\n", .{ o, s.vtext[ops[1].value.toIndex().?], sv, r, p, o });
            }
        },
        .fieldaddr => {
            const fo = layout.fieldOffset(c.tgt, &c.mod.types, inst.ty, extra.field_index) catch return error.LayoutFailed;
            const p = try s.opnd(w, ops[0], rty);
            const o = try s.iconst(w, "i64", fo, 64);
            try w.print("    {s} = iadd {s}, {s}\n", .{ r, p, o });
        },
        .load => try w.print("    {s} = load.{s} {s}\n", .{ r, try clifTy(c, rty), try s.opnd(w, ops[0], rty) }),
        .store => {
            const p = try s.opnd(w, ops[0], rty);
            try w.print("    store {s}, {s}\n", .{ s.vtext[ops[1].value.toIndex().?], p });
        },
        .stackalloc => {
            const st = try c.stride(inst.ty);
            const n: u64 = @intCast(litInt(ops[0].literal).?);
            const al = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null) extra.mem_attrs.align_bytes.? else (try c.layoutOf(inst.ty)).@"align";
            try s.pre.writer.print("    ss{d} = explicit_slot {d}, align = {d}\n", .{ s.n_ss, st * n, al });
            try w.print("    {s} = stack_addr.i64 ss{d}\n", .{ r, s.n_ss });
            s.n_ss += 1;
        },
        .addr => {
            if (c.globalBySym(extra.symbol)) |gi| {
                const gv = s.gv_of.get(@intCast(gi)) orelse blk: {
                    try s.pre.writer.print("    gv{d} = symbol colocated u1:{d}\n", .{ s.n_gv, c.gl_idx[gi] });
                    try s.gv_of.put(c.a, @intCast(gi), s.n_gv);
                    s.n_gv += 1;
                    break :blk s.n_gv - 1;
                };
                try w.print("    {s} = symbol_value.i64 gv{d}\n", .{ r, gv });
            } else {
                const fr = try s.fnRef(c.funcBySym(extra.symbol).?);
                try w.print("    {s} = func_addr.i64 fn{d}\n", .{ r, fr });
            }
        },
        .call, .call_indirect => {
            var param_tys: []const ids.TypeId = undefined;
            var args = ops;
            var head: []const u8 = undefined;
            if (op == .call) {
                const cfi = c.funcBySym(extra.symbol).?;
                const cf = &c.mod.functions.items[cfi];
                const pt = try c.a.alloc(ids.TypeId, cf.params.items.len);
                for (cf.params.items, 0..) |p, i| pt[i] = valTy(cf, p);
                param_tys = pt;
                head = try std.fmt.allocPrint(c.a, "call fn{d}(", .{try s.fnRef(cfi)});
            } else {
                const fty = c.td(valTy(func, ops[0].value)).fnptr;
                param_tys = c.mod.types.listSlice(fty.params);
                const sg = try s.sig(param_tys, c.mod.types.listSlice(fty.results));
                head = try std.fmt.allocPrint(c.a, "call_indirect sig{d}, {s}(", .{ sg, s.vtext[ops[0].value.toIndex().?] });
                args = ops[1..];
            }
            const at = try c.a.alloc([]const u8, args.len);
            for (args, 0..) |arg, i| at[i] = try s.opnd(w, arg, param_tys[i]);
            try w.writeAll("    ");
            if (res.len > 0) try w.print("{s} = ", .{r});
            try w.writeAll(head);
            for (at, 0..) |x, i| try w.print("{s}{s}", .{ if (i > 0) ", " else "", x });
            try w.writeAll(")\n");
        },
        .splat => try w.print("    {s} = splat.{s} {s}\n", .{ r, try clifTy(c, rty), try s.opnd(w, ops[0], c.td(rty).vec.elem) }),
        .jump => try w.print("    jump {s}\n", .{try clifEdge(s, w, extra.jump)}),
        .branch => {
            const cnd = try s.opnd(w, ops[0], types.TypePool.isize_id);
            const t = try clifEdge(s, w, extra.branch.then_edge);
            const e = try clifEdge(s, w, extra.branch.else_edge);
            try w.print("    brif {s}, {s}, {s}\n", .{ cnd, t, e });
        },
        .switch_term => try clifSwitch(s, w, iid, ops[0].value, extra),
        .ret => {
            if (ops.len == 0) try w.writeAll("    return\n") else {
                const v = try s.opnd(w, ops[0], func.result_types.items[0]);
                try w.print("    return {s}\n", .{v});
            }
        },
        else => return error.Unsupported,
    }
}

/// Dense 0..N-1 cases become a range check plus `br_table`; other case sets a compare chain.
fn clifSwitch(s: *CFn, w: *std.Io.Writer, iid: ids.InstId, scrut: ids.ValueId, extra: module_mod.InstExtra) Error!void {
    _ = iid;
    const c = s.c;
    const func = s.func;
    const cases = extra.switch_data.cases.slice(module_mod.SwitchCase, func.switch_cases.items);
    const sty = valTy(func, scrut);
    const t = try clifTy(c, sty);
    const bits = intBits(c, sty).?;
    const x = s.vtext[scrut.toIndex().?];
    const dflt = try clifEdge(s, w, extra.switch_data.default_edge);
    var dense = cases.len > 0;
    const slot = try c.a.alloc(?usize, cases.len);
    @memset(slot, null);
    for (cases, 0..) |cs, i| {
        const v = litInt(cs.value).?;
        if (v < 0 or v >= cases.len or slot[@intCast(v)] != null) {
            dense = false;
            break;
        }
        slot[@intCast(v)] = i;
    }
    if (dense) {
        var idx = x;
        if (bits > 32) {
            const n = try s.iconst(w, t, @intCast(cases.len), bits);
            const in_range = try s.val();
            const tbl = try s.blk();
            try w.print("    {s} = icmp ult {s}, {s}\n    brif {s}, {s}, {s}\n\n{s}:\n", .{ in_range, x, n, in_range, tbl, dflt, tbl });
            idx = try s.val();
            try w.print("    {s} = ireduce.i32 {s}\n", .{ idx, x });
        } else if (bits < 32) {
            const z = try s.val();
            try w.print("    {s} = uextend.i32 {s}\n", .{ z, x });
            idx = z;
        }
        const targets = try c.a.alloc([]const u8, cases.len);
        for (slot, 0..) |ci, k| targets[k] = try clifEdge(s, w, cases[ci.?].edge);
        try w.print("    br_table {s}, {s}, [", .{ idx, dflt });
        for (targets, 0..) |tg, k| try w.print("{s}{s}", .{ if (k > 0) ", " else "", tg });
        try w.writeAll("]\n");
        return;
    }
    for (cases) |cs| {
        const k = try s.iconst(w, t, litInt(cs.value).?, bits);
        const cnd = try s.val();
        const target = try clifEdge(s, w, cs.edge);
        const next = try s.blk();
        try w.print("    {s} = icmp eq {s}, {s}\n    brif {s}, {s}, {s}\n\n{s}:\n", .{ cnd, x, k, cnd, target, next, next });
    }
    try w.print("    jump {s}\n", .{dflt});
}

// ---------------------------------------------------------------------------------------------
// QBE IL (non-SSA input: block parameters become temporaries assigned on edges; QBE rebuilds SSA)

fn qbeCls(c: *const Ctx, ty: ids.TypeId) Error![]const u8 {
    return switch (c.td(ty)) {
        .bool, .i8, .i16, .i32 => "w",
        .i64, .isize, .ptr, .fnptr => "l",
        .f32 => "s",
        .f64 => "d",
        else => error.Unsupported,
    };
}

fn qbeTarget(c: *const Ctx) []const u8 {
    return switch (c.tgt.arch) {
        .aarch64 => if (c.tgt.os == .macos) "arm64_apple" else "arm64",
        else => if (c.tgt.os == .macos) "amd64_apple" else "amd64_sysv",
    };
}

const QFn = struct {
    c: *const Ctx,
    func: *const Function,
    vtext: [][]const u8,
    tmp: u32 = 0,
    starts: std.Io.Writer.Allocating, // allocs in @start
    tramps: std.Io.Writer.Allocating,
    uses_trap: bool = false,

    fn fresh(s: *QFn, prefix: []const u8) ![]const u8 {
        s.tmp += 1;
        return std.fmt.allocPrint(s.c.a, "{s}{d}", .{ prefix, s.tmp });
    }
    fn opnd(s: *QFn, o: Operand, ty: ids.TypeId) Error![]const u8 {
        const c = s.c;
        return switch (o) {
            .value => |v| s.vtext[v.toIndex().?],
            .literal => |l| switch (c.td(ty)) {
                .f64 => try std.fmt.allocPrint(c.a, "d_{e}", .{@as(f64, @bitCast(try floatBits(c, ty, l)))}),
                .f32 => try std.fmt.allocPrint(c.a, "s_{e}", .{@as(f32, @bitCast(@as(u32, @intCast(try floatBits(c, ty, l)))))}),
                else => blk: {
                    const bits = intBits(c, ty) orelse 64;
                    const u = wrapInt(litInt(l) orelse return error.Unsupported, bits);
                    // Canonical form of sub-word integers is zero-extended.
                    break :blk try std.fmt.allocPrint(c.a, "{d}", .{if (bits >= 64) @as(i64, @bitCast(u)) else @as(i64, @intCast(u))});
                },
            },
        };
    }
    /// Copies edge arguments into the target's parameter temporaries (via fresh temporaries, so
    /// a parameter used as another's argument is read before it is overwritten).
    fn edgeCopies(s: *QFn, w: *std.Io.Writer, edge: module_mod.Edge) Error!void {
        const c = s.c;
        const args = edge.args.slice(Operand, s.func.edge_arg_pool.items);
        const params = s.func.blocks.items[edge.target.toIndex().?].params.items;
        const tmps = try c.a.alloc([]const u8, args.len);
        for (args, 0..) |arg, i| {
            const ty = valTy(s.func, params[i]);
            tmps[i] = try s.fresh("%e");
            try w.print("    {s} ={s} copy {s}\n", .{ tmps[i], try qbeCls(c, ty), try s.opnd(arg, ty) });
        }
        for (params, 0..) |p, i| try w.print("    {s} ={s} copy {s}\n", .{ s.vtext[p.toIndex().?], try qbeCls(c, valTy(s.func, p)), tmps[i] });
    }
    /// Label for a conditional edge: the block itself, or a trampoline performing the copies.
    fn condEdge(s: *QFn, edge: module_mod.Edge) Error![]const u8 {
        const args = edge.args.slice(Operand, s.func.edge_arg_pool.items);
        const tl = try std.fmt.allocPrint(s.c.a, "@b{d}", .{edge.target.toIndex().?});
        if (args.len == 0) return tl;
        const t = try s.fresh("@t");
        try s.tramps.writer.print("{s}\n", .{t});
        try s.edgeCopies(&s.tramps.writer, edge);
        try s.tramps.writer.print("    jmp {s}\n", .{tl});
        return t;
    }
    fn trapIf(s: *QFn, w: *std.Io.Writer, cond: []const u8) !void {
        s.uses_trap = true;
        const k = try s.fresh("@k");
        try w.print("    jnz {s}, @trap, {s}\n{s}\n", .{ cond, k, k });
    }
    /// Sub-word canonicalization: masks a w result back to its zero-extended width.
    fn mask(s: *QFn, w: *std.Io.Writer, r: []const u8, ty: ids.TypeId) !void {
        const bits = intBits(s.c, ty) orelse return;
        if (bits == 8 or bits == 16) try w.print("    {s} =w and {s}, {d}\n", .{ r, r, (@as(u32, 1) << @intCast(bits)) - 1 });
    }
    /// Sign-extended copy of a canonical sub-word operand (or the operand itself).
    fn sext(s: *QFn, w: *std.Io.Writer, o: Operand, ty: ids.TypeId) Error![]const u8 {
        const bits = intBits(s.c, ty) orelse 64;
        const x = try s.opnd(o, ty);
        if (bits != 8 and bits != 16) return x;
        const t = try s.fresh("%x");
        try w.print("    {s} =w {s} {s}\n", .{ t, if (bits == 8) "extsb" else "extsh", x });
        return t;
    }
};

fn qbeModule(c: *const Ctx, w: *std.Io.Writer) Error!void {
    try w.print("# generated by Hadron bench-reference (M05P/P1.4) from runtime_suite.hir; qbe -t {s}\n", .{qbeTarget(c)});
    for (c.mod.globals.items, 0..) |*g, i| {
        if (!c.keep_gl[i]) continue;
        const d = try globalData(c, g);
        try w.print("{s}data ${s} = align {d} {{ ", .{ if (g.attrs.is_export) "export " else "", c.name(g.name), d.@"align" });
        if (d.bytes == null) {
            try w.print("z {d} }}\n", .{d.size});
            continue;
        }
        var pos: u64 = 0;
        var first = true;
        while (pos < d.size) {
            var rel: ?Reloc = null;
            for (d.relocs) |rl| {
                if (rl.off == pos) rel = rl;
            }
            if (!first) try w.writeAll(", ");
            first = false;
            if (rel) |rl| {
                try w.print("l ${s}", .{c.name(rl.sym)});
                pos += 8;
            } else {
                try w.print("b {d}", .{d.bytes.?[@intCast(pos)]});
                pos += 1;
            }
        }
        try w.writeAll(" }\n");
    }
    for (c.mod.functions.items, 0..) |*f, i| {
        if (!c.keep_fn[i]) continue;
        try qbeFunc(c, f, w);
    }
}

fn qbeFunc(c: *const Ctx, func: *const Function, w: *std.Io.Writer) Error!void {
    var s: QFn = .{
        .c = c,
        .func = func,
        .vtext = try c.a.alloc([]const u8, func.values.items.len),
        .starts = .init(c.a),
        .tramps = .init(c.a),
    };
    for (s.vtext, 0..) |*t, i| t.* = try std.fmt.allocPrint(c.a, "%v{d}", .{i});
    var body: std.Io.Writer.Allocating = .init(c.a);
    const bw = &body.writer;
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        try bw.print("@b{d}\n", .{bid.toIndex().?});
        for (blk.insts.items) |iid| {
            if (!func.insts.items[iid.toIndex().?].alive) continue;
            try qbeInst(&s, bw, iid);
        }
    }
    try w.print("\n{s}function ", .{if (func.attrs.is_export) "export " else ""});
    if (func.result_types.items.len > 0) try w.print("{s} ", .{try qbeCls(c, func.result_types.items[0])});
    try w.print("${s}(", .{c.name(func.name)});
    for (func.params.items, 0..) |p, i| try w.print("{s}{s} {s}", .{ if (i > 0) ", " else "", try qbeCls(c, valTy(func, p)), s.vtext[p.toIndex().?] });
    try w.print(") {{\n@start\n{s}    jmp @b{d}\n{s}{s}", .{ s.starts.written(), func.block_order.items[0].toIndex().?, body.written(), s.tramps.written() });
    if (s.uses_trap) try w.writeAll("@trap\n    hlt\n");
    try w.writeAll("}\n");
}

fn qbeInst(s: *QFn, w: *std.Io.Writer, iid: ids.InstId) Error!void {
    const c = s.c;
    const func = s.func;
    const inst = func.insts.items[iid.toIndex().?];
    const op = opcodes.fromId(inst.opcode).?;
    const ops = try opsOf(c.a, func, iid);
    const res = func.instResults(iid).?;
    const extra = func.instExtra(iid) orelse .none;
    const rty = res_ty(func, res, inst.ty);
    const r = if (res.len > 0) s.vtext[res[0].toIndex().?] else "";
    const cls = if (res.len > 0) try qbeCls(c, rty) else "";
    switch (op) {
        .const_op => try w.print("    {s} ={s} copy {s}\n", .{ r, cls, try s.opnd(ops[0], rty) }),
        .add, .sub, .mul, .bit_and, .bit_or, .bit_xor, .fadd, .fsub, .fmul, .fdiv => {
            const name = switch (op) {
                .add, .fadd => "add",
                .sub, .fsub => "sub",
                .mul, .fmul => "mul",
                .fdiv => "div",
                .bit_and => "and",
                .bit_or => "or",
                else => "xor",
            };
            try w.print("    {s} ={s} {s} {s}, {s}\n", .{ r, cls, name, try s.opnd(ops[0], rty), try s.opnd(ops[1], rty) });
            if (op == .add or op == .sub or op == .mul) try s.mask(w, r, rty);
        },
        .shl, .lshr, .ashr => {
            const bits = intBits(c, rty).?;
            const amt = try s.opnd(ops[1], rty);
            if (ops[1] == .value) {
                const cnd = try s.fresh("%c");
                try w.print("    {s} =w cuge{s} {s}, {d}\n", .{ cnd, cls, amt, bits });
                try s.trapIf(w, cnd);
            }
            const x = if (op == .ashr) try s.sext(w, ops[0], rty) else try s.opnd(ops[0], rty);
            try w.print("    {s} ={s} {s} {s}, {s}\n", .{ r, cls, switch (op) {
                .shl => "shl",
                .lshr => "shr",
                else => "sar",
            }, x, amt });
            if (op != .lshr) try s.mask(w, r, rty);
        },
        .rotl, .rotr => {
            // QBE has no rotate: (x << k) | (x >> ((W - k) & (W - 1))) with k = amount & (W - 1).
            const bits = intBits(c, rty).?;
            const x = try s.opnd(ops[0], rty);
            const k = try s.fresh("%r");
            const k2 = try s.fresh("%r");
            const lo = try s.fresh("%r");
            const hi = try s.fresh("%r");
            try w.print("    {s} ={s} and {s}, {d}\n    {s} ={s} sub {d}, {s}\n    {s} ={s} and {s}, {d}\n", .{ k, cls, try s.opnd(ops[1], rty), bits - 1, k2, cls, bits, k, k2, cls, k2, bits - 1 });
            const lk = if (op == .rotl) k else k2;
            const rk = if (op == .rotl) k2 else k;
            try w.print("    {s} ={s} shl {s}, {s}\n    {s} ={s} shr {s}, {s}\n    {s} ={s} or {s}, {s}\n", .{ lo, cls, x, lk, hi, cls, x, rk, r, cls, lo, hi });
            try s.mask(w, r, rty);
        },
        .sdiv, .srem, .udiv, .urem => {
            const bits = intBits(c, rty).?;
            const b_lit: ?i128 = if (ops[1] == .literal) litInt(ops[1].literal) else null;
            const signed = op == .sdiv or op == .srem;
            const a = if (signed) try s.sext(w, ops[0], rty) else try s.opnd(ops[0], rty);
            const b = if (signed) try s.sext(w, ops[1], rty) else try s.opnd(ops[1], rty);
            if (b_lit == null or b_lit.? == 0) {
                const cnd = try s.fresh("%c");
                try w.print("    {s} =w ceq{s} {s}, 0\n", .{ cnd, cls, b });
                try s.trapIf(w, cnd);
            }
            if (signed and (b_lit == null or b_lit.? == -1)) {
                const c1 = try s.fresh("%c");
                const c2 = try s.fresh("%c");
                const c3 = try s.fresh("%c");
                try w.print("    {s} =w ceq{s} {s}, {d}\n    {s} =w ceq{s} {s}, -1\n    {s} =w and {s}, {s}\n", .{ c1, cls, a, signedMin(bits), c2, cls, b, c3, c1, c2 });
                try s.trapIf(w, c3);
            }
            try w.print("    {s} ={s} {s} {s}, {s}\n", .{ r, cls, switch (op) {
                .sdiv => "div",
                .srem => "rem",
                .udiv => "udiv",
                else => "urem",
            }, a, b });
            if (signed) try s.mask(w, r, rty);
        },
        .fneg => try w.print("    {s} ={s} neg {s}\n", .{ r, cls, try s.opnd(ops[0], rty) }),
        .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => {
            const oty = operandTy(func, ops, 0, rty);
            const signed = switch (op) {
                .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge => true,
                else => false,
            };
            const a = if (signed) try s.sext(w, ops[0], oty) else try s.opnd(ops[0], oty);
            const b = if (signed) try s.sext(w, ops[1], oty) else try s.opnd(ops[1], oty);
            try w.print("    {s} =w c{s}{s} {s}, {s}\n", .{ r, @tagName(op)[5..], try qbeCls(c, oty), a, b });
        },
        .fcmp_oeq, .fcmp_olt, .fcmp_ole, .fcmp_ogt, .fcmp_oge => {
            const oty = operandTy(func, ops, 0, rty);
            try w.print("    {s} =w c{s}{s} {s}, {s}\n", .{ r, @tagName(op)[6..], try qbeCls(c, oty), try s.opnd(ops[0], oty), try s.opnd(ops[1], oty) });
        },
        .select => {
            // QBE has no select: a diamond assigning the result temporary.
            const a = try s.opnd(ops[1], rty);
            const b = try s.opnd(ops[2], rty);
            const t = try s.fresh("@s");
            const j = try s.fresh("@s");
            try w.print("    {s} ={s} copy {s}\n    jnz {s}, {s}, {s}\n{s}\n    {s} ={s} copy {s}\n{s}\n", .{ r, cls, b, try s.opnd(ops[0], types.TypePool.isize_id), t, j, t, r, cls, a, j });
        },
        .zext, .sext, .trunc => {
            const sty = valTy(func, ops[0].value);
            const sb = intBits(c, sty).?;
            const db = intBits(c, rty).?;
            const x = s.vtext[ops[0].value.toIndex().?];
            if (op == .trunc) {
                try w.print("    {s} ={s} copy {s}\n", .{ r, cls, x });
                try s.mask(w, r, rty);
            } else if (op == .zext) {
                // Canonical sub-word values are already zero-extended.
                try w.print("    {s} ={s} {s} {s}\n", .{ r, cls, if (db == 64 and sb <= 32) "extuw" else "copy", x });
            } else {
                const ext = switch (sb) {
                    8 => "extsb",
                    16 => "extsh",
                    32 => if (db == 64) "extsw" else "copy",
                    else => "copy",
                };
                try w.print("    {s} ={s} {s} {s}\n", .{ r, cls, ext, x });
                try s.mask(w, r, rty);
            }
        },
        .bitcast => try w.print("    {s} ={s} cast {s}\n", .{ r, cls, s.vtext[ops[0].value.toIndex().?] }),
        .sitofp, .uitofp => {
            const sty = valTy(func, ops[0].value);
            const sb = intBits(c, sty).?;
            const x = if (op == .sitofp) try s.sext(w, ops[0], sty) else s.vtext[ops[0].value.toIndex().?];
            try w.print("    {s} ={s} {s}{s}tof {s}\n", .{ r, cls, if (op == .sitofp) "s" else "u", if (sb == 64) "l" else "w", x });
        },
        .ptrindex => {
            const st = try c.stride(inst.ty);
            const p = try s.opnd(ops[0], rty);
            if (ops[1] == .literal) {
                try w.print("    {s} =l add {s}, {d}\n", .{ r, p, litInt(ops[1].literal).? * st });
            } else {
                const o = try s.fresh("%o");
                try w.print("    {s} =l mul {s}, {d}\n    {s} =l add {s}, {s}\n", .{ o, s.vtext[ops[1].value.toIndex().?], st, r, p, o });
            }
        },
        .fieldaddr => {
            const fo = layout.fieldOffset(c.tgt, &c.mod.types, inst.ty, extra.field_index) catch return error.LayoutFailed;
            try w.print("    {s} =l add {s}, {d}\n", .{ r, try s.opnd(ops[0], rty), fo });
        },
        .load => {
            const name = switch (c.td(rty)) {
                .bool, .i8 => "loadub",
                .i16 => "loaduh",
                .i32 => "loadw",
                .f32 => "loads",
                .f64 => "loadd",
                else => "loadl",
            };
            try w.print("    {s} ={s} {s} {s}\n", .{ r, cls, name, try s.opnd(ops[0], rty) });
        },
        .store => {
            const vty = valTy(func, ops[1].value);
            const name = switch (c.td(vty)) {
                .bool, .i8 => "storeb",
                .i16 => "storeh",
                .i32 => "storew",
                .f32 => "stores",
                .f64 => "stored",
                else => "storel",
            };
            try w.print("    {s} {s}, {s}\n", .{ name, s.vtext[ops[1].value.toIndex().?], try s.opnd(ops[0], rty) });
        },
        .stackalloc => {
            const st = try c.stride(inst.ty);
            const n: u64 = @intCast(litInt(ops[0].literal).?);
            const al = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null) extra.mem_attrs.align_bytes.? else (try c.layoutOf(inst.ty)).@"align";
            if (al > 16) return error.Unsupported;
            try s.starts.writer.print("    {s} =l alloc{d} {d}\n", .{ r, @max(al, 4), st * n });
        },
        .addr => try w.print("    {s} =l copy ${s}\n", .{ r, c.name(extra.symbol) }),
        .call, .call_indirect => {
            var param_tys: []const ids.TypeId = undefined;
            var args = ops;
            var callee: []const u8 = undefined;
            if (op == .call) {
                const cf = &c.mod.functions.items[c.funcBySym(extra.symbol).?];
                const pt = try c.a.alloc(ids.TypeId, cf.params.items.len);
                for (cf.params.items, 0..) |p, i| pt[i] = valTy(cf, p);
                param_tys = pt;
                callee = try std.fmt.allocPrint(c.a, "${s}", .{c.name(extra.symbol)});
            } else {
                param_tys = c.mod.types.listSlice(c.td(valTy(func, ops[0].value)).fnptr.params);
                callee = s.vtext[ops[0].value.toIndex().?];
                args = ops[1..];
            }
            for (param_tys) |pt| if ((intBits(c, pt) orelse 64) < 32) return error.Unsupported;
            try w.writeAll("    ");
            if (res.len > 0) try w.print("{s} ={s} ", .{ r, cls });
            try w.print("call {s}(", .{callee});
            for (args, 0..) |arg, i| try w.print("{s}{s} {s}", .{ if (i > 0) ", " else "", try qbeCls(c, param_tys[i]), try s.opnd(arg, param_tys[i]) });
            try w.writeAll(")\n");
        },
        .jump => {
            try s.edgeCopies(w, extra.jump);
            try w.print("    jmp @b{d}\n", .{extra.jump.target.toIndex().?});
        },
        .branch => {
            const t = try s.condEdge(extra.branch.then_edge);
            const e = try s.condEdge(extra.branch.else_edge);
            try w.print("    jnz {s}, {s}, {s}\n", .{ try s.opnd(ops[0], types.TypePool.isize_id), t, e });
        },
        .switch_term => {
            const sty = valTy(func, ops[0].value);
            const sc = try qbeCls(c, sty);
            const x = s.vtext[ops[0].value.toIndex().?];
            for (extra.switch_data.cases.slice(module_mod.SwitchCase, func.switch_cases.items)) |cs| {
                const cnd = try s.fresh("%c");
                const next = try s.fresh("@n");
                const target = try s.condEdge(cs.edge);
                try w.print("    {s} =w ceq{s} {s}, {d}\n    jnz {s}, {s}, {s}\n{s}\n", .{ cnd, sc, x, wrapInt(litInt(cs.value).?, intBits(c, sty).?), cnd, target, next, next });
            }
            try s.edgeCopies(w, extra.switch_data.default_edge);
            try w.print("    jmp @b{d}\n", .{extra.switch_data.default_edge.target.toIndex().?});
        },
        .ret => {
            if (ops.len == 0) try w.writeAll("    ret\n") else try w.print("    ret {s}\n", .{try s.opnd(ops[0], func.result_types.items[0])});
        },
        else => return error.Unsupported,
    }
}

// ---------------------------------------------------------------------------------------------
// Tests (syntax and execution are validated end to end by `bench-reference`, which compiles the
// exported text with the real tools and checks every kernel against the C reference).

const TestModule = struct {
    ctx: hadron.context.Context,
    diags: hadron.diag.DiagnosticBag,
    mod: Module,

    fn init(self: *TestModule, src: []const u8) !void {
        self.ctx = hadron.context.Context.init(std.testing.allocator, .{});
        self.diags = hadron.diag.DiagnosticBag.init(std.testing.allocator, 16);
        self.mod = try hadron.hir.parser.parse(&self.ctx, src, &self.diags);
        try hadron.hir.verifier.verify(&self.mod, &self.diags, .{});
    }
    fn deinit(self: *TestModule) void {
        self.mod.deinit();
        self.diags.deinit();
        self.ctx.deinit() catch unreachable;
    }
};

fn expectOmitted(r: Result, name: []const u8, reason_part: []const u8) !void {
    for (r.omitted) |o| if (std.mem.eql(u8, o.name, name)) {
        try std.testing.expect(std.mem.indexOf(u8, o.reason, reason_part) != null);
        return;
    };
    return error.TestExpectedOmission;
}

test "P1.4 exporter: whole runtime suite, per-backend omissions with reasons" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var tm: TestModule = undefined;
    try tm.init(@embedFile("runtime_suite.hir"));
    defer tm.deinit();
    for ([_]Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux }) |t| {
        const ll = try exportModule(arena.allocator(), &tm.mod, t, .llvm);
        const cl = try exportModule(arena.allocator(), &tm.mod, t, .clif);
        const qb = try exportModule(arena.allocator(), &tm.mod, t, .qbe);
        // M05P/P4.2 `h_range_f32` uses HIR fmin/fmax (canonical-NaN, -0 < +0 semantics), which no
        // reference backend is given: omitted everywhere, with the opcode as the reason.
        try std.testing.expectEqual(@as(usize, 1), ll.omitted.len);
        try std.testing.expectEqual(@as(usize, 1), cl.omitted.len);
        try expectOmitted(ll, "h_range_f32", "fmin");
        try expectOmitted(cl, "h_range_f32", "fmin");
        try std.testing.expectEqual(@as(usize, 5), qb.omitted.len);
        try expectOmitted(qb, "h_range_f32", "fmin");
        try expectOmitted(qb, "h_bitcount", "bit-count");
        try expectOmitted(qb, "h_bitrev", "bit-count");
        try expectOmitted(qb, "h_dist", "sqrt");
        try expectOmitted(qb, "h_vec4", "type");
        // Every exported function and the readonly function-pointer table appear in the CLIF manifest
        // (M05P/P4.4 added `h_shiftmix`, `h_clampsel` and `h_condsum`, exported by every backend).
        try std.testing.expectEqual(@as(usize, 50), std.mem.count(u8, cl.manifest, "func ") - std.mem.count(u8, cl.manifest, " func "));
        try std.testing.expectEqual(@as(usize, 4), std.mem.count(u8, cl.manifest, "reloc 0 "));
        // Determinism: identical input, identical output.
        const ll2 = try exportModule(arena.allocator(), &tm.mod, t, .llvm);
        try std.testing.expectEqualStrings(ll.text, ll2.text);
    }
}

test "P6.0b exporter: scalar neg/not/booltoint/ptradd/ptrcmp/saturating forms; CLIF omits 64-bit signed saturation" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var tm: TestModule = undefined;
    try tm.init(
        \\hir 0.1
        \\module @p60b_forms
        \\func @s64(%a: i64, %b: i64) -> i64 [export] {
        \\entry:
        \\    %r = add.saturating.s %a, %b
        \\    ret %r
        \\}
        \\func @s32(%a: i32, %b: i32) -> i32 [export] {
        \\entry:
        \\    %r = sub.saturating.s %a, %b
        \\    %n = neg %r
        \\    %m = not %n
        \\    ret %m
        \\}
        \\func @u16(%a: i16, %b: i16) -> i16 [export] {
        \\entry:
        \\    %r = sub.saturating.u %a, %b
        \\    ret %r
        \\}
        \\func @pa(%p: ptr, %o: isize, %q: ptr) -> i32 [export] {
        \\entry:
        \\    %x = ptradd %p, %o
        \\    %e = ptrcmp.eq %x, %q
        \\    %r = booltoint.i32 %e
        \\    ret %r
        \\}
    );
    defer tm.deinit();
    const cl = try exportModule(arena.allocator(), &tm.mod, .x86_64_linux, .clif);
    try std.testing.expectEqual(@as(usize, 1), cl.omitted.len);
    try expectOmitted(cl, "s64", "64-bit signed saturating");
    for ([_][]const u8{ "smax", "smin", "ineg", "bnot", "uextend.i32", "icmp eq", "icmp ult" }) |needle| {
        if (std.mem.indexOf(u8, cl.text, needle) == null) {
            std.debug.print("CLIF lacks {s}\n{s}\n", .{ needle, cl.text });
            return error.TestUnexpectedResult;
        }
    }
    const ll = try exportModule(arena.allocator(), &tm.mod, .x86_64_linux, .llvm);
    try std.testing.expectEqual(@as(usize, 0), ll.omitted.len);
    for ([_][]const u8{ "@llvm.sadd.sat.i64", "@llvm.ssub.sat.i32", "@llvm.usub.sat.i16", "sub i32 0,", "xor i32 ", "zext i1 ", "icmp eq ptr", "getelementptr i8, ptr" }) |needle| {
        if (std.mem.indexOf(u8, ll.text, needle) == null) {
            std.debug.print("LLVM IR lacks {s}\n{s}\n", .{ needle, ll.text });
            return error.TestUnexpectedResult;
        }
    }
    const qb = try exportModule(arena.allocator(), &tm.mod, .x86_64_linux, .qbe);
    try std.testing.expectEqual(@as(usize, 4), qb.omitted.len);
}

/// P6.0b: `error.HeldoutSealBroken` unless every file's SHA-256 equals its manifest entry.
fn checkSeal(contents: []const []const u8, manifest: []const []const u8, names: []const []const u8) !void {
    if (contents.len != manifest.len or contents.len != names.len) return error.HeldoutSealBroken;
    for (contents, manifest, names) |data, want, name| {
        var d: [32]u8 = undefined;
        std.crypto.hash.sha2.Sha256.hash(data, &d, .{});
        const got = std.fmt.bytesToHex(d, .lower);
        if (!std.mem.eql(u8, &got, want)) {
            std.debug.print("held-out file {s} changed: sha256 {s}, manifest {s} (bump the held-out version deliberately)\n", .{ name, &got, want });
            return error.HeldoutSealBroken;
        }
    }
}

test "P6.0b held-out seal: files match the frozen SHA-256 manifest; a changed file breaks it" {
    const suites = @import("suites.zig");
    const contents = [_][]const u8{ @embedFile("heldout/suite.hir"), @embedFile("heldout/ref.c"), @embedFile("heldout/cases.h") };
    try checkSeal(&contents, &suites.heldout_sha256, &suites.heldout_files);
    var edited = contents;
    edited[1] = "/* edited */";
    try std.testing.expectError(error.HeldoutSealBroken, checkSeal(&edited, &suites.heldout_sha256, &suites.heldout_files));
    try std.testing.expectError(error.HeldoutSealBroken, checkSeal(contents[0..2], &suites.heldout_sha256, &suites.heldout_files));
}

test "P6.0b exporter: held-out set exports whole to LLVM IR and CLIF; QBE omissions with reasons" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    var tm: TestModule = undefined;
    try tm.init(@embedFile("heldout/suite.hir"));
    defer tm.deinit();
    for ([_]Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux }) |t| {
        const ll = try exportModule(arena.allocator(), &tm.mod, t, .llvm);
        const cl = try exportModule(arena.allocator(), &tm.mod, t, .clif);
        const qb = try exportModule(arena.allocator(), &tm.mod, t, .qbe);
        try std.testing.expectEqual(@as(usize, 0), ll.omitted.len);
        try std.testing.expectEqual(@as(usize, 0), cl.omitted.len);
        // QBE (optional third reference): no saturating/neg/not/booltoint/ptradd/ptrcmp forms, no
        // sqrt, no bit counts, no sub-word parameters, no i128; callers of omitted functions go
        // with them.
        try std.testing.expectEqual(@as(usize, 21), qb.omitted.len);
        try expectOmitted(qb, "h_mul128", "value type");
        try expectOmitted(qb, "h_bigmul", "value type");
        try expectOmitted(qb, "h_satblend", "add_saturating_u");
        try expectOmitted(qb, "h_dot16", "add_saturating_s");
        try expectOmitted(qb, "h_crc32", "neg");
        try expectOmitted(qb, "h_sha256", "bit_not");
        try expectOmitted(qb, "h_ufind", "booltoint");
        try expectOmitted(qb, "h_spmv", "ptradd");
        try expectOmitted(qb, "h_msort", "ptrcmp_eq");
        try expectOmitted(qb, "h_nbody", "sqrt");
        try expectOmitted(qb, "h_nfa", "bit-count");
        try expectOmitted(qb, "nw_a", "sub-word");
        try expectOmitted(qb, "h_narrowabi", "references omitted");
        try expectOmitted(qb, "h_smallcalls", "references omitted");
        // Saturating forms: LLVM intrinsics; CLIF expansions (no scalar saturating instructions).
        try std.testing.expect(std.mem.indexOf(u8, ll.text, "@llvm.uadd.sat.i8") != null);
        try std.testing.expect(std.mem.indexOf(u8, ll.text, "@llvm.sadd.sat.i16") != null);
        try std.testing.expect(std.mem.indexOf(u8, cl.text, "smax") != null);
        // Native i128 (h_mul128 / h_bigmul): LLVM i128, CLIF i128 with iconcat constants.
        try std.testing.expect(std.mem.indexOf(u8, ll.text, "mul i128") != null);
        try std.testing.expect(std.mem.indexOf(u8, cl.text, "imul ") != null and std.mem.indexOf(u8, cl.text, "uextend.i128") != null);
        const ll2 = try exportModule(arena.allocator(), &tm.mod, t, .llvm);
        try std.testing.expectEqualStrings(ll.text, ll2.text);
    }
}

test "P1.4 exporter: HIR traps stay explicit; omission propagates to callers" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var tm: TestModule = undefined;
    try tm.init(
        \\hir 0.1
        \\module @t
        \\func @k(%x: i64, %s: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %a = shl %x, %s
        \\    %b = srem %a, %s
        \\    %c = rotl %b, %s
        \\    ret %c
        \\}
        \\func @pc(%x: i64) -> i64 [cc(c)] {
        \\entry:
        \\    %p = popcnt %x
        \\    ret %p
        \\}
        \\func @user(%x: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %r = call @pc(%x)
        \\    ret %r
        \\}
    );
    defer tm.deinit();
    const t: Target = .x86_64_linux;
    const ll = try exportModule(a, &tm.mod, t, .llvm);
    // Shift amount >= 64 and srem zero divisor / MIN % -1 trap; rotl keeps modulo semantics.
    try std.testing.expect(std.mem.indexOf(u8, ll.text, "icmp uge i64 %v1, 64") != null);
    try std.testing.expect(std.mem.indexOf(u8, ll.text, "icmp eq i64 %v1, 0") != null);
    try std.testing.expect(std.mem.indexOf(u8, ll.text, "-9223372036854775808") != null);
    try std.testing.expect(std.mem.indexOf(u8, ll.text, "call void @llvm.trap()") != null);
    try std.testing.expect(std.mem.indexOf(u8, ll.text, "@llvm.fshl.i64") != null);
    try std.testing.expect(std.mem.indexOf(u8, ll.text, "nsw") == null and std.mem.indexOf(u8, ll.text, "inbounds") == null);
    const cl = try exportModule(a, &tm.mod, t, .clif);
    // Cranelift masks shift amounts and returns 0 for MIN % -1: both checks are explicit.
    try std.testing.expectEqual(@as(usize, 2), std.mem.count(u8, cl.text, "trapnz"));
    try std.testing.expect(std.mem.indexOf(u8, cl.text, "rotl") != null);
    const qb = try exportModule(a, &tm.mod, t, .qbe);
    try std.testing.expect(std.mem.indexOf(u8, qb.text, "hlt") != null);
    try expectOmitted(qb, "pc", "bit-count");
    try expectOmitted(qb, "user", "references omitted @pc");
    try std.testing.expect(std.mem.indexOf(u8, qb.text, "$user") == null);
    try std.testing.expect(std.mem.indexOf(u8, qb.text, "export function l $k(") != null);
}
