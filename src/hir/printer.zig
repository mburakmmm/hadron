const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("types.zig");
const opcodes = @import("opcodes.zig");
const module_mod = @import("module.zig");

fn writeSymbol(mod: *const module_mod.Module, sym: ids.SymbolId, w: *std.Io.Writer) !void {
    if (mod.symbols.resolve(sym)) |name| {
        try w.writeAll(name);
    } else {
        try w.print("sym_{d}", .{sym.raw()});
    }
}

fn writeBlockName(mod: *const module_mod.Module, func: *const module_mod.Function, blk_id: ids.BlockId, w: *std.Io.Writer) !void {
    const idx = blk_id.toIndex() orelse return w.writeAll("bb_invalid");
    if (idx < func.block_names.items.len and func.block_names.items[idx].isValid()) {
        try writeSymbol(mod, func.block_names.items[idx], w);
    } else {
        try w.print("bb{d}", .{idx});
    }
}

fn writeValueName(mod: *const module_mod.Module, func: *const module_mod.Function, val_id: ids.ValueId, w: *std.Io.Writer) !void {
    const idx = val_id.toIndex() orelse return w.writeAll("%v_invalid");
    if (idx < func.value_names.items.len and func.value_names.items[idx].isValid()) {
        try w.writeByte('%');
        try writeSymbol(mod, func.value_names.items[idx], w);
    } else {
        try w.print("%v{d}", .{idx});
    }
}

pub fn writeType(pool: *const types.TypePool, ty_id: ids.TypeId, w: *std.Io.Writer) anyerror!void {
    const data = pool.get(ty_id) orelse return w.writeAll("<invalid_type>");
    switch (data) {
        .void => try w.writeAll("void"),
        .bool => try w.writeAll("bool"),
        .i8 => try w.writeAll("i8"),
        .i16 => try w.writeAll("i16"),
        .i32 => try w.writeAll("i32"),
        .i64 => try w.writeAll("i64"),
        .i128 => try w.writeAll("i128"),
        .isize => try w.writeAll("isize"),
        .f16 => try w.writeAll("f16"),
        .bf16 => try w.writeAll("bf16"),
        .f32 => try w.writeAll("f32"),
        .f64 => try w.writeAll("f64"),
        .f128 => try w.writeAll("f128"),
        .ptr => |as| {
            if (as == .host) {
                try w.writeAll("ptr");
            } else {
                try w.print("ptr<{s}>", .{@tagName(as)});
            }
        },
        .vec => |v| {
            try w.print("vec<{d}, ", .{v.lanes});
            try writeType(pool, v.elem, w);
            try w.writeByte('>');
        },
        .svec => |v| {
            try w.print("svec<{d}, ", .{v.lanes});
            try writeType(pool, v.elem, w);
            try w.writeByte('>');
        },
        .array => |a| {
            try w.print("array<{d}, ", .{a.len});
            try writeType(pool, a.elem, w);
            try w.writeByte('>');
        },
        .struct_type => |s| {
            try w.writeAll(if (s.packed_layout) "packed<" else "struct<");
            const fields = pool.listSlice(s.fields);
            for (fields, 0..) |f, i| {
                if (i > 0) try w.writeAll(", ");
                try writeType(pool, f, w);
            }
            try w.writeByte('>');
        },
        .fnptr => |f| {
            try w.writeAll("fnptr<(");
            const params = pool.listSlice(f.params);
            for (params, 0..) |p, i| {
                if (i > 0) try w.writeAll(", ");
                try writeType(pool, p, w);
                try writeAbiExt(pool.extAt(f.param_exts, i), w);
            }
            if (f.variadic) try w.writeAll(if (params.len > 0) ", ..." else "...");
            try w.writeAll(")->");
            const results = pool.listSlice(f.results);
            if (results.len == 0) {
                try w.writeAll("void");
            } else if (results.len == 1) {
                try writeType(pool, results[0], w);
                try writeAbiExt(pool.extAt(f.result_exts, 0), w);
            } else {
                try w.writeByte('(');
                for (results, 0..) |r, i| {
                    if (i > 0) try w.writeAll(", ");
                    try writeType(pool, r, w);
                    try writeAbiExt(pool.extAt(f.result_exts, i), w);
                }
                try w.writeByte(')');
            }
            const cc_name = if (f.cc == .internal) "hir" else @tagName(f.cc);
            try w.print(", {s}>", .{cc_name});
        },
    }
}

fn writeLiteral(mod: *const module_mod.Module, lit: module_mod.Literal, w: *std.Io.Writer) !void {
    switch (lit) {
        .int => |v| try w.print("{d}", .{v}),
        .boolean => |b| try w.writeAll(if (b) "true" else "false"),
        .float_f64 => |f| {
            if (std.math.isNan(f)) {
                try w.writeAll("nan");
            } else if (std.math.isPositiveInf(f)) {
                try w.writeAll("inf");
            } else if (std.math.isNegativeInf(f)) {
                try w.writeAll("-inf");
            } else {
                // Ensure decimal point or exponent is always present for canonical float literals.
                var buf: [400]u8 = undefined; // up to 309 digits in front of the point, 324 zeros and 17 digits behind it
                const s = try std.fmt.bufPrint(&buf, "{d}", .{f});
                try w.writeAll(s);
                if (std.mem.indexOfAny(u8, s, ".eE") == null) {
                    try w.writeAll(".0");
                }
            }
        },
        .float_bits => |fb| {
            try w.writeAll("bits<");
            try writeType(&mod.types, fb.ty, w);
            try w.print(">(0x{x})", .{fb.bits});
        },
        .null_ptr => try w.writeAll("null"),
    }
}

