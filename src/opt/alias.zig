const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const layout_mod = @import("../target/layout.zig");
const value_mod = @import("../interp/value.zig");
const effects_mod = @import("effects.zig");
const use_def_mod = @import("use_def.zig");

pub const AliasResult = enum {
    no_alias,
    may_alias,
    must_alias,
};

pub const ModRef = enum {
    none,
    ref,
    mod,
    mod_ref,

    pub fn merge(a: ModRef, b: ModRef) ModRef {
        if (a == .none) return b;
        if (b == .none) return a;
        if (a == b) return a;
        return .mod_ref;
    }

    pub fn writes(self: ModRef) bool {
        return self == .mod or self == .mod_ref;
    }

    pub fn reads(self: ModRef) bool {
        return self == .ref or self == .mod_ref;
    }
};

pub const BaseObject = union(enum) {
    stackalloc: ids.InstId,
    global_sym: ids.SymbolId,
    func_param: u32,
    unknown,

    pub fn eql(a: BaseObject, b: BaseObject) bool {
        return switch (a) {
            .stackalloc => |ia| b == .stackalloc and ids.InstId.eql(ia, b.stackalloc),
            .global_sym => |sa| b == .global_sym and ids.SymbolId.eql(sa, b.global_sym),
            .func_param => |pa| b == .func_param and pa == b.func_param,
            .unknown => b == .unknown,
        };
    }

    pub fn isKnownDistinctObject(self: BaseObject) bool {
        return self != .unknown;
    }
};

pub const MemoryLocation = struct {
    base: BaseObject = .unknown,
    offset: ?i64 = null,
    size: ?u64 = null,
    ptr_val: ?ids.ValueId = null,
};

pub const StackAllocInfo = struct {
    inst_id: ids.InstId,
    result_val: ids.ValueId,
    total_bytes: ?u64,
    align_bytes: u32,
    escaped: bool = false,
    has_reader: bool = false,
    /// A `select` or block parameter may yield the address; accesses through it have an unknown base.
    merged: bool = false,
};

fn resolveStaticIntOperand(
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    op: module_mod.Operand,
    expected_ty: ids.TypeId,
    pointer_bits: u16,
) ?i64 {
    const lit: module_mod.Literal = switch (op) {
        .literal => |l| l,
        .value => |v| blk: {
            const vd = func.values.items[v.toIndex() orelse return null];
            if (vd.def != .inst_result) return null;
            const def_iid = vd.def.inst_result.inst;
            const def_inst = func.insts.items[def_iid.toIndex() orelse return null];
            if (!def_inst.alive) return null;
            if (opcodes.fromId(def_inst.opcode) != .const_op) return null;
            const rich = func.instRichOperands(def_iid) orelse return null;
            if (rich.len != 1 or rich[0] != .literal) return null;
            break :blk rich[0].literal;
        },
    };
    const rv = value_mod.fromLiteralForTarget(lit, expected_ty, &mod.types, pointer_bits) catch return null;
    return switch (rv) {
        .i8_val => |x| @as(i64, @as(i8, @bitCast(x))),
        .i16_val => |x| @as(i64, @as(i16, @bitCast(x))),
        .i32_val => |x| @as(i64, @as(i32, @bitCast(x))),
        .i64_val => |x| @bitCast(x),
        .isize_val => |x| blk: {
            if (pointer_bits == 0 or pointer_bits >= 64) break :blk @bitCast(x);
            const shift: u6 = @intCast(64 - pointer_bits);
            break :blk @as(i64, @bitCast(x << shift)) >> shift;
        },
        else => null,
    };
}

