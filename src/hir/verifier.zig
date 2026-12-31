const std = @import("std");
const ids = @import("../core/ids.zig");
const diag = @import("../core/diag.zig");
const types = @import("types.zig");
const opcodes = @import("opcodes.zig");
const module_mod = @import("module.zig");

pub const VerifyOptions = struct {
    allow_unreachable_blocks: bool = false,
};

pub const VerifyError = error{
    VerificationFailed,
    OutOfMemory,
};

const Verifier = struct {
    mod: *module_mod.Module,
    diags: *diag.DiagnosticBag,
    opts: VerifyOptions,
    globals_by_sym: std.AutoHashMapUnmanaged(u32, usize) = .empty,
    funcs_by_sym: std.AutoHashMapUnmanaged(u32, usize) = .empty,
    had_error: bool = false,
    cur_func_name: ?[]const u8 = null,
    cur_block_name: ?[]const u8 = null,

    fn alloc(self: *const Verifier) std.mem.Allocator {
        return self.mod.ctx.allocator;
    }

    fn deinit(self: *Verifier) void {
        self.globals_by_sym.deinit(self.alloc());
        self.funcs_by_sym.deinit(self.alloc());
    }

    fn report(
        self: *Verifier,
        code: []const u8,
        span: ?diag.SourceSpan,
        comptime fmt: []const u8,
        args: anytype,
    ) error{OutOfMemory}!void {
        self.had_error = true;
        try self.diags.add(code, .@"error", span, self.cur_func_name, self.cur_block_name, fmt, args);
    }

    fn symName(self: *const Verifier, sym: ids.SymbolId) []const u8 {
        return self.mod.symbols.resolve(sym) orelse "<unnamed>";
    }

    fn blockName(self: *const Verifier, func: *const module_mod.Function, blk_id: ids.BlockId) []const u8 {
        if (blk_id.toIndex()) |idx| {
            if (idx < func.block_names.items.len and func.block_names.items[idx].isValid()) {
                return self.symName(func.block_names.items[idx]);
            }
        }
        return "<block>";
    }

    fn intBitWidth(ty_data: types.TypeData) ?u16 {
        return switch (ty_data) {
            .i8 => 8,
            .i16 => 16,
            .i32 => 32,
            .i64 => 64,
            .i128 => 128,
            else => null,
        };
    }

    fn isIntType(ty_data: types.TypeData) bool {
        return switch (ty_data) {
            .i8, .i16, .i32, .i64, .i128, .isize => true,
            else => false,
        };
    }

    fn fpRank(ty_data: types.TypeData) ?struct { bits: u16, order: u8 } {
        return switch (ty_data) {
            .f16 => .{ .bits = 16, .order = 1 },
            .bf16 => .{ .bits = 16, .order = 1 },
            .f32 => .{ .bits = 32, .order = 2 },
            .f64 => .{ .bits = 64, .order = 3 },
            .f128 => .{ .bits = 128, .order = 4 },
            else => null,
        };
    }

    fn knownScalarBitSize(ty_data: types.TypeData) ?u16 {
        return switch (ty_data) {
            .i8 => 8,
            .i16, .f16, .bf16 => 16,
            .i32, .f32 => 32,
            .i64, .f64 => 64,
            .i128, .f128 => 128,
            else => null,
        };
    }

    fn knownNumericBitSize(self: *const Verifier, ty_data: types.TypeData) ?u32 {
        if (knownScalarBitSize(ty_data)) |sb| return sb;
        if (ty_data == .vec) {
            const elem_td = self.mod.types.get(ty_data.vec.elem) orelse return null;
            const eb = knownScalarBitSize(elem_td) orelse return null;
            const total = @as(u64, ty_data.vec.lanes) * @as(u64, eb);
            if (total > std.math.maxInt(u32)) return null;
            return @intCast(total);
        }
        return null;
    }

    fn unwrapVecOrScalar(self: *const Verifier, ty_id: ids.TypeId) ?struct { elem_ty: ids.TypeId, elem_data: types.TypeData, lanes: ?u32 } {
        const td = self.mod.types.get(ty_id) orelse return null;
        if (td == .vec) {
            const ed = self.mod.types.get(td.vec.elem) orelse return null;
            return .{ .elem_ty = td.vec.elem, .elem_data = ed, .lanes = td.vec.lanes };
        }
        return .{ .elem_ty = ty_id, .elem_data = td, .lanes = null };
    }

    fn internMaybeVec(self: *Verifier, lanes: ?u32, elem_ty: ids.TypeId, span: diag.SourceSpan) error{OutOfMemory}!?ids.TypeId {
        if (lanes) |n| {
            return self.mod.types.internVec(n, elem_ty) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                else => {
                    try self.report("HIR-E020", span, "invalid vector result type ({s})", .{@errorName(err)});
                    return null;
                },
            };
        }
        return elem_ty;
    }

    fn isAggregate(td: types.TypeData) bool {
        return td == .struct_type or td == .array;
    }

    fn isDataPtr(ty_data: types.TypeData) bool {
        return ty_data == .ptr;
    }

    fn isAnyPtr(ty_data: types.TypeData) bool {
        return ty_data == .ptr or ty_data == .fnptr;
    }

    fn isCpuAtomicPtr(ty_data: types.TypeData) bool {
        return ty_data == .ptr and (ty_data.ptr == .host or ty_data.ptr == .generic);
    }

    fn supportedAtomicByteSize(ty_data: types.TypeData) ?u32 {
        return switch (ty_data) {
            .i8 => 1,
            .i16 => 2,
            .i32 => 4,
            .i64 => 8,
            else => null,
        };
    }

    fn isValidCasPair(succ: module_mod.AtomicOrder, fail: module_mod.AtomicOrder) bool {
        return switch (succ) {
            .relaxed => fail == .relaxed,
            .acquire => fail == .relaxed or fail == .acquire,
            .release => fail == .relaxed,
            .acq_rel => fail == .relaxed or fail == .acquire,
            .seq_cst => fail == .relaxed or fail == .acquire or fail == .seq_cst,
        };
    }

    fn verifyAtomicAlignment(
        self: *Verifier,
        attrs: module_mod.AtomicAttrs,
        elem_size: u32,
        span: diag.SourceSpan,
        mnemonic: []const u8,
    ) error{OutOfMemory}!bool {
        if (attrs.align_bytes) |al| {
            if (al == 0 or !std.math.isPowerOfTwo(al) or al < elem_size) {
                try self.report("HIR-E021", span, "'{s}' alignment {d} must be a power of two >= natural size {d}", .{ mnemonic, al, elem_size });
                return false;
            }
        }
        return true;
    }

    fn literalFitsType(self: *const Verifier, lit: module_mod.Literal, ty_id: ids.TypeId) bool {
        const ty_data = self.mod.types.get(ty_id) orelse return false;
        switch (lit) {
            .int => |val| {
                if (ty_data == .isize) {
                    const min_s: i128 = std.math.minInt(i64);
                    const max_u: i128 = std.math.maxInt(u64);
                    return val >= min_s and val <= max_u;
                }
                const w = intBitWidth(ty_data) orelse return false;
                if (val >= 0) {
                    if (w == 128) return true;
                    const max_u: u128 = (@as(u128, 1) << @intCast(w)) - 1;
                    return @as(u128, @intCast(val)) <= max_u;
                } else {
                    if (w == 128) return true;
                    const min_s: i128 = -(@as(i128, 1) << @intCast(w - 1));
                    return val >= min_s;
                }
            },
            .boolean => return ty_data == .bool,
            .float_f64 => return fpRank(ty_data) != null,
            .float_bits => |fb| {
                if (!ids.TypeId.eql(fb.ty, ty_id)) return false;
                const fp = fpRank(ty_data) orelse return false;
                if (fp.bits < 64) {
                    const max_bits: u64 = (@as(u64, 1) << @intCast(fp.bits)) - 1;
                    return fb.bits <= max_bits;
                }
                return true;
            },
            .null_ptr => return isAnyPtr(ty_data),
        }
    }

    fn normalizeSwitchCaseBits(self: *const Verifier, lit: module_mod.Literal, ty_id: ids.TypeId) ?u128 {
        if (!self.literalFitsType(lit, ty_id)) return null;
        const val = switch (lit) {
            .int => |v| v,
            else => return null,
        };
        const ty_data = self.mod.types.get(ty_id) orelse return null;
        const bits: u128 = @bitCast(val);
        if (ty_data == .isize) {
            return bits & std.math.maxInt(u64);
        }
        const w = intBitWidth(ty_data) orelse return null;
        if (w == 128) return bits;
        const mask: u128 = (@as(u128, 1) << @intCast(w)) - 1;
        return bits & mask;
    }

    fn verifyGlobalInit(self: *Verifier, gi: module_mod.GlobalInit, ty_id: ids.TypeId, span: diag.SourceSpan) error{OutOfMemory}!void {
        const ty_data = self.mod.types.get(ty_id) orelse {
            try self.report("HIR-E020", span, "invalid global type", .{});
            return;
        };
        switch (gi) {
            .zero => {
                if (ty_data == .void) {
                    try self.report("HIR-E020", span, "global cannot have void type", .{});
                }
            },
            .scalar => |lit| {
                if (!self.literalFitsType(lit, ty_id)) {
                    try self.report("HIR-E022", span, "global initializer literal does not fit target type", .{});
                }
            },
            .addr_sym => |a| {
                const sym = a.sym;
                if (self.mod.tlsGlobal(sym) != null) {
                    try self.report("HIR-E021", span, "addr(@{s}) is not a constant: every thread has its own", .{self.symName(sym)});
                } else if (self.globals_by_sym.contains(sym.raw())) {
                    if (ty_data != .ptr) {
                        try self.report("HIR-E021", span, "addr(@{s}) requires data pointer type", .{self.symName(sym)});
                    }
                } else if (self.funcs_by_sym.get(sym.raw())) |f_idx| {
                    const f = &self.mod.functions.items[f_idx];
                    const expected_fnptr = self.funcPointerType(f) catch return error.OutOfMemory;
                    if (!ids.TypeId.eql(ty_id, expected_fnptr)) {
                        try self.report("HIR-E021", span, "addr(@{s}) fnptr signature mismatch", .{self.symName(sym)});
                    } else if (a.offset != 0) {
                        try self.report("HIR-E021", span, "addr(@{s}, {d}): the address of a function takes no offset", .{ self.symName(sym), a.offset });
                    }
                } else {
                    try self.report("HIR-E018", span, "undefined symbol '@{s}' in global initializer", .{self.symName(sym)});
                }
            },
            .aggregate => |agg| {
                const elems = agg.elements.slice(module_mod.GlobalInit, self.mod.global_init_pool.items);
                if (agg.is_struct) {
                    if (ty_data != .struct_type) {
                        try self.report("HIR-E021", span, "struct initializer used for non-struct global", .{});
                        return;
                    }
                    const fields = self.mod.types.listSlice(ty_data.struct_type.fields);
                    if (elems.len != fields.len) {
                        try self.report("HIR-E021", span, "struct initializer field count mismatch: expected {d}, found {d}", .{ fields.len, elems.len });
                        return;
                    }
                    for (elems, fields) |elem, f_ty| {
                        try self.verifyGlobalInit(elem, f_ty, span);
                    }
                } else {
                    switch (ty_data) {
                        .array => |arr| {
                            if (elems.len != arr.len) {
                                try self.report("HIR-E021", span, "array initializer length mismatch: expected {d}, found {d}", .{ arr.len, elems.len });
                                return;
                            }
                            for (elems) |elem| {
                                try self.verifyGlobalInit(elem, arr.elem, span);
                            }
                        },
                        .vec => |v| {
                            if (elems.len != v.lanes) {
                                try self.report("HIR-E021", span, "vector initializer lane count mismatch: expected {d}, found {d}", .{ v.lanes, elems.len });
                                return;
                            }
                            for (elems) |elem| {
                                try self.verifyGlobalInit(elem, v.elem, span);
                            }
                        },
                        else => try self.report("HIR-E021", span, "bracket initializer used for non-array/vector global", .{}),
                    }
                }
            },
        }
    }

    fn isNarrowIntForAbiExt(ty_data: types.TypeData) bool {
        return ty_data == .i8 or ty_data == .i16;
    }

    fn verifyAbiExtOnType(
        self: *Verifier,
        ty_id: ids.TypeId,
        ext: types.AbiExt,
        span: diag.SourceSpan,
        what: []const u8,
        required: bool,
    ) error{OutOfMemory}!void {
        const td = self.mod.types.get(ty_id) orelse .void;
        if (ext.isPlacement()) return;
        if (ext != .none) {
            if (!isNarrowIntForAbiExt(td)) {
                try self.report("HIR-E021", span, "{s} attribute '{s}' is only allowed on i8 and i16", .{ what, @tagName(ext) });
            }
            return;
        }
        if (required and isNarrowIntForAbiExt(td)) {
            try self.report("HIR-E021", span, "{s} of type '{s}' at C ABI boundary requires [signext] or [zeroext]", .{ what, @tagName(td) });
        }
    }

    fn verifyTypeAbiExts(self: *Verifier, ty_id: ids.TypeId, span: diag.SourceSpan) error{OutOfMemory}!void {
        const td = self.mod.types.get(ty_id) orelse return;
        switch (td) {
            .fnptr => |fp| {
                const required = fp.cc == .c;
                const params = self.mod.types.listSlice(fp.params);
                for (params, 0..) |p_ty, i| {
                    try self.verifyAbiExtOnType(p_ty, self.mod.types.extAt(fp.param_exts, i), span, "fnptr parameter ABI", required);
                    try self.verifyTypeAbiExts(p_ty, span);
                }
                const results = self.mod.types.listSlice(fp.results);
                for (results, 0..) |r_ty, i| {
                    try self.verifyAbiExtOnType(r_ty, self.mod.types.extAt(fp.result_exts, i), span, "fnptr result ABI", required);
                    try self.verifyTypeAbiExts(r_ty, span);
                }
            },
            .struct_type => |st| {
                for (self.mod.types.listSlice(st.fields)) |f_ty| {
                    try self.verifyTypeAbiExts(f_ty, span);
                }
            },
            .array => |arr| try self.verifyTypeAbiExts(arr.elem, span),
            else => {},
        }
    }

    /// The arguments of a call beyond the fixed ones; false when the call cannot be read further.
    fn verifyVarargs(self: *Verifier, func: *const module_mod.Function, inst_ty: ids.TypeId, variadic: bool, args: []const module_mod.Operand, n_fixed: usize, span: ?diag.SourceSpan) error{OutOfMemory}!bool {
        const pool = &self.mod.types;
        const tys = pool.varargTypes(inst_ty);
        if (tys.len == 0) return true;
        if (!variadic) {
            try self.report("HIR-E021", span, "typed arguments need a callee with '...'", .{});
            return false;
        }
        if (args.len != n_fixed + tys.len) {
            try self.report("HIR-E021", span, "variadic call passes {d} arguments before the typed ones, expected {d}", .{ args.len -| tys.len, n_fixed });
            return false;
        }
        for (args[n_fixed..], tys, 0..) |arg, ty, k| {
            // What `opt/aggregates.zig` leaves are parts of an argument, not arguments.
            if (!pool.varargExt(inst_ty, k).isPlacement()) switch (pool.get(ty).?) {
                .bool, .i8, .i16, .f16, .bf16, .f32 => try self.report("HIR-E021", span, "variadic argument {d} needs the default argument promotions of C first (i32 or f64)", .{n_fixed + k + 1}),
                else => {},
            };
            switch (arg) {
                .value => |v| if (!ids.TypeId.eql(func.values.items[v.toIndex().?].ty, ty)) {
                    try self.report("HIR-E021", span, "variadic argument type mismatch", .{});
                },
                .literal => |lit| if (!self.literalFitsType(lit, ty)) {
                    try self.report("HIR-E022", span, "variadic literal argument does not fit its type", .{});
                },
            }
        }
        return true;
    }

    /// The `roots` of a call are its last operands, and its last results are what they are afterwards.
    fn verifyRoots(self: *Verifier, func: *module_mod.Function, iid: ids.InstId, ops: []const module_mod.Operand, n_results: usize, span: ?diag.SourceSpan) error{OutOfMemory}!bool {
        const n = self.mod.types.rootCount(func.insts.items[iid.toIndex().?].ty);
        if (n > ops.len) {
            try self.report("HIR-E021", span, "call with fewer operands than roots", .{});
            return false;
        }
        const ptr = types.TypePool.ptr_host_id;
        for (ops[ops.len - n ..], 1..) |o, k| {
            const ok = switch (o) {
                .value => |v| ids.TypeId.eql(func.values.items[v.toIndex().?].ty, ptr),
                .literal => |lit| self.literalFitsType(lit, ptr),
            };
            if (!ok) {
                try self.report("HIR-E021", span, "root {d} of a call must be a 'ptr'", .{k});
                return false;
            }
        }
        const results = func.instResults(iid);
        if (results != null and results.?.len == n_results + n) {
            for (n_results..n_results + n) |k| setResultType(func, iid, k, ptr);
        }
        return true;
    }

    /// The transfer of a `tailcall`: its callee answers to our caller.
    fn verifyTail(self: *Verifier, func: *const module_mod.Function, iid: ids.InstId, cc: types.CallingConv, result_tys: []const ids.TypeId, ext_ctx: anytype, span: ?diag.SourceSpan) error{OutOfMemory}!void {
        if (!self.mod.types.isTailCall(func.insts.items[iid.toIndex().?].ty)) return;
        if (cc != func.cc) return self.report("HIR-E021", span, "tailcall needs a callee with the calling convention of the caller", .{});
        const same = result_tys.len == func.result_types.items.len and for (result_tys, func.result_types.items, 0..) |a, b, k| {
            if (!ids.TypeId.eql(a, b) or ext_ctx.at(k) != func.resultExt(k)) break false;
        } else true;
        if (!same) return self.report("HIR-E021", span, "tailcall needs a callee with the results of the caller", .{});
        if (!func.tailReturns(iid)) try self.report("HIR-E021", span, "a tail call must be returned at once", .{});
    }

    fn funcPointerType(self: *Verifier, func: *const module_mod.Function) types.TypeError!ids.TypeId {
        var param_tys: std.ArrayList(ids.TypeId) = .empty;
        defer param_tys.deinit(self.alloc());
        try param_tys.ensureUnusedCapacity(self.alloc(), func.params.items.len);
        for (func.params.items) |p_val| {
            param_tys.appendAssumeCapacity(func.values.items[p_val.toIndex().?].ty);
        }
        return self.mod.types.internFnPtrExt(
            param_tys.items,
            func.param_exts.items,
            func.result_types.items,
            func.result_exts.items,
            func.cc,
            func.variadic,
        );
    }

    fn verifyModuleGlobals(self: *Verifier) error{OutOfMemory}!void {
        if (self.mod.hir_major != 0 or self.mod.hir_minor != 1) {
            try self.report("HIR-E003", null, "unsupported HIR version {d}.{d}", .{ self.mod.hir_major, self.mod.hir_minor });
        }
        if (self.mod.functions.items.len > self.mod.ctx.limits.max_functions) {
            try self.report("HIR-E010", null, "resource limit max_functions ({d}) exceeded", .{self.mod.ctx.limits.max_functions});
        }

        for (self.mod.globals.items, 0..) |g, idx| {
            if (!g.name.isValid()) {
                try self.report("HIR-E007", g.span, "global has invalid symbol id", .{});
                continue;
            }
            if (self.globals_by_sym.contains(g.name.raw()) or self.funcs_by_sym.contains(g.name.raw())) {
                try self.report("HIR-E007", g.span, "duplicate module symbol '@{s}'", .{self.symName(g.name)});
                continue;
            }
            try self.globals_by_sym.put(self.alloc(), g.name.raw(), idx);
        }

        for (self.mod.functions.items, 0..) |*f, idx| {
            if (!f.name.isValid()) {
                try self.report("HIR-E007", f.span, "function has invalid symbol id", .{});
                continue;
            }
            if (self.globals_by_sym.contains(f.name.raw()) or self.funcs_by_sym.contains(f.name.raw())) {
                try self.report("HIR-E007", f.span, "duplicate module symbol '@{s}'", .{self.symName(f.name)});
                continue;
            }
            try self.funcs_by_sym.put(self.alloc(), f.name.raw(), idx);
        }

        for (self.mod.type_aliases.items) |alias| {
            try self.verifyTypeAbiExts(alias.ty, alias.span);
        }

        for (self.mod.globals.items) |g| {
            if (!self.mod.types.isValueType(g.ty)) {
                try self.report("HIR-E020", g.span, "global '@{s}' must have a non-void value type", .{self.symName(g.name)});
            }
            try self.verifyTypeAbiExts(g.ty, g.span);
            if (g.attrs.align_bytes) |al| {
                if (al == 0 or !std.math.isPowerOfTwo(al)) {
                    try self.report("HIR-E009", g.span, "global '@{s}' alignment must be positive power of two", .{self.symName(g.name)});
                }
            }
            if (!g.is_extern) {
                if (g.init) |gi| {
                    try self.verifyGlobalInit(gi, g.ty, g.span);
                } else {
                    try self.report("HIR-E005", g.span, "defined global '@{s}' missing initializer", .{self.symName(g.name)});
                }
            }
        }
    }

    fn verifyFunction(self: *Verifier, func: *module_mod.Function) error{OutOfMemory}!void {
        self.cur_func_name = self.symName(func.name);
        defer self.cur_func_name = null;

        if (func.variadic and (func.cc != .c or !func.is_declaration)) {
            try self.report("HIR-E021", func.span, "'...' needs a declaration with cc(c)", .{});
        }
        const req_c_ext = func.cc == .c and (func.is_declaration or func.attrs.is_export);
        for (func.params.items, 0..) |p_val, p_i| {
            const p_idx = p_val.toIndex() orelse {
                try self.report("HIR-E020", func.span, "invalid function parameter value id", .{});
                return;
            };
            if (p_idx >= func.values.items.len or !self.mod.types.isValueType(func.values.items[p_idx].ty)) {
                try self.report("HIR-E020", func.span, "invalid function parameter type", .{});
            } else {
                try self.verifyAbiExtOnType(func.values.items[p_idx].ty, func.paramExt(p_i), func.span, "parameter ABI", req_c_ext);
                try self.verifyTypeAbiExts(func.values.items[p_idx].ty, func.span);
            }
        }
        for (func.result_types.items, 0..) |rt, r_i| {
            if (!self.mod.types.isValueType(rt)) {
                try self.report("HIR-E020", func.span, "invalid function result type", .{});
            } else {
                try self.verifyAbiExtOnType(rt, func.resultExt(r_i), func.span, "result ABI", req_c_ext);
                try self.verifyTypeAbiExts(rt, func.span);
            }
        }

        if (func.is_declaration) return;

        // Collect alive blocks in logical order.
        var alive_blocks: std.ArrayList(u32) = .empty;
        defer alive_blocks.deinit(self.alloc());
        for (func.block_order.items) |blk_id| {
            const b_idx = blk_id.toIndex() orelse {
                try self.report("HIR-E014", func.span, "invalid block id in block_order", .{});
                return;
            };
            if (b_idx >= func.blocks.items.len) {
                try self.report("HIR-E014", func.span, "out-of-bounds block id in block_order", .{});
                return;
            }
            if (func.blocks.items[b_idx].alive) {
                try alive_blocks.append(self.alloc(), @intCast(b_idx));
            }
        }

        if (alive_blocks.items.len == 0) {
            try self.report("HIR-E013", func.span, "defined function '@{s}' has no alive blocks", .{self.symName(func.name)});
            return;
        }

        const entry_idx = alive_blocks.items[0];
        if (func.blocks.items[entry_idx].params.items.len != 0) {
            self.cur_block_name = self.blockName(func, @fromBackingInt(@intCast(entry_idx)));
            try self.report("HIR-E012", func.span, "entry block cannot have parameters", .{});
            self.cur_block_name = null;
        }

        const num_blocks = func.blocks.items.len;
        const invalid_u32: u32 = std.math.maxInt(u32);

        // Build per-instruction location table (block index + position within block) and validate block structure.
        const inst_block = try self.alloc().alloc(u32, func.insts.items.len);
        defer self.alloc().free(inst_block);
        @memset(inst_block, invalid_u32);

        const inst_pos = try self.alloc().alloc(u32, func.insts.items.len);
        defer self.alloc().free(inst_pos);
        @memset(inst_pos, 0);

        const block_succs = try self.alloc().alloc(std.ArrayList(u32), num_blocks);
        defer {
            for (block_succs) |*s| s.deinit(self.alloc());
            self.alloc().free(block_succs);
        }
        @memset(block_succs, .empty);

        var cfg_valid = true;
        for (alive_blocks.items) |b_idx| {
            const blk = &func.blocks.items[b_idx];
            const blk_id: ids.BlockId = @fromBackingInt(@intCast(b_idx));
            self.cur_block_name = self.blockName(func, blk_id);
            defer self.cur_block_name = null;

            for (blk.params.items) |bp_val| {
                const bp_idx = bp_val.toIndex() orelse {
                    try self.report("HIR-E020", func.span, "invalid block parameter value id", .{});
                    cfg_valid = false;
                    continue;
                };
                if (bp_idx >= func.values.items.len or !self.mod.types.isValueType(func.values.items[bp_idx].ty)) {
                    try self.report("HIR-E020", func.span, "block parameter must have a valid non-void type", .{});
                    cfg_valid = false;
                } else {
                    try self.verifyTypeAbiExts(func.values.items[bp_idx].ty, func.span);
                }
            }

            var alive_inst_count: usize = 0;
            var last_alive_inst: ?ids.InstId = null;
            for (blk.insts.items) |inst_id| {
                const i_idx = inst_id.toIndex() orelse {
                    try self.report("HIR-E013", func.span, "invalid instruction id in block", .{});
                    cfg_valid = false;
                    continue;
                };
                if (i_idx >= func.insts.items.len) {
                    try self.report("HIR-E013", func.span, "out-of-bounds instruction id in block", .{});
                    cfg_valid = false;
                    continue;
                }
                const inst = func.insts.items[i_idx];
                if (!inst.alive) continue;
                try self.verifyTypeAbiExts(inst.ty, if (i_idx < func.inst_spans.items.len) func.spanAt(i_idx) else func.span);

                const op = opcodes.fromId(inst.opcode) orelse {
                    const sp = if (i_idx < func.inst_spans.items.len) func.spanAt(i_idx) else func.span;
                    try self.report("HIR-E006", sp, "unknown opcode id {d}", .{inst.opcode});
                    cfg_valid = false;
                    continue;
                };
                const meta = opcodes.info(op);
                if (last_alive_inst != null) {
                    const prev_idx = last_alive_inst.?.toIndex().?;
                    if (opcodes.fromId(func.insts.items[prev_idx].opcode)) |prev_op| {
                        if (opcodes.info(prev_op).is_terminator) {
                            const sp = if (i_idx < func.inst_spans.items.len) func.spanAt(i_idx) else func.span;
                            try self.report("HIR-E013", sp, "instruction '{s}' appears after block terminator", .{meta.mnemonic});
                            cfg_valid = false;
                        }
                    }
                }

                inst_block[i_idx] = b_idx;
                inst_pos[i_idx] = @intCast(alive_inst_count);
                alive_inst_count += 1;
                last_alive_inst = inst_id;
            }

            if (last_alive_inst) |term_id| {
                const term_idx = term_id.toIndex().?;
                const term_op = opcodes.fromId(func.insts.items[term_idx].opcode) orelse {
                    cfg_valid = false;
                    continue;
                };
                const term_meta = opcodes.info(term_op);
                const term_span = if (term_idx < func.inst_spans.items.len) func.spanAt(term_idx) else func.span;
                if (!term_meta.is_terminator) {
                    try self.report("HIR-E013", term_span, "block '{s}' does not end with a terminator", .{self.blockName(func, blk_id)});
                    cfg_valid = false;
                    continue;
                }

                const extra = func.instExtra(term_id) orelse .none;
                switch (term_meta.syntax) {
                    .jump => {
                        if (extra != .jump) {
                            try self.report("HIR-E013", term_span, "jump instruction missing edge target", .{});
                            cfg_valid = false;
                        } else {
                            try self.recordEdgeTarget(func, entry_idx, extra.jump.target, term_span, &block_succs[b_idx], &cfg_valid);
                        }
                    },
                    .branch => {
                        if (extra != .branch) {
                            try self.report("HIR-E013", term_span, "branch instruction missing edge targets", .{});
                            cfg_valid = false;
                        } else {
                            try self.recordEdgeTarget(func, entry_idx, extra.branch.then_edge.target, term_span, &block_succs[b_idx], &cfg_valid);
                            try self.recordEdgeTarget(func, entry_idx, extra.branch.else_edge.target, term_span, &block_succs[b_idx], &cfg_valid);
                        }
                    },
                    .switch_term => {
                        if (extra != .switch_data) {
                            try self.report("HIR-E013", term_span, "switch instruction missing edge targets", .{});
                            cfg_valid = false;
                        } else {
                            try self.recordEdgeTarget(func, entry_idx, extra.switch_data.default_edge.target, term_span, &block_succs[b_idx], &cfg_valid);
                            const cases = extra.switch_data.cases.slice(module_mod.SwitchCase, func.switch_cases.items);
                            for (cases) |c| {
                                try self.recordEdgeTarget(func, entry_idx, c.edge.target, term_span, &block_succs[b_idx], &cfg_valid);
                            }
                        }
                    },
                    .ret, .trap => {},
                    else => {},
                }
            } else {
                try self.report("HIR-E013", func.span, "block '{s}' is empty and missing a terminator", .{self.blockName(func, blk_id)});
                cfg_valid = false;
            }
        }

        if (!cfg_valid) return;

        // Iterative DFS to compute Reverse Postorder (RPO) from entry.
        const visited = try self.alloc().alloc(bool, num_blocks);
        defer self.alloc().free(visited);
        @memset(visited, false);

        var postorder: std.ArrayList(u32) = .empty;
        defer postorder.deinit(self.alloc());

        const DfsFrame = struct { block: u32, next_succ: usize };
        var dfs_stack: std.ArrayList(DfsFrame) = .empty;
        defer dfs_stack.deinit(self.alloc());

        visited[entry_idx] = true;
        try dfs_stack.append(self.alloc(), .{ .block = entry_idx, .next_succ = 0 });

        while (dfs_stack.items.len > 0) {
            const top = &dfs_stack.items[dfs_stack.items.len - 1];
            const succs = block_succs[top.block].items;
            if (top.next_succ < succs.len) {
                const s = succs[top.next_succ];
                top.next_succ += 1;
                if (!visited[s]) {
                    visited[s] = true;
                    try dfs_stack.append(self.alloc(), .{ .block = s, .next_succ = 0 });
                }
            } else {
                try postorder.append(self.alloc(), top.block);
                _ = dfs_stack.pop();
            }
        }

        // Check unreachable blocks.
        if (!self.opts.allow_unreachable_blocks) {
            for (alive_blocks.items) |b_idx| {
                if (!visited[b_idx]) {
                    const blk_id: ids.BlockId = @fromBackingInt(@intCast(b_idx));
                    self.cur_block_name = self.blockName(func, blk_id);
                    try self.report("HIR-E015", func.span, "unreachable block '{s}'", .{self.blockName(func, blk_id)});
                    self.cur_block_name = null;
                }
            }
        }

        // Reverse postorder list and block->rpo_index map.
        const rpo = try self.alloc().alloc(u32, postorder.items.len);
        defer self.alloc().free(rpo);
        const rpo_index = try self.alloc().alloc(u32, num_blocks);
        defer self.alloc().free(rpo_index);
        @memset(rpo_index, invalid_u32);

        for (postorder.items, 0..) |b_idx, i| {
            const r_idx = postorder.items.len - 1 - i;
            rpo[r_idx] = b_idx;
            rpo_index[b_idx] = @intCast(r_idx);
        }

        // Collect reachable predecessors per reachable RPO block.
        const rpo_preds = try self.alloc().alloc(std.ArrayList(u32), rpo.len);
        defer {
            for (rpo_preds) |*p| p.deinit(self.alloc());
            self.alloc().free(rpo_preds);
        }
        @memset(rpo_preds, .empty);

        for (rpo, 0..) |b_idx, pred_rpo| {
            for (block_succs[b_idx].items) |succ_b| {
                const succ_rpo = rpo_index[succ_b];
                if (succ_rpo != invalid_u32) {
                    try rpo_preds[succ_rpo].append(self.alloc(), @intCast(pred_rpo));
                }
            }
        }

        // Compute immediate dominators (Cooper-Harvey-Kennedy iterative algorithm).
        const idom = try self.alloc().alloc(u32, rpo.len);
        defer self.alloc().free(idom);
        @memset(idom, invalid_u32);
        idom[0] = 0;

        var changed = true;
        while (changed) {
            changed = false;
            var r: usize = 1;
            while (r < rpo.len) : (r += 1) {
                var new_idom: u32 = invalid_u32;
                for (rpo_preds[r].items) |p_rpo| {
                    if (idom[p_rpo] != invalid_u32) {
                        new_idom = p_rpo;
                        break;
                    }
                }
                std.debug.assert(new_idom != invalid_u32);
                for (rpo_preds[r].items) |p_rpo| {
                    if (p_rpo == new_idom) continue;
                    if (idom[p_rpo] != invalid_u32) {
                        new_idom = intersectIdom(idom, p_rpo, new_idom);
                    }
                }
                if (idom[r] != new_idom) {
                    idom[r] = new_idom;
                    changed = true;
                }
            }
        }

        // Walk reachable blocks in RPO order: check dominance of all uses, infer/verify instruction and edge types.
        for (rpo) |b_idx| {
            const blk = &func.blocks.items[b_idx];
            const blk_id: ids.BlockId = @fromBackingInt(@intCast(b_idx));
            self.cur_block_name = self.blockName(func, blk_id);
            defer self.cur_block_name = null;

            for (blk.insts.items) |inst_id| {
                const i_idx = inst_id.toIndex().?;
                const inst = func.insts.items[i_idx];
                if (!inst.alive) continue;

                const sp = if (i_idx < func.inst_spans.items.len) func.spanAt(i_idx) else func.span;
                try self.verifyAndTypeInstruction(func, inst_id, b_idx, inst_pos[i_idx], inst_block, inst_pos, rpo_index, idom, sp);
            }
        }
    }

    fn recordEdgeTarget(
        self: *Verifier,
        func: *const module_mod.Function,
        entry_idx: u32,
        target: ids.BlockId,
        span: diag.SourceSpan,
        succs: *std.ArrayList(u32),
        cfg_valid: *bool,
    ) error{OutOfMemory}!void {
        const t_idx = target.toIndex() orelse {
            try self.report("HIR-E014", span, "edge targets invalid block id", .{});
            cfg_valid.* = false;
            return;
        };
        if (t_idx >= func.blocks.items.len or !func.blocks.items[t_idx].alive) {
            try self.report("HIR-E014", span, "edge targets non-existent or dead block", .{});
            cfg_valid.* = false;
            return;
        }
        if (t_idx == entry_idx) {
            try self.report("HIR-E012", span, "entry block cannot have incoming edges", .{});
            cfg_valid.* = false;
            return;
        }
        try succs.append(self.alloc(), @intCast(t_idx));
    }

    fn intersectIdom(idom: []const u32, b1_in: u32, b2_in: u32) u32 {
        var f1 = b1_in;
        var f2 = b2_in;
        while (f1 != f2) {
            while (f1 > f2) f1 = idom[f1];
            while (f2 > f1) f2 = idom[f2];
        }
        return f1;
    }

    fn dominatesRpo(rpo_index: []const u32, idom: []const u32, def_blk: u32, use_blk: u32) bool {
        if (def_blk == use_blk) return true;
        const def_rpo = rpo_index[def_blk];
        var cur_rpo = rpo_index[use_blk];
        const invalid_u32: u32 = std.math.maxInt(u32);
        if (def_rpo == invalid_u32 or cur_rpo == invalid_u32) return false;
        while (cur_rpo != 0 and cur_rpo > def_rpo) {
            cur_rpo = idom[cur_rpo];
        }
        return cur_rpo == def_rpo;
    }

    fn checkOperandDominance(
        self: *Verifier,
        func: *const module_mod.Function,
        val_id: ids.ValueId,
        use_blk: u32,
        use_pos: u32,
        inst_block: []const u32,
        inst_pos: []const u32,
        rpo_index: []const u32,
        idom: []const u32,
        span: diag.SourceSpan,
    ) error{OutOfMemory}!bool {
        const v_idx = val_id.toIndex() orelse {
            try self.report("HIR-E016", span, "use of invalid SSA value", .{});
            return false;
        };
        if (v_idx >= func.values.items.len) {
            try self.report("HIR-E016", span, "use of out-of-bounds SSA value", .{});
            return false;
        }

        const def = func.values.items[v_idx].def;
        switch (def) {
            .func_param => return true,
            .block_param => |bp| {
                const def_blk: u32 = @intCast(bp.block.toIndex().?);
                if (!dominatesRpo(rpo_index, idom, def_blk, use_blk)) {
                    try self.report("HIR-E016", span, "block parameter does not dominate its use", .{});
                    return false;
                }
                return true;
            },
            .inst_result => |ir| {
                const def_inst_idx = ir.inst.toIndex() orelse {
                    try self.report("HIR-E016", span, "value defined by invalid instruction", .{});
                    return false;
                };
                if (def_inst_idx >= inst_block.len or inst_block[def_inst_idx] == std.math.maxInt(u32)) {
                    try self.report("HIR-E016", span, "value definition is dead or unreachable", .{});
                    return false;
                }
                const def_blk = inst_block[def_inst_idx];
                if (def_blk == use_blk) {
                    if (inst_pos[def_inst_idx] >= use_pos) {
                        try self.report("HIR-E016", span, "SSA value used before its definition in the same block", .{});
                        return false;
                    }
                    return true;
                }
                if (!dominatesRpo(rpo_index, idom, def_blk, use_blk)) {
                    try self.report("HIR-E016", span, "instruction result does not dominate its use", .{});
                    return false;
                }
                return true;
            },
        }
    }

    fn verifyEdge(
        self: *Verifier,
        func: *const module_mod.Function,
        edge: module_mod.Edge,
        use_blk: u32,
        use_pos: u32,
        inst_block: []const u32,
        inst_pos: []const u32,
        rpo_index: []const u32,
        idom: []const u32,
        span: diag.SourceSpan,
    ) error{OutOfMemory}!void {
        const t_idx = edge.target.toIndex().?;
        const target_blk = &func.blocks.items[t_idx];
        const args = edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);

        if (args.len != target_blk.params.items.len) {
            try self.report(
                "HIR-E017",
                span,
                "edge to '{s}' passes {d} arguments, expected {d}",
                .{ self.blockName(func, edge.target), args.len, target_blk.params.items.len },
            );
            return;
        }

        for (args, target_blk.params.items) |arg, param_val| {
            const expected_ty = func.values.items[param_val.toIndex().?].ty;
            switch (arg) {
                .value => |v| {
                    if (!try self.checkOperandDominance(func, v, use_blk, use_pos, inst_block, inst_pos, rpo_index, idom, span)) {
                        continue;
                    }
                    const actual_ty = func.values.items[v.toIndex().?].ty;
                    if (!ids.TypeId.eql(actual_ty, expected_ty)) {
                        try self.report("HIR-E017", span, "edge argument type mismatch", .{});
                    }
                },
                .literal => |lit| {
                    if (!self.literalFitsType(lit, expected_ty)) {
                        try self.report("HIR-E017", span, "edge literal does not fit destination block parameter type", .{});
                    }
                },
            }
        }
    }

    fn getInstOperandsUnified(
        self: *Verifier,
        func: *const module_mod.Function,
        inst_id: ids.InstId,
        scratch_ops: *std.ArrayList(module_mod.Operand),
    ) error{OutOfMemory}![]const module_mod.Operand {
        if (func.instRichOperands(inst_id)) |rich| return rich;
        const val_ops = func.instOperands(inst_id) orelse return &.{};
        try scratch_ops.ensureUnusedCapacity(self.alloc(), val_ops.len);
        for (val_ops) |v| {
            scratch_ops.appendAssumeCapacity(.{ .value = v });
        }
        return scratch_ops.items;
    }

    fn resolveCommonOperandType(
        self: *Verifier,
        func: *const module_mod.Function,
        a: module_mod.Operand,
        b: module_mod.Operand,
        span: diag.SourceSpan,
    ) error{OutOfMemory}!?ids.TypeId {
        switch (a) {
            .value => |va| {
                const ty_a = func.values.items[va.toIndex().?].ty;
                switch (b) {
                    .value => |vb| {
                        const ty_b = func.values.items[vb.toIndex().?].ty;
                        if (!ids.TypeId.eql(ty_a, ty_b)) {
                            try self.report("HIR-E021", span, "operand type mismatch", .{});
                            return null;
                        }
                        return ty_a;
                    },
                    .literal => |lit_b| {
                        if (!self.literalFitsType(lit_b, ty_a)) {
                            try self.report("HIR-E022", span, "literal operand does not fit peer operand type", .{});
                            return null;
                        }
                        return ty_a;
                    },
                }
            },
            .literal => |lit_a| {
                switch (b) {
                    .value => |vb| {
                        const ty_b = func.values.items[vb.toIndex().?].ty;
                        if (!self.literalFitsType(lit_a, ty_b)) {
                            try self.report("HIR-E022", span, "literal operand does not fit peer operand type", .{});
                            return null;
                        }
                        return ty_b;
                    },
                    .literal => {
                        try self.report("HIR-E021", span, "ambiguous untyped literals in binary operation", .{});
                        return null;
                    },
                }
            },
        }
    }

    fn setResultType(func: *module_mod.Function, inst_id: ids.InstId, res_idx: usize, ty: ids.TypeId) void {
        const results = func.instResults(inst_id) orelse return;
        if (res_idx < results.len) {
            func.values.items[results[res_idx].toIndex().?].ty = ty;
        }
    }

    fn verifyAndTypeInstruction(
        self: *Verifier,
        func: *module_mod.Function,
        inst_id: ids.InstId,
        use_blk: u32,
        use_pos: u32,
        inst_block: []const u32,
        inst_pos: []const u32,
        rpo_index: []const u32,
        idom: []const u32,
        span: diag.SourceSpan,
    ) error{OutOfMemory}!void {
        const inst = func.insts.items[inst_id.toIndex().?];
        const op = opcodes.fromId(inst.opcode).?;
        const meta = opcodes.info(op);
        const results = func.instResults(inst_id) orelse &.{};
        const extra = func.instExtra(inst_id) orelse .none;

        if (meta.capability == .atomics and !self.mod.requires_atomics) {
            try self.report("HIR-E004", span, "atomic instruction '{s}' requires module capability 'requires [atomics]'", .{meta.mnemonic});
            return;
        }

        switch (meta.result_count) {
            .zero => if (results.len != 0) {
                try self.report("HIR-E021", span, "opcode '{s}' must produce 0 results", .{meta.mnemonic});
                return;
            },
            .one => if (results.len != 1) {
                try self.report("HIR-E021", span, "opcode '{s}' must produce 1 result", .{meta.mnemonic});
                return;
            },
            .two => if (results.len != 2) {
                try self.report("HIR-E021", span, "opcode '{s}' must produce 2 results", .{meta.mnemonic});
                return;
            },
            .variadic => {},
        }

        var scratch_ops: std.ArrayList(module_mod.Operand) = .empty;
        defer scratch_ops.deinit(self.alloc());
        const ops = try self.getInstOperandsUnified(func, inst_id, &scratch_ops);

        // Verify SSA dominance for all direct value operands first.
        var all_ops_dominated = true;
        for (ops) |operand| {
            if (operand == .value) {
                if (!try self.checkOperandDominance(func, operand.value, use_blk, use_pos, inst_block, inst_pos, rpo_index, idom, span)) {
                    all_ops_dominated = false;
                }
            }
        }
        if (!all_ops_dominated) return;

        switch (op) {
            .const_op => {
                if (ops.len != 1 or ops[0] != .literal) {
                    try self.report("HIR-E021", span, "const requires 1 literal operand", .{});
                    return;
                }
                if (!self.mod.types.isValueType(inst.ty)) {
                    try self.report("HIR-E020", span, "const requires a non-void scalar type", .{});
                    return;
                }
                if (!self.literalFitsType(ops[0].literal, inst.ty)) {
                    try self.report("HIR-E022", span, "constant literal does not fit target type", .{});
                    return;
                }
                setResultType(func, inst_id, 0, inst.ty);
            },

            .add,
            .sub,
            .mul,
            .add_trap_s,
            .add_trap_u,
            .sub_trap_s,
            .sub_trap_u,
            .mul_trap_s,
            .mul_trap_u,
            .add_saturating_s,
            .add_saturating_u,
            .sub_saturating_s,
            .sub_saturating_u,
            .mul_saturating_s,
            .mul_saturating_u,
            .sdiv,
            .udiv,
            .srem,
            .urem,
            .shl,
            .lshr,
            .ashr,
            .rotl,
            .rotr,
            => {
                if (ops.len != 2) {
                    try self.report("HIR-E021", span, "'{s}' requires 2 operands", .{meta.mnemonic});
                    return;
                }
                const common_ty = (try self.resolveCommonOperandType(func, ops[0], ops[1], span)) orelse return;
                const uv = self.unwrapVecOrScalar(common_ty) orelse return;
                if (!isIntType(uv.elem_data)) {
                    try self.report("HIR-E021", span, "'{s}' requires scalar or vector integer operands", .{meta.mnemonic});
                    return;
                }
                setResultType(func, inst_id, 0, common_ty);
            },

            .add_checked_s,
            .add_checked_u,
            .sub_checked_s,
            .sub_checked_u,
            .mul_checked_s,
            .mul_checked_u,
            => {
                if (ops.len != 2) {
                    try self.report("HIR-E021", span, "'{s}' requires 2 operands", .{meta.mnemonic});
                    return;
                }
                const common_ty = (try self.resolveCommonOperandType(func, ops[0], ops[1], span)) orelse return;
                const uv = self.unwrapVecOrScalar(common_ty) orelse return;
                if (!isIntType(uv.elem_data)) {
                    try self.report("HIR-E021", span, "'{s}' requires scalar or vector integer operands", .{meta.mnemonic});
                    return;
                }
                const ovf_ty = (try self.internMaybeVec(uv.lanes, types.TypePool.bool_id, span)) orelse return;
                setResultType(func, inst_id, 0, common_ty);
                setResultType(func, inst_id, 1, ovf_ty);
            },

            .neg, .popcnt, .clz, .ctz, .bswap, .bitrev => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "'{s}' requires 1 typed SSA operand", .{meta.mnemonic});
                    return;
                }
                const op_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const uv = self.unwrapVecOrScalar(op_ty) orelse return;
                if (!isIntType(uv.elem_data)) {
                    try self.report("HIR-E021", span, "'{s}' requires integer or vector-integer operand", .{meta.mnemonic});
                    return;
                }
                if (op == .bswap) {
                    if (intBitWidth(uv.elem_data)) |w| {
                        if (w < 16) {
                            try self.report("HIR-E021", span, "bswap requires integer width >= 16 bits", .{});
                            return;
                        }
                    }
                }
                setResultType(func, inst_id, 0, op_ty);
            },

            .bit_and, .bit_or, .bit_xor => {
                if (ops.len != 2) {
                    try self.report("HIR-E021", span, "'{s}' requires 2 operands", .{meta.mnemonic});
                    return;
                }
                const common_ty = (try self.resolveCommonOperandType(func, ops[0], ops[1], span)) orelse return;
                const uv = self.unwrapVecOrScalar(common_ty) orelse return;
                if (!isIntType(uv.elem_data) and uv.elem_data != .bool) {
                    try self.report("HIR-E021", span, "'{s}' requires integer or bool operands (scalar or vector)", .{meta.mnemonic});
                    return;
                }
                setResultType(func, inst_id, 0, common_ty);
            },

            .bit_not => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "not requires 1 typed SSA operand", .{});
                    return;
                }
                const op_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const uv = self.unwrapVecOrScalar(op_ty) orelse return;
                if (!isIntType(uv.elem_data) and uv.elem_data != .bool) {
                    try self.report("HIR-E021", span, "not requires integer or bool operand (scalar or vector)", .{});
                    return;
                }
                setResultType(func, inst_id, 0, op_ty);
            },

            .icmp_eq,
            .icmp_ne,
            .icmp_slt,
            .icmp_sle,
            .icmp_sgt,
            .icmp_sge,
            .icmp_ult,
            .icmp_ule,
            .icmp_ugt,
            .icmp_uge,
            => {
                if (ops.len != 2) {
                    try self.report("HIR-E021", span, "'{s}' requires 2 operands", .{meta.mnemonic});
                    return;
                }
                const common_ty = (try self.resolveCommonOperandType(func, ops[0], ops[1], span)) orelse return;
                const uv = self.unwrapVecOrScalar(common_ty) orelse return;
                if (!isIntType(uv.elem_data) and !(uv.elem_data == .bool and (op == .icmp_eq or op == .icmp_ne))) {
                    try self.report("HIR-E021", span, "'{s}' requires scalar or vector integer operands", .{meta.mnemonic});
                    return;
                }
                const res_ty = (try self.internMaybeVec(uv.lanes, types.TypePool.bool_id, span)) orelse return;
                setResultType(func, inst_id, 0, res_ty);
            },

            .select => {
                if (ops.len != 3) {
                    try self.report("HIR-E021", span, "select requires 3 operands", .{});
                    return;
                }
                switch (ops[0]) {
                    .value => |v| if (!ids.TypeId.eql(func.values.items[v.toIndex().?].ty, types.TypePool.bool_id)) {
                        try self.report("HIR-E021", span, "select condition must be bool", .{});
                        return;
                    },
                    .literal => |l| if (!self.literalFitsType(l, types.TypePool.bool_id)) {
                        try self.report("HIR-E021", span, "select condition must be bool", .{});
                        return;
                    },
                }
                const common_ty = (try self.resolveCommonOperandType(func, ops[1], ops[2], span)) orelse return;
                setResultType(func, inst_id, 0, common_ty);
            },

            .guard => {
                if (ops.len != 1) {
                    try self.report("HIR-E021", span, "guard requires 1 condition operand", .{});
                    return;
                }
                switch (ops[0]) {
                    .value => |v| if (!ids.TypeId.eql(func.values.items[v.toIndex().?].ty, types.TypePool.bool_id)) {
                        try self.report("HIR-E021", span, "guard condition must be bool", .{});
                    },
                    .literal => |l| if (!self.literalFitsType(l, types.TypePool.bool_id)) {
                        try self.report("HIR-E021", span, "guard condition must be bool", .{});
                    },
                }
            },

            .fadd, .fsub, .fmul, .fdiv, .fcopysign, .fmin, .fmax, .fminnum, .fmaxnum => {
                if (ops.len != 2) {
                    try self.report("HIR-E021", span, "'{s}' requires 2 operands", .{meta.mnemonic});
                    return;
                }
                const common_ty = (try self.resolveCommonOperandType(func, ops[0], ops[1], span)) orelse return;
                const uv = self.unwrapVecOrScalar(common_ty) orelse return;
                if (fpRank(uv.elem_data) == null) {
                    try self.report("HIR-E021", span, "'{s}' requires floating-point operands (scalar or vector)", .{meta.mnemonic});
                    return;
                }
                setResultType(func, inst_id, 0, common_ty);
            },

            .fsqrt, .fneg, .fabs, .ffloor, .fceil, .ftrunc, .froundeven => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "'{s}' requires 1 typed FP operand", .{meta.mnemonic});
                    return;
                }
                const op_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const uv = self.unwrapVecOrScalar(op_ty) orelse return;
                if (fpRank(uv.elem_data) == null) {
                    try self.report("HIR-E021", span, "'{s}' requires floating-point operand (scalar or vector)", .{meta.mnemonic});
                    return;
                }
                setResultType(func, inst_id, 0, op_ty);
            },

            .fma => {
                if (ops.len != 3 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "fma requires 3 matching FP operands", .{});
                    return;
                }
                const t01 = (try self.resolveCommonOperandType(func, ops[0], ops[1], span)) orelse return;
                const t02 = (try self.resolveCommonOperandType(func, ops[0], ops[2], span)) orelse return;
                const uv = self.unwrapVecOrScalar(t01) orelse return;
                if (!ids.TypeId.eql(t01, t02) or fpRank(uv.elem_data) == null) {
                    try self.report("HIR-E021", span, "fma operands must have identical FP type (scalar or vector)", .{});
                    return;
                }
                setResultType(func, inst_id, 0, t01);
            },

            .fcmp_oeq,
            .fcmp_one,
            .fcmp_olt,
            .fcmp_ole,
            .fcmp_ogt,
            .fcmp_oge,
            .fcmp_ord,
            .fcmp_ueq,
            .fcmp_une,
            .fcmp_ult,
            .fcmp_ule,
            .fcmp_ugt,
            .fcmp_uge,
            .fcmp_uno,
            => {
                if (ops.len != 2) {
                    try self.report("HIR-E021", span, "'{s}' requires 2 operands", .{meta.mnemonic});
                    return;
                }
                const common_ty = (try self.resolveCommonOperandType(func, ops[0], ops[1], span)) orelse return;
                const uv = self.unwrapVecOrScalar(common_ty) orelse return;
                if (fpRank(uv.elem_data) == null) {
                    try self.report("HIR-E021", span, "'{s}' requires floating-point operands (scalar or vector)", .{meta.mnemonic});
                    return;
                }
                const res_ty = (try self.internMaybeVec(uv.lanes, types.TypePool.bool_id, span)) orelse return;
                setResultType(func, inst_id, 0, res_ty);
            },

            .fisnan, .fisinf, .fisfinite, .fsignbit => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "'{s}' requires 1 typed FP operand", .{meta.mnemonic});
                    return;
                }
                const op_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const uv = self.unwrapVecOrScalar(op_ty) orelse return;
                if (fpRank(uv.elem_data) == null) {
                    try self.report("HIR-E021", span, "'{s}' requires floating-point operand (scalar or vector)", .{meta.mnemonic});
                    return;
                }
                const res_ty = (try self.internMaybeVec(uv.lanes, types.TypePool.bool_id, span)) orelse return;
                setResultType(func, inst_id, 0, res_ty);
            },

            .trunc, .zext, .sext => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "'{s}' requires 1 typed SSA integer operand", .{meta.mnemonic});
                    return;
                }
                const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const uv_src = self.unwrapVecOrScalar(src_ty) orelse return;
                const uv_dst = self.unwrapVecOrScalar(inst.ty) orelse return;
                if (uv_src.lanes != uv_dst.lanes) {
                    try self.report("HIR-E021", span, "'{s}' vector conversion requires matching lane counts", .{meta.mnemonic});
                    return;
                }
                // `isize` is 32 or 64 bits depending on the target (HIR.md §4 conversions). A
                // conversion with one `isize` side is accepted only when it is valid for both
                // widths, so verification stays target-independent; equal widths are identity.
                const src_isize = uv_src.elem_data == .isize;
                const dst_isize = uv_dst.elem_data == .isize;
                if (src_isize or dst_isize) {
                    if (src_isize and dst_isize) {
                        try self.report("HIR-E021", span, "'{s}' between isize and isize is not a conversion", .{meta.mnemonic});
                        return;
                    }
                    const other = intBitWidth(if (src_isize) uv_dst.elem_data else uv_src.elem_data) orelse {
                        try self.report("HIR-E021", span, "'{s}' requires a fixed-width integer on the non-isize side", .{meta.mnemonic});
                        return;
                    };
                    const widening = op == .zext or op == .sext;
                    // Narrow side must be <= 32 bits, wide side >= 64 bits, for every isize width.
                    const ok = if (widening == dst_isize) other <= 32 else other >= 64;
                    if (!ok) {
                        try self.report("HIR-E021", span, "'{s}' with isize requires the fixed-width side to be {s} so it is valid for 32- and 64-bit isize", .{ meta.mnemonic, if (widening == dst_isize) "at most 32 bits" else "at least 64 bits" });
                        return;
                    }
                    setResultType(func, inst_id, 0, inst.ty);
                    return;
                }
                const src_w = intBitWidth(uv_src.elem_data) orelse {
                    try self.report("HIR-E021", span, "'{s}' requires fixed-width integer source", .{meta.mnemonic});
                    return;
                };
                const dst_w = intBitWidth(uv_dst.elem_data) orelse {
                    try self.report("HIR-E021", span, "'{s}' requires fixed-width integer destination", .{meta.mnemonic});
                    return;
                };
                if (op == .trunc and dst_w >= src_w) {
                    try self.report("HIR-E021", span, "trunc destination width must be strictly narrower than source", .{});
                    return;
                }
                if ((op == .zext or op == .sext) and dst_w <= src_w) {
                    try self.report("HIR-E021", span, "'{s}' destination width must be strictly wider than source", .{meta.mnemonic});
                    return;
                }
                setResultType(func, inst_id, 0, inst.ty);
            },

            .booltoint => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "booltoint requires 1 bool SSA operand", .{});
                    return;
                }
                const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const uv_src = self.unwrapVecOrScalar(src_ty) orelse return;
                const uv_dst = self.unwrapVecOrScalar(inst.ty) orelse return;
                if (uv_src.lanes != uv_dst.lanes) {
                    try self.report("HIR-E021", span, "booltoint requires matching scalar/vector lane counts", .{});
                    return;
                }
                if (uv_src.elem_data != .bool) {
                    try self.report("HIR-E021", span, "booltoint source must be bool (or bool vector)", .{});
                    return;
                }
                if (!isIntType(uv_dst.elem_data)) {
                    try self.report("HIR-E021", span, "booltoint destination must be integer (or integer vector)", .{});
                    return;
                }
                setResultType(func, inst_id, 0, inst.ty);
            },

            .inttobool => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "inttobool requires 1 integer SSA operand", .{});
                    return;
                }
                const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const uv_src = self.unwrapVecOrScalar(src_ty) orelse return;
                if (!isIntType(uv_src.elem_data)) {
                    try self.report("HIR-E021", span, "inttobool source must be integer (scalar or vector)", .{});
                    return;
                }
                const res_ty = (try self.internMaybeVec(uv_src.lanes, types.TypePool.bool_id, span)) orelse return;
                setResultType(func, inst_id, 0, res_ty);
            },

            .sitofp, .uitofp => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "'{s}' requires 1 integer SSA operand", .{meta.mnemonic});
                    return;
                }
                const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const uv_src = self.unwrapVecOrScalar(src_ty) orelse return;
                const uv_dst = self.unwrapVecOrScalar(inst.ty) orelse return;
                if (uv_src.lanes != uv_dst.lanes) {
                    try self.report("HIR-E021", span, "'{s}' vector conversion requires matching lane counts", .{meta.mnemonic});
                    return;
                }
                if (!isIntType(uv_src.elem_data)) {
                    try self.report("HIR-E021", span, "'{s}' source must be integer (scalar or vector)", .{meta.mnemonic});
                    return;
                }
                if (fpRank(uv_dst.elem_data) == null) {
                    try self.report("HIR-E021", span, "'{s}' destination must be floating-point (scalar or vector)", .{meta.mnemonic});
                    return;
                }
                setResultType(func, inst_id, 0, inst.ty);
            },

            .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "'{s}' requires 1 FP SSA operand", .{meta.mnemonic});
                    return;
                }
                const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const uv_src = self.unwrapVecOrScalar(src_ty) orelse return;
                const uv_dst = self.unwrapVecOrScalar(inst.ty) orelse return;
                if (uv_src.lanes != uv_dst.lanes) {
                    try self.report("HIR-E021", span, "'{s}' vector conversion requires matching lane counts", .{meta.mnemonic});
                    return;
                }
                if (fpRank(uv_src.elem_data) == null) {
                    try self.report("HIR-E021", span, "'{s}' source must be floating-point (scalar or vector)", .{meta.mnemonic});
                    return;
                }
                if (!isIntType(uv_dst.elem_data)) {
                    try self.report("HIR-E021", span, "'{s}' destination must be integer (scalar or vector)", .{meta.mnemonic});
                    return;
                }
                setResultType(func, inst_id, 0, inst.ty);
            },

            .fpext, .fptrunc, .fpconvert => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "'{s}' requires 1 FP SSA operand", .{meta.mnemonic});
                    return;
                }
                const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const uv_src = self.unwrapVecOrScalar(src_ty) orelse return;
                const uv_dst = self.unwrapVecOrScalar(inst.ty) orelse return;
                if (uv_src.lanes != uv_dst.lanes) {
                    try self.report("HIR-E021", span, "'{s}' vector conversion requires matching lane counts", .{meta.mnemonic});
                    return;
                }
                const src_fp = fpRank(uv_src.elem_data) orelse {
                    try self.report("HIR-E021", span, "'{s}' source must be floating-point (scalar or vector)", .{meta.mnemonic});
                    return;
                };
                const dst_fp = fpRank(uv_dst.elem_data) orelse {
                    try self.report("HIR-E021", span, "'{s}' destination must be floating-point (scalar or vector)", .{meta.mnemonic});
                    return;
                };
                if (op == .fpext and dst_fp.order <= src_fp.order) {
                    try self.report("HIR-E021", span, "fpext requires strictly wider destination format", .{});
                    return;
                }
                if (op == .fptrunc and dst_fp.order >= src_fp.order) {
                    try self.report("HIR-E021", span, "fptrunc requires strictly narrower destination format", .{});
                    return;
                }
                setResultType(func, inst_id, 0, inst.ty);
            },

            .bitcast => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "bitcast requires 1 typed SSA operand", .{});
                    return;
                }
                const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const src_bits = self.knownNumericBitSize(self.mod.types.get(src_ty).?) orelse {
                    try self.report("HIR-E021", span, "bitcast source must be fixed-size numeric scalar or vector", .{});
                    return;
                };
                const dst_bits = self.knownNumericBitSize(self.mod.types.get(inst.ty) orelse .void) orelse {
                    try self.report("HIR-E021", span, "bitcast destination must be fixed-size numeric scalar or vector", .{});
                    return;
                };
                if (src_bits != dst_bits) {
                    try self.report("HIR-E021", span, "bitcast requires equal bit widths ({d} vs {d})", .{ src_bits, dst_bits });
                    return;
                }
                setResultType(func, inst_id, 0, inst.ty);
            },

            .ptrtoint => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "ptrtoint requires 1 pointer SSA operand", .{});
                    return;
                }
                const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                if (!isAnyPtr(self.mod.types.get(src_ty).?)) {
                    try self.report("HIR-E021", span, "ptrtoint requires pointer operand", .{});
                    return;
                }
                if (!isIntType(self.mod.types.get(inst.ty) orelse .void)) {
                    try self.report("HIR-E021", span, "ptrtoint destination must be integer", .{});
                    return;
                }
                setResultType(func, inst_id, 0, inst.ty);
            },

            .inttoptr => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "inttoptr requires 1 integer SSA operand", .{});
                    return;
                }
                const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                if (!isIntType(self.mod.types.get(src_ty).?)) {
                    try self.report("HIR-E021", span, "inttoptr requires integer operand", .{});
                    return;
                }
                if (!isAnyPtr(self.mod.types.get(inst.ty) orelse .void)) {
                    try self.report("HIR-E021", span, "inttoptr destination must be a pointer", .{});
                    return;
                }
                setResultType(func, inst_id, 0, inst.ty);
            },

            .addrspacecast => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "addrspacecast requires 1 pointer SSA operand", .{});
                    return;
                }
                const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                if (!isDataPtr(self.mod.types.get(src_ty).?) or !isDataPtr(self.mod.types.get(inst.ty) orelse .void)) {
                    try self.report("HIR-E021", span, "addrspacecast requires data pointer source and destination", .{});
                    return;
                }
                setResultType(func, inst_id, 0, inst.ty);
            },

            .addr => {
                if (extra != .symbol or !extra.symbol.isValid()) {
                    try self.report("HIR-E018", span, "addr missing symbol reference", .{});
                    return;
                }
                const sym = extra.symbol;
                if (self.globals_by_sym.contains(sym.raw())) {
                    setResultType(func, inst_id, 0, types.TypePool.ptr_host_id);
                } else if (self.funcs_by_sym.get(sym.raw())) |f_idx| {
                    const target_fn = &self.mod.functions.items[f_idx];
                    const fnptr_ty = self.funcPointerType(target_fn) catch return error.OutOfMemory;
                    setResultType(func, inst_id, 0, fnptr_ty);
                } else {
                    try self.report("HIR-E018", span, "undefined symbol '@{s}'", .{self.symName(sym)});
                }
            },

            .stackalloc => {
                if (ops.len != 1) {
                    try self.report("HIR-E021", span, "stackalloc requires 1 count operand", .{});
                    return;
                }
                if (!self.mod.types.isValueType(inst.ty)) {
                    try self.report("HIR-E020", span, "stackalloc element type cannot be void", .{});
                    return;
                }
                switch (ops[0]) {
                    .value => |v| if (!ids.TypeId.eql(func.values.items[v.toIndex().?].ty, types.TypePool.isize_id)) {
                        try self.report("HIR-E021", span, "stackalloc count must have type isize", .{});
                    },
                    .literal => |l| if (!self.literalFitsType(l, types.TypePool.isize_id) or (l == .int and l.int < 0)) {
                        try self.report("HIR-E022", span, "stackalloc count literal must be non-negative isize", .{});
                    },
                }
                setResultType(func, inst_id, 0, types.TypePool.ptr_host_id);
            },

            .ptradd, .ptrindex => {
                if (ops.len != 2 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "'{s}' requires pointer base and integer offset", .{meta.mnemonic});
                    return;
                }
                const base_ty = func.values.items[ops[0].value.toIndex().?].ty;
                if (!isDataPtr(self.mod.types.get(base_ty).?)) {
                    try self.report("HIR-E021", span, "'{s}' base operand must be a data pointer", .{meta.mnemonic});
                    return;
                }
                if (op == .ptrindex and !self.mod.types.isValueType(inst.ty)) {
                    try self.report("HIR-E020", span, "ptrindex requires non-void element type", .{});
                    return;
                }
                switch (ops[1]) {
                    .value => |v| if (!ids.TypeId.eql(func.values.items[v.toIndex().?].ty, types.TypePool.isize_id)) {
                        try self.report("HIR-E021", span, "'{s}' offset must have type isize", .{meta.mnemonic});
                        return;
                    },
                    .literal => |l| if (!self.literalFitsType(l, types.TypePool.isize_id)) {
                        try self.report("HIR-E022", span, "'{s}' offset literal out of isize range", .{meta.mnemonic});
                        return;
                    },
                }
                setResultType(func, inst_id, 0, base_ty);
            },

            .fieldaddr => {
                if (ops.len != 1 or ops[0] != .value or extra != .field_index) {
                    try self.report("HIR-E021", span, "fieldaddr requires pointer base and field index", .{});
                    return;
                }
                const base_ty = func.values.items[ops[0].value.toIndex().?].ty;
                if (!isDataPtr(self.mod.types.get(base_ty).?)) {
                    try self.report("HIR-E021", span, "fieldaddr base operand must be a data pointer", .{});
                    return;
                }
                const agg_data = self.mod.types.get(inst.ty) orelse .void;
                if (agg_data != .struct_type) {
                    try self.report("HIR-E021", span, "fieldaddr type parameter must be a struct or packed struct", .{});
                    return;
                }
                const fields = self.mod.types.listSlice(agg_data.struct_type.fields);
                if (extra.field_index >= fields.len) {
                    try self.report("HIR-E021", span, "fieldaddr field index {d} out of bounds (len {d})", .{ extra.field_index, fields.len });
                    return;
                }
                setResultType(func, inst_id, 0, base_ty);
            },

            .load => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "load requires 1 data pointer operand", .{});
                    return;
                }
                const ptr_ty = func.values.items[ops[0].value.toIndex().?].ty;
                if (!isDataPtr(self.mod.types.get(ptr_ty).?)) {
                    try self.report("HIR-E021", span, "load operand must be a data pointer", .{});
                    return;
                }
                if (!self.mod.types.isValueType(inst.ty)) {
                    try self.report("HIR-E020", span, "load type cannot be void", .{});
                    return;
                }
                if ((self.mod.types.get(inst.ty) orelse .void) == .vec and extra == .mem_attrs and extra.mem_attrs.is_volatile) {
                    try self.report("HIR-E021", span, "volatile vector load is not core", .{});
                    return;
                }
                if (isAggregate(self.mod.types.get(inst.ty) orelse .void) and extra == .mem_attrs and extra.mem_attrs.is_volatile) {
                    try self.report("HIR-E021", span, "volatile aggregate load is not core", .{});
                    return;
                }
                setResultType(func, inst_id, 0, inst.ty);
            },

            .store => {
                if (ops.len != 2 or ops[0] != .value or ops[1] != .value) {
                    try self.report("HIR-E021", span, "store requires data pointer and typed SSA value", .{});
                    return;
                }
                const ptr_ty = func.values.items[ops[0].value.toIndex().?].ty;
                if (!isDataPtr(self.mod.types.get(ptr_ty).?)) {
                    try self.report("HIR-E021", span, "store destination must be a data pointer", .{});
                }
                const val_ty = func.values.items[ops[1].value.toIndex().?].ty;
                if ((self.mod.types.get(val_ty) orelse .void) == .vec and extra == .mem_attrs and extra.mem_attrs.is_volatile) {
                    try self.report("HIR-E021", span, "volatile vector store is not core", .{});
                }
                if (isAggregate(self.mod.types.get(val_ty) orelse .void) and extra == .mem_attrs and extra.mem_attrs.is_volatile) {
                    try self.report("HIR-E021", span, "volatile aggregate store is not core", .{});
                }
                // An optimizer pass left its own form behind (`opt/cond_store.zig`).
                if (extra == .mem_attrs and extra.mem_attrs.kept != .none) {
                    try self.report("HIR-E021", span, "conditional store was not taken apart", .{});
                }
            },

            .memcpy, .memmove => {
                if (ops.len != 3 or ops[0] != .value or ops[1] != .value) {
                    try self.report("HIR-E021", span, "'{s}' requires dst ptr, src ptr, and isize length", .{meta.mnemonic});
                    return;
                }
                if (!isDataPtr(self.mod.types.get(func.values.items[ops[0].value.toIndex().?].ty).?) or
                    !isDataPtr(self.mod.types.get(func.values.items[ops[1].value.toIndex().?].ty).?))
                {
                    try self.report("HIR-E021", span, "'{s}' pointers must be data pointers", .{meta.mnemonic});
                    return;
                }
                switch (ops[2]) {
                    .value => |v| if (!ids.TypeId.eql(func.values.items[v.toIndex().?].ty, types.TypePool.isize_id)) {
                        try self.report("HIR-E021", span, "'{s}' length must be isize", .{meta.mnemonic});
                    },
                    .literal => |l| if (!self.literalFitsType(l, types.TypePool.isize_id) or (l == .int and l.int < 0)) {
                        try self.report("HIR-E022", span, "'{s}' length literal must be non-negative isize", .{meta.mnemonic});
                    },
                }
            },

            .memset => {
                if (ops.len != 3 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "memset requires dst ptr, i8 byte, and isize length", .{});
                    return;
                }
                if (!isDataPtr(self.mod.types.get(func.values.items[ops[0].value.toIndex().?].ty).?)) {
                    try self.report("HIR-E021", span, "memset destination must be a data pointer", .{});
                    return;
                }
                switch (ops[1]) {
                    .value => |v| if (!ids.TypeId.eql(func.values.items[v.toIndex().?].ty, types.TypePool.i8_id)) {
                        try self.report("HIR-E021", span, "memset fill byte must be i8", .{});
                    },
                    .literal => |l| if (!self.literalFitsType(l, types.TypePool.i8_id)) {
                        try self.report("HIR-E022", span, "memset fill byte literal out of i8 range", .{});
                    },
                }
                switch (ops[2]) {
                    .value => |v| if (!ids.TypeId.eql(func.values.items[v.toIndex().?].ty, types.TypePool.isize_id)) {
                        try self.report("HIR-E021", span, "memset length must be isize", .{});
                    },
                    .literal => |l| if (!self.literalFitsType(l, types.TypePool.isize_id) or (l == .int and l.int < 0)) {
                        try self.report("HIR-E022", span, "memset length literal must be non-negative isize", .{});
                    },
                }
            },

            .ptrcmp_eq, .ptrcmp_ne, .ptrcmp_lt, .ptrcmp_le, .ptrcmp_gt, .ptrcmp_ge => {
                if (ops.len != 2) {
                    try self.report("HIR-E021", span, "'{s}' requires 2 pointer operands", .{meta.mnemonic});
                    return;
                }
                const common_ty = (try self.resolveCommonOperandType(func, ops[0], ops[1], span)) orelse return;
                const ty_data = self.mod.types.get(common_ty).?;
                if (!isAnyPtr(ty_data)) {
                    try self.report("HIR-E021", span, "'{s}' requires pointer operands", .{meta.mnemonic});
                    return;
                }
                if (ty_data == .fnptr and op != .ptrcmp_eq and op != .ptrcmp_ne) {
                    try self.report("HIR-E021", span, "ordered pointer comparison '{s}' is not allowed on function pointers", .{meta.mnemonic});
                    return;
                }
                setResultType(func, inst_id, 0, types.TypePool.bool_id);
            },

            .call => {
                if (extra != .symbol or !extra.symbol.isValid()) {
                    try self.report("HIR-E018", span, "call missing callee symbol", .{});
                    return;
                }
                const f_idx = self.funcs_by_sym.get(extra.symbol.raw()) orelse {
                    try self.report("HIR-E018", span, "call to undefined function '@{s}'", .{self.symName(extra.symbol)});
                    return;
                };
                const callee = &self.mod.functions.items[f_idx];
                const n_roots = self.mod.types.rootCount(inst.ty);
                if (!try self.verifyRoots(func, inst_id, ops, callee.result_types.items.len, span)) return;
                const args = ops[0 .. ops.len - n_roots];
                if (!try self.verifyVarargs(func, inst.ty, callee.variadic, args, callee.params.items.len, span)) return;
                const fixed = args[0 .. args.len - self.mod.types.varargTypes(inst.ty).len];
                if (fixed.len != callee.params.items.len) {
                    try self.report("HIR-E021", span, "call to '@{s}' passes {d} arguments, expected {d}", .{ self.symName(extra.symbol), fixed.len, callee.params.items.len });
                    return;
                }
                for (fixed, callee.params.items) |arg, p_val| {
                    const expected_ty = callee.values.items[p_val.toIndex().?].ty;
                    switch (arg) {
                        .value => |v| {
                            if (!ids.TypeId.eql(func.values.items[v.toIndex().?].ty, expected_ty)) {
                                try self.report("HIR-E021", span, "call argument type mismatch", .{});
                            }
                        },
                        .literal => |lit| {
                            if (!self.literalFitsType(lit, expected_ty)) {
                                try self.report("HIR-E022", span, "call literal argument does not fit parameter type", .{});
                            }
                        },
                    }
                }
                if (results.len != callee.result_types.items.len + n_roots) {
                    try self.report("HIR-E021", span, "call result count mismatch: got {d}, expected {d}", .{ results.len, callee.result_types.items.len + n_roots });
                    return;
                }
                for (callee.result_types.items, 0..) |rt, r_idx| {
                    setResultType(func, inst_id, r_idx, rt);
                }
                const Exts = struct {
                    f: *const module_mod.Function,
                    fn at(e: @This(), k: usize) types.AbiExt {
                        return e.f.resultExt(k);
                    }
                };
                try self.verifyTail(func, inst_id, callee.cc, callee.result_types.items, Exts{ .f = callee }, span);
            },

            .call_indirect => {
                if (ops.len < 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "call.indirect requires fnptr callee operand", .{});
                    return;
                }
                const fn_ty_id = func.values.items[ops[0].value.toIndex().?].ty;
                const fn_ty = self.mod.types.get(fn_ty_id) orelse .void;
                if (fn_ty != .fnptr) {
                    try self.report("HIR-E021", span, "call.indirect callee must have fnptr type", .{});
                    return;
                }
                const param_tys = self.mod.types.listSlice(fn_ty.fnptr.params);
                const result_tys = self.mod.types.listSlice(fn_ty.fnptr.results);
                const n_roots = self.mod.types.rootCount(inst.ty);
                if (!try self.verifyRoots(func, inst_id, ops[1..], result_tys.len, span)) return;
                const passed = ops[1 .. ops.len - n_roots];
                if (!try self.verifyVarargs(func, inst.ty, fn_ty.fnptr.variadic, passed, param_tys.len, span)) return;
                const args = passed[0 .. passed.len - self.mod.types.varargTypes(inst.ty).len];
                if (args.len != param_tys.len) {
                    try self.report("HIR-E021", span, "call.indirect passes {d} arguments, expected {d}", .{ args.len, param_tys.len });
                    return;
                }
                for (args, param_tys) |arg, expected_ty| {
                    switch (arg) {
                        .value => |v| {
                            if (!ids.TypeId.eql(func.values.items[v.toIndex().?].ty, expected_ty)) {
                                try self.report("HIR-E021", span, "call.indirect argument type mismatch", .{});
                            }
                        },
                        .literal => |lit| {
                            if (!self.literalFitsType(lit, expected_ty)) {
                                try self.report("HIR-E022", span, "call.indirect literal argument does not fit parameter type", .{});
                            }
                        },
                    }
                }
                if (results.len != result_tys.len + n_roots) {
                    try self.report("HIR-E021", span, "call.indirect result count mismatch: got {d}, expected {d}", .{ results.len, result_tys.len + n_roots });
                    return;
                }
                for (result_tys, 0..) |rt, r_idx| {
                    setResultType(func, inst_id, r_idx, rt);
                }
                const Exts = struct {
                    pool: *const types.TypePool,
                    list: @FieldType(@FieldType(types.TypeData, "fnptr"), "result_exts"),
                    fn at(e: @This(), k: usize) types.AbiExt {
                        return e.pool.extAt(e.list, k);
                    }
                };
                try self.verifyTail(func, inst_id, fn_ty.fnptr.cc, result_tys, Exts{ .pool = &self.mod.types, .list = fn_ty.fnptr.result_exts }, span);
            },

            .jump => {
                try self.verifyEdge(func, extra.jump, use_blk, use_pos, inst_block, inst_pos, rpo_index, idom, span);
            },

            .branch => {
                if (ops.len != 1) {
                    try self.report("HIR-E021", span, "branch requires 1 bool condition", .{});
                    return;
                }
                switch (ops[0]) {
                    .value => |v| if (!ids.TypeId.eql(func.values.items[v.toIndex().?].ty, types.TypePool.bool_id)) {
                        try self.report("HIR-E021", span, "branch condition must be bool", .{});
                    },
                    .literal => |l| if (!self.literalFitsType(l, types.TypePool.bool_id)) {
                        try self.report("HIR-E021", span, "branch condition must be bool", .{});
                    },
                }
                try self.verifyEdge(func, extra.branch.then_edge, use_blk, use_pos, inst_block, inst_pos, rpo_index, idom, span);
                try self.verifyEdge(func, extra.branch.else_edge, use_blk, use_pos, inst_block, inst_pos, rpo_index, idom, span);
            },

            .switch_term => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "switch requires 1 typed scalar integer scrutinee", .{});
                    return;
                }
                const scr_ty = func.values.items[ops[0].value.toIndex().?].ty;
                if (!isIntType(self.mod.types.get(scr_ty).?)) {
                    try self.report("HIR-E021", span, "switch scrutinee must be a scalar integer", .{});
                    return;
                }
                try self.verifyEdge(func, extra.switch_data.default_edge, use_blk, use_pos, inst_block, inst_pos, rpo_index, idom, span);

                const cases = extra.switch_data.cases.slice(module_mod.SwitchCase, func.switch_cases.items);
                var seen_cases: std.AutoHashMapUnmanaged(u128, void) = .empty;
                defer seen_cases.deinit(self.alloc());

                for (cases) |c| {
                    const norm = self.normalizeSwitchCaseBits(c.value, scr_ty) orelse {
                        try self.report("HIR-E022", span, "switch case literal does not fit scrutinee type", .{});
                        continue;
                    };
                    if ((try seen_cases.getOrPut(self.alloc(), norm)).found_existing) {
                        try self.report("HIR-E023", span, "duplicate switch case value after bit-pattern normalization", .{});
                    }
                    try self.verifyEdge(func, c.edge, use_blk, use_pos, inst_block, inst_pos, rpo_index, idom, span);
                }
            },

            .ret => {
                if (ops.len != func.result_types.items.len) {
                    try self.report("HIR-E021", span, "return arity mismatch: got {d}, expected {d}", .{ ops.len, func.result_types.items.len });
                    return;
                }
                for (ops, func.result_types.items) |rv, expected_ty| {
                    switch (rv) {
                        .value => |v| {
                            if (!ids.TypeId.eql(func.values.items[v.toIndex().?].ty, expected_ty)) {
                                try self.report("HIR-E021", span, "return value type mismatch", .{});
                            }
                        },
                        .literal => |lit| {
                            if (!self.literalFitsType(lit, expected_ty)) {
                                try self.report("HIR-E022", span, "return literal does not fit return type", .{});
                            }
                        },
                    }
                }
            },

            .trap => {},

            .splat => {
                if (ops.len != 1) {
                    try self.report("HIR-E021", span, "splat requires 1 scalar operand", .{});
                    return;
                }
                const dst_td = self.mod.types.get(inst.ty) orelse .void;
                if (dst_td != .vec) {
                    try self.report("HIR-E020", span, "splat destination type must be a fixed vector", .{});
                    return;
                }
                const elem_ty = dst_td.vec.elem;
                switch (ops[0]) {
                    .value => |v| if (!ids.TypeId.eql(func.values.items[v.toIndex().?].ty, elem_ty)) {
                        try self.report("HIR-E021", span, "splat operand type must match vector element type", .{});
                        return;
                    },
                    .literal => |l| if (!self.literalFitsType(l, elem_ty)) {
                        try self.report("HIR-E022", span, "splat literal does not fit vector element type", .{});
                        return;
                    },
                }
                setResultType(func, inst_id, 0, inst.ty);
            },

            .extractlane => {
                if (ops.len != 2 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "extractlane requires vector and integer lane index", .{});
                    return;
                }
                const v_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const v_td = self.mod.types.get(v_ty) orelse .void;
                if (v_td != .vec) {
                    try self.report("HIR-E021", span, "extractlane first operand must be a fixed vector", .{});
                    return;
                }
                switch (ops[1]) {
                    .value => |iv| if (!isIntType(self.mod.types.get(func.values.items[iv.toIndex().?].ty).?)) {
                        try self.report("HIR-E021", span, "extractlane index must be scalar integer", .{});
                        return;
                    },
                    .literal => |l| if (!self.literalFitsType(l, types.TypePool.isize_id) or (l == .int and l.int < 0)) {
                        try self.report("HIR-E022", span, "extractlane literal index must be non-negative isize", .{});
                        return;
                    },
                }
                setResultType(func, inst_id, 0, v_td.vec.elem);
            },

            .insertlane => {
                if (ops.len != 3 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "insertlane requires vector, scalar element, and integer lane index", .{});
                    return;
                }
                const v_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const v_td = self.mod.types.get(v_ty) orelse .void;
                if (v_td != .vec) {
                    try self.report("HIR-E021", span, "insertlane first operand must be a fixed vector", .{});
                    return;
                }
                switch (ops[1]) {
                    .value => |ev| if (!ids.TypeId.eql(func.values.items[ev.toIndex().?].ty, v_td.vec.elem)) {
                        try self.report("HIR-E021", span, "insertlane element type mismatch", .{});
                        return;
                    },
                    .literal => |l| if (!self.literalFitsType(l, v_td.vec.elem)) {
                        try self.report("HIR-E022", span, "insertlane literal does not fit vector element type", .{});
                        return;
                    },
                }
                switch (ops[2]) {
                    .value => |iv| if (!isIntType(self.mod.types.get(func.values.items[iv.toIndex().?].ty).?)) {
                        try self.report("HIR-E021", span, "insertlane index must be scalar integer", .{});
                        return;
                    },
                    .literal => |l| if (!self.literalFitsType(l, types.TypePool.isize_id) or (l == .int and l.int < 0)) {
                        try self.report("HIR-E022", span, "insertlane literal index must be non-negative isize", .{});
                        return;
                    },
                }
                setResultType(func, inst_id, 0, v_ty);
            },

            .shuffle => {
                if (ops.len != 2 or ops[0] != .value or ops[1] != .value or extra != .shuffle_mask) {
                    try self.report("HIR-E021", span, "shuffle requires 2 vector operands and index mask", .{});
                    return;
                }
                const t0 = func.values.items[ops[0].value.toIndex().?].ty;
                const t1 = func.values.items[ops[1].value.toIndex().?].ty;
                if (!ids.TypeId.eql(t0, t1)) {
                    try self.report("HIR-E021", span, "shuffle inputs must have identical vector type", .{});
                    return;
                }
                const td = self.mod.types.get(t0) orelse .void;
                if (td != .vec) {
                    try self.report("HIR-E021", span, "shuffle operands must be fixed vectors", .{});
                    return;
                }
                const mask = extra.shuffle_mask.slice(u32, func.shuffle_indices.items);
                if (mask.len == 0) {
                    try self.report("HIR-E021", span, "shuffle index mask cannot be empty", .{});
                    return;
                }
                const max_idx: u64 = @as(u64, td.vec.lanes) * 2;
                for (mask) |lane_i| {
                    if (@as(u64, lane_i) >= max_idx) {
                        try self.report("HIR-E021", span, "shuffle index {d} out of bounds for 2*{d} input lanes", .{ lane_i, td.vec.lanes });
                        return;
                    }
                }
                const res_ty = (try self.internMaybeVec(@intCast(mask.len), td.vec.elem, span)) orelse return;
                setResultType(func, inst_id, 0, res_ty);
            },

            .vselect => {
                if (ops.len != 3 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "vselect requires bool vector mask and 2 matching vector values", .{});
                    return;
                }
                const mask_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const mask_td = self.mod.types.get(mask_ty) orelse .void;
                if (mask_td != .vec or !ids.TypeId.eql(mask_td.vec.elem, types.TypePool.bool_id)) {
                    try self.report("HIR-E021", span, "vselect mask must have type vec<N, bool>", .{});
                    return;
                }
                const common_ty = (try self.resolveCommonOperandType(func, ops[1], ops[2], span)) orelse return;
                const val_td = self.mod.types.get(common_ty) orelse .void;
                if (val_td != .vec or val_td.vec.lanes != mask_td.vec.lanes) {
                    try self.report("HIR-E021", span, "vselect value vectors must match mask lane count", .{});
                    return;
                }
                setResultType(func, inst_id, 0, common_ty);
            },

            .reduce_add, .reduce_mul, .reduce_min_s, .reduce_min_u, .reduce_max_s, .reduce_max_u => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "'{s}' requires 1 vector operand", .{meta.mnemonic});
                    return;
                }
                const v_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const v_td = self.mod.types.get(v_ty) orelse .void;
                if (v_td != .vec or !isIntType(self.mod.types.get(v_td.vec.elem).?)) {
                    try self.report("HIR-E021", span, "'{s}' requires integer vector operand", .{meta.mnemonic});
                    return;
                }
                setResultType(func, inst_id, 0, v_td.vec.elem);
            },

            .reduce_and, .reduce_or, .reduce_xor => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "'{s}' requires 1 vector operand", .{meta.mnemonic});
                    return;
                }
                const v_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const v_td = self.mod.types.get(v_ty) orelse .void;
                if (v_td != .vec) {
                    try self.report("HIR-E021", span, "'{s}' requires vector operand", .{meta.mnemonic});
                    return;
                }
                const elem_td = self.mod.types.get(v_td.vec.elem).?;
                if (!isIntType(elem_td) and elem_td != .bool) {
                    try self.report("HIR-E021", span, "'{s}' requires integer or bool vector operand", .{meta.mnemonic});
                    return;
                }
                setResultType(func, inst_id, 0, v_td.vec.elem);
            },

            .reduce_any, .reduce_all => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "'{s}' requires 1 bool vector operand", .{meta.mnemonic});
                    return;
                }
                const v_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const v_td = self.mod.types.get(v_ty) orelse .void;
                if (v_td != .vec or !ids.TypeId.eql(v_td.vec.elem, types.TypePool.bool_id)) {
                    try self.report("HIR-E021", span, "'{s}' requires vec<N, bool> operand", .{meta.mnemonic});
                    return;
                }
                setResultType(func, inst_id, 0, types.TypePool.bool_id);
            },

            .reduce_fadd, .reduce_fmul, .reduce_fmin, .reduce_fmax => {
                if (ops.len != 1 or ops[0] != .value) {
                    try self.report("HIR-E021", span, "'{s}' requires 1 FP vector operand", .{meta.mnemonic});
                    return;
                }
                const v_ty = func.values.items[ops[0].value.toIndex().?].ty;
                const v_td = self.mod.types.get(v_ty) orelse .void;
                if (v_td != .vec or fpRank(self.mod.types.get(v_td.vec.elem).?) == null) {
                    try self.report("HIR-E021", span, "'{s}' requires floating-point vector operand", .{meta.mnemonic});
                    return;
                }
                setResultType(func, inst_id, 0, v_td.vec.elem);
            },

            .vload_masked => {
                if (ops.len != 3 or ops[0] != .value or ops[1] != .value or ops[2] != .value) {
                    try self.report("HIR-E021", span, "vload.masked requires pointer, bool mask vector, and passthrough vector", .{});
                    return;
                }
                const dst_td = self.mod.types.get(inst.ty) orelse .void;
                if (dst_td != .vec) {
                    try self.report("HIR-E020", span, "vload.masked type parameter must be fixed vector", .{});
                    return;
                }
                if (!isDataPtr(self.mod.types.get(func.values.items[ops[0].value.toIndex().?].ty).?)) {
                    try self.report("HIR-E021", span, "vload.masked base must be a data pointer", .{});
                    return;
                }
                const mask_td = self.mod.types.get(func.values.items[ops[1].value.toIndex().?].ty) orelse .void;
                if (mask_td != .vec or !ids.TypeId.eql(mask_td.vec.elem, types.TypePool.bool_id) or mask_td.vec.lanes != dst_td.vec.lanes) {
                    try self.report("HIR-E021", span, "vload.masked mask must be vec<N, bool> matching result lanes", .{});
                    return;
                }
                if (!ids.TypeId.eql(func.values.items[ops[2].value.toIndex().?].ty, inst.ty)) {
                    try self.report("HIR-E021", span, "vload.masked passthrough must match result vector type", .{});
                    return;
                }
                setResultType(func, inst_id, 0, inst.ty);
            },

            .vstore_masked => {
                if (ops.len != 3 or ops[0] != .value or ops[1] != .value or ops[2] != .value) {
                    try self.report("HIR-E021", span, "vstore.masked requires pointer, vector value, and bool mask vector", .{});
                    return;
                }
                if (!isDataPtr(self.mod.types.get(func.values.items[ops[0].value.toIndex().?].ty).?)) {
                    try self.report("HIR-E021", span, "vstore.masked base must be a data pointer", .{});
                    return;
                }
                const val_td = self.mod.types.get(func.values.items[ops[1].value.toIndex().?].ty) orelse .void;
                const mask_td = self.mod.types.get(func.values.items[ops[2].value.toIndex().?].ty) orelse .void;
                if (val_td != .vec) {
                    try self.report("HIR-E021", span, "vstore.masked value must be a fixed vector", .{});
                    return;
                }
                if (mask_td != .vec or !ids.TypeId.eql(mask_td.vec.elem, types.TypePool.bool_id) or mask_td.vec.lanes != val_td.vec.lanes) {
                    try self.report("HIR-E021", span, "vstore.masked mask must be vec<N, bool> matching value lanes", .{});
                    return;
                }
            },

            .gather => {
                if (ops.len != 4 or ops[0] != .value or ops[1] != .value or ops[2] != .value or ops[3] != .value) {
                    try self.report("HIR-E021", span, "gather requires pointer, isize offsets vector, bool mask vector, and passthrough vector", .{});
                    return;
                }
                const dst_td = self.mod.types.get(inst.ty) orelse .void;
                if (dst_td != .vec) {
                    try self.report("HIR-E020", span, "gather type parameter must be fixed vector", .{});
                    return;
                }
                if (!isDataPtr(self.mod.types.get(func.values.items[ops[0].value.toIndex().?].ty).?)) {
                    try self.report("HIR-E021", span, "gather base must be a data pointer", .{});
                    return;
                }
                const off_td = self.mod.types.get(func.values.items[ops[1].value.toIndex().?].ty) orelse .void;
                if (off_td != .vec or !ids.TypeId.eql(off_td.vec.elem, types.TypePool.isize_id) or off_td.vec.lanes != dst_td.vec.lanes) {
                    try self.report("HIR-E021", span, "gather offsets must be vec<N, isize> matching result lanes", .{});
                    return;
                }
                const mask_td = self.mod.types.get(func.values.items[ops[2].value.toIndex().?].ty) orelse .void;
                if (mask_td != .vec or !ids.TypeId.eql(mask_td.vec.elem, types.TypePool.bool_id) or mask_td.vec.lanes != dst_td.vec.lanes) {
                    try self.report("HIR-E021", span, "gather mask must be vec<N, bool> matching result lanes", .{});
                    return;
                }
                if (!ids.TypeId.eql(func.values.items[ops[3].value.toIndex().?].ty, inst.ty)) {
                    try self.report("HIR-E021", span, "gather passthrough must match result vector type", .{});
                    return;
                }
                setResultType(func, inst_id, 0, inst.ty);
            },

            .atomic_load => {
                if (ops.len != 1 or ops[0] != .value or extra != .atomic_attrs) {
                    try self.report("HIR-E021", span, "atomic.load requires 1 pointer operand and atomic attributes", .{});
                    return;
                }
                const attrs = extra.atomic_attrs;
                if (attrs.scope != .system) {
                    try self.report("HIR-E021", span, "unsupported atomic scope '{s}' (only 'system' scope is supported on CPU targets)", .{@tagName(attrs.scope)});
                    return;
                }
                switch (attrs.order) {
                    .relaxed, .acquire, .seq_cst => {},
                    .release, .acq_rel => {
                        try self.report("HIR-E021", span, "atomic.load cannot use '{s}' ordering", .{@tagName(attrs.order)});
                        return;
                    },
                }
                const ptr_td = self.mod.types.get(func.values.items[ops[0].value.toIndex().?].ty) orelse .void;
                if (!isCpuAtomicPtr(ptr_td)) {
                    try self.report("HIR-E021", span, "atomic.load base must be ptr<host> or ptr<generic>", .{});
                    return;
                }
                const val_td = self.mod.types.get(inst.ty) orelse .void;
                const elem_size = supportedAtomicByteSize(val_td) orelse {
                    try self.report("HIR-E020", span, "unsupported atomic.load type (only i8, i16, i32, i64 are supported in baseline)", .{});
                    return;
                };
                if (!try self.verifyAtomicAlignment(attrs, elem_size, span, meta.mnemonic)) return;
                setResultType(func, inst_id, 0, inst.ty);
            },

            .atomic_store => {
                if (ops.len != 2 or ops[0] != .value or ops[1] != .value or extra != .atomic_attrs) {
                    try self.report("HIR-E021", span, "atomic.store requires pointer, typed integer value, and atomic attributes", .{});
                    return;
                }
                const attrs = extra.atomic_attrs;
                if (attrs.scope != .system) {
                    try self.report("HIR-E021", span, "unsupported atomic scope '{s}' (only 'system' scope is supported on CPU targets)", .{@tagName(attrs.scope)});
                    return;
                }
                switch (attrs.order) {
                    .relaxed, .release, .seq_cst => {},
                    .acquire, .acq_rel => {
                        try self.report("HIR-E021", span, "atomic.store cannot use '{s}' ordering", .{@tagName(attrs.order)});
                        return;
                    },
                }
                const ptr_td = self.mod.types.get(func.values.items[ops[0].value.toIndex().?].ty) orelse .void;
                if (!isCpuAtomicPtr(ptr_td)) {
                    try self.report("HIR-E021", span, "atomic.store base must be ptr<host> or ptr<generic>", .{});
                    return;
                }
                const val_ty = func.values.items[ops[1].value.toIndex().?].ty;
                const val_td = self.mod.types.get(val_ty) orelse .void;
                const elem_size = supportedAtomicByteSize(val_td) orelse {
                    try self.report("HIR-E020", span, "unsupported atomic.store value type (only i8, i16, i32, i64 are supported in baseline)", .{});
                    return;
                };
                if (!try self.verifyAtomicAlignment(attrs, elem_size, span, meta.mnemonic)) return;
            },

            .atomic_rmw_xchg,
            .atomic_rmw_add,
            .atomic_rmw_sub,
            .atomic_rmw_and,
            .atomic_rmw_or,
            .atomic_rmw_xor,
            .atomic_rmw_min_s,
            .atomic_rmw_min_u,
            .atomic_rmw_max_s,
            .atomic_rmw_max_u,
            => {
                if (ops.len != 2 or ops[0] != .value or ops[1] != .value or extra != .atomic_attrs) {
                    try self.report("HIR-E021", span, "'{s}' requires pointer, typed integer value, and atomic attributes", .{meta.mnemonic});
                    return;
                }
                const attrs = extra.atomic_attrs;
                if (attrs.scope != .system) {
                    try self.report("HIR-E021", span, "unsupported atomic scope '{s}' (only 'system' scope is supported on CPU targets)", .{@tagName(attrs.scope)});
                    return;
                }
                const ptr_td = self.mod.types.get(func.values.items[ops[0].value.toIndex().?].ty) orelse .void;
                if (!isCpuAtomicPtr(ptr_td)) {
                    try self.report("HIR-E021", span, "'{s}' base must be ptr<host> or ptr<generic>", .{meta.mnemonic});
                    return;
                }
                const val_ty = func.values.items[ops[1].value.toIndex().?].ty;
                const val_td = self.mod.types.get(val_ty) orelse .void;
                const elem_size = supportedAtomicByteSize(val_td) orelse {
                    try self.report("HIR-E020", span, "unsupported atomic RMW width for '{s}' (only i8, i16, i32, i64 are supported in baseline)", .{meta.mnemonic});
                    return;
                };
                if (!try self.verifyAtomicAlignment(attrs, elem_size, span, meta.mnemonic)) return;
                setResultType(func, inst_id, 0, val_ty);
            },

            .atomic_cmpxchg, .atomic_cmpxchg_weak => {
                if (ops.len != 3 or ops[0] != .value or ops[1] != .value or ops[2] != .value or extra != .atomic_attrs) {
                    try self.report("HIR-E021", span, "'{s}' requires pointer, typed expected, typed desired, and success/failure attributes", .{meta.mnemonic});
                    return;
                }
                const attrs = extra.atomic_attrs;
                if (attrs.scope != .system) {
                    try self.report("HIR-E021", span, "unsupported atomic scope '{s}' (only 'system' scope is supported on CPU targets)", .{@tagName(attrs.scope)});
                    return;
                }
                const fail_ord = attrs.failure_order orelse {
                    try self.report("HIR-E021", span, "'{s}' missing failure ordering", .{meta.mnemonic});
                    return;
                };
                if (!isValidCasPair(attrs.order, fail_ord)) {
                    try self.report("HIR-E021", span, "'{s}' invalid success({s})/failure({s}) ordering pair", .{
                        meta.mnemonic,
                        @tagName(attrs.order),
                        @tagName(fail_ord),
                    });
                    return;
                }
                const ptr_td = self.mod.types.get(func.values.items[ops[0].value.toIndex().?].ty) orelse .void;
                if (!isCpuAtomicPtr(ptr_td)) {
                    try self.report("HIR-E021", span, "'{s}' base must be ptr<host> or ptr<generic>", .{meta.mnemonic});
                    return;
                }
                const exp_ty = func.values.items[ops[1].value.toIndex().?].ty;
                const des_ty = func.values.items[ops[2].value.toIndex().?].ty;
                if (!ids.TypeId.eql(exp_ty, des_ty)) {
                    try self.report("HIR-E021", span, "'{s}' expected and desired operands must have matching type", .{meta.mnemonic});
                    return;
                }
                const val_td = self.mod.types.get(exp_ty) orelse .void;
                const elem_size = supportedAtomicByteSize(val_td) orelse {
                    try self.report("HIR-E020", span, "unsupported compare-exchange type for '{s}' (only i8, i16, i32, i64 are supported in baseline)", .{meta.mnemonic});
                    return;
                };
                if (!try self.verifyAtomicAlignment(attrs, elem_size, span, meta.mnemonic)) return;
                setResultType(func, inst_id, 0, exp_ty);
                setResultType(func, inst_id, 1, types.TypePool.bool_id);
            },

            .fence => {
                if (ops.len != 0 or extra != .atomic_attrs) {
                    try self.report("HIR-E021", span, "fence takes 0 operands and order attribute", .{});
                    return;
                }
                const attrs = extra.atomic_attrs;
                if (attrs.scope != .system) {
                    try self.report("HIR-E021", span, "unsupported fence scope '{s}' (only 'system' scope is supported on CPU targets)", .{@tagName(attrs.scope)});
                    return;
                }
                if (attrs.order == .relaxed) {
                    try self.report("HIR-E021", span, "fence cannot use 'relaxed' ordering", .{});
                    return;
                }
            },

            .scatter => {
                if (ops.len != 4 or ops[0] != .value or ops[1] != .value or ops[2] != .value or ops[3] != .value) {
                    try self.report("HIR-E021", span, "scatter requires pointer, isize offsets vector, value vector, and bool mask vector", .{});
                    return;
                }
                if (!isDataPtr(self.mod.types.get(func.values.items[ops[0].value.toIndex().?].ty).?)) {
                    try self.report("HIR-E021", span, "scatter base must be a data pointer", .{});
                    return;
                }
                const val_td = self.mod.types.get(func.values.items[ops[2].value.toIndex().?].ty) orelse .void;
                if (val_td != .vec) {
                    try self.report("HIR-E021", span, "scatter value must be a fixed vector", .{});
                    return;
                }
                const off_td = self.mod.types.get(func.values.items[ops[1].value.toIndex().?].ty) orelse .void;
                if (off_td != .vec or !ids.TypeId.eql(off_td.vec.elem, types.TypePool.isize_id) or off_td.vec.lanes != val_td.vec.lanes) {
                    try self.report("HIR-E021", span, "scatter offsets must be vec<N, isize> matching value lanes", .{});
                    return;
                }
                const mask_td = self.mod.types.get(func.values.items[ops[3].value.toIndex().?].ty) orelse .void;
                if (mask_td != .vec or !ids.TypeId.eql(mask_td.vec.elem, types.TypePool.bool_id) or mask_td.vec.lanes != val_td.vec.lanes) {
                    try self.report("HIR-E021", span, "scatter mask must be vec<N, bool> matching value lanes", .{});
                    return;
                }
            },
        }
    }
};