/// `T: ` before an argument that the callee has no parameter for.
fn writeVarargType(mod: *const module_mod.Module, inst_ty: ids.TypeId, arg: usize, n_args: usize, w: *std.Io.Writer) !void {
    const tys = mod.types.varargTypes(inst_ty);
    if (arg + tys.len < n_args) return;
    const k = arg + tys.len - n_args;
    try writeType(&mod.types, tys[k], w);
    try writeAbiExt(mod.types.varargExt(inst_ty, k), w);
    try w.writeByte(':');
}

fn writeOperand(mod: *const module_mod.Module, func: *const module_mod.Function, op: module_mod.Operand, w: *std.Io.Writer) !void {
    switch (op) {
        .value => |v| try writeValueName(mod, func, v, w),
        .literal => |l| try writeLiteral(mod, l, w),
    }
}

fn writeEdge(mod: *const module_mod.Module, func: *const module_mod.Function, edge: module_mod.Edge, w: *std.Io.Writer) !void {
    try writeBlockName(mod, func, edge.target, w);
    const args = edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);
    if (args.len > 0) {
        try w.writeByte('(');
        for (args, 0..) |arg, i| {
            if (i > 0) try w.writeAll(", ");
            try writeOperand(mod, func, arg, w);
        }
        try w.writeByte(')');
    }
}

/// `, ` or ` [` in front of the next attribute; `endAttrs` closes the list.
fn nextAttr(open: *bool, w: *std.Io.Writer) !void {
    try w.writeAll(if (open.*) ", " else " [");
    open.* = true;
}

fn writeLoc(mod: *const module_mod.Module, id: u32, func_loc: u32, open: *bool, w: *std.Io.Writer) !void {
    const l = mod.getLoc(id) orelse return;
    try nextAttr(open, w);
    if (func_loc != 0 and mod.getLoc(func_loc).?.file == l.file) {
        try w.print("loc({d}, {d})", .{ l.line, l.col });
    } else try w.print("loc({d}, {d}, {d})", .{ l.file, l.line, l.col });
}

/// The `roots` of a call, also when there are none.
fn writeRoots(mod: *const module_mod.Module, func: *const module_mod.Function, inst_ty: ids.TypeId, roots: []const module_mod.Operand, open: *bool, w: *std.Io.Writer) !void {
    if (mod.types.safepointRoots(inst_ty) == null) return;
    try nextAttr(open, w);
    try w.writeAll("roots(");
    for (roots, 0..) |r, i| {
        if (i > 0) try w.writeAll(", ");
        try writeOperand(mod, func, r, w);
    }
    try w.writeByte(')');
}

fn writeSymbolAttrs(open: *bool, attrs: module_mod.SymbolAttrs, is_global: bool, w: *std.Io.Writer) !void {
    if (!is_global and attrs.cc != null and attrs.cc.? != .internal) {
        try nextAttr(open, w);
        try w.print("cc({s})", .{@tagName(attrs.cc.?)});
    }
    if (is_global and attrs.align_bytes != null) {
        try nextAttr(open, w);
        try w.print("align({d})", .{attrs.align_bytes.?});
    }
    for ([_]bool{ is_global and attrs.is_readonly, is_global and attrs.is_tls, attrs.is_export }, [_][]const u8{ "readonly", "tls", "export" }) |has, name| if (has) {
        try nextAttr(open, w);
        try w.writeAll(name);
    };
}

fn writeAbiExt(ext: types.AbiExt, w: *std.Io.Writer) !void {
    switch (ext) {
        .none => {},
        .signext => try w.writeAll(" [signext]"),
        .zeroext => try w.writeAll(" [zeroext]"),
        // Not readable back: lowered signatures only exist between the passes.
        .part, .part_next, .on_stack, .result_ptr, .part16, .on_stack16 => try w.print(" [abi.{s}]", .{@tagName(ext)}),
    }
}

fn writeMemAttrs(open: *bool, attrs: module_mod.MemAttrs, w: *std.Io.Writer) !void {
    if (attrs.is_volatile) {
        try nextAttr(open, w);
        try w.writeAll("volatile");
    }
    if (attrs.align_bytes) |al| {
        try nextAttr(open, w);
        try w.print("align({d})", .{al});
    }
}

fn writeAtomicAttrs(open: *bool, attrs: module_mod.AtomicAttrs, is_cmpxchg: bool, w: *std.Io.Writer) !void {
    try nextAttr(open, w);
    if (is_cmpxchg) {
        try w.print("success({s}), failure({s})", .{
            @tagName(attrs.order),
            @tagName(attrs.failure_order orelse .relaxed),
        });
    } else {
        try w.print("order({s})", .{@tagName(attrs.order)});
    }
    if (attrs.scope != .system) {
        try w.print(", scope({s})", .{@tagName(attrs.scope)});
    }
    if (attrs.align_bytes) |al| {
        try w.print(", align({d})", .{al});
    }
}

fn writeGlobalInit(mod: *const module_mod.Module, gi: module_mod.GlobalInit, w: *std.Io.Writer) anyerror!void {
    switch (gi) {
        .zero => try w.writeAll("zero"),
        .scalar => |lit| try writeLiteral(mod, lit, w),
        .addr_sym => |a| {
            try w.writeAll("addr(@");
            try writeSymbol(mod, a.sym, w);
            if (a.offset != 0) try w.print(", {d}", .{a.offset});
            try w.writeByte(')');
        },
        .aggregate => |agg| {
            try w.writeByte(if (agg.is_struct) '{' else '[');
            const elems = agg.elements.slice(module_mod.GlobalInit, mod.global_init_pool.items);
            for (elems, 0..) |elem, i| {
                if (i > 0) try w.writeAll(", ");
                try writeGlobalInit(mod, elem, w);
            }
            try w.writeByte(if (agg.is_struct) '}' else ']');
        },
    }
}

