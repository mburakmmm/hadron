const std = @import("std");
const ids = @import("../core/ids.zig");
const limits_mod = @import("../core/limits.zig");

/// Memory address space for HIR data pointers.
pub const AddressSpace = enum(u16) {
    host = 0,
    global = 1,
    shared = 2,
    constant = 3,
    private = 4,
    generic = 5,
    _,
};

/// Function calling convention encoded in function declarations and fnptr types.
pub const CallingConv = enum(u8) {
    internal = 0,
    c = 1,
    fast = 2,
    tail = 3,
    gpu_kernel = 4,
};

/// Optional narrow-integer (`i8`/`i16`) ABI extension attribute on function/fnptr parameters and results.
pub const AbiExt = enum(u8) {
    none = 0,
    signext = 1,
    zeroext = 2,
    /// The rest is not part of the text: `opt/aggregates.zig` marks the pieces of a struct passed by
    /// value. `part` starts a struct whose pieces (`part_next`) get registers together or none.
    part = 3,
    part_next = 4,
    /// Always in the stack area of the arguments.
    on_stack = 5,
    /// Address for a result that is returned in memory.
    result_ptr = 6,
    /// `part` and `on_stack` for a value aligned to 16 bytes: an even AArch64 register, a stack slot
    /// at a multiple of 16.
    part16 = 7,
    on_stack16 = 8,

    pub fn isPlacement(e: AbiExt) bool {
        return @backingInt(e) >= @backingInt(AbiExt.part);
    }
};

pub fn hasNonDefaultExt(exts: []const AbiExt) bool {
    for (exts) |e| {
        if (e != .none) return true;
    }
    return false;
}

pub fn normalizeExtSlice(exts: []const AbiExt) []const AbiExt {
    return if (hasNonDefaultExt(exts)) exts else &.{};
}

pub fn extAtSlice(exts: []const AbiExt, idx: usize) AbiExt {
    return if (idx < exts.len) exts[idx] else .none;
}

pub const TypeError = limits_mod.LimitError || error{
    InvalidType,
    ZeroLaneVector,
    InvalidVectorElement,
    VoidNotAllowed,
    IdOverflow,
    OutOfMemory,
};

/// Structural representation of an interned HIR type.
pub const TypeData = union(enum) {
    void,
    bool,
    i8,
    i16,
    i32,
    i64,
    i128,
    isize,
    f16,
    bf16,
    f32,
    f64,
    f128,
    ptr: AddressSpace,
    vec: struct {
        lanes: u32,
        elem: ids.TypeId,
    },
    svec: struct {
        lanes: u32,
        elem: ids.TypeId,
    },
    array: struct {
        len: u64,
        elem: ids.TypeId,
    },
    struct_type: struct {
        fields: ids.IndexSpan,
        packed_layout: bool,
    },
    fnptr: struct {
        params: ids.IndexSpan,
        results: ids.IndexSpan,
        param_exts: ids.IndexSpan = .empty,
        result_exts: ids.IndexSpan = .empty,
        cc: CallingConv,
        /// `...` after the parameters. A call lists the types of its further arguments in `Inst.ty`.
        variadic: bool = false,
    },
};

const LookupKey = union(enum) {
    ptr: AddressSpace,
    vec: struct {
        lanes: u32,
        elem: ids.TypeId,
    },
    svec: struct {
        lanes: u32,
        elem: ids.TypeId,
    },
    array: struct {
        len: u64,
        elem: ids.TypeId,
    },
    struct_type: struct {
        fields: []const ids.TypeId,
        packed_layout: bool,
    },
    fnptr: struct {
        params: []const ids.TypeId,
        results: []const ids.TypeId,
        param_exts: []const AbiExt = &.{},
        result_exts: []const AbiExt = &.{},
        cc: CallingConv,
        variadic: bool = false,
    },
};