/// Verifies structural, CFG, dominance, symbol, and type invariants of `mod`.
/// `verify` for passes that rewrite the bodies of a few functions of a verified module: checks the
/// module-level items and the functions with `changed[index]` set. The caller vouches that the
/// module was verified before and that nothing else has been modified since.
pub fn verifyChanged(mod: *module_mod.Module, diags: *diag.DiagnosticBag, opts: VerifyOptions, changed: []const bool) VerifyError!void {
    std.debug.assert(changed.len == mod.functions.items.len);
    return verifyFunctions(mod, diags, opts, changed);
}

pub fn verify(mod: *module_mod.Module, diags: *diag.DiagnosticBag, opts: VerifyOptions) VerifyError!void {
    return verifyFunctions(mod, diags, opts, null);
}

fn verifyFunctions(mod: *module_mod.Module, diags: *diag.DiagnosticBag, opts: VerifyOptions, only: ?[]const bool) VerifyError!void {
    mod.verified_revision = null;

    var verifier: Verifier = .{
        .mod = mod,
        .diags = diags,
        .opts = opts,
    };
    defer verifier.deinit();

    try verifier.verifyModuleGlobals();
    for (mod.functions.items, 0..) |*func, i| {
        if (only) |set| if (!set[i]) continue;
        try verifier.verifyFunction(func);
    }

    if (verifier.had_error) {
        return error.VerificationFailed;
    }
    mod.markVerified();
}