/// Prints a canonical textual representation of `mod` deterministically.
pub fn printModule(mod: *const module_mod.Module, w: *std.Io.Writer) !void {
    try w.print("hir {d}.{d}\n", .{ mod.hir_major, mod.hir_minor });
    try w.writeAll("module @");
    if (mod.name.isValid()) {
        try writeSymbol(mod, mod.name, w);
    } else {
        try w.writeAll("unnamed");
    }
    if (mod.requires_simd or mod.requires_atomics) {
        try w.writeAll(" requires [");
        var req_count: usize = 0;
        if (mod.requires_simd) {
            try w.writeAll("simd");
            req_count += 1;
        }
        if (mod.requires_atomics) {
            if (req_count > 0) try w.writeAll(", ");
            try w.writeAll("atomics");
        }
        try w.writeByte(']');
    }
    try w.writeByte('\n');

    if (mod.target_triple) |triple| {
        try w.print("target \"{s}\"\n", .{triple});
    }

    if (mod.files.items.len > 0 or mod.type_aliases.items.len > 0 or mod.globals.items.len > 0 or mod.functions.items.len > 0) {
        try w.writeByte('\n');
    }

    for (mod.files.items) |f| {
        try w.print("file {d} \"", .{f.number});
        for (f.name) |c| {
            if (c == '"' or c == '\\') try w.writeByte('\\');
            try w.writeByte(c);
        }
        try w.writeAll("\"\n");
    }

    for (mod.type_aliases.items) |alias| {
        try w.writeAll("type @");
        try writeSymbol(mod, alias.name, w);
        try w.writeAll(" = ");
        try writeType(&mod.types, alias.ty, w);
        try w.writeByte('\n');
    }

    for (mod.globals.items) |g| {
        if (g.is_extern) {
            try w.writeAll("extern global @");
        } else {
            try w.writeAll("global @");
        }
        try writeSymbol(mod, g.name, w);
        try w.writeAll(": ");
        try writeType(&mod.types, g.ty, w);
        var open = false;
        try writeSymbolAttrs(&open, g.attrs, true, w);
        if (open) try w.writeByte(']');
        if (g.init) |gi| {
            try w.writeAll(" = ");
            try writeGlobalInit(mod, gi, w);
        }
        try w.writeByte('\n');
    }

    for (mod.functions.items, 0..) |*func, f_idx| {
        if (f_idx > 0 and !func.is_declaration) try w.writeByte('\n');
        if (func.is_declaration) {
            try w.writeAll("extern func @");
        } else {
            try w.writeAll("func @");
        }
        try writeSymbol(mod, func.name, w);
        try w.writeByte('(');
        for (func.params.items, 0..) |p_val, p_idx| {
            if (p_idx > 0) try w.writeAll(", ");
            try writeValueName(mod, func, p_val, w);
            try w.writeAll(": ");
            try writeType(&mod.types, func.values.items[p_val.toIndex().?].ty, w);
            try writeAbiExt(func.paramExt(p_idx), w);
        }
        if (func.variadic) try w.writeAll(if (func.params.items.len > 0) ", ..." else "...");
        try w.writeAll(") -> ");
        if (func.result_types.items.len == 0) {
            try w.writeAll("void");
        } else if (func.result_types.items.len == 1) {
            try writeType(&mod.types, func.result_types.items[0], w);
            try writeAbiExt(func.resultExt(0), w);
        } else {
            try w.writeByte('(');
            for (func.result_types.items, 0..) |rt, r_idx| {
                if (r_idx > 0) try w.writeAll(", ");
                try writeType(&mod.types, rt, w);
                try writeAbiExt(func.resultExt(r_idx), w);
            }
            try w.writeByte(')');
        }
        var attrs = func.attrs;
        if (attrs.cc == null and func.cc != .internal) attrs.cc = func.cc;
        var fopen = false;
        try writeSymbolAttrs(&fopen, attrs, false, w);
        try writeLoc(mod, func.loc, 0, &fopen, w);
        if (fopen) try w.writeByte(']');

        if (func.is_declaration) {
            try w.writeByte('\n');
            continue;
        }

        try w.writeAll(" {\n");
        for (func.block_order.items) |blk_id| {
            const blk = &func.blocks.items[blk_id.toIndex().?];
            if (!blk.alive) continue;
            try writeBlockName(mod, func, blk_id, w);
            if (blk.params.items.len > 0) {
                try w.writeByte('(');
                for (blk.params.items, 0..) |bp_val, bp_idx| {
                    if (bp_idx > 0) try w.writeAll(", ");
                    try writeValueName(mod, func, bp_val, w);
                    try w.writeAll(": ");
                    try writeType(&mod.types, func.values.items[bp_val.toIndex().?].ty, w);
                }
                try w.writeByte(')');
            }
            try w.writeAll(":\n");

            for (blk.insts.items) |inst_id| {
                const inst_idx = inst_id.toIndex().?;
                const inst = func.insts.items[inst_idx];
                if (!inst.alive) continue;

                try w.writeAll("    ");
                const results = func.instResults(inst_id).?;
                const tail = (inst.opcode == opcodes.info(.call).id or inst.opcode == opcodes.info(.call_indirect).id) and mod.types.isTailCall(inst.ty) and func.tailReturns(inst_id);
                if (tail) {
                    try w.writeAll("tail");
                } else if (results.len > 0) {
                    for (results, 0..) |r_val, r_idx| {
                        if (r_idx > 0) try w.writeAll(", ");
                        try writeValueName(mod, func, r_val, w);
                    }
                    try w.writeAll(" = ");
                }

                const op = opcodes.fromId(inst.opcode) orelse return error.UnknownOpcode;
                const meta = opcodes.info(op);
                try w.writeAll(meta.mnemonic);
                if (meta.has_type_param) {
                    try w.writeByte('.');
                    try writeType(&mod.types, inst.ty, w);
                }

                const extra = func.instExtra(inst_id) orelse .none;
                const ops = func.instRichOperands(inst_id) orelse &.{};
                var open = false;

                switch (meta.syntax) {
                    .const_lit, .unop => {
                        try w.writeByte(' ');
                        try writeOperand(mod, func, ops[0], w);
                    },
                    .binop => {
                        try w.writeByte(' ');
                        try writeOperand(mod, func, ops[0], w);
                        try w.writeAll(", ");
                        try writeOperand(mod, func, ops[1], w);
                    },
                    .ternop => {
                        try w.writeByte(' ');
                        try writeOperand(mod, func, ops[0], w);
                        try w.writeAll(", ");
                        try writeOperand(mod, func, ops[1], w);
                        try w.writeAll(", ");
                        try writeOperand(mod, func, ops[2], w);
                    },
                    .guard => {
                        try w.writeByte(' ');
                        try writeOperand(mod, func, ops[0], w);
                        try w.writeAll(", ");
                        try writeSymbol(mod, extra.trap_code, w);
                    },
                    .addr => {
                        try w.writeAll(" @");
                        try writeSymbol(mod, extra.symbol, w);
                    },
                    .stackalloc => {
                        try w.writeByte(' ');
                        try writeOperand(mod, func, ops[0], w);
                        try writeMemAttrs(&open, extra.mem_attrs, w);
                    },
                    .fieldaddr => {
                        try w.writeByte(' ');
                        try writeOperand(mod, func, ops[0], w);
                        try w.print(", {d}", .{extra.field_index});
                    },
                    .load => {
                        try w.writeByte(' ');
                        try writeOperand(mod, func, ops[0], w);
                        try writeMemAttrs(&open, extra.mem_attrs, w);
                    },
                    .store => {
                        try w.writeByte(' ');
                        try writeOperand(mod, func, ops[0], w);
                        try w.writeAll(", ");
                        try writeOperand(mod, func, ops[1], w);
                        try writeMemAttrs(&open, extra.mem_attrs, w);
                    },
                    .shuffle => {
                        try w.writeByte(' ');
                        try writeOperand(mod, func, ops[0], w);
                        try w.writeAll(", ");
                        try writeOperand(mod, func, ops[1], w);
                        try w.writeAll(", [");
                        const idxs = extra.shuffle_mask.slice(u32, func.shuffle_indices.items);
                        for (idxs, 0..) |idx_val, k| {
                            if (k > 0) try w.writeAll(", ");
                            try w.print("{d}", .{idx_val});
                        }
                        try w.writeByte(']');
                    },
                    .vload_masked, .vstore_masked => {
                        try w.writeByte(' ');
                        try writeOperand(mod, func, ops[0], w);
                        try w.writeAll(", ");
                        try writeOperand(mod, func, ops[1], w);
                        try w.writeAll(", ");
                        try writeOperand(mod, func, ops[2], w);
                        try writeMemAttrs(&open, extra.mem_attrs, w);
                    },
                    .gather, .scatter => {
                        try w.writeByte(' ');
                        try writeOperand(mod, func, ops[0], w);
                        try w.writeAll(", ");
                        try writeOperand(mod, func, ops[1], w);
                        try w.writeAll(", ");
                        try writeOperand(mod, func, ops[2], w);
                        try w.writeAll(", ");
                        try writeOperand(mod, func, ops[3], w);
                        try writeMemAttrs(&open, extra.mem_attrs, w);
                    },
                    .call => {
                        const n = ops.len - mod.types.rootCount(inst.ty);
                        try w.writeAll(" @");
                        try writeSymbol(mod, extra.symbol, w);
                        try w.writeByte('(');
                        for (ops[0..n], 0..) |arg, i| {
                            if (i > 0) try w.writeAll(", ");
                            try writeVarargType(mod, inst.ty, i, n, w);
                            try writeOperand(mod, func, arg, w);
                        }
                        try w.writeByte(')');
                        try writeRoots(mod, func, inst.ty, ops[n..], &open, w);
                    },
                    .call_indirect => {
                        const n = ops.len - mod.types.rootCount(inst.ty);
                        try w.writeByte(' ');
                        try writeOperand(mod, func, ops[0], w);
                        try w.writeByte('(');
                        for (ops[1..n], 0..) |arg, i| {
                            if (i > 0) try w.writeAll(", ");
                            try writeVarargType(mod, inst.ty, i, n - 1, w);
                            try writeOperand(mod, func, arg, w);
                        }
                        try w.writeByte(')');
                        try writeRoots(mod, func, inst.ty, ops[n..], &open, w);
                    },
                    .jump => {
                        try w.writeByte(' ');
                        try writeEdge(mod, func, extra.jump, w);
                    },
                    .branch => {
                        try w.writeByte(' ');
                        try writeOperand(mod, func, ops[0], w);
                        try w.writeAll(", ");
                        try writeEdge(mod, func, extra.branch.then_edge, w);
                        try w.writeAll(", ");
                        try writeEdge(mod, func, extra.branch.else_edge, w);
                    },
                    .switch_term => {
                        try w.writeByte(' ');
                        try writeOperand(mod, func, ops[0], w);
                        try w.writeAll(", ");
                        try writeEdge(mod, func, extra.switch_data.default_edge, w);
                        try w.writeAll(", [");
                        const cases = extra.switch_data.cases.slice(module_mod.SwitchCase, func.switch_cases.items);
                        for (cases, 0..) |c, i| {
                            if (i > 0) try w.writeAll(", ");
                            try writeLiteral(mod, c.value, w);
                            try w.writeAll(": ");
                            try writeEdge(mod, func, c.edge, w);
                        }
                        try w.writeByte(']');
                    },
                    .ret => {
                        if (ops.len > 0) {
                            try w.writeByte(' ');
                            for (ops, 0..) |rv, i| {
                                if (i > 0) try w.writeAll(", ");
                                try writeOperand(mod, func, rv, w);
                            }
                        }
                    },
                    .trap => {
                        try w.writeByte(' ');
                        try writeSymbol(mod, extra.trap_code, w);
                    },
                    .atomic_load => {
                        try w.writeByte(' ');
                        try writeOperand(mod, func, ops[0], w);
                        try writeAtomicAttrs(&open, extra.atomic_attrs, false, w);
                    },
                    .atomic_store, .atomic_rmw => {
                        try w.writeByte(' ');
                        try writeOperand(mod, func, ops[0], w);
                        try w.writeAll(", ");
                        try writeOperand(mod, func, ops[1], w);
                        try writeAtomicAttrs(&open, extra.atomic_attrs, false, w);
                    },
                    .atomic_cmpxchg => {
                        try w.writeByte(' ');
                        try writeOperand(mod, func, ops[0], w);
                        try w.writeAll(", ");
                        try writeOperand(mod, func, ops[1], w);
                        try w.writeAll(", ");
                        try writeOperand(mod, func, ops[2], w);
                        try writeAtomicAttrs(&open, extra.atomic_attrs, true, w);
                    },
                    .fence => {
                        try writeAtomicAttrs(&open, extra.atomic_attrs, false, w);
                    },
                }
                try writeLoc(mod, func.spanAt(inst_idx).loc, func.loc, &open, w);
                if (open) try w.writeByte(']');
                try w.writeByte('\n');
                if (tail) break; // its `ret` is part of it
            }
        }
        try w.writeAll("}\n");
    }
}