fn hashTypeKey(key: LookupKey) u64 {
    var hasher = std.hash.Wyhash.init(0);
    const tag: u8 = switch (key) {
        .ptr => 1,
        .vec => 2,
        .svec => 3,
        .array => 4,
        .struct_type => 5,
        .fnptr => 6,
    };
    hasher.update(&.{tag});
    switch (key) {
        .ptr => |as| hasher.update(std.mem.asBytes(&@backingInt(as))),
        .vec => |v| {
            hasher.update(std.mem.asBytes(&v.lanes));
            const elem_raw = v.elem.raw();
            hasher.update(std.mem.asBytes(&elem_raw));
        },
        .svec => |v| {
            hasher.update(std.mem.asBytes(&v.lanes));
            const elem_raw = v.elem.raw();
            hasher.update(std.mem.asBytes(&elem_raw));
        },
        .array => |a| {
            hasher.update(std.mem.asBytes(&a.len));
            const elem_raw = a.elem.raw();
            hasher.update(std.mem.asBytes(&elem_raw));
        },
        .struct_type => |s| {
            const packed_byte: u8 = if (s.packed_layout) 1 else 0;
            hasher.update(&.{packed_byte});
            const len_u32: u32 = @intCast(s.fields.len);
            hasher.update(std.mem.asBytes(&len_u32));
            for (s.fields) |field_id| {
                const raw = field_id.raw();
                hasher.update(std.mem.asBytes(&raw));
            }
        },
        .fnptr => |f| {
            hasher.update(&.{ @backingInt(f.cc), @intFromBool(f.variadic) });
            const params_len: u32 = @intCast(f.params.len);
            const results_len: u32 = @intCast(f.results.len);
            hasher.update(std.mem.asBytes(&params_len));
            for (f.params) |p| {
                const raw = p.raw();
                hasher.update(std.mem.asBytes(&raw));
            }
            hasher.update(std.mem.asBytes(&results_len));
            for (f.results) |r| {
                const raw = r.raw();
                hasher.update(std.mem.asBytes(&raw));
            }
            const pe = normalizeExtSlice(f.param_exts);
            if (pe.len > 0) {
                hasher.update(&.{1});
                for (0..f.params.len) |i| {
                    hasher.update(&.{@backingInt(extAtSlice(pe, i))});
                }
            } else {
                hasher.update(&.{0});
            }
            const re = normalizeExtSlice(f.result_exts);
            if (re.len > 0) {
                hasher.update(&.{1});
                for (0..f.results.len) |i| {
                    hasher.update(&.{@backingInt(extAtSlice(re, i))});
                }
            } else {
                hasher.update(&.{0});
            }
        },
    }
    return hasher.final();
}

fn typeDataToLookupKey(data: TypeData, type_lists: []const ids.TypeId, ext_lists: []const AbiExt) ?LookupKey {
    return switch (data) {
        .ptr => |as| .{ .ptr = as },
        .vec => |v| .{ .vec = .{ .lanes = v.lanes, .elem = v.elem } },
        .svec => |v| .{ .svec = .{ .lanes = v.lanes, .elem = v.elem } },
        .array => |a| .{ .array = .{ .len = a.len, .elem = a.elem } },
        .struct_type => |s| .{
            .struct_type = .{
                .fields = s.fields.slice(ids.TypeId, type_lists),
                .packed_layout = s.packed_layout,
            },
        },
        .fnptr => |f| .{
            .fnptr = .{
                .params = f.params.slice(ids.TypeId, type_lists),
                .results = f.results.slice(ids.TypeId, type_lists),
                .param_exts = f.param_exts.slice(AbiExt, ext_lists),
                .result_exts = f.result_exts.slice(AbiExt, ext_lists),
                .cc = f.cc,
                .variadic = f.variadic,
            },
        },
        else => null,
    };
}