const context = @import("../core/context.zig");
const parser = @import("parser.zig");

fn verifySource(src: []const u8, opts: VerifyOptions) !void {
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();

    try verify(&mod, &diags, opts);
    try std.testing.expect(mod.isVerified());
}

fn expectVerifyFail(src: []const u8, expected_code: []const u8, opts: VerifyOptions) !void {
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();

    try std.testing.expectError(error.VerificationFailed, verify(&mod, &diags, opts));
    try std.testing.expect(!mod.isVerified());
    try std.testing.expect(diags.hasErrors());
    try std.testing.expectEqualStrings(expected_code, diags.items.items[0].code);
}

fn expectVerifyFailMsg(src: []const u8, expected_code: []const u8, expected_substr: []const u8, opts: VerifyOptions) !void {
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();

    try std.testing.expectError(error.VerificationFailed, verify(&mod, &diags, opts));
    try std.testing.expect(!mod.isVerified());
    try std.testing.expect(diags.hasErrors());
    try std.testing.expectEqualStrings(expected_code, diags.items.items[0].code);
    try std.testing.expect(std.mem.indexOf(u8, diags.items.items[0].message, expected_substr) != null);
}

test "verifier positive cases including irreducible cfg and allow_unreachable_blocks" {
    const sum_src =
        \\hir 0.1
        \\module @example
        \\
        \\func @sum(%n: i64) -> i64 {
        \\entry:
        \\    jump loop(0, 0)
        \\loop(%i: i64, %acc: i64):
        \\    %more = icmp.ult %i, %n
        \\    branch %more, body, exit(%acc)
        \\body:
        \\    %next = add %i, 1
        \\    %total = add %acc, %i
        \\    jump loop(%next, %total)
        \\exit(%result: i64):
        \\    ret %result
        \\}
    ;
    try verifySource(sum_src, .{});

    const globals_src =
        \\hir 0.1
        \\module @globals
        \\
        \\type @Pair = struct<i32, i64>
        \\global @counter: i64 [align(8)] = 0
        \\global @label: array<3, i8> [readonly] = [65, 66, 0]
        \\extern func @puts(%s: ptr) -> i32 [cc(c)]
        \\
        \\func @main() -> i32 [cc(c), export] {
        \\entry:
        \\    %p = addr @label
        \\    %status = call @puts(%p)
        \\    ret %status
        \\}
    ;
    try verifySource(globals_src, .{});

    // Irreducible CFG (two-entry loop L1 <-> L2 entered from entry).
    const irreducible_src =
        \\hir 0.1
        \\module @irred
        \\
        \\func @irred(%flag: bool, %x: i32) -> i32 {
        \\entry:
        \\    branch %flag, L1(%x), L2(%x)
        \\L1(%a: i32):
        \\    %c1 = icmp.eq %a, 0
        \\    branch %c1, exit(%a), L2(%a)
        \\L2(%b: i32):
        \\    %next = add %b, 1
        \\    %c2 = icmp.eq %next, 10
        \\    branch %c2, exit(%next), L1(%next)
        \\exit(%r: i32):
        \\    ret %r
        \\}
    ;
    try verifySource(irreducible_src, .{});

    // Unreachable block legal only when allow_unreachable_blocks = true.
    const unreach_src =
        \\hir 0.1
        \\module @unreach
        \\
        \\func @f() -> i32 {
        \\entry:
        \\    ret 0
        \\dead:
        \\    ret 1
        \\}
    ;
    try expectVerifyFail(unreach_src, "HIR-E015", .{ .allow_unreachable_blocks = false });
    try verifySource(unreach_src, .{ .allow_unreachable_blocks = true });
}