const context = @import("../core/context.zig");
const diag = @import("../core/diag.zig");
const parser = @import("parser.zig");

fn assertRoundTrip(source: []const u8) ![]u8 {
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;

    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    var mod1 = try parser.parse(&ctx, source, &diags);
    defer mod1.deinit();
    try std.testing.expect(!diags.hasErrors());

    var out1: std.Io.Writer.Allocating = .init(std.testing.allocator);
    errdefer out1.deinit();
    try printModule(&mod1, &out1.writer);

    var mod2 = try parser.parse(&ctx, out1.written(), &diags);
    defer mod2.deinit();
    try std.testing.expect(!diags.hasErrors());

    var out2: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer out2.deinit();
    try printModule(&mod2, &out2.writer);

    try std.testing.expectEqualStrings(out1.written(), out2.written());
    return out1.toOwnedSlice();
}

test "parser and printer canonical round-trip on HIR examples" {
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
    const printed_sum = try assertRoundTrip(sum_src);
    defer std.testing.allocator.free(printed_sum);
    try std.testing.expect(std.mem.indexOf(u8, printed_sum, "    %more = icmp.ult %i, %n\n") != null);

    const globals_src =
        \\hir 0.1
        \\module @globals
        \\target "aarch64-apple-darwin"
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
    const printed_globals = try assertRoundTrip(globals_src);
    defer std.testing.allocator.free(printed_globals);
    try std.testing.expect(std.mem.indexOf(u8, printed_globals, "type @Pair = struct<i32, i64>") != null);
    try std.testing.expect(std.mem.indexOf(u8, printed_globals, "func @main() -> i32 [cc(c), export]") != null);
}