fn lookupKeyEql(a: LookupKey, b: LookupKey) bool {
    const Tag = std.meta.Tag(LookupKey);
    if (@as(Tag, a) != @as(Tag, b)) return false;
    return switch (a) {
        .ptr => |as| as == b.ptr,
        .vec => |v| v.lanes == b.vec.lanes and ids.TypeId.eql(v.elem, b.vec.elem),
        .svec => |v| v.lanes == b.svec.lanes and ids.TypeId.eql(v.elem, b.svec.elem),
        .array => |arr| arr.len == b.array.len and ids.TypeId.eql(arr.elem, b.array.elem),
        .struct_type => |s| {
            if (s.packed_layout != b.struct_type.packed_layout) return false;
            if (s.fields.len != b.struct_type.fields.len) return false;
            for (s.fields, b.struct_type.fields) |fa, fb| {
                if (!ids.TypeId.eql(fa, fb)) return false;
            }
            return true;
        },
        .fnptr => |f| {
            if (f.cc != b.fnptr.cc or f.variadic != b.fnptr.variadic) return false;
            if (f.params.len != b.fnptr.params.len or f.results.len != b.fnptr.results.len) return false;
            for (f.params, b.fnptr.params) |pa, pb| {
                if (!ids.TypeId.eql(pa, pb)) return false;
            }
            for (f.results, b.fnptr.results) |ra, rb| {
                if (!ids.TypeId.eql(ra, rb)) return false;
            }
            for (0..f.params.len) |i| {
                if (extAtSlice(f.param_exts, i) != extAtSlice(b.fnptr.param_exts, i)) return false;
            }
            for (0..f.results.len) |i| {
                if (extAtSlice(f.result_exts, i) != extAtSlice(b.fnptr.result_exts, i)) return false;
            }
            return true;
        },
    };
}

const StoredContext = struct {
    types: []const TypeData,
    type_lists: []const ids.TypeId,
    ext_lists: []const AbiExt,

    pub fn hash(self: StoredContext, id: ids.TypeId) u64 {
        const idx = id.toIndex().?;
        const key = typeDataToLookupKey(self.types[idx], self.type_lists, self.ext_lists).?;
        return hashTypeKey(key);
    }

    pub fn eql(self: StoredContext, a: ids.TypeId, b: ids.TypeId) bool {
        if (ids.TypeId.eql(a, b)) return true;
        const ka = typeDataToLookupKey(self.types[a.toIndex().?], self.type_lists, self.ext_lists).?;
        const kb = typeDataToLookupKey(self.types[b.toIndex().?], self.type_lists, self.ext_lists).?;
        return lookupKeyEql(ka, kb);
    }
};

const LookupContext = struct {
    types: []const TypeData,
    type_lists: []const ids.TypeId,
    ext_lists: []const AbiExt,

    pub fn hash(_: LookupContext, key: LookupKey) u64 {
        return hashTypeKey(key);
    }

    pub fn eql(self: LookupContext, key: LookupKey, stored_id: ids.TypeId) bool {
        const kb = typeDataToLookupKey(self.types[stored_id.toIndex().?], self.type_lists, self.ext_lists).?;
        return lookupKeyEql(key, kb);
    }
};

const DedupMap = std.HashMapUnmanaged(ids.TypeId, void, StoredContext, std.hash_map.default_max_load_percentage);