test "verifier negative cases and deterministic error codes" {
    // Incoming edge to entry block.
    try expectVerifyFail(
        \\hir 0.1
        \\module @m
        \\func @f() -> void {
        \\entry:
        \\    jump entry
        \\}
    , "HIR-E012", .{});

    // Forward SSA use within same block (dominance violation).
    try expectVerifyFail(
        \\hir 0.1
        \\module @m
        \\func @f(%x: i32) -> i32 {
        \\entry:
        \\    %a = add %b, 1
        \\    %b = add %x, 1
        \\    ret %a
        \\}
    , "HIR-E016", .{});

    // Cross-block dominance violation (sibling branch).
    try expectVerifyFail(
        \\hir 0.1
        \\module @m
        \\func @f(%c: bool, %x: i32) -> i32 {
        \\entry:
        \\    branch %c, left, right
        \\left:
        \\    %v = add %x, 1
        \\    jump done
        \\right:
        \\    jump done
        \\done:
        \\    %r = add %v, 1
        \\    ret %r
        \\}
    , "HIR-E016", .{});

    // Edge argument count mismatch.
    try expectVerifyFail(
        \\hir 0.1
        \\module @m
        \\func @f(%x: i32) -> i32 {
        \\entry:
        \\    jump next
        \\next(%a: i32):
        \\    ret %a
        \\}
    , "HIR-E017", .{});

    // Undefined callee in call.
    try expectVerifyFail(
        \\hir 0.1
        \\module @m
        \\func @f() -> i32 {
        \\entry:
        \\    %r = call @missing()
        \\    ret %r
        \\}
    , "HIR-E018", .{});

    // Ambiguous untyped literals in binary operation.
    try expectVerifyFail(
        \\hir 0.1
        \\module @m
        \\func @f() -> i32 {
        \\entry:
        \\    %r = add 1, 2
        \\    ret %r
        \\}
    , "HIR-E021", .{});

    // Operand type mismatch.
    try expectVerifyFail(
        \\hir 0.1
        \\module @m
        \\func @f(%a: i32, %b: i64) -> i32 {
        \\entry:
        \\    %r = add %a, %b
        \\    ret %r
        \\}
    , "HIR-E021", .{});

    // Ordered comparison on function pointers is disallowed.
    try expectVerifyFail(
        \\hir 0.1
        \\module @m
        \\func @f(%a: fnptr<()->void, c>, %b: fnptr<()->void, c>) -> bool {
        \\entry:
        \\    %r = ptrcmp.lt %a, %b
        \\    ret %r
        \\}
    , "HIR-E021", .{});

    // Invalid bitcast (pointer or mismatched size).
    try expectVerifyFail(
        \\hir 0.1
        \\module @m
        \\func @f(%p: ptr) -> i64 {
        \\entry:
        \\    %r = bitcast.i64 %p
        \\    ret %r
        \\}
    , "HIR-E021", .{});

    // Integer literal out of range for type.
    try expectVerifyFail(
        \\hir 0.1
        \\module @m
        \\func @f() -> i8 {
        \\entry:
        \\    %r = const.i8 256
        \\    ret %r
        \\}
    , "HIR-E022", .{});
    try expectVerifyFail(
        \\hir 0.1
        \\module @m
        \\func @f() -> i8 {
        \\entry:
        \\    %r = const.i8 -129
        \\    ret %r
        \\}
    , "HIR-E022", .{});

    // Duplicate switch case after bit-pattern normalization (-1 == 0xff for i8).
    try expectVerifyFail(
        \\hir 0.1
        \\module @m
        \\func @f(%x: i8) -> i8 {
        \\entry:
        \\    switch %x, d, [-1: d, 0xff: d]
        \\d:
        \\    ret %x
        \\}
    , "HIR-E023", .{});
}