test "parser and printer round-trip multi-result, switch, fp, memory, and call.indirect" {
    const src =
        \\hir 0.1
        \\module @features requires [core]
        \\
        \\type @Pair = packed<i8, i64>
        \\
        \\func @kernel_scalar(%a: i32, %b: i32, %fn: fnptr<(i32)->i32, c>) -> (i32, bool) {
        \\entry:
        \\    %sum, %ovf = add.checked.s %a, %b
        \\    %slot = stackalloc.struct<i32, i64> 1 [align(8)]
        \\    %faddr = fieldaddr.struct<i32, i64> %slot, 1
        \\    %wide = sext.i64 %sum
        \\    store %faddr, %wide [volatile, align(8)]
        \\    %loaded = load.i64 %faddr [volatile, align(8)]
        \\    %f0 = const.f32 bits<f32>(0x3f800000)
        \\    %f1 = const.f32 -inf
        \\    %f2 = fadd %f0, %f1
        \\    %ok = fisnan %f2
        \\    guard %ok, domain_err
        \\    switch %a, done(%sum, %ovf), [0: call_blk, 1: fail_blk]
        \\call_blk:
        \\    %c = call.indirect %fn(%sum)
        \\    jump done(%c, false)
        \\fail_blk:
        \\    trap unreachable
        \\done(%res: i32, %flag: bool):
        \\    ret %res, %flag
        \\}
    ;
    const printed = try assertRoundTrip(src);
    defer std.testing.allocator.free(printed);
    try std.testing.expect(std.mem.indexOf(u8, printed, "%sum, %ovf = add.checked.s %a, %b") != null);
    try std.testing.expect(std.mem.indexOf(u8, printed, "bits<f32>(0x3f800000)") != null);
}