/// Module-owned immutable interned type pool.
pub const TypePool = struct {
    allocator: std.mem.Allocator,
    limits: limits_mod.ResourceLimits,
    limit_hit: ?limits_mod.Limit = null,
    types: std.ArrayList(TypeData) = .empty,
    type_lists: std.ArrayList(ids.TypeId) = .empty,
    ext_lists: std.ArrayList(AbiExt) = .empty,
    dedup_map: DedupMap = .empty,

    // Fixed primitive TypeIds pre-interned during `init`.
    pub const void_id: ids.TypeId = @fromBackingInt(@intCast(0));
    pub const bool_id: ids.TypeId = @fromBackingInt(@intCast(1));
    pub const i8_id: ids.TypeId = @fromBackingInt(@intCast(2));
    pub const i16_id: ids.TypeId = @fromBackingInt(@intCast(3));
    pub const i32_id: ids.TypeId = @fromBackingInt(@intCast(4));
    pub const i64_id: ids.TypeId = @fromBackingInt(@intCast(5));
    pub const i128_id: ids.TypeId = @fromBackingInt(@intCast(6));
    pub const isize_id: ids.TypeId = @fromBackingInt(@intCast(7));
    pub const f16_id: ids.TypeId = @fromBackingInt(@intCast(8));
    pub const bf16_id: ids.TypeId = @fromBackingInt(@intCast(9));
    pub const f32_id: ids.TypeId = @fromBackingInt(@intCast(10));
    pub const f64_id: ids.TypeId = @fromBackingInt(@intCast(11));
    pub const f128_id: ids.TypeId = @fromBackingInt(@intCast(12));
    pub const ptr_host_id: ids.TypeId = @fromBackingInt(@intCast(13));

    const primitive_types = [_]TypeData{
        .void,
        .bool,
        .i8,
        .i16,
        .i32,
        .i64,
        .i128,
        .isize,
        .f16,
        .bf16,
        .f32,
        .f64,
        .f128,
    };

    pub fn init(allocator: std.mem.Allocator, limits: limits_mod.ResourceLimits) TypeError!TypePool {
        var pool: TypePool = .{
            .allocator = allocator,
            .limits = limits,
        };
        errdefer pool.deinit();

        for (primitive_types) |prim| {
            try limits_mod.ResourceLimits.checkCount(pool.types.items.len, limits.max_types);
            _ = try ids.TypeId.fromIndex(pool.types.items.len);
            try pool.types.append(allocator, prim);
        }
        _ = try pool.internPtr(.host);
        return pool;
    }

    pub fn deinit(self: *TypePool) void {
        self.dedup_map.deinit(self.allocator);
        self.ext_lists.deinit(self.allocator);
        self.type_lists.deinit(self.allocator);
        self.types.deinit(self.allocator);
    }

    pub fn count(self: *const TypePool) usize {
        return self.types.items.len;
    }

    pub fn get(self: *const TypePool, id: ids.TypeId) ?TypeData {
        const idx = id.toIndex() orelse return null;
        if (idx >= self.types.items.len) return null;
        return self.types.items[idx];
    }

    pub fn listSlice(self: *const TypePool, span: ids.IndexSpan) []const ids.TypeId {
        return span.slice(ids.TypeId, self.type_lists.items);
    }

    pub fn extSlice(self: *const TypePool, span: ids.IndexSpan) []const AbiExt {
        return span.slice(AbiExt, self.ext_lists.items);
    }

    pub fn extAt(self: *const TypePool, span: ids.IndexSpan, idx: usize) AbiExt {
        return extAtSlice(self.extSlice(span), idx);
    }

    /// Returns true if `id` is a valid SSA value/storage type (i.e., valid and not `void`).
    pub fn isValueType(self: *const TypePool, id: ids.TypeId) bool {
        const data = self.get(id) orelse return false;
        return data != .void;
    }

    /// Returns true if `id` is a valid baseline vector element type (scalar int, FP, or bool).
    pub fn isScalarVectorElem(self: *const TypePool, id: ids.TypeId) bool {
        const data = self.get(id) orelse return false;
        return switch (data) {
            .bool, .i8, .i16, .i32, .i64, .i128, .isize, .f16, .bf16, .f32, .f64, .f128 => true,
            else => false,
        };
    }

    fn lookupExisting(self: *const TypePool, key: LookupKey) ?ids.TypeId {
        const ctx: LookupContext = .{
            .types = self.types.items,
            .type_lists = self.type_lists.items,
            .ext_lists = self.ext_lists.items,
        };
        return self.dedup_map.getKeyAdapted(key, ctx);
    }

    fn limited(self: *TypePool, limit: limits_mod.Limit) limits_mod.LimitError {
        self.limit_hit = limit;
        return error.ResourceLimitExceeded;
    }

    fn insertCompound(self: *TypePool, key: LookupKey) TypeError!ids.TypeId {
        if (self.lookupExisting(key)) |existing| return existing;

        if (self.types.items.len >= self.limits.max_types) return self.limited(.max_types);
        const new_id = try ids.TypeId.fromIndex(self.types.items.len);

        const extra_list_items: usize = switch (key) {
            .struct_type => |s| s.fields.len,
            .fnptr => |f| f.params.len + f.results.len,
            else => 0,
        };
        const extra_ext_items: usize = switch (key) {
            .fnptr => |f| normalizeExtSlice(f.param_exts).len + normalizeExtSlice(f.result_exts).len,
            else => 0,
        };
        if (self.type_lists.items.len + extra_list_items > std.math.maxInt(u32)) {
            return error.IdOverflow;
        }
        if (self.ext_lists.items.len + extra_ext_items > std.math.maxInt(u32)) {
            return error.IdOverflow;
        }

        // Reserve all capacities upfront so OOM never leaves orphan entries in type_lists, ext_lists, or types.
        try self.type_lists.ensureUnusedCapacity(self.allocator, extra_list_items);
        try self.ext_lists.ensureUnusedCapacity(self.allocator, extra_ext_items);
        try self.types.ensureUnusedCapacity(self.allocator, 1);

        const stored_ctx: StoredContext = .{
            .types = self.types.items,
            .type_lists = self.type_lists.items,
            .ext_lists = self.ext_lists.items,
        };
        try self.dedup_map.ensureUnusedCapacityContext(self.allocator, 1, stored_ctx);

        const data: TypeData = switch (key) {
            .ptr => |as| .{ .ptr = as },
            .vec => |v| .{ .vec = .{ .lanes = v.lanes, .elem = v.elem } },
            .svec => |v| .{ .svec = .{ .lanes = v.lanes, .elem = v.elem } },
            .array => |a| .{ .array = .{ .len = a.len, .elem = a.elem } },
            .struct_type => |s| blk: {
                const start: u32 = @intCast(self.type_lists.items.len);
                self.type_lists.appendSliceAssumeCapacity(s.fields);
                break :blk .{
                    .struct_type = .{
                        .fields = .{ .start = start, .len = @intCast(s.fields.len) },
                        .packed_layout = s.packed_layout,
                    },
                };
            },
            .fnptr => |f| blk: {
                const params_start: u32 = @intCast(self.type_lists.items.len);
                self.type_lists.appendSliceAssumeCapacity(f.params);
                const results_start: u32 = @intCast(self.type_lists.items.len);
                self.type_lists.appendSliceAssumeCapacity(f.results);
                const pe = normalizeExtSlice(f.param_exts);
                const pe_span: ids.IndexSpan = if (pe.len > 0) sp: {
                    const st: u32 = @intCast(self.ext_lists.items.len);
                    self.ext_lists.appendSliceAssumeCapacity(pe);
                    break :sp .{ .start = st, .len = @intCast(pe.len) };
                } else .empty;
                const re = normalizeExtSlice(f.result_exts);
                const re_span: ids.IndexSpan = if (re.len > 0) sp: {
                    const st: u32 = @intCast(self.ext_lists.items.len);
                    self.ext_lists.appendSliceAssumeCapacity(re);
                    break :sp .{ .start = st, .len = @intCast(re.len) };
                } else .empty;
                break :blk .{
                    .fnptr = .{
                        .params = .{ .start = params_start, .len = @intCast(f.params.len) },
                        .results = .{ .start = results_start, .len = @intCast(f.results.len) },
                        .param_exts = pe_span,
                        .result_exts = re_span,
                        .cc = f.cc,
                        .variadic = f.variadic,
                    },
                };
            },
        };
        self.types.appendAssumeCapacity(data);

        const updated_ctx: StoredContext = .{
            .types = self.types.items,
            .type_lists = self.type_lists.items,
            .ext_lists = self.ext_lists.items,
        };
        self.dedup_map.putAssumeCapacityNoClobberContext(new_id, {}, updated_ctx);
        return new_id;
    }

    pub fn internPtr(self: *TypePool, address_space: AddressSpace) TypeError!ids.TypeId {
        return self.insertCompound(.{ .ptr = address_space });
    }

    pub fn internVec(self: *TypePool, lanes: u32, elem: ids.TypeId) TypeError!ids.TypeId {
        if (lanes == 0) return error.ZeroLaneVector;
        if (lanes > self.limits.max_vector_lanes) return self.limited(.max_vector_lanes);
        if (!self.isScalarVectorElem(elem)) return error.InvalidVectorElement;

        return self.insertCompound(.{ .vec = .{ .lanes = lanes, .elem = elem } });
    }

    pub fn internSvec(self: *TypePool, lanes: u32, elem: ids.TypeId) TypeError!ids.TypeId {
        if (lanes == 0) return error.ZeroLaneVector;
        if (lanes > self.limits.max_vector_lanes) return self.limited(.max_vector_lanes);
        if (!self.isScalarVectorElem(elem)) return error.InvalidVectorElement;

        return self.insertCompound(.{ .svec = .{ .lanes = lanes, .elem = elem } });
    }

    pub fn internArray(self: *TypePool, len: u64, elem: ids.TypeId) TypeError!ids.TypeId {
        const data = self.get(elem) orelse return error.InvalidType;
        if (data == .void) return error.VoidNotAllowed;

        return self.insertCompound(.{ .array = .{ .len = len, .elem = elem } });
    }

    pub fn internStruct(self: *TypePool, fields: []const ids.TypeId, packed_layout: bool) TypeError!ids.TypeId {
        if (fields.len > self.limits.max_aggregate_fields) return self.limited(.max_aggregate_fields);
        for (fields) |field_id| {
            const data = self.get(field_id) orelse return error.InvalidType;
            if (data == .void) return error.VoidNotAllowed;
        }

        return self.insertCompound(.{
            .struct_type = .{ .fields = fields, .packed_layout = packed_layout },
        });
    }

    pub fn internFnPtr(
        self: *TypePool,
        params: []const ids.TypeId,
        results: []const ids.TypeId,
        cc: CallingConv,
    ) TypeError!ids.TypeId {
        return self.internFnPtrExt(params, &.{}, results, &.{}, cc, false);
    }

    pub fn internFnPtrExt(
        self: *TypePool,
        params: []const ids.TypeId,
        param_exts: []const AbiExt,
        results: []const ids.TypeId,
        result_exts: []const AbiExt,
        cc: CallingConv,
        variadic: bool,
    ) TypeError!ids.TypeId {
        if (params.len > self.limits.max_aggregate_fields or results.len > self.limits.max_aggregate_fields) {
            return self.limited(.max_aggregate_fields);
        }
        for (params) |p| {
            const data = self.get(p) orelse return error.InvalidType;
            if (data == .void) return error.VoidNotAllowed;
        }
        for (results) |r| {
            const data = self.get(r) orelse return error.InvalidType;
            if (data == .void) return error.VoidNotAllowed;
        }

        return self.insertCompound(.{
            .fnptr = .{
                .params = params,
                .results = results,
                .param_exts = normalizeExtSlice(param_exts),
                .result_exts = normalizeExtSlice(result_exts),
                .cc = cc,
                .variadic = variadic,
            },
        });
    }

    /// The type of a variadic call instruction: the types of the arguments after the fixed ones.
    /// With `tail` it marks a `tailcall`: the call and the `ret` behind it are one transfer.
    pub fn internVarargs(self: *TypePool, tys: []const ids.TypeId, exts: []const AbiExt, tail: bool) TypeError!ids.TypeId {
        return self.internFnPtrExt(tys, exts, if (tail) &.{bool_id} else &.{}, &.{}, .c, false);
    }

    /// M06/R02e: `internVarargs` for a call with `roots`, the last `n_roots` operands and results.
    pub fn internSafepoint(self: *TypePool, tys: []const ids.TypeId, exts: []const AbiExt, n_roots: usize) TypeError!ids.TypeId {
        const marks = try self.allocator.alloc(ids.TypeId, n_roots + 1);
        defer self.allocator.free(marks);
        @memset(marks, ptr_host_id);
        marks[0] = isize_id;
        return self.internFnPtrExt(tys, exts, marks, &.{}, .c, false);
    }

    /// The number of `roots` of a call of type `inst_ty`; null for a call without the attribute.
    pub fn safepointRoots(self: *const TypePool, inst_ty: ids.TypeId) ?usize {
        const d = self.get(inst_ty) orelse return null;
        if (d != .fnptr or d.fnptr.results.len == 0) return null;
        const marks = self.listSlice(d.fnptr.results);
        return if (ids.TypeId.eql(marks[0], isize_id)) marks.len - 1 else null;
    }

    /// How many operands, and how many results, of a call of type `inst_ty` are roots.
    pub fn rootCount(self: *const TypePool, inst_ty: ids.TypeId) usize {
        return self.safepointRoots(inst_ty) orelse 0;
    }

    /// Whether `inst_ty`, the type of a call instruction, marks a `tailcall`.
    pub fn isTailCall(self: *const TypePool, inst_ty: ids.TypeId) bool {
        const d = self.get(inst_ty) orelse return false;
        return d == .fnptr and d.fnptr.results.len > 0 and ids.TypeId.eql(self.listSlice(d.fnptr.results)[0], bool_id);
    }

    /// The types `internVarargs` was given; none for a call without further arguments.
    pub fn varargTypes(self: *const TypePool, inst_ty: ids.TypeId) []const ids.TypeId {
        const d = self.get(inst_ty) orelse return &.{};
        return if (d == .fnptr) self.listSlice(d.fnptr.params) else &.{};
    }

    pub fn varargExt(self: *const TypePool, inst_ty: ids.TypeId, k: usize) AbiExt {
        return self.extAt(self.get(inst_ty).?.fnptr.param_exts, k);
    }

    /// Adds the further arguments of a variadic call to its fixed ones.
    pub fn appendVarargs(self: *const TypePool, allocator: std.mem.Allocator, inst_ty: ids.TypeId, tys: *std.ArrayList(ids.TypeId), exts: *std.ArrayList(AbiExt)) error{OutOfMemory}!void {
        for (self.varargTypes(inst_ty), 0..) |t, k| {
            try tys.append(allocator, t);
            try exts.append(allocator, self.varargExt(inst_ty, k));
        }
    }
};