fn verifyOomScenario(allocator: std.mem.Allocator) !void {
    const src =
        \\hir 0.1
        \\module @oom
        \\func @sum(%n: i64) -> i64 {
        \\entry:
        \\    jump loop(0, 0)
        \\loop(%i: i64, %acc: i64):
        \\    %more = icmp.ult %i, %n
        \\    branch %more, body, exit(%acc)
        \\body:
        \\    %next = add %i, 1
        \\    %total = add %acc, %i
        \\    jump loop(%next, %total)
        \\exit(%result: i64):
        \\    ret %result
        \\}
    ;
    var ctx = context.Context.init(allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(allocator, 16);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();

    try verify(&mod, &diags, .{});
}

test "verifier oom cleanup" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, verifyOomScenario, .{});
}

test "verifier validates fixed vector ops and rejects invalid masks, shuffle indices, lane mismatches, and volatile vectors" {
    const ok_src =
        \\hir 0.1
        \\module @vec_ok requires [simd]
        \\func @v(%p: ptr<generic>, %a: i32, %b: i32) -> i32 {
        \\entry:
        \\    %va = splat.vec<4, i32> %a
        \\    %vb = splat.vec<4, i32> %b
        \\    %vc = add %va, %vb
        \\    %mask = icmp.sgt %vc, %va
        \\    %vd = vselect %mask, %vc, %vb
        \\    %shuf = shuffle %vc, %vd, [0, 5, 2]
        \\    %vld = vload.masked.vec<3, i32> %p, %mask2, %shuf [align(4)]
        \\    %mask2 = splat.vec<3, bool> true
        \\    vstore.masked %p, %vld, %mask2 [align(4)]
        \\    %sum = reduce.add %vld
        \\    ret %sum
        \\}
    ;
    // Note: %mask2 must be defined before %vld in SSA order!
    _ = ok_src;

    const ok_ssa_src =
        \\hir 0.1
        \\module @vec_ok requires [simd]
        \\func @v(%p: ptr<generic>, %a: i32, %b: i32) -> i32 {
        \\entry:
        \\    %va = splat.vec<4, i32> %a
        \\    %vb = splat.vec<4, i32> %b
        \\    %vc = add %va, %vb
        \\    %mask = icmp.sgt %vc, %va
        \\    %vd = vselect %mask, %vc, %vb
        \\    %shuf = shuffle %vc, %vd, [0, 5, 2]
        \\    %mask3 = splat.vec<3, bool> true
        \\    %vld = vload.masked.vec<3, i32> %p, %mask3, %shuf [align(4)]
        \\    vstore.masked %p, %vld, %mask3 [align(4)]
        \\    %sum = reduce.add %vld
        \\    ret %sum
        \\}
    ;
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, ok_ssa_src, &diags);
    defer mod.deinit();
    try verify(&mod, &diags, .{});

    // Negative: non-bool vector mask in vselect
    try expectVerifyFail(
        \\hir 0.1
        \\module @bad requires [simd]
        \\func @f(%x: vec<4, i32>) -> vec<4, i32> {
        \\entry:
        \\    %r = vselect %x, %x, %x
        \\    ret %r
        \\}
    , "HIR-E021", .{});

    // Negative: shuffle index >= 2*N
    try expectVerifyFail(
        \\hir 0.1
        \\module @bad requires [simd]
        \\func @f(%x: vec<4, i32>) -> vec<2, i32> {
        \\entry:
        \\    %r = shuffle %x, %x, [0, 8]
        \\    ret %r
        \\}
    , "HIR-E021", .{});

    // Negative: volatile vector load forbidden in core/simd
    try expectVerifyFail(
        \\hir 0.1
        \\module @bad requires [simd]
        \\func @f(%p: ptr<generic>) -> vec<4, i32> {
        \\entry:
        \\    %r = load.vec<4, i32> %p [align(4), volatile]
        \\    ret %r
        \\}
    , "HIR-E021", .{});
}