test "parser rejects malformed inputs and enforces limits/capabilities" {
    const cases = [_]struct {
        src: []const u8,
        expected_err: anyerror,
        expected_code: []const u8,
    }{
        .{
            .src = "hir 0.2\nmodule @m\n",
            .expected_err = error.UnsupportedVersion,
            .expected_code = "HIR-E003",
        },
        .{
            .src = "hir 0.1\nmodule @m requires [gpu]\n",
            .expected_err = error.UnsupportedCapability,
            .expected_code = "HIR-E004",
        },
        .{
            .src = "hir 0.1\nmodule @m\nkernel @k() {\nentry:\n ret\n}\n",
            .expected_err = error.UnsupportedCapability,
            .expected_code = "HIR-E004",
        },
        .{
            .src = "hir 0.1\nmodule @m\nfunc @f() -> void {\nentry:\n %x = bogus 1\n ret\n}\n",
            .expected_err = error.UnknownOpcode,
            .expected_code = "HIR-E006",
        },
        .{
            .src = "hir 0.1\nmodule @m\nfunc @f() -> void {\nentry:\n %x = add.i32 1, 2\n ret\n}\n",
            .expected_err = error.UnknownOpcode,
            .expected_code = "HIR-E006",
        },
        .{
            .src = "hir 0.1\nmodule @m\nfunc @f() -> void {\nentry:\n jump missing\n}\n",
            .expected_err = error.UndefinedSymbol,
            .expected_code = "HIR-E008",
        },
        .{
            .src = "hir 0.1\nmodule @m\nfunc @f() -> void {\nentry:\n %r = add %missing, 1\n ret\n}\n",
            .expected_err = error.UndefinedSymbol,
            .expected_code = "HIR-E008",
        },
        .{
            .src = "hir 0.1\nmodule @m\nfunc @f() -> void {\nentry:\n ret\nentry:\n ret\n}\n",
            .expected_err = error.DuplicateSymbol,
            .expected_code = "HIR-E007",
        },
        .{
            .src = "hir 0.1\nmodule @m\nglobal @g: i32 [align(3)] = 0\n",
            .expected_err = error.SyntaxError,
            .expected_code = "HIR-E009",
        },
        .{
            .src = "hir 0.1\nmodule @m\nfunc @f() -> void {\nentry(%x: i32):\n ret\n}\n",
            .expected_err = error.EntryBlockParamNotAllowed,
            .expected_code = "HIR-E005",
        },
    };

    for (cases) |tc| {
        var ctx = context.Context.init(std.testing.allocator, .{});
        defer ctx.deinit() catch unreachable;

        var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
        defer diags.deinit();

        try std.testing.expectError(tc.expected_err, parser.parse(&ctx, tc.src, &diags));
        try std.testing.expect(diags.hasErrors());
        try std.testing.expectEqualStrings(tc.expected_code, diags.items.items[0].code);
        try std.testing.expectEqual(@as(u32, 0), ctx.liveChildren());
    }

    // Input size limit and nesting depth limit.
    {
        var ctx = context.Context.init(std.testing.allocator, .{ .max_input_bytes = 8, .max_nesting_depth = 2 });
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(std.testing.allocator, 8);
        defer diags.deinit();

        try std.testing.expectError(error.ResourceLimitExceeded, parser.parse(&ctx, "hir 0.1\nmodule @too_long\n", &diags));
        try std.testing.expectEqualStrings("HIR-E001", diags.items.items[0].code);
    }
    {
        var ctx = context.Context.init(std.testing.allocator, .{ .max_nesting_depth = 2 });
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(std.testing.allocator, 8);
        defer diags.deinit();

        try std.testing.expectError(
            error.ResourceLimitExceeded,
            parser.parse(&ctx, "hir 0.1\nmodule @m\ntype @T = array<4, array<4, array<4, i32>>>\n", &diags),
        );
        try std.testing.expectEqualStrings("HIR-E010", diags.items.items[0].code);
    }
}

fn parserOomScenario(allocator: std.mem.Allocator) !void {
    const src =
        \\hir 0.1
        \\module @oom
        \\type @Pair = struct<i32, i64>
        \\global @g: i32 = 42
        \\func @f(%x: i32) -> i32 {
        \\entry:
        \\    %y = const.i32 1
        \\    %z = add %x, %y
        \\    jump exit(%z)
        \\exit(%r: i32):
        \\    ret %r
        \\}
        \\func @h(%a: i64, %b: i64) -> i64 {
        \\entry:
        \\    %c = mul %a, %b
        \\    ret %c
        \\}
    ;
    var ctx = context.Context.init(allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(allocator, 16);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    for (mod.functions.items) |*func| {
        try func.rich_operand_pool.ensureUnusedCapacity(allocator, 64);
        try func.blocks.items[0].insts.ensureUnusedCapacity(allocator, 64);
        try func.trimSlack(allocator);
        try std.testing.expect(!func.hasSlack());
    }

    var out: std.Io.Writer.Allocating = .init(allocator);
    defer out.deinit();
    printModule(&mod, &out.writer) catch |err| {
        return if (err == error.WriteFailed) error.OutOfMemory else err;
    };
}

test "parser and printer oom cleanup" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, parserOomScenario, .{});
}