fn edgeTargetAndArg(func: *const module_mod.Function, site: use_def_mod.UseSite) ?struct { target: ids.BlockId, slot: u32 } {
    const extra = func.instExtra(site.inst) orelse return null;
    return switch (site.kind) {
        .jump_edge_arg => if (extra == .jump) .{ .target = extra.jump.target, .slot = site.slot } else null,
        .branch_then_arg => if (extra == .branch) .{ .target = extra.branch.then_edge.target, .slot = site.slot } else null,
        .branch_else_arg => if (extra == .branch) .{ .target = extra.branch.else_edge.target, .slot = site.slot } else null,
        .switch_default_arg => if (extra == .switch_data) .{ .target = extra.switch_data.default_edge.target, .slot = site.slot } else null,
        .switch_case_arg => if (extra == .switch_data) blk: {
            const cases = extra.switch_data.cases.slice(module_mod.SwitchCase, func.switch_cases.items);
            if (site.aux < cases.len) {
                break :blk .{ .target = cases[site.aux].edge.target, .slot = site.slot };
            }
            break :blk null;
        } else null,
        else => null,
    };
}

/// Sound provenance-based pointer alias and escape analysis (NO type-based alias assumptions / TBAA).
pub const AliasAnalysis = struct {
    target: target_mod.Target,
    stackallocs: []StackAllocInfo,
    /// Dense map indexed by `InstId.toIndex()` -> index into `stackallocs` (or null).
    inst_to_alloc: []?u32,

    pub fn deinit(self: *AliasAnalysis, allocator: std.mem.Allocator) void {
        allocator.free(self.stackallocs);
        allocator.free(self.inst_to_alloc);
    }

    pub fn getStackAllocInfo(self: *const AliasAnalysis, inst_id: ids.InstId) ?StackAllocInfo {
        const idx = inst_id.toIndex() orelse return null;
        if (idx >= self.inst_to_alloc.len) return null;
        const ai = self.inst_to_alloc[idx] orelse return null;
        return self.stackallocs[ai];
    }

    /// Whether a pointer with base `other` may point into the stack slot: any pointer when its address
    /// escaped, an `unknown` one also when a `select` or a block parameter can yield the address.
    fn reachedBy(self: *const AliasAnalysis, inst_id: ids.InstId, other: BaseObject) bool {
        const info = self.getStackAllocInfo(inst_id) orelse return true;
        return info.escaped or (info.merged and other == .unknown);
    }

    pub fn isEscaped(self: *const AliasAnalysis, inst_id: ids.InstId) bool {
        return if (self.getStackAllocInfo(inst_id)) |info| info.escaped else true;
    }

    pub fn compute(
        allocator: std.mem.Allocator,
        mod: *const module_mod.Module,
        func_id: ids.FuncId,
        ud: *const use_def_mod.UseDefAnalysis,
        target: target_mod.Target,
    ) error{ InvalidFunction, OutOfMemory }!AliasAnalysis {
        const f_idx = func_id.toIndex() orelse return error.InvalidFunction;
        const func = &mod.functions.items[f_idx];
        const num_insts = func.insts.items.len;
        const num_vals = func.values.items.len;

        const inst_to_alloc = try allocator.alloc(?u32, num_insts);
        errdefer allocator.free(inst_to_alloc);
        @memset(inst_to_alloc, null);

        var allocs: std.ArrayList(StackAllocInfo) = .empty;
        errdefer allocs.deinit(allocator);

        for (func.block_order.items) |bid| {
            const blk = &func.blocks.items[bid.toIndex().?];
            if (!blk.alive) continue;
            for (blk.insts.items) |iid| {
                const i_idx = iid.toIndex().?;
                const inst = func.insts.items[i_idx];
                if (!inst.alive) continue;
                if (opcodes.fromId(inst.opcode) != .stackalloc) continue;
                const res = func.instResults(iid) orelse continue;
                if (res.len == 0) continue;

                const tl = layout_mod.layoutOf(target, &mod.types, inst.ty) catch null;
                const extra = func.instExtra(iid) orelse .none;
                const explicit_align = if (extra == .mem_attrs) extra.mem_attrs.align_bytes else null;
                const align_bytes: u32 = explicit_align orelse (if (tl) |t| t.@"align" else 1);

                var total_bytes: ?u64 = null;
                if (tl) |t| {
                    var cnt_op: ?module_mod.Operand = null;
                    if (func.instRichOperands(iid)) |rich| {
                        if (rich.len >= 1) cnt_op = rich[0];
                    } else if (func.instOperands(iid)) |ops| {
                        if (ops.len >= 1) cnt_op = .{ .value = ops[0] };
                    }
                    if (cnt_op) |co| {
                        if (resolveStaticIntOperand(mod, func, co, types.TypePool.isize_id, target.pointer_bits)) |cnt_i64| {
                            if (cnt_i64 >= 0) {
                                const mask: u64 = @as(u64, t.@"align") - 1;
                                if (std.math.add(u64, t.size, mask)) |sum| {
                                    const stride = sum & ~mask;
                                    total_bytes = std.math.mul(u64, stride, @as(u64, @intCast(cnt_i64))) catch null;
                                } else |_| {}
                            }
                        }
                    }
                }

                const slot_idx: u32 = @intCast(allocs.items.len);
                inst_to_alloc[i_idx] = slot_idx;
                try allocs.append(allocator, .{
                    .inst_id = iid,
                    .result_val = res[0],
                    .total_bytes = total_bytes,
                    .align_bytes = align_bytes,
                });
            }
        }

        // Escape and reader propagation over derived pointers using bounded BFS per stackalloc.
        const visited_vals = try allocator.alloc(u32, num_vals);
        defer allocator.free(visited_vals);
        @memset(visited_vals, 0);
        var queue: std.ArrayList(ids.ValueId) = .empty;
        defer queue.deinit(allocator);

        var stamp: u32 = 0;
        for (allocs.items) |*info| {
            stamp += 1;
            queue.clearRetainingCapacity();
            const start_vi = info.result_val.toIndex().?;
            visited_vals[start_vi] = stamp;
            try queue.append(allocator, info.result_val);

            var head: usize = 0;
            while (head < queue.items.len) : (head += 1) {
                const cur_v = queue.items[head];
                for (ud.usesOf(cur_v)) |site| {
                    if (edgeTargetAndArg(func, site)) |edge_info| {
                        const dst_blk = &func.blocks.items[edge_info.target.toIndex().?];
                        if (dst_blk.alive and edge_info.slot < dst_blk.params.items.len) {
                            const bp = dst_blk.params.items[edge_info.slot];
                            const bp_vi = bp.toIndex().?;
                            if (visited_vals[bp_vi] != stamp) {
                                visited_vals[bp_vi] = stamp;
                                try queue.append(allocator, bp);
                            }
                            info.merged = true;
                            // Pointer passed across block boundary cannot be statically resolved locally; be safe on unread tracking.
                            info.has_reader = true;
                        } else {
                            info.escaped = true;
                            info.has_reader = true;
                        }
                        continue;
                    }

                    const u_inst = func.insts.items[site.inst.toIndex().?];
                    if (!u_inst.alive) continue;
                    const u_op = opcodes.fromId(u_inst.opcode) orelse {
                        info.escaped = true;
                        info.has_reader = true;
                        continue;
                    };
                    const eff = effects_mod.classifyInst(func, site.inst);
                    if (eff.is_volatile or eff.is_atomic) {
                        info.has_reader = true;
                        info.escaped = true;
                    }

                    switch (u_op) {
                        .ptradd, .ptrindex, .fieldaddr, .addrspacecast, .bitcast => {
                            if (site.slot == 0) {
                                if (func.instResults(site.inst)) |r| {
                                    if (r.len >= 1) {
                                        const rvi = r[0].toIndex().?;
                                        if (visited_vals[rvi] != stamp) {
                                            visited_vals[rvi] = stamp;
                                            try queue.append(allocator, r[0]);
                                        }
                                    }
                                }
                            } else {
                                info.escaped = true;
                                info.has_reader = true;
                            }
                        },
                        .select => {
                            if (site.slot == 1 or site.slot == 2) {
                                if (func.instResults(site.inst)) |r| {
                                    if (r.len >= 1) {
                                        const rvi = r[0].toIndex().?;
                                        if (visited_vals[rvi] != stamp) {
                                            visited_vals[rvi] = stamp;
                                            try queue.append(allocator, r[0]);
                                        }
                                    }
                                }
                                info.has_reader = true;
                                info.merged = true;
                            } else {
                                info.escaped = true;
                                info.has_reader = true;
                            }
                        },
                        .store => {
                            if (site.slot == 1) {
                                // Address written to memory -> escapes!
                                info.escaped = true;
                                info.has_reader = true;
                            }
                            // site.slot == 0 is destination address only -> does not escape or read!
                        },
                        .load => {
                            info.has_reader = true;
                        },
                        .memset => {
                            // `memset(dst, byte, len)`: dst in slot 0 does not escape or read.
                            if (site.slot != 0) {
                                info.escaped = true;
                                info.has_reader = true;
                            }
                        },
                        .memcpy, .memmove => {
                            if (site.slot == 1) {
                                info.has_reader = true;
                            } else if (site.slot != 0) {
                                info.escaped = true;
                                info.has_reader = true;
                            }
                        },
                        .ptrcmp_eq, .ptrcmp_ne, .ptrcmp_lt, .ptrcmp_le, .ptrcmp_gt, .ptrcmp_ge => {},
                        .call, .call_indirect, .ret, .ptrtoint => {
                            info.escaped = true;
                            info.has_reader = true;
                        },
                        else => {
                            info.escaped = true;
                            info.has_reader = true;
                        },
                    }
                }
            }
        }

        return .{
            .target = target,
            .stackallocs = try allocs.toOwnedSlice(allocator),
            .inst_to_alloc = inst_to_alloc,
        };
    }

    pub fn resolveLocation(
        self: *const AliasAnalysis,
        mod: *const module_mod.Module,
        func: *const module_mod.Function,
        ptr_val: ids.ValueId,
        access_size: ?u64,
    ) MemoryLocation {
        var cur = ptr_val;
        var offset_accum: ?i64 = 0;
        var depth: u32 = 0;

        while (depth < 32) : (depth += 1) {
            const vi = cur.toIndex() orelse return .{ .size = access_size, .ptr_val = ptr_val };
            if (vi >= func.values.items.len) return .{ .size = access_size, .ptr_val = ptr_val };
            const vd = func.values.items[vi];
            switch (vd.def) {
                .func_param => |pidx| return .{
                    .base = .{ .func_param = pidx },
                    .offset = offset_accum,
                    .size = access_size,
                    .ptr_val = ptr_val,
                },
                .block_param => return .{
                    .base = .unknown,
                    .offset = null,
                    .size = access_size,
                    .ptr_val = ptr_val,
                },
                .inst_result => |ir| {
                    const i_idx = ir.inst.toIndex() orelse break;
                    const inst = func.insts.items[i_idx];
                    if (!inst.alive) break;
                    const hop = opcodes.fromId(inst.opcode) orelse break;
                    switch (hop) {
                        .stackalloc => return .{
                            .base = .{ .stackalloc = ir.inst },
                            .offset = offset_accum,
                            .size = access_size,
                            .ptr_val = ptr_val,
                        },
                        .addr => {
                            const extra = func.instExtra(ir.inst) orelse .none;
                            if (extra == .symbol) {
                                return .{
                                    .base = .{ .global_sym = extra.symbol },
                                    .offset = offset_accum,
                                    .size = access_size,
                                    .ptr_val = ptr_val,
                                };
                            }
                            break;
                        },
                        .addrspacecast, .bitcast => {
                            if (func.instOperands(ir.inst)) |ops| {
                                if (ops.len >= 1) {
                                    cur = ops[0];
                                    continue;
                                }
                            } else if (func.instRichOperands(ir.inst)) |rich| {
                                if (rich.len >= 1 and rich[0] == .value) {
                                    cur = rich[0].value;
                                    continue;
                                }
                            }
                            break;
                        },
                        .fieldaddr => {
                            const extra = func.instExtra(ir.inst) orelse .none;
                            if (extra != .field_index) break;
                            var base_val: ?ids.ValueId = null;
                            if (func.instOperands(ir.inst)) |ops| {
                                if (ops.len >= 1) base_val = ops[0];
                            } else if (func.instRichOperands(ir.inst)) |rich| {
                                if (rich.len >= 1 and rich[0] == .value) base_val = rich[0].value;
                            }
                            const bv = base_val orelse break;
                            if (offset_accum) |acc| {
                                if (layout_mod.fieldOffset(self.target, &mod.types, inst.ty, extra.field_index)) |foff| {
                                    if (std.math.cast(i64, foff)) |fo_i64| {
                                        offset_accum = std.math.add(i64, acc, fo_i64) catch null;
                                    } else {
                                        offset_accum = null;
                                    }
                                } else |_| {
                                    offset_accum = null;
                                }
                            }
                            cur = bv;
                            continue;
                        },
                        .ptradd => {
                            var base_val: ?ids.ValueId = null;
                            var off_op: ?module_mod.Operand = null;
                            if (func.instRichOperands(ir.inst)) |rich| {
                                if (rich.len >= 2 and rich[0] == .value) {
                                    base_val = rich[0].value;
                                    off_op = rich[1];
                                }
                            } else if (func.instOperands(ir.inst)) |ops| {
                                if (ops.len >= 2) {
                                    base_val = ops[0];
                                    off_op = .{ .value = ops[1] };
                                }
                            }
                            const bv = base_val orelse break;
                            if (offset_accum) |acc| {
                                if (resolveStaticIntOperand(mod, func, off_op.?, types.TypePool.isize_id, self.target.pointer_bits)) |delta| {
                                    offset_accum = std.math.add(i64, acc, delta) catch null;
                                } else {
                                    offset_accum = null;
                                }
                            }
                            cur = bv;
                            continue;
                        },
                        .ptrindex => {
                            var base_val: ?ids.ValueId = null;
                            var idx_op: ?module_mod.Operand = null;
                            if (func.instRichOperands(ir.inst)) |rich| {
                                if (rich.len >= 2 and rich[0] == .value) {
                                    base_val = rich[0].value;
                                    idx_op = rich[1];
                                }
                            } else if (func.instOperands(ir.inst)) |ops| {
                                if (ops.len >= 2) {
                                    base_val = ops[0];
                                    idx_op = .{ .value = ops[1] };
                                }
                            }
                            const bv = base_val orelse break;
                            if (offset_accum) |acc| {
                                if (resolveStaticIntOperand(mod, func, idx_op.?, types.TypePool.isize_id, self.target.pointer_bits)) |idx_i64| {
                                    if (layout_mod.layoutOf(self.target, &mod.types, inst.ty)) |tl| {
                                        const mask: u64 = @as(u64, tl.@"align") - 1;
                                        if (std.math.add(u64, tl.size, mask)) |sum| {
                                            const stride: i128 = @intCast(sum & ~mask);
                                            const delta_128 = @as(i128, idx_i64) * stride;
                                            if (std.math.cast(i64, delta_128)) |delta| {
                                                offset_accum = std.math.add(i64, acc, delta) catch null;
                                            } else {
                                                offset_accum = null;
                                            }
                                        } else |_| {
                                            offset_accum = null;
                                        }
                                    } else |_| {
                                        offset_accum = null;
                                    }
                                } else {
                                    offset_accum = null;
                                }
                            }
                            cur = bv;
                            continue;
                        },
                        else => break,
                    }
                },
            }
        }

        return .{ .base = .unknown, .offset = null, .size = access_size, .ptr_val = ptr_val };
    }

    /// Provenance + byte-range alias check. Numeric types never imply NoAlias.
    pub fn alias(self: *const AliasAnalysis, a: MemoryLocation, b: MemoryLocation) AliasResult {
        // Distinct stackallocs never alias.
        if (a.base == .stackalloc and b.base == .stackalloc and !ids.InstId.eql(a.base.stackalloc, b.base.stackalloc)) {
            return .no_alias;
        }
        // Distinct globals never alias.
        if (a.base == .global_sym and b.base == .global_sym and !ids.SymbolId.eql(a.base.global_sym, b.base.global_sym)) {
            return .no_alias;
        }
        // Stackalloc vs global never aliases (separate storage classes).
        if ((a.base == .stackalloc and b.base == .global_sym) or (a.base == .global_sym and b.base == .stackalloc)) {
            return .no_alias;
        }
        // Non-escaping stackalloc cannot alias a func_param or unknown pointer.
        if (a.base == .stackalloc and (b.base == .func_param or b.base == .unknown)) {
            return if (self.reachedBy(a.base.stackalloc, b.base)) .may_alias else .no_alias;
        }
        if (b.base == .stackalloc and (a.base == .func_param or a.base == .unknown)) {
            return if (self.reachedBy(b.base.stackalloc, a.base)) .may_alias else .no_alias;
        }

        // Same known base object -> inspect byte ranges.
        if (a.base.isKnownDistinctObject() and a.base.eql(b.base)) {
            if (a.offset != null and b.offset != null and a.size != null and b.size != null) {
                const s1 = a.size.?;
                const s2 = b.size.?;
                if (s1 > 0 and s2 > 0) {
                    const o1: i128 = a.offset.?;
                    const o2: i128 = b.offset.?;
                    if (o1 == o2 and s1 == s2) return .must_alias;
                    if (o1 + @as(i128, s1) <= o2 or o2 + @as(i128, s2) <= o1) return .no_alias;
                    return .may_alias;
                }
            }
        }

        // Fallback: identical SSA pointer value and identical known non-zero size -> must_alias.
        if (a.ptr_val != null and b.ptr_val != null and ids.ValueId.eql(a.ptr_val.?, b.ptr_val.?)) {
            if (a.size != null and b.size != null and a.size.? == b.size.? and a.size.? > 0) {
                return .must_alias;
            }
        }

        return .may_alias;
    }

    pub fn instModRef(
        self: *const AliasAnalysis,
        mod: *const module_mod.Module,
        func: *const module_mod.Function,
        inst_id: ids.InstId,
        loc: MemoryLocation,
    ) ModRef {
        const eff = effects_mod.classifyInst(func, inst_id);
        if (!eff.reads_memory and !eff.writes_memory and !eff.is_volatile and !eff.is_atomic) return .none;
        if (eff.is_volatile or eff.is_atomic) return .mod_ref;

        const inst = func.insts.items[inst_id.toIndex() orelse return .mod_ref];
        const hop = opcodes.fromId(inst.opcode) orelse return .mod_ref;

        switch (hop) {
            .call, .call_indirect => {
                // Non-escaping stackalloc cannot be observed or mutated by external/unknown callees.
                if (loc.base == .stackalloc and !self.isEscaped(loc.base.stackalloc)) {
                    return .none;
                }
                return .mod_ref;
            },
            .load => {
                const ptr_v = instPtrOperand(func, inst_id, 0) orelse return .ref;
                const tl = layout_mod.layoutOf(self.target, &mod.types, inst.ty) catch null;
                const load_loc = self.resolveLocation(mod, func, ptr_v, if (tl) |t| t.size else null);
                return if (self.alias(load_loc, loc) != .no_alias) .ref else .none;
            },
            .store => {
                const ptr_v = instPtrOperand(func, inst_id, 0) orelse return .mod;
                const val_v = instPtrOperand(func, inst_id, 1);
                const store_sz: ?u64 = if (val_v) |vv| blk: {
                    const vty = func.values.items[vv.toIndex().?].ty;
                    const tl = layout_mod.layoutOf(self.target, &mod.types, vty) catch break :blk null;
                    break :blk tl.size;
                } else null;
                const store_loc = self.resolveLocation(mod, func, ptr_v, store_sz);
                return if (self.alias(store_loc, loc) != .no_alias) .mod else .none;
            },
            .memset => {
                const dst_v = instPtrOperand(func, inst_id, 0) orelse return .mod;
                const len_op = instAnyOperand(func, inst_id, 2);
                const len_u64: ?u64 = if (len_op) |lo| blk: {
                    const li = resolveStaticIntOperand(mod, func, lo, types.TypePool.isize_id, self.target.pointer_bits) orelse break :blk null;
                    break :blk if (li >= 0) @intCast(li) else null;
                } else null;
                const dst_loc = self.resolveLocation(mod, func, dst_v, len_u64);
                return if (self.alias(dst_loc, loc) != .no_alias) .mod else .none;
            },
            .memcpy, .memmove => {
                const dst_v = instPtrOperand(func, inst_id, 0);
                const src_v = instPtrOperand(func, inst_id, 1);
                const len_op = instAnyOperand(func, inst_id, 2);
                const len_u64: ?u64 = if (len_op) |lo| blk: {
                    const li = resolveStaticIntOperand(mod, func, lo, types.TypePool.isize_id, self.target.pointer_bits) orelse break :blk null;
                    break :blk if (li >= 0) @intCast(li) else null;
                } else null;
                var mr: ModRef = .none;
                if (dst_v) |dv| {
                    const dl = self.resolveLocation(mod, func, dv, len_u64);
                    if (self.alias(dl, loc) != .no_alias) mr = mr.merge(.mod);
                } else {
                    mr = mr.merge(.mod);
                }
                if (src_v) |sv| {
                    const sl = self.resolveLocation(mod, func, sv, len_u64);
                    if (self.alias(sl, loc) != .no_alias) mr = mr.merge(.ref);
                } else {
                    mr = mr.merge(.ref);
                }
                return mr;
            },
            else => {
                var mr: ModRef = .none;
                if (eff.reads_memory) mr = mr.merge(.ref);
                if (eff.writes_memory) mr = mr.merge(.mod);
                return mr;
            },
        }
    }

    pub fn instPtrOperand(func: *const module_mod.Function, inst_id: ids.InstId, slot: usize) ?ids.ValueId {
        if (func.instRichOperands(inst_id)) |rich| {
            if (slot < rich.len and rich[slot] == .value) return rich[slot].value;
            return null;
        }
        if (func.instOperands(inst_id)) |ops| {
            if (slot < ops.len) return ops[slot];
        }
        return null;
    }

    pub fn instAnyOperand(func: *const module_mod.Function, inst_id: ids.InstId, slot: usize) ?module_mod.Operand {
        if (func.instRichOperands(inst_id)) |rich| {
            if (slot < rich.len) return rich[slot];
            return null;
        }
        if (func.instOperands(inst_id)) |ops| {
            if (slot < ops.len) return .{ .value = ops[slot] };
        }
        return null;
    }
};