test "atomic verification rules and negative rejections" {
    try verifySource(
        \\hir 0.1
        \\module @atomics_ok requires [atomics]
        \\func @a(%p: ptr<host>, %v32: i32, %v8: i8) -> bool {
        \\entry:
        \\    %x = atomic.load.i32 %p [order(acquire), align(4)]
        \\    atomic.store %p, %v32 [order(release), align(4)]
        \\    %old = atomic.rmw.add %p, %v32 [order(acq_rel), align(4)]
        \\    %obs, %ok = atomic.cmpxchg %p, %old, %x [success(seq_cst), failure(acquire), align(4)]
        \\    atomic.store %p, %v8 [order(relaxed), align(1)]
        \\    fence [order(seq_cst)]
        \\    ret %ok
        \\}
    , .{});

    // Missing requires [atomics]
    try expectVerifyFail(
        \\hir 0.1
        \\module @no_cap
        \\func @f(%p: ptr<host>) -> i64 {
        \\entry:
        \\    %x = atomic.load.i64 %p [order(relaxed), align(8)]
        \\    ret %x
        \\}
    , "HIR-E004", .{});

    // Illegal atomic.load ordering (release)
    try expectVerifyFail(
        \\hir 0.1
        \\module @bad_ld requires [atomics]
        \\func @f(%p: ptr<host>) -> i64 {
        \\entry:
        \\    %x = atomic.load.i64 %p [order(release), align(8)]
        \\    ret %x
        \\}
    , "HIR-E021", .{});

    // Illegal atomic.store ordering (acquire)
    try expectVerifyFail(
        \\hir 0.1
        \\module @bad_st requires [atomics]
        \\func @f(%p: ptr<host>, %v: i64) -> void {
        \\entry:
        \\    atomic.store %p, %v [order(acquire), align(8)]
        \\    ret
        \\}
    , "HIR-E021", .{});

    // Illegal relaxed fence
    try expectVerifyFail(
        \\hir 0.1
        \\module @bad_fence requires [atomics]
        \\func @f() -> void {
        \\entry:
        \\    fence [order(relaxed)]
        \\    ret
        \\}
    , "HIR-E021", .{});

    // Illegal CAS failure stronger than success / release failure
    try expectVerifyFail(
        \\hir 0.1
        \\module @bad_cas requires [atomics]
        \\func @f(%p: ptr<host>, %e: i64, %d: i64) -> bool {
        \\entry:
        \\    %o, %ok = atomic.cmpxchg %p, %e, %d [success(acquire), failure(seq_cst), align(8)]
        \\    ret %ok
        \\}
    , "HIR-E021", .{});

    try expectVerifyFail(
        \\hir 0.1
        \\module @bad_cas_rel requires [atomics]
        \\func @f(%p: ptr<host>, %e: i64, %d: i64) -> bool {
        \\entry:
        \\    %o, %ok = atomic.cmpxchg %p, %e, %d [success(acq_rel), failure(release), align(8)]
        \\    ret %ok
        \\}
    , "HIR-E021", .{});

    // Unaligned atomic (i64 with align(4))
    try expectVerifyFail(
        \\hir 0.1
        \\module @bad_align requires [atomics]
        \\func @f(%p: ptr<host>) -> i64 {
        \\entry:
        \\    %x = atomic.load.i64 %p [order(relaxed), align(4)]
        \\    ret %x
        \\}
    , "HIR-E021", .{});

    // Unsupported atomic width (i128, f64)
    try expectVerifyFail(
        \\hir 0.1
        \\module @bad_width requires [atomics]
        \\func @f(%p: ptr<host>) -> i128 {
        \\entry:
        \\    %x = atomic.load.i128 %p [order(seq_cst), align(16)]
        \\    ret %x
        \\}
    , "HIR-E020", .{});

    try expectVerifyFail(
        \\hir 0.1
        \\module @bad_fp requires [atomics]
        \\func @f(%p: ptr<host>, %x: f64) -> f64 {
        \\entry:
        \\    %old = atomic.rmw.xchg %p, %x [order(seq_cst), align(8)]
        \\    ret %old
        \\}
    , "HIR-E020", .{});

    // Unsupported non-system scope
    try expectVerifyFail(
        \\hir 0.1
        \\module @bad_scope requires [atomics]
        \\func @f(%p: ptr<host>) -> i32 {
        \\entry:
        \\    %x = atomic.load.i32 %p [order(acquire), scope(workgroup), align(4)]
        \\    ret %x
        \\}
    , "HIR-E021", .{});
}