test "type pool structural deduplication and validation" {
    var pool = try TypePool.init(std.testing.allocator, .{});
    defer pool.deinit();

    try std.testing.expectEqual(TypeData.void, pool.get(TypePool.void_id).?);
    try std.testing.expectEqual(TypeData.i32, pool.get(TypePool.i32_id).?);
    try std.testing.expectEqual(TypeData{ .ptr = .host }, pool.get(TypePool.ptr_host_id).?);
    try std.testing.expect(!pool.isValueType(TypePool.void_id));
    try std.testing.expect(pool.isValueType(TypePool.i32_id));
    try std.testing.expect(!pool.isValueType(.invalid));

    // Pointers deduplicate structurally.
    try std.testing.expect(ids.TypeId.eql(TypePool.ptr_host_id, try pool.internPtr(.host)));
    const ptr_global = try pool.internPtr(.global);
    try std.testing.expect(!ids.TypeId.eql(TypePool.ptr_host_id, ptr_global));
    try std.testing.expect(ids.TypeId.eql(ptr_global, try pool.internPtr(.global)));

    // Vectors deduplicate and enforce constraints.
    const v4f32_a = try pool.internVec(4, TypePool.f32_id);
    const v4f32_b = try pool.internVec(4, TypePool.f32_id);
    try std.testing.expect(ids.TypeId.eql(v4f32_a, v4f32_b));
    try std.testing.expectError(error.ZeroLaneVector, pool.internVec(0, TypePool.i32_id));
    try std.testing.expectError(error.InvalidVectorElement, pool.internVec(4, TypePool.ptr_host_id));
    try std.testing.expectError(error.InvalidVectorElement, pool.internVec(4, TypePool.void_id));

    // Arrays allow length 0, reject void elements.
    const arr0 = try pool.internArray(0, TypePool.i8_id);
    try std.testing.expect(ids.TypeId.eql(arr0, try pool.internArray(0, TypePool.i8_id)));
    try std.testing.expectError(error.VoidNotAllowed, pool.internArray(4, TypePool.void_id));
    try std.testing.expectError(error.InvalidType, pool.internArray(4, .invalid));

    // Structs distinguish packed vs unpacked and deduplicate fields.
    const fields = [_]ids.TypeId{ TypePool.i32_id, TypePool.f64_id };
    const st_unpacked = try pool.internStruct(&fields, false);
    const st_unpacked_2 = try pool.internStruct(&fields, false);
    const st_packed = try pool.internStruct(&fields, true);
    try std.testing.expect(ids.TypeId.eql(st_unpacked, st_unpacked_2));
    try std.testing.expect(!ids.TypeId.eql(st_unpacked, st_packed));
    try std.testing.expectEqualSlices(ids.TypeId, &fields, pool.listSlice(pool.get(st_unpacked).?.struct_type.fields));
    try std.testing.expectError(error.VoidNotAllowed, pool.internStruct(&.{TypePool.void_id}, false));

    // Function pointers distinguish calling conventions and signatures.
    const fn_c = try pool.internFnPtr(&.{ TypePool.i32_id, TypePool.ptr_host_id }, &.{TypePool.i64_id}, .c);
    const fn_c2 = try pool.internFnPtr(&.{ TypePool.i32_id, TypePool.ptr_host_id }, &.{TypePool.i64_id}, .c);
    const fn_fast = try pool.internFnPtr(&.{ TypePool.i32_id, TypePool.ptr_host_id }, &.{TypePool.i64_id}, .fast);
    try std.testing.expect(ids.TypeId.eql(fn_c, fn_c2));
    try std.testing.expect(!ids.TypeId.eql(fn_c, fn_fast));
    try std.testing.expectError(error.VoidNotAllowed, pool.internFnPtr(&.{TypePool.void_id}, &.{}, .c));
    try std.testing.expectError(error.VoidNotAllowed, pool.internFnPtr(&.{}, &.{TypePool.void_id}, .c));

    // fnptr ABI ext canonicalization: all-.none equals unannotated, signext/zeroext are distinct.
    const f_plain = try pool.internFnPtr(&.{TypePool.i8_id}, &.{TypePool.i16_id}, .c);
    const f_none = try pool.internFnPtrExt(&.{TypePool.i8_id}, &.{.none}, &.{TypePool.i16_id}, &.{.none}, .c, false);
    const f_sext = try pool.internFnPtrExt(&.{TypePool.i8_id}, &.{.signext}, &.{TypePool.i16_id}, &.{.signext}, .c, false);
    const f_zext = try pool.internFnPtrExt(&.{TypePool.i8_id}, &.{.zeroext}, &.{TypePool.i16_id}, &.{.zeroext}, .c, false);
    try std.testing.expect(ids.TypeId.eql(f_plain, f_none));
    try std.testing.expect(!ids.TypeId.eql(f_plain, f_sext));
    try std.testing.expect(!ids.TypeId.eql(f_sext, f_zext));
}