test "alias and escape analysis distinguishes disjoint stackallocs/fields and detects pointer escapes" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @aa_test
        \\type @pair = struct<i64, i32>
        \\extern func @ext(%p: ptr<generic>) -> i64 [cc(c)]
        \\func @f(%arg_p: ptr<generic>, %esc_slot: ptr<generic>) -> i64 {
        \\entry:
        \\    %s1 = stackalloc.@pair 1 [align(8)]
        \\    %s2 = stackalloc.i64 2 [align(8)]
        \\    %f0 = fieldaddr.@pair %s1, 0
        \\    %f1 = fieldaddr.@pair %s1, 1
        \\    %s2_0 = ptradd %s2, 0
        \\    %s2_8 = ptradd %s2, 8
        \\    %esc = stackalloc.i64 1 [align(8)]
        \\    store %esc_slot, %esc [align(8)]
        \\    %v = call @ext(%arg_p)
        \\    %c = const.i64 1
        \\    store %s2_0, %c [align(8)]
        \\    %ld = load.i64 %s2_0 [align(8)]
        \\    %sum = add %v, %ld
        \\    ret %sum
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    const f_id: ids.FuncId = @fromBackingInt(1);
    const func = &mod.functions.items[1];
    var ud = try use_def_mod.UseDefAnalysis.compute(std.testing.allocator, func);
    defer ud.deinit(std.testing.allocator);

    var aa = try AliasAnalysis.compute(std.testing.allocator, &mod, f_id, &ud, target_mod.Target.aarch64_macos);
    defer aa.deinit(std.testing.allocator);

    const s1_val = func.instResults(@fromBackingInt(0)).?[0];
    const s2_val = func.instResults(@fromBackingInt(1)).?[0];
    const f0_val = func.instResults(@fromBackingInt(2)).?[0];
    const f1_val = func.instResults(@fromBackingInt(3)).?[0];
    const s2_0_val = func.instResults(@fromBackingInt(4)).?[0];
    const s2_8_val = func.instResults(@fromBackingInt(5)).?[0];
    const esc_val = func.instResults(@fromBackingInt(6)).?[0];

    const loc_f0 = aa.resolveLocation(&mod, func, f0_val, 8);
    const loc_f1 = aa.resolveLocation(&mod, func, f1_val, 4);
    const loc_s1 = aa.resolveLocation(&mod, func, s1_val, 8);
    const loc_s2_0 = aa.resolveLocation(&mod, func, s2_0_val, 8);
    const loc_s2_8 = aa.resolveLocation(&mod, func, s2_8_val, 8);
    const loc_arg = aa.resolveLocation(&mod, func, func.params.items[0], 8);
    const loc_esc = aa.resolveLocation(&mod, func, esc_val, 8);

    // Must-alias / disjoint checks
    try std.testing.expectEqual(AliasResult.must_alias, aa.alias(loc_s1, loc_f0));
    try std.testing.expectEqual(AliasResult.no_alias, aa.alias(loc_f0, loc_f1));
    try std.testing.expectEqual(AliasResult.no_alias, aa.alias(loc_s2_0, loc_s2_8));
    try std.testing.expectEqual(AliasResult.no_alias, aa.alias(loc_s1, loc_s2_0));
    try std.testing.expectEqual(AliasResult.must_alias, aa.alias(aa.resolveLocation(&mod, func, s2_val, 8), loc_s2_0));

    // Escape checks: %s2 does not escape even across external call, while %esc escaped via store-value.
    try std.testing.expect(!aa.isEscaped(@fromBackingInt(1)));
    try std.testing.expect(aa.isEscaped(@fromBackingInt(6)));
    try std.testing.expectEqual(AliasResult.no_alias, aa.alias(loc_s2_0, loc_arg));
    try std.testing.expectEqual(AliasResult.may_alias, aa.alias(loc_esc, loc_arg));

    // External call ModRef: .none on non-escaping %s2, .mod_ref on escaping %esc and %arg_p.
    const call_iid: ids.InstId = @fromBackingInt(8);
    try std.testing.expectEqual(ModRef.none, aa.instModRef(&mod, func, call_iid, loc_s2_0));
    try std.testing.expectEqual(ModRef.mod_ref, aa.instModRef(&mod, func, call_iid, loc_esc));
    try std.testing.expectEqual(ModRef.mod_ref, aa.instModRef(&mod, func, call_iid, loc_arg));
}