test "isize zext/sext/trunc are accepted only when valid for 32- and 64-bit isize" {
    const ok =
        \\hir 0.1
        \\module @isz
        \\func @f(%a: i32, %w: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %x = zext.isize %a
        \\    %y = sext.isize %a
        \\    %n = trunc.i8 %a
        \\    %z = sext.isize %n
        \\    %t = trunc.isize %w
        \\    %u = trunc.i32 %x
        \\    %v = sext.i64 %y
        \\    %r = zext.i64 %t
        \\    ret %v
        \\}
    ;
    try verifySource(ok, .{});
    const bad = [_][]const u8{
        "zext.isize %w", // i64 -> isize is narrowing on 32-bit targets
        "sext.isize %w",
        "trunc.isize %a", // i32 -> isize is widening on 64-bit targets
        "trunc.i64 %x", // isize -> i64 widens on 32-bit targets
        "sext.i32 %x", // isize -> i32 narrows on 64-bit targets
        "zext.isize %x", // isize -> isize
    };
    for (bad) |ins| {
        var buf: [512]u8 = undefined;
        const src = try std.fmt.bufPrint(&buf,
            \\hir 0.1
            \\module @isz
            \\func @f(%a: i32, %w: i64) -> i32 [cc(c), export] {{
            \\entry:
            \\    %x = zext.isize %a
            \\    %bad = {s}
            \\    ret %a
            \\}}
        , .{ins});
        try std.testing.expectError(error.VerificationFailed, verifySource(src, .{}));
    }
}