test "type pool resource limits" {
    try std.testing.expectError(error.ResourceLimitExceeded, TypePool.init(std.testing.allocator, .{ .max_types = 8 }));

    var pool = try TypePool.init(std.testing.allocator, .{
        .max_types = 15,
        .max_vector_lanes = 8,
        .max_aggregate_fields = 2,
    });
    defer pool.deinit();

    // 14 primitives already occupy slots 0..13; 15th succeeds.
    _ = try pool.internVec(8, TypePool.i32_id);
    try std.testing.expectError(error.ResourceLimitExceeded, pool.internVec(16, TypePool.i32_id));
    try std.testing.expectError(
        error.ResourceLimitExceeded,
        pool.internStruct(&.{ TypePool.i32_id, TypePool.i32_id, TypePool.i32_id }, false),
    );
    try std.testing.expectError(error.ResourceLimitExceeded, pool.internPtr(.global));
}

fn typePoolOomScenario(allocator: std.mem.Allocator) !void {
    var pool = try TypePool.init(allocator, .{});
    defer pool.deinit();

    const p = try pool.internPtr(.global);
    const v = try pool.internVec(4, TypePool.f32_id);
    const s = try pool.internStruct(&.{ TypePool.i32_id, p, v }, false);
    _ = try pool.internFnPtr(&.{s}, &.{TypePool.i64_id}, .c);
}

test "type pool oom cleanup" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, typePoolOomScenario, .{});
}