test "parser and printer round-trip requires simd and vector instructions" {
    const src =
        \\hir 0.1
        \\module @simd_rt
        \\requires [simd]
        \\
        \\func @k(%p: ptr<host>, %s: f32) -> f32 {
        \\entry:
        \\    %v0 = splat.vec<4, f32> %s
        \\    %v1 = insertlane %v0, 2.5, 1
        \\    %sh = shuffle %v0, %v1, [0, 5, 2, 7]
        \\    %m0 = splat.vec<4, bool> true
        \\    %off = splat.vec<4, isize> 0
        \\    %g = gather.vec<4, f32> %p, %off, %m0, %sh [align(4)]
        \\    %ld = vload.masked.vec<4, f32> %p, %m0, %g [align(16)]
        \\    vstore.masked %p, %ld, %m0 [align(16)]
        \\    scatter %p, %off, %ld, %m0 [align(4)]
        \\    %sel = vselect %m0, %ld, %v1
        \\    %sum = reduce.fadd %sel
        \\    ret %sum
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod1 = try parser.parse(&ctx, src, &diags);
    defer mod1.deinit();
    try std.testing.expect(mod1.requires_simd);

    var w1: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer w1.deinit();
    try printModule(&mod1, &w1.writer);

    var mod2 = try parser.parse(&ctx, w1.written(), &diags);
    defer mod2.deinit();
    var w2: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer w2.deinit();
    try printModule(&mod2, &w2.writer);

    try std.testing.expectEqualStrings(w1.written(), w2.written());
}

test "parser and printer round-trip requires atomics and atomic instructions" {
    const src =
        \\hir 0.1
        \\module @atomics_rt
        \\requires [simd, atomics]
        \\
        \\func @k(%p: ptr<host>, %v: i64) -> (i64, bool) {
        \\entry:
        \\    %ld = atomic.load.i64 %p [order(acquire), align(8)]
        \\    atomic.store %p, %v [order(release), align(8)]
        \\    %r0 = atomic.rmw.xchg %p, %v [order(acq_rel), align(8)]
        \\    %r1 = atomic.rmw.add %p, %ld [order(relaxed), align(8)]
        \\    %c1 = const.i64 1
        \\    %r2 = atomic.rmw.sub %p, %c1 [order(seq_cst), align(8)]
        \\    %r3 = atomic.rmw.and %p, %r0 [order(relaxed), align(8)]
        \\    %r4 = atomic.rmw.or %p, %r1 [order(acquire), align(8)]
        \\    %r5 = atomic.rmw.xor %p, %r2 [order(release), align(8)]
        \\    %r6 = atomic.rmw.min.s %p, %r3 [order(acq_rel), align(8)]
        \\    %r7 = atomic.rmw.min.u %p, %r4 [order(relaxed), align(8)]
        \\    %r8 = atomic.rmw.max.s %p, %r5 [order(seq_cst), align(8)]
        \\    %r9 = atomic.rmw.max.u %p, %r6 [order(acquire), scope(workgroup), align(8)]
        \\    %obs0, %ok0 = atomic.cmpxchg %p, %r7, %r8 [success(acq_rel), failure(acquire), align(8)]
        \\    %obs1, %ok1 = atomic.cmpxchg.weak %p, %r9, %obs0 [success(relaxed), failure(relaxed), align(8)]
        \\    fence [order(seq_cst)]
        \\    ret %obs1, %ok1
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod1 = try parser.parse(&ctx, src, &diags);
    defer mod1.deinit();
    try std.testing.expect(mod1.requires_simd);
    try std.testing.expect(mod1.requires_atomics);

    var w1: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer w1.deinit();
    try printModule(&mod1, &w1.writer);

    var mod2 = try parser.parse(&ctx, w1.written(), &diags);
    defer mod2.deinit();
    var w2: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer w2.deinit();
    try printModule(&mod2, &w2.writer);

    try std.testing.expectEqualStrings(w1.written(), w2.written());
}

test "parser and printer round-trip narrow integer signext/zeroext ABI attributes" {
    const src =
        \\hir 0.1
        \\module @abi_ext_rt
        \\type @Cb = fnptr<(i8 [signext], i16 [zeroext])->i8 [signext], c>
        \\extern func @ext_s8(%x: i8 [signext]) -> i8 [signext] [cc(c)]
        \\func @single_with_attrs(%a: i16 [signext]) -> i16 [signext] [cc(c), export] {
        \\entry:
        \\    ret %a
        \\}
        \\func @single_no_attrs(%a: i8 [signext]) -> i16 [zeroext] {
        \\entry:
        \\    %z = zext.i16 %a
        \\    ret %z
        \\}
        \\func @pair_with_attrs(%a: i16 [signext], %b: i8 [zeroext], %fn: @Cb) -> (i8 [signext], i16 [zeroext]) [cc(c), export] {
        \\entry:
        \\    %r0 = call.indirect %fn(%b, %a)
        \\    ret %r0, %a
        \\}
        \\func @pair_no_attrs(%a: i8 [zeroext], %b: i16 [signext]) -> (i8 [zeroext], i16 [signext]) {
        \\entry:
        \\    ret %a, %b
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod1 = try parser.parse(&ctx, src, &diags);
    defer mod1.deinit();

    var w1: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer w1.deinit();
    try printModule(&mod1, &w1.writer);

    try std.testing.expect(std.mem.indexOf(u8, w1.written(), "fnptr<(i8 [signext], i16 [zeroext])->i8 [signext], c>") != null);
    try std.testing.expect(std.mem.indexOf(u8, w1.written(), "extern func @ext_s8(%x: i8 [signext]) -> i8 [signext] [cc(c)]") != null);
    try std.testing.expect(std.mem.indexOf(u8, w1.written(), "func @single_with_attrs(%a: i16 [signext]) -> i16 [signext] [cc(c), export]") != null);
    try std.testing.expect(std.mem.indexOf(u8, w1.written(), "func @single_no_attrs(%a: i8 [signext]) -> i16 [zeroext] {") != null);
    try std.testing.expect(std.mem.indexOf(u8, w1.written(), "func @pair_with_attrs(%a: i16 [signext], %b: i8 [zeroext], %fn: fnptr<(i8 [signext], i16 [zeroext])->i8 [signext], c>) -> (i8 [signext], i16 [zeroext]) [cc(c), export]") != null);
    try std.testing.expect(std.mem.indexOf(u8, w1.written(), "func @pair_no_attrs(%a: i8 [zeroext], %b: i16 [signext]) -> (i8 [zeroext], i16 [signext]) {") != null);

    var mod2 = try parser.parse(&ctx, w1.written(), &diags);
    defer mod2.deinit();
    var w2: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer w2.deinit();
    try printModule(&mod2, &w2.writer);
    try std.testing.expectEqualStrings(w1.written(), w2.written());
}

test "M06/R02 source locations: text, short form, bad input" {
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @t
        \\file 1 "a \"b\" c\\d.x"
        \\file 9 "other.x"
        \\func @f(%a: ptr, %b: i64) -> i64 [cc(c), loc(1, 10, 1)] {
        \\entry:
        \\    %q = udiv %b, 3 [loc(11, 9)]
        \\    store %a, %q [align(8), loc(9, 12, 3)]
        \\    %l = load.i64 %a [loc(16777215, 65535)]
        \\    %n = add %l, 1
        \\    ret %n [loc(13, 0)]
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    const f = &mod.functions.items[0];
    try std.testing.expectEqualStrings("a \"b\" c\\d.x", mod.files.items[0].name);
    const want = [_]?module_mod.Loc{ .{ .file = 1, .line = 11, .col = 9 }, .{ .file = 9, .line = 12, .col = 3 }, .{ .file = 1, .line = 16777215, .col = 65535 }, null, .{ .file = 1, .line = 13, .col = 0 } };
    try std.testing.expectEqual(want.len, f.inst_spans.items.len);
    for (want, 0..) |w, i| try std.testing.expectEqual(w, mod.getLoc(f.spanAt(i).loc));
    try std.testing.expectEqual(@as(?module_mod.Loc, .{ .file = 1, .line = 10, .col = 1 }), mod.getLoc(f.loc));

    var w1: std.Io.Writer.Allocating = .init(alloc);
    defer w1.deinit();
    try printModule(&mod, &w1.writer);
    var mod2 = try parser.parse(&ctx, w1.written(), &diags);
    defer mod2.deinit();
    var w2: std.Io.Writer.Allocating = .init(alloc);
    defer w2.deinit();
    try printModule(&mod2, &w2.writer);
    try std.testing.expectEqualStrings(w1.written(), w2.written());
    try std.testing.expectEqualSlices(module_mod.Loc, mod.locs.items, mod2.locs.items);

    // Declaration of files, attributes of the function, of the instruction.
    for ([_][3][]const u8{
        .{ "file 1 \"a\"\nfile 1 \"b\"", "", "" },
        .{ "file 0 \"a\"", "", "" },
        .{ "file 1 \"\"", "", "" },
        .{ "file 1 \"a\\n\"", "", "" },
        .{ "", " [loc(1, 1, 1)]", "" },
        .{ "file 1 \"a\"", " [loc(2, 1, 1)]", "" },
        .{ "file 1 \"a\"", " [loc(1, 1)]", "" },
        .{ "file 1 \"a\"", " [loc(1, 0, 1)]", "" },
        .{ "file 1 \"a\"", " [loc(1, 1, 1), loc(1, 1, 1)]", "" },
        .{ "file 1 \"a\"", "", " [loc(1, 1)]" }, // the function has no file
        .{ "file 1 \"a\"", " [loc(1, 1, 1)]", " [loc(16777216, 1)]" },
        .{ "file 1 \"a\"", " [loc(1, 1, 1)]", " [loc(1, 65536)]" },
        .{ "file 1 \"a\"", " [loc(1, 1, 1)]", " [loc(3, 1, 1)]" },
        .{ "file 1 \"a\"", " [loc(1, 1, 1)]", " [loc(1)]" },
        .{ "file 1 \"a\"", " [loc(1, 1, 1)]", " [align(8)]" },
        .{ "file 1 \"a\"", " [loc(1, 1, 1)]", " [loc(-1, 1)]" },
    }) |c| {
        errdefer std.debug.print("{s}|{s}|{s}\n", .{ c[0], c[1], c[2] });
        const text = try std.fmt.allocPrint(alloc, "hir 0.1\nmodule @t\n{s}\nfunc @f() -> void{s} {{\nentry:\n    ret{s}\n}}\n", .{ c[0], c[1], c[2] });
        defer alloc.free(text);
        var bag = diag.DiagnosticBag.init(alloc, 16);
        defer bag.deinit();
        if (parser.parse(&ctx, text, &bag)) |m| {
            var m2 = m;
            m2.deinit();
            return error.Accepted;
        } else |_| {}
        try std.testing.expect(bag.items.items.len > 0);
    }
}