test "narrow integer signext/zeroext ABI attribute verification and fnptr identity" {
    try verifySource(
        \\hir 0.1
        \\module @abi_ext_ok
        \\type @FnS = fnptr<(i8 [signext])->i16 [signext], c>
        \\extern func @ext_s(%x: i8 [signext]) -> i16 [signext] [cc(c)]
        \\func @f(%x: i8 [signext]) -> i16 [signext] [cc(c), export] {
        \\entry:
        \\    %r = call @ext_s(%x)
        \\    ret %r
        \\}
        \\func @caller(%x: i8 [signext]) -> i16 [signext] [cc(c), export] {
        \\entry:
        \\    %fp = addr @f
        \\    %r = call.indirect %fp(%x)
        \\    ret %r
        \\}
        \\func @get_exact_fp() -> fnptr<(i8 [signext])->i16 [signext], c> {
        \\entry:
        \\    %fp = addr @f
        \\    ret %fp
        \\}
    , .{});

    // Reject signext/zeroext on non-narrow types (i32, bool, f32, ptr) and fnptr.
    const bad_cases = [_][]const u8{
        "func @f(%x: i32 [signext]) -> void { entry: ret }",
        "func @f(%x: bool [zeroext]) -> void { entry: ret }",
        "func @f(%x: f32 [signext]) -> void { entry: ret }",
        "func @f(%x: ptr [zeroext]) -> void { entry: ret }",
        "func @f() -> i32 [signext] { entry: %c = const.i32 0 ret %c }",
        "func @f(%cb: fnptr<(i32 [signext])->void, c>) -> void { entry: ret }",
        "func @f(%cb: fnptr<(i8 [signext])->i64 [zeroext], c>) -> void { entry: ret }",
        // Mandatory C ABI boundary attributes:
        "extern func @f(%x: i8) -> void [cc(c)]",
        "func @f(%x: i16) -> void [cc(c), export] { entry: ret }",
        "func @f() -> i8 [cc(c), export] { entry: %c = const.i8 0 ret %c }",
        "func @f(%cb: fnptr<(i8)->i32, c>) -> void { entry: ret }",
        "func @f(%cb: fnptr<()->i16, c>) -> void { entry: ret }",
        "type @BadCb = fnptr<(i8)->i32, c>",
    };
    for (bad_cases) |decl| {
        var buf: [512]u8 = undefined;
        const src = try std.fmt.bufPrint(&buf, "hir 0.1\nmodule @abi_bad\n{s}\n", .{decl});
        try expectVerifyFail(src, "HIR-E021", .{});
    }

    // Internal (non-extern, non-export) functions may omit signext/zeroext even with cc(c).
    try verifySource(
        \\hir 0.1
        \\module @abi_internal_ok
        \\func @h(%x: i8) -> i16 {
        \\entry:
        \\    %z = zext.i16 %x
        \\    ret %z
        \\}
        \\func @hc(%x: i8) -> i16 [cc(c)] {
        \\entry:
        \\    %z = zext.i16 %x
        \\    ret %z
        \\}
    , .{});

    // Mismatched fnptr ext attribute rejected on call.indirect (passed to @expect_u expecting zeroext).
    try expectVerifyFail(
        \\hir 0.1
        \\module @abi_mismatch
        \\func @target(%x: i8 [signext]) -> i8 [signext] [cc(c)] {
        \\entry:
        \\    ret %x
        \\}
        \\func @expect_u(%cb: fnptr<(i8 [zeroext])->i8 [zeroext], c>, %x: i8) -> i8 [cc(c)] {
        \\entry:
        \\    %r = call.indirect %cb(%x)
        \\    ret %r
        \\}
        \\func @main(%x: i8) -> i8 [cc(c)] {
        \\entry:
        \\    %fp = addr @target
        \\    %r = call @expect_u(%fp, %x)
        \\    ret %r
        \\}
    , "HIR-E021", .{});

    // Direct addr @f mismatch: @f has i8 [signext], callee returns fnptr<(i8 [zeroext])->i8 [zeroext], c>.
    try expectVerifyFailMsg(
        \\hir 0.1
        \\module @abi_addr_mismatch
        \\func @f(%x: i8 [signext]) -> i8 [signext] [cc(c), export] {
        \\entry:
        \\    ret %x
        \\}
        \\func @get_fp() -> fnptr<(i8 [zeroext])->i8 [zeroext], c> {
        \\entry:
        \\    %fp = addr @f
        \\    ret %fp
        \\}
    , "HIR-E021", "return value type mismatch", .{});
}

test "P6.R4 verifyChanged: checks the listed functions and only those" {
    const alloc = std.testing.allocator;
    var ctx = @import("../core/context.zig").Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 8);
    defer diags.deinit();
    var mod = try @import("parser.zig").parse(&ctx,
        \\hir 0.1
        \\module @t
        \\func @a(%x: i64) -> i64 {
        \\entry:
        \\    ret %x
        \\}
        \\func @b(%x: i64) -> i64 {
        \\entry:
        \\    ret %x
        \\}
    , &diags);
    defer mod.deinit();
    try verify(&mod, &diags, .{});
    // Break @b: its block loses the terminator.
    mod.functions.items[1].blocks.items[0].insts.clearRetainingCapacity();
    _ = mod.bumpRevision();
    try verifyChanged(&mod, &diags, .{}, &.{ true, false }); // the caller's promise is not checked
    try std.testing.expect(mod.isVerified());
    _ = mod.bumpRevision();
    try std.testing.expectError(error.VerificationFailed, verifyChanged(&mod, &diags, .{}, &.{ false, true }));
    try std.testing.expect(!mod.isVerified());
}

test "M06/R01 variadic declarations, pointers and calls: round trip and refusals" {
    const printer = @import("printer.zig");
    const head = "hir 0.1\nmodule @t\n\nextern func @p(%f: ptr, ...) -> i32 [cc(c)]\nextern func @q(...) -> void [cc(c)]\n\n";
    const good = head ++
        \\func @f(%s: ptr, %x: f64, %c: fnptr<(ptr, ...)->i32, c>) -> i32 {
        \\entry:
        \\    %a = call @p(%s)
        \\    %b = call @p(%s, i32:-1, f64:%x, struct<i8, f32>:%v, ptr:null)
        \\    call @q(i64:%w)
        \\    %g = addr @p
        \\    %d = call.indirect %g(%s, i32:%b)
        \\    %e = call.indirect %c(%s, f64:1.5, i128:7)
        \\    ret %e
        \\}
        \\
    ;
    // Operands that are defined, for the text above.
    const src = try std.mem.replaceOwned(u8, std.testing.allocator, good, "entry:\n", "entry:\n    %v = load.struct<i8, f32> %s\n    %w = ptrtoint.i64 %s\n");
    defer std.testing.allocator.free(src);
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch {};
    {
        var diags = diag.DiagnosticBag.init(std.testing.allocator, 8);
        defer diags.deinit();
        errdefer for (diags.items.items) |d| std.debug.print("{s}\n", .{d.message});
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verify(&mod, &diags, .{});
        var out: std.Io.Writer.Allocating = .init(std.testing.allocator);
        defer out.deinit();
        try printer.printModule(&mod, &out.writer);
        try std.testing.expectEqualStrings(src, out.written());
    }
    const bad = [_][]const u8{
        "    %r = call @p(%s, f32:1.5)\n", // C promotes it to double
        "    %r = call @p(%s, i8:1)\n",
        "    %r = call @p(%s, i32:%x)\n",
        "    %r = call @p(i32:1)\n", // the fixed one is missing
        "    %r = call @p(%s, 1)\n", // no type
        "    call @g(i32:1)\n", // not variadic
        "    %h = addr @p\n    call @k(%h)\n", // `...` is part of the pointer type
    };
    for (bad) |line| {
        const text = try std.fmt.allocPrint(std.testing.allocator, head ++ "extern func @g(%a: i32) -> void [cc(c)]\nextern func @k(%a: fnptr<(ptr)->i32, c>) -> void [cc(c)]\nfunc @f(%s: ptr, %x: f64) -> void {{\nentry:\n{s}    ret\n}}\n", .{line});
        defer std.testing.allocator.free(text);
        var diags = diag.DiagnosticBag.init(std.testing.allocator, 8);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, text, &diags);
        defer mod.deinit();
        try std.testing.expectError(error.VerificationFailed, verify(&mod, &diags, .{}));
    }
    for ([_][]const u8{ "func @f(%a: ptr, ...) -> void [cc(c)] {\nentry:\n    ret\n}\n", "type @T = fnptr<(ptr, ...)->i32, hir>\n", "extern func @f(..., %a: ptr) -> void [cc(c)]\n" }) |decl| {
        const text = try std.mem.concat(std.testing.allocator, u8, &.{ "hir 0.1\nmodule @t\n", decl });
        defer std.testing.allocator.free(text);
        var diags = diag.DiagnosticBag.init(std.testing.allocator, 8);
        defer diags.deinit();
        if (parser.parse(&ctx, text, &diags)) |m| {
            var mod = m;
            mod.deinit();
            return error.TestUnexpectedResult;
        } else |_| {}
    }
}

test "M06/R01 tailcall: round trip, refusals, constant depth in the interpreter" {
    const printer = @import("printer.zig");
    const interp = @import("../interp/interp.zig");
    const head = "hir 0.1\nmodule @t\n\nextern func @p(%f: ptr, ...) -> i32 [cc(c)]\nextern func @n(%a: i64) -> i8 [signext] [cc(c)]\n\n";
    const src = head ++
        \\func @even(%n: i64) -> (i64, i32) {
        \\entry:
        \\    %z = icmp.eq %n, 0
        \\    branch %z, a, b
        \\a:
        \\    ret %n, 7
        \\b:
        \\    %m = sub %n, 1
        \\    tailcall @odd(%m)
        \\}
        \\
        \\func @odd(%n: i64) -> (i64, i32) {
        \\entry:
        \\    %m = sub %n, 1
        \\    %f = addr @even
        \\    tailcall.indirect %f(%m)
        \\}
        \\
        \\func @say(%s: ptr) -> i32 [cc(c)] {
        \\entry:
        \\    tailcall @p(%s, i32:3, f64:0.5)
        \\}
        \\
    ;
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch {};
    {
        var diags = diag.DiagnosticBag.init(std.testing.allocator, 8);
        defer diags.deinit();
        errdefer for (diags.items.items) |d| std.debug.print("{s}\n", .{d.message});
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verify(&mod, &diags, .{});
        var out: std.Io.Writer.Allocating = .init(std.testing.allocator);
        defer out.deinit();
        try printer.printModule(&mod, &out.writer);
        try std.testing.expectEqualStrings(src, out.written());
        var r = try interp.runFunction(std.testing.allocator, &mod, "even", &.{.{ .i64_val = 2000 }}, .{ .max_call_depth = 2 });
        defer r.deinit();
        try std.testing.expectEqual(0, r.status.returned[0].i64_val);
        try std.testing.expectEqual(7, r.status.returned[1].i32_val);
    }
    const bad = [_][]const u8{
        "func @f(%n: i64) -> i64 {\nentry:\n    tailcall @g(%n)\n}\nfunc @g(%n: i64) -> i32 {\nentry:\n    ret 1\n}\n",
        "func @f(%n: i64) -> void {\nentry:\n    tailcall @g(%n)\n}\nfunc @g(%n: i64) -> i32 {\nentry:\n    ret 1\n}\n",
        "func @f(%s: ptr) -> i32 {\nentry:\n    tailcall @p(%s)\n}\n", // another calling convention
        "func @f(%n: i64) -> i8 [zeroext] [cc(c)] {\nentry:\n    tailcall @n(%n)\n}\n", // another extension
        "func @f(%n: i64) -> i8 [signext] [cc(c)] {\nentry:\n    tailcall @n(%n, 1)\n}\n",
    };
    for (bad) |body| {
        const text = try std.mem.concat(std.testing.allocator, u8, &.{ head, body });
        defer std.testing.allocator.free(text);
        var diags = diag.DiagnosticBag.init(std.testing.allocator, 8);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, text, &diags);
        defer mod.deinit();
        try std.testing.expectError(error.VerificationFailed, verify(&mod, &diags, .{}));
    }
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 8);
    defer diags.deinit();
    try std.testing.expectError(error.SyntaxError, parser.parse(&ctx, head ++ "func @f(%n: i64) -> i64 {\nentry:\n    %r = tailcall @f(%n)\n}\n", &diags));
}

test "M06/R02 thread-local globals: round trip and refusals" {
    const printer = @import("printer.zig");
    const src =
        \\hir 0.1
        \\module @t
        \\
        \\extern global @far: i32 [tls]
        \\global @plain: i64 = 1
        \\global @near: ptr [align(16), tls, export] = addr(@plain)
        \\func @f() -> ptr {
        \\entry:
        \\    %a = addr @near
        \\    ret %a
        \\}
        \\
    ;
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch {};
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 8);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verify(&mod, &diags, .{});
    var out: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer out.deinit();
    try printer.printModule(&mod, &out.writer);
    try std.testing.expectEqualStrings(src, out.written());
    // No link-time constant; and only variables can be thread-local.
    try expectVerifyFail("hir 0.1\nmodule @t\nglobal @x: i32 [tls] = 1\nglobal @p: ptr = addr(@x)\n", "HIR-E021", .{});
    try std.testing.expectError(error.SyntaxError, parser.parse(&ctx, "hir 0.1\nmodule @t\nfunc @f() -> void [tls] {\nentry:\n    ret\n}\n", &diags));
}

test "M06/R02 roots of a call: round trip, the interpreter, refusals" {
    const interp = @import("../interp/interp.zig");
    const printer = @import("printer.zig");
    const head =
        \\hir 0.1
        \\module @t
        \\
        \\file 1 "a.x"
        \\extern func @n(%a: ptr) -> i64 [cc(c)]
        \\
        \\
    ;
    const src = head ++
        \\func @two(%a: ptr) -> (ptr, i64) {
        \\entry:
        \\    ret %a, 5
        \\}
        \\
        \\func @f() -> i64 {
        \\entry:
        \\    %a = stackalloc.i64 1 [align(8)]
        \\    %b = stackalloc.i64 1 [align(8)]
        \\    %p, %x, %b2, %z, %b3 = call @two(%a) [roots(%b, null, %b)]
        \\    %q, %y = call @two(%b2) [roots()]
        \\    %g = addr @two
        \\    %h, %w, %q2 = call.indirect %g(%p) [roots(%q), loc(1, 3, 4)]
        \\    %e = ptrcmp.eq %q2, %b3
        \\    %i = booltoint.i64 %e
        \\    %n = ptrcmp.eq %z, null
        \\    %j = booltoint.i64 %n
        \\    %k = shl %j, 1
        \\    %l = or %i, %k
        \\    %s = add %l, %w
        \\    ret %s
        \\}
        \\
    ;
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch {};
    {
        var diags = diag.DiagnosticBag.init(std.testing.allocator, 8);
        defer diags.deinit();
        errdefer for (diags.items.items) |d| std.debug.print("{s}\n", .{d.message});
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verify(&mod, &diags, .{});
        var out: std.Io.Writer.Allocating = .init(std.testing.allocator);
        defer out.deinit();
        try printer.printModule(&mod, &out.writer);
        try std.testing.expectEqualStrings(src, out.written());
        var r = try interp.runFunction(std.testing.allocator, &mod, "f", &.{}, .{});
        defer r.deinit();
        try std.testing.expectEqual(8, r.status.returned[0].i64_val);
    }
    // A root is a `ptr`; one result per root, behind those of the callee.
    try expectVerifyFail(head ++ "func @f(%a: ptr, %i: i64) -> void {\nentry:\n    %x, %r = call @n(%a) [roots(%i)]\n    ret\n}\n", "HIR-E021", .{});
    for ([_][]const u8{ "%x = call @n(%a) [roots(%a)]", "%x, %r = call @n(%a) [roots()]", "%x, %r, %s = call @n(%a) [roots(%a)]", "tailcall @n(%a) [roots(%a)]", "%x = call @n(%a) [root(%a)]", "%x, %r = call @n(%a) [roots(%a), roots(%a)]" }) |line| {
        const text = try std.mem.concat(std.testing.allocator, u8, &.{ head, "func @f(%a: ptr) -> i64 [cc(c)] {\nentry:\n    ", line, "\n    ret 1\n}\n" });
        defer std.testing.allocator.free(text);
        var diags = diag.DiagnosticBag.init(std.testing.allocator, 8);
        defer diags.deinit();
        var mod = parser.parse(&ctx, text, &diags) catch continue;
        defer mod.deinit();
        std.testing.expectError(error.VerificationFailed, verify(&mod, &diags, .{})) catch |e| {
            std.debug.print("{s}\n", .{line});
            return e;
        };
    }
}

test "M06/N03 addresses with an offset in data, function addresses as numbers" {
    const interp = @import("../interp/interp.zig");
    const head = "hir 0.1\nmodule @m\nglobal @g: array<4, i32> = [1, 2, 3, 4]\nglobal @t: i64 [tls] = 1\nfunc @f(%x: i64) -> i64 [cc(c)] {\na:\n    ret %x\n}\n";
    for ([_][2][]const u8{
        .{ "global @p: ptr = addr(@g, -8)\n", "" },
        .{ "global @p: fnptr<(i64)->i64, c> = addr(@f, 0)\n", "" },
        .{ "global @p: fnptr<(i64)->i64, c> = addr(@f, 4)\n", "takes no offset" },
        .{ "global @p: ptr = addr(@t, 4)\n", "is not a constant" },
        .{ "global @p: i64 = addr(@g, 4)\n", "requires data pointer type" },
        .{ "global @p: ptr = addr(@h, 4)\n", "undefined symbol" },
        .{ "func @q(%x: f64) -> i64 {\na:\n    %n = ptrtoint.i64 %x\n    ret %n\n}\n", "requires pointer operand" },
        .{ "func @q(%x: i64) -> f64 {\na:\n    %n = inttoptr.f64 %x\n    ret %n\n}\n", "must be a pointer" },
    }) |case| {
        const src = try std.mem.concat(std.testing.allocator, u8, &.{ head, case[0] });
        defer std.testing.allocator.free(src);
        var ctx = @import("../core/context.zig").Context.init(std.testing.allocator, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        if (case[1].len == 0) {
            try verify(&mod, &diags, .{});
        } else {
            try std.testing.expect(std.meta.isError(verify(&mod, &diags, .{})));
            try std.testing.expect(std.mem.indexOf(u8, diags.items.items[0].message, case[1]) != null);
        }
    }

    // The interpreter calls what a number names only if a function of this signature is there.
    const src = head ++
        \\func @two(%x: i64, %y: i64) -> i64 [cc(c)] {
        \\a:
        \\    ret %y
        \\}
        \\func @call(%k: i64) -> i64 {
        \\a:
        \\    %f = addr @f
        \\    %n = ptrtoint.i64 %f
        \\    %m = add %n, %k
        \\    %g = inttoptr.fnptr<(i64)->i64, c> %m
        \\    %r = call.indirect %g(77)
        \\    ret %r
        \\}
        \\
    ;
    var ctx = @import("../core/context.zig").Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verify(&mod, &diags, .{});
    for ([_]u64{ 0, 1, 16, 1 << 20 }) |k| {
        var r = try interp.runFunction(std.testing.allocator, &mod, "call", &.{.{ .i64_val = k }}, .{});
        defer r.deinit();
        if (k == 0) try std.testing.expectEqual(@as(u64, 77), r.status.returned[0].i64_val) else try std.testing.expect(r.status == .unsupported);
    }
}
