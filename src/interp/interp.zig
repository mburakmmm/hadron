const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const layout_mod = @import("../target/layout.zig");
const memory_mod = @import("memory.zig");
const value_mod = @import("value.zig");

pub const RuntimeValue = value_mod.RuntimeValue;
pub const MemoryViolation = memory_mod.MemoryViolation;

pub const HostCallResult = union(enum) {
    ok,
    trapped: []const u8,
    memory_violation: MemoryViolation,
    unsupported: []const u8,
};

pub const HostFn = *const fn (
    user_data: ?*anyopaque,
    mem: *memory_mod.AbstractMemory,
    args: []const RuntimeValue,
    out_results: []RuntimeValue,
) HostCallResult;

pub const HostImport = struct {
    name: []const u8,
    func: HostFn,
    user_data: ?*anyopaque = null,
};

pub const InterpOptions = struct {
    target: ?target_mod.Target = null,
    max_steps: ?u64 = null,
    max_call_depth: u32 = 256,
    max_memory_bytes: u64 = 16 * 1024 * 1024,
    host_imports: []const HostImport = &.{},
};

pub const ResourceLimitKind = enum {
    steps_exceeded,
    stack_overflow,
    memory_limit_exceeded,
};

pub const ExecStatus = union(enum) {
    returned: []RuntimeValue,
    trapped: []const u8,
    memory_violation: MemoryViolation,
    resource_limit: ResourceLimitKind,
    unsupported: []const u8,
};

pub const ExecOutcome = struct {
    allocator: std.mem.Allocator,
    status: ExecStatus,
    steps_executed: u64,

    pub fn deinit(self: *ExecOutcome) void {
        switch (self.status) {
            .returned => |vals| self.allocator.free(vals),
            else => {},
        }
    }
};

pub const InterpError = error{
    ModuleNotVerified,
    UnsupportedTarget,
    FunctionNotFound,
    FunctionIsDeclaration,
    ArgumentCountMismatch,
    ArgumentTypeMismatch,
    OutOfMemory,
};

const StepControl = union(enum) {
    next,
    branch_to: module_mod.Edge,
    ret_vals: []RuntimeValue,
    trapped: []const u8,
    memory_violation: MemoryViolation,
    resource_limit: ResourceLimitKind,
    unsupported: []const u8,
};

pub const IntResult = union(enum) {
    one: u64,
    two: struct { val: u64, flag: bool },
    cmp: bool,
    trapped: []const u8,
};

const ExecContext = struct {
    allocator: std.mem.Allocator,
    mod: *const module_mod.Module,
    target: target_mod.Target,
    mem: memory_mod.AbstractMemory,
    global_allocs: []memory_mod.AllocId,
    host_imports: []const HostImport,
    max_steps: u64,
    max_call_depth: u32,
    steps: u64 = 0,

    fn findHostImport(self: *const ExecContext, name: []const u8) ?HostImport {
        for (self.host_imports) |imp| {
            if (std.mem.eql(u8, imp.name, name)) return imp;
        }
        return null;
    }

    fn findFuncIndex(self: *const ExecContext, sym: ids.SymbolId) ?usize {
        for (self.mod.functions.items, 0..) |*f, idx| {
            if (ids.SymbolId.eql(f.name, sym)) return idx;
        }
        return null;
    }

    fn findGlobalIndex(self: *const ExecContext, sym: ids.SymbolId) ?usize {
        for (self.mod.globals.items, 0..) |g, idx| {
            if (ids.SymbolId.eql(g.name, sym)) return idx;
        }
        return null;
    }
};

pub fn execIntBinopTyped(comptime U: type, comptime S: type, op: opcodes.Opcode, a_raw: u64, b_raw: u64) IntResult {
    const a: U = @truncate(a_raw);
    const b: U = @truncate(b_raw);
    const sa: S = @bitCast(a);
    const sb: S = @bitCast(b);
    const bits: u16 = @typeInfo(U).int.bits;

    return switch (op) {
        .add => .{ .one = a +% b },
        .sub => .{ .one = a -% b },
        .mul => .{ .one = a *% b },
        .bit_and => .{ .one = a & b },
        .bit_or => .{ .one = a | b },
        .bit_xor => .{ .one = a ^ b },

        .add_checked_s => blk: {
            const ov = @addWithOverflow(sa, sb);
            break :blk .{ .two = .{ .val = @as(U, @bitCast(ov[0])), .flag = ov[1] != 0 } };
        },
        .add_checked_u => blk: {
            const ov = @addWithOverflow(a, b);
            break :blk .{ .two = .{ .val = ov[0], .flag = ov[1] != 0 } };
        },
        .sub_checked_s => blk: {
            const ov = @subWithOverflow(sa, sb);
            break :blk .{ .two = .{ .val = @as(U, @bitCast(ov[0])), .flag = ov[1] != 0 } };
        },
        .sub_checked_u => blk: {
            const ov = @subWithOverflow(a, b);
            break :blk .{ .two = .{ .val = ov[0], .flag = ov[1] != 0 } };
        },
        .mul_checked_s => blk: {
            const ov = @mulWithOverflow(sa, sb);
            break :blk .{ .two = .{ .val = @as(U, @bitCast(ov[0])), .flag = ov[1] != 0 } };
        },
        .mul_checked_u => blk: {
            const ov = @mulWithOverflow(a, b);
            break :blk .{ .two = .{ .val = ov[0], .flag = ov[1] != 0 } };
        },

        .add_trap_s => blk: {
            const ov = @addWithOverflow(sa, sb);
            break :blk if (ov[1] != 0) .{ .trapped = "integer_overflow" } else .{ .one = @as(U, @bitCast(ov[0])) };
        },
        .add_trap_u => blk: {
            const ov = @addWithOverflow(a, b);
            break :blk if (ov[1] != 0) .{ .trapped = "integer_overflow" } else .{ .one = ov[0] };
        },
        .sub_trap_s => blk: {
            const ov = @subWithOverflow(sa, sb);
            break :blk if (ov[1] != 0) .{ .trapped = "integer_overflow" } else .{ .one = @as(U, @bitCast(ov[0])) };
        },
        .sub_trap_u => blk: {
            const ov = @subWithOverflow(a, b);
            break :blk if (ov[1] != 0) .{ .trapped = "integer_overflow" } else .{ .one = ov[0] };
        },
        .mul_trap_s => blk: {
            const ov = @mulWithOverflow(sa, sb);
            break :blk if (ov[1] != 0) .{ .trapped = "integer_overflow" } else .{ .one = @as(U, @bitCast(ov[0])) };
        },
        .mul_trap_u => blk: {
            const ov = @mulWithOverflow(a, b);
            break :blk if (ov[1] != 0) .{ .trapped = "integer_overflow" } else .{ .one = ov[0] };
        },

        .add_saturating_s => .{ .one = @as(U, @bitCast(sa +| sb)) },
        .add_saturating_u => .{ .one = a +| b },
        .sub_saturating_s => .{ .one = @as(U, @bitCast(sa -| sb)) },
        .sub_saturating_u => .{ .one = a -| b },
        .mul_saturating_s => blk: {
            const prod: i128 = @as(i128, sa) * @as(i128, sb);
            const clamped: S = @intCast(std.math.clamp(prod, std.math.minInt(S), std.math.maxInt(S)));
            break :blk .{ .one = @as(U, @bitCast(clamped)) };
        },
        .mul_saturating_u => .{ .one = a *| b },

        .sdiv => blk: {
            if (sb == 0) break :blk .{ .trapped = "division_by_zero" };
            if (sa == std.math.minInt(S) and sb == -1) break :blk .{ .trapped = "integer_overflow" };
            break :blk .{ .one = @as(U, @bitCast(@divTrunc(sa, sb))) };
        },
        .udiv => if (b == 0) .{ .trapped = "division_by_zero" } else .{ .one = a / b },
        .srem => blk: {
            if (sb == 0) break :blk .{ .trapped = "division_by_zero" };
            if (sa == std.math.minInt(S) and sb == -1) break :blk .{ .trapped = "integer_overflow" };
            break :blk .{ .one = @as(U, @bitCast(@rem(sa, sb))) };
        },
        .urem => if (b == 0) .{ .trapped = "division_by_zero" } else .{ .one = a % b },

        .shl => if (b >= bits) .{ .trapped = "invalid_shift" } else .{ .one = a << @intCast(b) },
        .lshr => if (b >= bits) .{ .trapped = "invalid_shift" } else .{ .one = a >> @intCast(b) },
        .ashr => if (b >= bits) .{ .trapped = "invalid_shift" } else .{ .one = @as(U, @bitCast(sa >> @intCast(b))) },
        .rotl => .{ .one = std.math.rotl(U, a, b % bits) },
        .rotr => .{ .one = std.math.rotr(U, a, b % bits) },

        .icmp_eq => .{ .cmp = a == b },
        .icmp_ne => .{ .cmp = a != b },
        .icmp_slt => .{ .cmp = sa < sb },
        .icmp_sle => .{ .cmp = sa <= sb },
        .icmp_sgt => .{ .cmp = sa > sb },
        .icmp_sge => .{ .cmp = sa >= sb },
        .icmp_ult => .{ .cmp = a < b },
        .icmp_ule => .{ .cmp = a <= b },
        .icmp_ugt => .{ .cmp = a > b },
        .icmp_uge => .{ .cmp = a >= b },

        else => unreachable,
    };
}

pub fn execIntUnopTyped(comptime U: type, op: opcodes.Opcode, a_raw: u64) u64 {
    const a: U = @truncate(a_raw);
    return switch (op) {
        .neg => 0 -% a,
        .bit_not => ~a,
        .popcnt => @popCount(a),
        .clz => @clz(a),
        .ctz => @ctz(a),
        .bswap => @byteSwap(a),
        .bitrev => @bitReverse(a),
        else => unreachable,
    };
}

pub fn packIntValue(ty_data: types.TypeData, raw: u64, pointer_bits: u16) RuntimeValue {
    return switch (ty_data) {
        .i8 => .{ .i8_val = @truncate(raw) },
        .i16 => .{ .i16_val = @truncate(raw) },
        .i32 => .{ .i32_val = @truncate(raw) },
        .i64 => .{ .i64_val = raw },
        .isize => .{ .isize_val = value_mod.maskForBits(raw, pointer_bits) },
        else => unreachable,
    };
}

pub fn unpackIntBits(val: RuntimeValue, pointer_bits: u16) ?struct { ty_data: types.TypeData, raw: u64, bits: u16 } {
    return switch (val) {
        .i8_val => |v| .{ .ty_data = .i8, .raw = v, .bits = 8 },
        .i16_val => |v| .{ .ty_data = .i16, .raw = v, .bits = 16 },
        .i32_val => |v| .{ .ty_data = .i32, .raw = v, .bits = 32 },
        .i64_val => |v| .{ .ty_data = .i64, .raw = v, .bits = 64 },
        .isize_val => |v| .{ .ty_data = .isize, .raw = v, .bits = pointer_bits },
        else => null,
    };
}

pub fn effectiveIntTyData(ty_data: types.TypeData, pointer_bits: u16) types.TypeData {
    if (ty_data == .isize) {
        return if (pointer_bits == 32) .i32 else .i64;
    }
    return ty_data;
}

pub fn signExtendToI64(val: RuntimeValue, pointer_bits: u16) i64 {
    return switch (val) {
        .i8_val => |v| @as(i8, @bitCast(v)),
        .i16_val => |v| @as(i16, @bitCast(v)),
        .i32_val => |v| @as(i32, @bitCast(v)),
        .i64_val => |v| @bitCast(v),
        .isize_val => |v| if (pointer_bits == 32) @as(i32, @bitCast(@as(u32, @truncate(v)))) else @bitCast(v),
        else => unreachable,
    };
}

pub fn zeroExtendToU64(val: RuntimeValue) u64 {
    return switch (val) {
        .i8_val => |v| v,
        .i16_val => |v| v,
        .i32_val => |v| v,
        .i64_val => |v| v,
        .isize_val => |v| v,
        else => unreachable,
    };
}

pub fn execFpCompare(comptime F: type, op: opcodes.Opcode, a: F, b: F) bool {
    const any_nan = std.math.isNan(a) or std.math.isNan(b);
    return switch (op) {
        .fcmp_ord => !any_nan,
        .fcmp_uno => any_nan,
        .fcmp_oeq => !any_nan and a == b,
        .fcmp_one => !any_nan and a != b,
        .fcmp_olt => !any_nan and a < b,
        .fcmp_ole => !any_nan and a <= b,
        .fcmp_ogt => !any_nan and a > b,
        .fcmp_oge => !any_nan and a >= b,
        .fcmp_ueq => any_nan or a == b,
        .fcmp_une => any_nan or a != b,
        .fcmp_ult => any_nan or a < b,
        .fcmp_ule => any_nan or a <= b,
        .fcmp_ugt => any_nan or a > b,
        .fcmp_uge => any_nan or a >= b,
        else => unreachable,
    };
}

fn resolveOperand(
    ec: *const ExecContext,
    slots: []const ?RuntimeValue,
    operand: module_mod.Operand,
    expected_ty: ids.TypeId,
) !RuntimeValue {
    return switch (operand) {
        .value => |v| slots[v.toIndex().?].?,
        .literal => |lit| try value_mod.fromLiteralForTarget(lit, expected_ty, &ec.mod.types, ec.target.pointer_bits),
    };
}

fn resolveBinaryOperands(
    ec: *const ExecContext,
    func: *const module_mod.Function,
    slots: []const ?RuntimeValue,
    a: module_mod.Operand,
    b: module_mod.Operand,
) !struct { va: RuntimeValue, vb: RuntimeValue, ty_id: ids.TypeId } {
    const ty_id: ids.TypeId = switch (a) {
        .value => |va| func.values.items[va.toIndex().?].ty,
        .literal => func.values.items[b.value.toIndex().?].ty,
    };
    const va = try resolveOperand(ec, slots, a, ty_id);
    const vb = try resolveOperand(ec, slots, b, ty_id);
    return .{ .va = va, .vb = vb, .ty_id = ty_id };
}

fn writeGlobalInitRecursive(
    ec: *ExecContext,
    alloc: *memory_mod.Allocation,
    offset: u64,
    ty_id: ids.TypeId,
    gi: module_mod.GlobalInit,
) !void {
    const ty_data = ec.mod.types.get(ty_id).?;
    const off: usize = @intCast(offset);
    switch (gi) {
        .zero => {
            const tl = layout_mod.layoutOf(ec.target, &ec.mod.types, ty_id) catch return error.OutOfMemory;
            const len: usize = @intCast(tl.size);
            @memset(alloc.bytes[off .. off + len], 0);
            @memset(alloc.init_mask[off .. off + len], true);
        },
        .scalar => |lit| {
            const rv = value_mod.fromLiteralForTarget(lit, ty_id, &ec.mod.types, ec.target.pointer_bits) catch unreachable;
            var buf: [16]u8 = undefined;
            var tag: ?memory_mod.StoredPtrTag = null;
            const written = value_mod.encodeScalarBytes(rv, ec.target, &buf, &tag) catch unreachable;
            @memcpy(alloc.bytes[off .. off + written], buf[0..written]);
            @memset(alloc.init_mask[off .. off + written], true);
            if (tag) |t| {
                try alloc.ptr_tags.put(ec.mem.allocator, offset, t);
            }
        },
        .addr_sym => |sym| {
            var rv: RuntimeValue = undefined;
            if (ec.findGlobalIndex(sym)) |g_idx| {
                const aid = ec.global_allocs[g_idx];
                rv = .{ .ptr_val = if (aid != 0) ec.mem.pointerFromAlloc(aid) else .null_ptr };
            } else if (ec.findFuncIndex(sym)) |f_idx| {
                rv = .{ .fnptr_val = .{ .func_idx = @intCast(f_idx) } };
            } else unreachable;

            var buf: [16]u8 = undefined;
            var tag: ?memory_mod.StoredPtrTag = null;
            const written = value_mod.encodeScalarBytes(rv, ec.target, &buf, &tag) catch unreachable;
            @memcpy(alloc.bytes[off .. off + written], buf[0..written]);
            @memset(alloc.init_mask[off .. off + written], true);
            if (tag) |t| {
                try alloc.ptr_tags.put(ec.mem.allocator, offset, t);
            }
        },
        .aggregate => |agg| {
            const elems = agg.elements.slice(module_mod.GlobalInit, ec.mod.global_init_pool.items);
            if (agg.is_struct) {
                const fields = ec.mod.types.listSlice(ty_data.struct_type.fields);
                for (elems, fields, 0..) |elem, f_ty, idx| {
                    const f_off = layout_mod.fieldOffset(ec.target, &ec.mod.types, ty_id, @intCast(idx)) catch unreachable;
                    try writeGlobalInitRecursive(ec, alloc, offset + f_off, f_ty, elem);
                }
            } else {
                const elem_ty = switch (ty_data) {
                    .array => |a| a.elem,
                    .vec => |v| v.elem,
                    else => unreachable,
                };
                const elem_layout = layout_mod.layoutOf(ec.target, &ec.mod.types, elem_ty) catch unreachable;
                const mask: u64 = @as(u64, elem_layout.@"align") - 1;
                const stride = (elem_layout.size + mask) & ~mask;
                for (elems, 0..) |elem, idx| {
                    try writeGlobalInitRecursive(ec, alloc, offset + @as(u64, @intCast(idx)) * stride, elem_ty, elem);
                }
            }
        },
    }
}

fn initializeGlobals(ec: *ExecContext) !?ExecStatus {
    for (ec.mod.globals.items, 0..) |g, idx| {
        if (g.is_extern) {
            ec.global_allocs[idx] = 0;
            continue;
        }
        const tl = layout_mod.layoutOf(ec.target, &ec.mod.types, g.ty) catch {
            return .{ .unsupported = "global type has no static target layout" };
        };
        const align_bytes = g.attrs.align_bytes orelse tl.@"align";
        const alloc_id = ec.mem.allocObject(.global, tl.size, align_bytes, g.attrs.is_readonly) catch |err| switch (err) {
            error.MemoryLimitExceeded => return .{ .resource_limit = .memory_limit_exceeded },
            error.OutOfMemory => return error.OutOfMemory,
        };
        ec.global_allocs[idx] = alloc_id;
    }

    for (ec.mod.globals.items, 0..) |g, idx| {
        if (g.is_extern) continue;
        const alloc = &ec.mem.allocs.items[ec.global_allocs[idx] - 1];
        if (g.init) |gi| {
            try writeGlobalInitRecursive(ec, alloc, 0, g.ty, gi);
        }
    }
    return null;
}

fn invokeCallee(
    ec: *ExecContext,
    func_idx: usize,
    arg_vals: []const RuntimeValue,
    depth: u32,
) error{OutOfMemory}!ExecStatus {
    const callee = &ec.mod.functions.items[func_idx];
    if (callee.is_declaration) {
        const name = ec.mod.symbols.resolve(callee.name) orelse "";
        const imp = ec.findHostImport(name) orelse {
            return .{ .unsupported = "unregistered extern function call" };
        };
        const out_res = try ec.allocator.alloc(RuntimeValue, callee.result_types.items.len);
        errdefer ec.allocator.free(out_res);
        switch (imp.func(imp.user_data, &ec.mem, arg_vals, out_res)) {
            .ok => return .{ .returned = out_res },
            .trapped => |msg| {
                ec.allocator.free(out_res);
                return .{ .trapped = msg };
            },
            .memory_violation => |mv| {
                ec.allocator.free(out_res);
                return .{ .memory_violation = mv };
            },
            .unsupported => |msg| {
                ec.allocator.free(out_res);
                return .{ .unsupported = msg };
            },
        }
    }
    return executeFunctionFrame(ec, callee, arg_vals, depth);
}

fn executeInst(
    ec: *ExecContext,
    func: *const module_mod.Function,
    inst_id: ids.InstId,
    slots: []?RuntimeValue,
    frame_stack_allocs: *std.ArrayList(memory_mod.AllocId),
    depth: u32,
) error{OutOfMemory}!StepControl {
    const inst = func.insts.items[inst_id.toIndex().?];
    const op = opcodes.fromId(inst.opcode).?;
    const results = func.instResults(inst_id) orelse &.{};
    const extra = func.instExtra(inst_id) orelse .none;

    var scratch_ops: std.ArrayList(module_mod.Operand) = .empty;
    defer scratch_ops.deinit(ec.allocator);
    const ops: []const module_mod.Operand = if (func.instRichOperands(inst_id)) |rich|
        rich
    else blk: {
        const val_ops = func.instOperands(inst_id) orelse &.{};
        try scratch_ops.ensureUnusedCapacity(ec.allocator, val_ops.len);
        for (val_ops) |v| scratch_ops.appendAssumeCapacity(.{ .value = v });
        break :blk scratch_ops.items;
    };

    switch (op) {
        .const_op => {
            const res_ty = func.values.items[results[0].toIndex().?].ty;
            const val = value_mod.fromLiteralForTarget(ops[0].literal, res_ty, &ec.mod.types, ec.target.pointer_bits) catch {
                return .{ .unsupported = "constant type unsupported in M01 interpreter" };
            };
            slots[results[0].toIndex().?] = val;
            return .next;
        },

        .add,
        .sub,
        .mul,
        .add_checked_s,
        .add_checked_u,
        .sub_checked_s,
        .sub_checked_u,
        .mul_checked_s,
        .mul_checked_u,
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
        .bit_and,
        .bit_or,
        .bit_xor,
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
            const pair = resolveBinaryOperands(ec, func, slots, ops[0], ops[1]) catch {
                return .{ .unsupported = "operand type unsupported in M01 interpreter" };
            };
            if (pair.va == .bool_val) {
                const ba = pair.va.bool_val;
                const bb = pair.vb.bool_val;
                const bres: bool = switch (op) {
                    .bit_and => ba and bb,
                    .bit_or => ba or bb,
                    .bit_xor => ba != bb,
                    .icmp_eq => ba == bb,
                    .icmp_ne => ba != bb,
                    else => return .{ .unsupported = "invalid bool binary op" },
                };
                slots[results[0].toIndex().?] = .{ .bool_val = bres };
                return .next;
            }
            const info_a = unpackIntBits(pair.va, ec.target.pointer_bits) orelse {
                return .{ .unsupported = "integer width unsupported in M01 (e.g. i128)" };
            };
            const info_b = unpackIntBits(pair.vb, ec.target.pointer_bits).?;
            const res: IntResult = switch (effectiveIntTyData(info_a.ty_data, ec.target.pointer_bits)) {
                .i8 => execIntBinopTyped(u8, i8, op, info_a.raw, info_b.raw),
                .i16 => execIntBinopTyped(u16, i16, op, info_a.raw, info_b.raw),
                .i32 => execIntBinopTyped(u32, i32, op, info_a.raw, info_b.raw),
                .i64 => execIntBinopTyped(u64, i64, op, info_a.raw, info_b.raw),
                else => unreachable,
            };
            switch (res) {
                .one => |raw| slots[results[0].toIndex().?] = packIntValue(info_a.ty_data, raw, ec.target.pointer_bits),
                .two => |pair_res| {
                    slots[results[0].toIndex().?] = packIntValue(info_a.ty_data, pair_res.val, ec.target.pointer_bits);
                    slots[results[1].toIndex().?] = .{ .bool_val = pair_res.flag };
                },
                .cmp => |flag| slots[results[0].toIndex().?] = .{ .bool_val = flag },
                .trapped => |msg| return .{ .trapped = msg },
            }
            return .next;
        },

        .neg, .bit_not, .popcnt, .clz, .ctz, .bswap, .bitrev => {
            const val = slots[ops[0].value.toIndex().?].?;
            if (val == .bool_val) {
                if (op != .bit_not) return .{ .unsupported = "invalid bool unary op" };
                slots[results[0].toIndex().?] = .{ .bool_val = !val.bool_val };
                return .next;
            }
            const info_a = unpackIntBits(val, ec.target.pointer_bits) orelse {
                return .{ .unsupported = "integer width unsupported in M01 (e.g. i128)" };
            };
            const raw = switch (effectiveIntTyData(info_a.ty_data, ec.target.pointer_bits)) {
                .i8 => execIntUnopTyped(u8, op, info_a.raw),
                .i16 => execIntUnopTyped(u16, op, info_a.raw),
                .i32 => execIntUnopTyped(u32, op, info_a.raw),
                .i64 => execIntUnopTyped(u64, op, info_a.raw),
                else => unreachable,
            };
            slots[results[0].toIndex().?] = packIntValue(info_a.ty_data, raw, ec.target.pointer_bits);
            return .next;
        },

        .select => {
            const cond = resolveOperand(ec, slots, ops[0], types.TypePool.bool_id) catch unreachable;
            const pair = resolveBinaryOperands(ec, func, slots, ops[1], ops[2]) catch {
                return .{ .unsupported = "select operand type unsupported in M01" };
            };
            slots[results[0].toIndex().?] = if (cond.bool_val) pair.va else pair.vb;
            return .next;
        },

        .guard => {
            const cond = resolveOperand(ec, slots, ops[0], types.TypePool.bool_id) catch unreachable;
            if (!cond.bool_val) {
                const msg = ec.mod.symbols.resolve(extra.trap_code) orelse "guard_failed";
                return .{ .trapped = msg };
            }
            return .next;
        },

        .fadd, .fsub, .fmul, .fdiv, .fcopysign, .fmin, .fmax, .fminnum, .fmaxnum => {
            const pair = resolveBinaryOperands(ec, func, slots, ops[0], ops[1]) catch {
                return .{ .unsupported = "FP width unsupported in M01" };
            };
            switch (pair.va) {
                .f32_bits => |ab| {
                    const bb = pair.vb.f32_bits;
                    const af: f32 = @bitCast(ab);
                    const bf: f32 = @bitCast(bb);
                    const out_bits: u32 = switch (op) {
                        .fadd => value_mod.canonicalizeF32(af + bf),
                        .fsub => value_mod.canonicalizeF32(af - bf),
                        .fmul => value_mod.canonicalizeF32(af * bf),
                        .fdiv => value_mod.canonicalizeF32(af / bf),
                        .fcopysign => (ab & 0x7fff_ffff) | (bb & 0x8000_0000),
                        .fmin => value_mod.fminF32(ab, bb, false),
                        .fmax => value_mod.fmaxF32(ab, bb, false),
                        .fminnum => value_mod.fminF32(ab, bb, true),
                        .fmaxnum => value_mod.fmaxF32(ab, bb, true),
                        else => unreachable,
                    };
                    slots[results[0].toIndex().?] = .{ .f32_bits = out_bits };
                },
                .f64_bits => |ab| {
                    const bb = pair.vb.f64_bits;
                    const af: f64 = @bitCast(ab);
                    const bf: f64 = @bitCast(bb);
                    const out_bits: u64 = switch (op) {
                        .fadd => value_mod.canonicalizeF64(af + bf),
                        .fsub => value_mod.canonicalizeF64(af - bf),
                        .fmul => value_mod.canonicalizeF64(af * bf),
                        .fdiv => value_mod.canonicalizeF64(af / bf),
                        .fcopysign => (ab & 0x7fff_ffff_ffff_ffff) | (bb & 0x8000_0000_0000_0000),
                        .fmin => value_mod.fminF64(ab, bb, false),
                        .fmax => value_mod.fmaxF64(ab, bb, false),
                        .fminnum => value_mod.fminF64(ab, bb, true),
                        .fmaxnum => value_mod.fmaxF64(ab, bb, true),
                        else => unreachable,
                    };
                    slots[results[0].toIndex().?] = .{ .f64_bits = out_bits };
                },
                else => return .{ .unsupported = "FP width unsupported in M01 (only f32/f64 enabled)" },
            }
            return .next;
        },

        .fma => {
            const ty_id = func.values.items[ops[0].value.toIndex().?].ty;
            const va = slots[ops[0].value.toIndex().?].?;
            const vb = resolveOperand(ec, slots, ops[1], ty_id) catch return .{ .unsupported = "FP width unsupported in M01" };
            const vc = resolveOperand(ec, slots, ops[2], ty_id) catch return .{ .unsupported = "FP width unsupported in M01" };
            switch (va) {
                .f32_bits => |ab| {
                    const res = @mulAdd(f32, @bitCast(ab), @bitCast(vb.f32_bits), @bitCast(vc.f32_bits));
                    slots[results[0].toIndex().?] = .{ .f32_bits = value_mod.canonicalizeF32(res) };
                },
                .f64_bits => |ab| {
                    const res = @mulAdd(f64, @bitCast(ab), @bitCast(vb.f64_bits), @bitCast(vc.f64_bits));
                    slots[results[0].toIndex().?] = .{ .f64_bits = value_mod.canonicalizeF64(res) };
                },
                else => return .{ .unsupported = "FP width unsupported in M01" },
            }
            return .next;
        },

        .fsqrt, .fneg, .fabs, .ffloor, .fceil, .ftrunc, .froundeven, .fisnan, .fisinf, .fisfinite, .fsignbit => {
            const val = slots[ops[0].value.toIndex().?].?;
            switch (val) {
                .f32_bits => |ab| {
                    const af: f32 = @bitCast(ab);
                    switch (op) {
                        .fsqrt => slots[results[0].toIndex().?] = .{ .f32_bits = value_mod.canonicalizeF32(@sqrt(af)) },
                        .fneg => slots[results[0].toIndex().?] = .{ .f32_bits = ab ^ 0x8000_0000 },
                        .fabs => slots[results[0].toIndex().?] = .{ .f32_bits = ab & 0x7fff_ffff },
                        .ffloor => slots[results[0].toIndex().?] = .{ .f32_bits = value_mod.canonicalizeF32(@floor(af)) },
                        .fceil => slots[results[0].toIndex().?] = .{ .f32_bits = value_mod.canonicalizeF32(@ceil(af)) },
                        .ftrunc => slots[results[0].toIndex().?] = .{ .f32_bits = value_mod.canonicalizeF32(@trunc(af)) },
                        .froundeven => slots[results[0].toIndex().?] = .{ .f32_bits = value_mod.roundEvenF32(ab) },
                        .fisnan => slots[results[0].toIndex().?] = .{ .bool_val = std.math.isNan(af) },
                        .fisinf => slots[results[0].toIndex().?] = .{ .bool_val = std.math.isInf(af) },
                        .fisfinite => slots[results[0].toIndex().?] = .{ .bool_val = std.math.isFinite(af) },
                        .fsignbit => slots[results[0].toIndex().?] = .{ .bool_val = (ab & 0x8000_0000) != 0 },
                        else => unreachable,
                    }
                },
                .f64_bits => |ab| {
                    const af: f64 = @bitCast(ab);
                    switch (op) {
                        .fsqrt => slots[results[0].toIndex().?] = .{ .f64_bits = value_mod.canonicalizeF64(@sqrt(af)) },
                        .fneg => slots[results[0].toIndex().?] = .{ .f64_bits = ab ^ 0x8000_0000_0000_0000 },
                        .fabs => slots[results[0].toIndex().?] = .{ .f64_bits = ab & 0x7fff_ffff_ffff_ffff },
                        .ffloor => slots[results[0].toIndex().?] = .{ .f64_bits = value_mod.canonicalizeF64(@floor(af)) },
                        .fceil => slots[results[0].toIndex().?] = .{ .f64_bits = value_mod.canonicalizeF64(@ceil(af)) },
                        .ftrunc => slots[results[0].toIndex().?] = .{ .f64_bits = value_mod.canonicalizeF64(@trunc(af)) },
                        .froundeven => slots[results[0].toIndex().?] = .{ .f64_bits = value_mod.roundEvenF64(ab) },
                        .fisnan => slots[results[0].toIndex().?] = .{ .bool_val = std.math.isNan(af) },
                        .fisinf => slots[results[0].toIndex().?] = .{ .bool_val = std.math.isInf(af) },
                        .fisfinite => slots[results[0].toIndex().?] = .{ .bool_val = std.math.isFinite(af) },
                        .fsignbit => slots[results[0].toIndex().?] = .{ .bool_val = (ab & 0x8000_0000_0000_0000) != 0 },
                        else => unreachable,
                    }
                },
                else => return .{ .unsupported = "FP width unsupported in M01 (only f32/f64 enabled)" },
            }
            return .next;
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
            const pair = resolveBinaryOperands(ec, func, slots, ops[0], ops[1]) catch {
                return .{ .unsupported = "FP width unsupported in M01" };
            };
            const flag: bool = switch (pair.va) {
                .f32_bits => |ab| execFpCompare(f32, op, @bitCast(ab), @bitCast(pair.vb.f32_bits)),
                .f64_bits => |ab| execFpCompare(f64, op, @bitCast(ab), @bitCast(pair.vb.f64_bits)),
                else => return .{ .unsupported = "FP width unsupported in M01" },
            };
            slots[results[0].toIndex().?] = .{ .bool_val = flag };
            return .next;
        },

        .trunc, .zext => {
            const src = slots[ops[0].value.toIndex().?].?;
            if (unpackIntBits(src, ec.target.pointer_bits) == null) return .{ .unsupported = "integer width unsupported in M01" };
            const raw = zeroExtendToU64(src);
            const dst_data = ec.mod.types.get(inst.ty).?;
            switch (dst_data) {
                .i8, .i16, .i32, .i64, .isize => slots[results[0].toIndex().?] = packIntValue(dst_data, raw, ec.target.pointer_bits),
                else => return .{ .unsupported = "destination integer width unsupported in M01" },
            }
            return .next;
        },

        .sext => {
            const src = slots[ops[0].value.toIndex().?].?;
            if (unpackIntBits(src, ec.target.pointer_bits) == null) return .{ .unsupported = "integer width unsupported in M01" };
            const s_val: u64 = @bitCast(signExtendToI64(src, ec.target.pointer_bits));
            const dst_data = ec.mod.types.get(inst.ty).?;
            switch (dst_data) {
                .i8, .i16, .i32, .i64, .isize => slots[results[0].toIndex().?] = packIntValue(dst_data, s_val, ec.target.pointer_bits),
                else => return .{ .unsupported = "destination integer width unsupported in M01" },
            }
            return .next;
        },

        .booltoint => {
            const b = slots[ops[0].value.toIndex().?].?.bool_val;
            const dst_data = ec.mod.types.get(inst.ty).?;
            const bit: u64 = if (b) 1 else 0;
            switch (dst_data) {
                .i8, .i16, .i32, .i64, .isize => slots[results[0].toIndex().?] = packIntValue(dst_data, bit, ec.target.pointer_bits),
                else => return .{ .unsupported = "booltoint destination width unsupported in M01" },
            }
            return .next;
        },

        .inttobool => {
            const src = slots[ops[0].value.toIndex().?].?;
            if (unpackIntBits(src, ec.target.pointer_bits) == null) return .{ .unsupported = "inttobool width unsupported in M01" };
            slots[results[0].toIndex().?] = .{ .bool_val = zeroExtendToU64(src) != 0 };
            return .next;
        },

        .sitofp, .uitofp => {
            const src = slots[ops[0].value.toIndex().?].?;
            if (unpackIntBits(src, ec.target.pointer_bits) == null) return .{ .unsupported = "integer width unsupported in M01" };
            const dst_data = ec.mod.types.get(inst.ty).?;
            switch (dst_data) {
                .f32 => {
                    const res: f32 = if (op == .sitofp) @floatFromInt(signExtendToI64(src, ec.target.pointer_bits)) else @floatFromInt(zeroExtendToU64(src));
                    slots[results[0].toIndex().?] = .{ .f32_bits = @bitCast(res) };
                },
                .f64 => {
                    const res: f64 = if (op == .sitofp) @floatFromInt(signExtendToI64(src, ec.target.pointer_bits)) else @floatFromInt(zeroExtendToU64(src));
                    slots[results[0].toIndex().?] = .{ .f64_bits = @bitCast(res) };
                },
                else => return .{ .unsupported = "FP destination width unsupported in M01" },
            }
            return .next;
        },

        .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating => {
            const src = slots[ops[0].value.toIndex().?].?;
            const dst_data = ec.mod.types.get(inst.ty).?;
            const eff_dst = effectiveIntTyData(dst_data, ec.target.pointer_bits);
            const saturating = (op == .fptosi_saturating or op == .fptoui_saturating);
            const signed = (op == .fptosi or op == .fptosi_saturating);

            const out_raw: u64 = switch (src) {
                .f32_bits => |ab| blk: {
                    const f: f32 = @bitCast(ab);
                    break :blk switch (eff_dst) {
                        .i8 => if (signed) @as(u8, @bitCast(value_mod.fpToSignedInt(f32, i8, f, saturating) catch return .{ .trapped = "invalid_conversion" })) else value_mod.fpToUnsignedInt(f32, u8, f, saturating) catch return .{ .trapped = "invalid_conversion" },
                        .i16 => if (signed) @as(u16, @bitCast(value_mod.fpToSignedInt(f32, i16, f, saturating) catch return .{ .trapped = "invalid_conversion" })) else value_mod.fpToUnsignedInt(f32, u16, f, saturating) catch return .{ .trapped = "invalid_conversion" },
                        .i32 => if (signed) @as(u32, @bitCast(value_mod.fpToSignedInt(f32, i32, f, saturating) catch return .{ .trapped = "invalid_conversion" })) else value_mod.fpToUnsignedInt(f32, u32, f, saturating) catch return .{ .trapped = "invalid_conversion" },
                        .i64 => if (signed) @as(u64, @bitCast(value_mod.fpToSignedInt(f32, i64, f, saturating) catch return .{ .trapped = "invalid_conversion" })) else value_mod.fpToUnsignedInt(f32, u64, f, saturating) catch return .{ .trapped = "invalid_conversion" },
                        else => return .{ .unsupported = "integer destination width unsupported in M01" },
                    };
                },
                .f64_bits => |ab| blk: {
                    const f: f64 = @bitCast(ab);
                    break :blk switch (eff_dst) {
                        .i8 => if (signed) @as(u8, @bitCast(value_mod.fpToSignedInt(f64, i8, f, saturating) catch return .{ .trapped = "invalid_conversion" })) else value_mod.fpToUnsignedInt(f64, u8, f, saturating) catch return .{ .trapped = "invalid_conversion" },
                        .i16 => if (signed) @as(u16, @bitCast(value_mod.fpToSignedInt(f64, i16, f, saturating) catch return .{ .trapped = "invalid_conversion" })) else value_mod.fpToUnsignedInt(f64, u16, f, saturating) catch return .{ .trapped = "invalid_conversion" },
                        .i32 => if (signed) @as(u32, @bitCast(value_mod.fpToSignedInt(f64, i32, f, saturating) catch return .{ .trapped = "invalid_conversion" })) else value_mod.fpToUnsignedInt(f64, u32, f, saturating) catch return .{ .trapped = "invalid_conversion" },
                        .i64 => if (signed) @as(u64, @bitCast(value_mod.fpToSignedInt(f64, i64, f, saturating) catch return .{ .trapped = "invalid_conversion" })) else value_mod.fpToUnsignedInt(f64, u64, f, saturating) catch return .{ .trapped = "invalid_conversion" },
                        else => return .{ .unsupported = "integer destination width unsupported in M01" },
                    };
                },
                else => return .{ .unsupported = "FP source width unsupported in M01" },
            };
            slots[results[0].toIndex().?] = packIntValue(dst_data, out_raw, ec.target.pointer_bits);
            return .next;
        },

        .fpext => {
            const src = slots[ops[0].value.toIndex().?].?;
            const dst_data = ec.mod.types.get(inst.ty).?;
            if (src == .f32_bits and dst_data == .f64) {
                const f: f32 = @bitCast(src.f32_bits);
                const wide: f64 = @floatCast(f);
                slots[results[0].toIndex().?] = .{ .f64_bits = value_mod.canonicalizeF64(wide) };
                return .next;
            }
            return .{ .unsupported = "fpext format unsupported in M01 (only f32->f64 enabled)" };
        },

        .fptrunc => {
            const src = slots[ops[0].value.toIndex().?].?;
            const dst_data = ec.mod.types.get(inst.ty).?;
            if (src == .f64_bits and dst_data == .f32) {
                const f: f64 = @bitCast(src.f64_bits);
                const narrow: f32 = @floatCast(f);
                slots[results[0].toIndex().?] = .{ .f32_bits = value_mod.canonicalizeF32(narrow) };
                return .next;
            }
            return .{ .unsupported = "fptrunc format unsupported in M01 (only f64->f32 enabled)" };
        },

        .fpconvert => return .{ .unsupported = "fpconvert format unsupported in M01" },

        .bitcast => {
            const src = slots[ops[0].value.toIndex().?].?;
            const dst_data = ec.mod.types.get(inst.ty).?;
            switch (src) {
                .i32_val => |v| if (dst_data == .f32) {
                    slots[results[0].toIndex().?] = .{ .f32_bits = v };
                    return .next;
                },
                .f32_bits => |v| if (dst_data == .i32) {
                    slots[results[0].toIndex().?] = .{ .i32_val = v };
                    return .next;
                },
                .i64_val => |v| if (dst_data == .f64) {
                    slots[results[0].toIndex().?] = .{ .f64_bits = v };
                    return .next;
                },
                .f64_bits => |v| if (dst_data == .i64) {
                    slots[results[0].toIndex().?] = .{ .i64_val = v };
                    return .next;
                },
                else => {},
            }
            return .{ .unsupported = "bitcast types unsupported in M01" };
        },

        .ptrtoint => {
            const p = slots[ops[0].value.toIndex().?].?.ptr_val;
            const addr = ec.mem.ptrToInt(p);
            const dst_data = ec.mod.types.get(inst.ty).?;
            switch (dst_data) {
                .i8, .i16, .i32, .i64, .isize => slots[results[0].toIndex().?] = packIntValue(dst_data, addr, ec.target.pointer_bits),
                else => return .{ .unsupported = "ptrtoint destination type unsupported" },
            }
            return .next;
        },

        .inttoptr => {
            const src = slots[ops[0].value.toIndex().?].?;
            const raw = zeroExtendToU64(src);
            slots[results[0].toIndex().?] = .{ .ptr_val = ec.mem.intToPtr(raw) };
            return .next;
        },

        .addrspacecast => {
            const src = slots[ops[0].value.toIndex().?].?.ptr_val;
            const src_as = ec.mod.types.get(func.values.items[ops[0].value.toIndex().?].ty).?.ptr;
            const dst_as = ec.mod.types.get(inst.ty).?.ptr;
            if ((src_as == .host or src_as == .generic) and (dst_as == .host or dst_as == .generic)) {
                slots[results[0].toIndex().?] = .{ .ptr_val = src };
                return .next;
            }
            return .{ .unsupported = "addrspacecast between incompatible address spaces" };
        },

        .addr => {
            if (ec.findGlobalIndex(extra.symbol)) |g_idx| {
                const aid = ec.global_allocs[g_idx];
                if (aid == 0) {
                    return .{ .unsupported = "addr of extern global requires explicit host memory registration" };
                }
                slots[results[0].toIndex().?] = .{ .ptr_val = ec.mem.pointerFromAlloc(aid) };
                return .next;
            }
            if (ec.findFuncIndex(extra.symbol)) |f_idx| {
                slots[results[0].toIndex().?] = .{ .fnptr_val = .{ .func_idx = @intCast(f_idx) } };
                return .next;
            }
            return .{ .unsupported = "unresolved symbol in addr" };
        },

        .stackalloc => {
            const cnt_val = resolveOperand(ec, slots, ops[0], types.TypePool.isize_id) catch unreachable;
            const count = cnt_val.isize_val;
            const tl = layout_mod.layoutOf(ec.target, &ec.mod.types, inst.ty) catch {
                return .{ .unsupported = "stackalloc element type has no static layout" };
            };
            const mask: u64 = @as(u64, tl.@"align") - 1;
            const stride = std.math.add(u64, tl.size, mask) catch return .{ .resource_limit = .memory_limit_exceeded };
            const aligned_stride = stride & ~mask;
            const total_size = std.math.mul(u64, aligned_stride, count) catch return .{ .resource_limit = .memory_limit_exceeded };
            const align_bytes = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null)
                extra.mem_attrs.align_bytes.?
            else
                tl.@"align";

            const alloc_id = ec.mem.allocObject(.stack, total_size, align_bytes, false) catch |err| switch (err) {
                error.MemoryLimitExceeded => return .{ .resource_limit = .memory_limit_exceeded },
                error.OutOfMemory => return error.OutOfMemory,
            };
            try frame_stack_allocs.append(ec.allocator, alloc_id);
            slots[results[0].toIndex().?] = .{ .ptr_val = ec.mem.pointerFromAlloc(alloc_id) };
            return .next;
        },

        .ptradd => {
            const p = slots[ops[0].value.toIndex().?].?.ptr_val;
            const off_val = resolveOperand(ec, slots, ops[1], types.TypePool.isize_id) catch unreachable;
            const signed_off = signExtendToI64(off_val, ec.target.pointer_bits);
            slots[results[0].toIndex().?] = .{ .ptr_val = ec.mem.ptrAdd(p, signed_off) };
            return .next;
        },

        .ptrindex => {
            const p = slots[ops[0].value.toIndex().?].?.ptr_val;
            const idx_val = resolveOperand(ec, slots, ops[1], types.TypePool.isize_id) catch unreachable;
            const signed_idx = signExtendToI64(idx_val, ec.target.pointer_bits);
            const tl = layout_mod.layoutOf(ec.target, &ec.mod.types, inst.ty) catch {
                return .{ .unsupported = "ptrindex type has no static layout" };
            };
            const mask: u64 = @as(u64, tl.@"align") - 1;
            const stride: i128 = @intCast((tl.size + mask) & ~mask);
            const byte_delta_i128 = @as(i128, signed_idx) * stride;
            const byte_delta_i64: i64 = std.math.cast(i64, byte_delta_i128) orelse {
                const trunc_delta: i64 = @truncate(byte_delta_i128);
                var lost = ec.mem.ptrAdd(p, trunc_delta);
                lost.alloc_id = 0;
                lost.offset = 0;
                lost.has_provenance = false;
                slots[results[0].toIndex().?] = .{ .ptr_val = lost };
                return .next;
            };
            slots[results[0].toIndex().?] = .{ .ptr_val = ec.mem.ptrAdd(p, byte_delta_i64) };
            return .next;
        },

        .fieldaddr => {
            const p = slots[ops[0].value.toIndex().?].?.ptr_val;
            const off = layout_mod.fieldOffset(ec.target, &ec.mod.types, inst.ty, extra.field_index) catch {
                return .{ .unsupported = "fieldaddr layout invalid" };
            };
            const off_i64: i64 = std.math.cast(i64, off) orelse return .{ .trapped = "layout_overflow" };
            slots[results[0].toIndex().?] = .{ .ptr_val = ec.mem.ptrAdd(p, off_i64) };
            return .next;
        },

        .load => {
            const p = slots[ops[0].value.toIndex().?].?.ptr_val;
            const ty_data = ec.mod.types.get(inst.ty).?;
            const tl = layout_mod.layoutOf(ec.target, &ec.mod.types, inst.ty) catch {
                return .{ .unsupported = "load type has no static layout" };
            };
            if (tl.size > 16) return .{ .unsupported = "aggregate load unsupported in M01 scalar interpreter" };
            const size_usize: usize = @intCast(tl.size);
            const access_align: u32 = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null)
                extra.mem_attrs.align_bytes.?
            else
                1;

            var buf: [16]u8 = undefined;
            switch (ec.mem.readBytes(p, buf[0..size_usize], access_align)) {
                .ok => |tag| {
                    switch (value_mod.decodeScalarBytes(ty_data, ec.target, buf[0..size_usize], tag)) {
                        .ok => |rv| slots[results[0].toIndex().?] = rv,
                        .violation => |mv| return .{ .memory_violation = mv },
                        .unsupported => |msg| return .{ .unsupported = msg },
                    }
                },
                .violation => |mv| return .{ .memory_violation = mv },
            }
            return .next;
        },

        .store => {
            const p = slots[ops[0].value.toIndex().?].?.ptr_val;
            const val = slots[ops[1].value.toIndex().?].?;
            const access_align: u32 = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null)
                extra.mem_attrs.align_bytes.?
            else
                1;

            var buf: [16]u8 = undefined;
            var tag: ?memory_mod.StoredPtrTag = null;
            const len = value_mod.encodeScalarBytes(val, ec.target, &buf, &tag) catch {
                return .{ .unsupported = "store value type unsupported in M01" };
            };
            switch (try ec.mem.writeBytes(p, buf[0..len], access_align, tag)) {
                .ok => {},
                .violation => |mv| return .{ .memory_violation = mv },
            }
            return .next;
        },

        .memcpy, .memmove => {
            const dst = slots[ops[0].value.toIndex().?].?.ptr_val;
            const src = slots[ops[1].value.toIndex().?].?.ptr_val;
            const len_val = resolveOperand(ec, slots, ops[2], types.TypePool.isize_id) catch unreachable;
            switch (try ec.mem.memcpyOrMove(dst, src, len_val.isize_val, op == .memmove)) {
                .ok => {},
                .violation => |mv| return .{ .memory_violation = mv },
            }
            return .next;
        },

        .memset => {
            const dst = slots[ops[0].value.toIndex().?].?.ptr_val;
            const byte_val = resolveOperand(ec, slots, ops[1], types.TypePool.i8_id) catch unreachable;
            const len_val = resolveOperand(ec, slots, ops[2], types.TypePool.isize_id) catch unreachable;
            switch (try ec.mem.memset(dst, byte_val.i8_val, len_val.isize_val)) {
                .ok => {},
                .violation => |mv| return .{ .memory_violation = mv },
            }
            return .next;
        },

        .ptrcmp_eq, .ptrcmp_ne, .ptrcmp_lt, .ptrcmp_le, .ptrcmp_gt, .ptrcmp_ge => {
            const pair = resolveBinaryOperands(ec, func, slots, ops[0], ops[1]) catch {
                return .{ .unsupported = "ptrcmp operand unsupported" };
            };
            if (pair.va == .fnptr_val) {
                const eq = pair.va.fnptr_val.func_idx == pair.vb.fnptr_val.func_idx;
                slots[results[0].toIndex().?] = .{ .bool_val = if (op == .ptrcmp_eq) eq else !eq };
                return .next;
            }
            const cmp_op: memory_mod.PtrCmpOp = switch (op) {
                .ptrcmp_eq => .eq,
                .ptrcmp_ne => .ne,
                .ptrcmp_lt => .lt,
                .ptrcmp_le => .le,
                .ptrcmp_gt => .gt,
                .ptrcmp_ge => .ge,
                else => unreachable,
            };
            switch (ec.mem.ptrCmp(cmp_op, pair.va.ptr_val, pair.vb.ptr_val)) {
                .ok => |b| slots[results[0].toIndex().?] = .{ .bool_val = b },
                .violation => |mv| return .{ .memory_violation = mv },
            }
            return .next;
        },

        .call => {
            const f_idx = ec.findFuncIndex(extra.symbol) orelse return .{ .unsupported = "missing callee symbol" };
            const callee = &ec.mod.functions.items[f_idx];
            var call_args: std.ArrayList(RuntimeValue) = .empty;
            defer call_args.deinit(ec.allocator);
            try call_args.ensureUnusedCapacity(ec.allocator, ops.len);
            for (ops, callee.params.items) |arg_op, p_val| {
                const p_ty = callee.values.items[p_val.toIndex().?].ty;
                const rv = resolveOperand(ec, slots, arg_op, p_ty) catch {
                    return .{ .unsupported = "call argument type unsupported" };
                };
                call_args.appendAssumeCapacity(rv);
            }
            const status = try invokeCallee(ec, f_idx, call_args.items, depth + 1);
            switch (status) {
                .returned => |vals| {
                    defer ec.allocator.free(vals);
                    for (results, vals) |res_id, v| {
                        slots[res_id.toIndex().?] = v;
                    }
                    return .next;
                },
                .trapped => |msg| return .{ .trapped = msg },
                .memory_violation => |mv| return .{ .memory_violation = mv },
                .resource_limit => |rl| return .{ .resource_limit = rl },
                .unsupported => |msg| return .{ .unsupported = msg },
            }
        },

        .call_indirect => {
            const fn_val = slots[ops[0].value.toIndex().?].?.fnptr_val;
            if (fn_val.func_idx >= ec.mod.functions.items.len) {
                return .{ .memory_violation = .null_deref };
            }
            const callee = &ec.mod.functions.items[fn_val.func_idx];
            var call_args: std.ArrayList(RuntimeValue) = .empty;
            defer call_args.deinit(ec.allocator);
            try call_args.ensureUnusedCapacity(ec.allocator, ops.len - 1);
            for (ops[1..], callee.params.items) |arg_op, p_val| {
                const p_ty = callee.values.items[p_val.toIndex().?].ty;
                const rv = resolveOperand(ec, slots, arg_op, p_ty) catch {
                    return .{ .unsupported = "call.indirect argument type unsupported" };
                };
                call_args.appendAssumeCapacity(rv);
            }
            const status = try invokeCallee(ec, fn_val.func_idx, call_args.items, depth + 1);
            switch (status) {
                .returned => |vals| {
                    defer ec.allocator.free(vals);
                    for (results, vals) |res_id, v| {
                        slots[res_id.toIndex().?] = v;
                    }
                    return .next;
                },
                .trapped => |msg| return .{ .trapped = msg },
                .memory_violation => |mv| return .{ .memory_violation = mv },
                .resource_limit => |rl| return .{ .resource_limit = rl },
                .unsupported => |msg| return .{ .unsupported = msg },
            }
        },

        .jump => return .{ .branch_to = extra.jump },

        .branch => {
            const cond = resolveOperand(ec, slots, ops[0], types.TypePool.bool_id) catch unreachable;
            return .{ .branch_to = if (cond.bool_val) extra.branch.then_edge else extra.branch.else_edge };
        },

        .switch_term => {
            const scr = slots[ops[0].value.toIndex().?].?;
            const scr_info = unpackIntBits(scr, ec.target.pointer_bits) orelse {
                return .{ .unsupported = "switch scrutinee width unsupported in M01" };
            };
            const cases = extra.switch_data.cases.slice(module_mod.SwitchCase, func.switch_cases.items);
            const mask: u128 = if (scr_info.bits == 64) std.math.maxInt(u64) else (@as(u128, 1) << @intCast(scr_info.bits)) - 1;
            for (cases) |c| {
                const case_bits: u128 = @as(u128, @bitCast(c.value.int)) & mask;
                if (@as(u128, scr_info.raw) == case_bits) {
                    return .{ .branch_to = c.edge };
                }
            }
            return .{ .branch_to = extra.switch_data.default_edge };
        },

        .ret => {
            const ret_vals = try ec.allocator.alloc(RuntimeValue, ops.len);
            errdefer ec.allocator.free(ret_vals);
            for (ops, func.result_types.items, 0..) |rv, r_ty, i| {
                ret_vals[i] = resolveOperand(ec, slots, rv, r_ty) catch {
                    ec.allocator.free(ret_vals);
                    return .{ .unsupported = "return type unsupported in M01" };
                };
            }
            return .{ .ret_vals = ret_vals };
        },

        .trap => {
            const msg = ec.mod.symbols.resolve(extra.trap_code) orelse "trap";
            return .{ .trapped = msg };
        },
    }
}

fn executeFunctionFrame(
    ec: *ExecContext,
    func: *const module_mod.Function,
    args: []const RuntimeValue,
    depth: u32,
) error{OutOfMemory}!ExecStatus {
    if (depth >= ec.max_call_depth) {
        return .{ .resource_limit = .stack_overflow };
    }

    const slots = try ec.allocator.alloc(?RuntimeValue, func.values.items.len);
    defer ec.allocator.free(slots);
    @memset(slots, null);

    for (args, func.params.items) |arg, p_val| {
        slots[p_val.toIndex().?] = arg;
    }

    var frame_stack_allocs: std.ArrayList(memory_mod.AllocId) = .empty;
    defer {
        for (frame_stack_allocs.items) |aid| {
            ec.mem.freeStackAlloc(aid);
        }
        frame_stack_allocs.deinit(ec.allocator);
    }

    var edge_buf: std.ArrayList(RuntimeValue) = .empty;
    defer edge_buf.deinit(ec.allocator);

    var cur_blk_id: ids.BlockId = func.block_order.items[0];
    while (true) {
        const blk = &func.blocks.items[cur_blk_id.toIndex().?];
        var next_edge: ?module_mod.Edge = null;

        for (blk.insts.items) |inst_id| {
            const inst = func.insts.items[inst_id.toIndex().?];
            if (!inst.alive) continue;

            if (ec.steps >= ec.max_steps) {
                return .{ .resource_limit = .steps_exceeded };
            }
            ec.steps += 1;

            const ctrl = try executeInst(ec, func, inst_id, slots, &frame_stack_allocs, depth);
            switch (ctrl) {
                .next => {},
                .branch_to => |edge| {
                    next_edge = edge;
                    break;
                },
                .ret_vals => |vals| return .{ .returned = vals },
                .trapped => |msg| return .{ .trapped = msg },
                .memory_violation => |mv| return .{ .memory_violation = mv },
                .resource_limit => |rl| return .{ .resource_limit = rl },
                .unsupported => |msg| return .{ .unsupported = msg },
            }
        }

        const edge = next_edge.?;
        const dst_blk = &func.blocks.items[edge.target.toIndex().?];
        const edge_args = edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);

        edge_buf.clearRetainingCapacity();
        try edge_buf.ensureUnusedCapacity(ec.allocator, edge_args.len);
        for (edge_args, dst_blk.params.items) |arg, p_val| {
            const p_ty = func.values.items[p_val.toIndex().?].ty;
            const resolved = resolveOperand(ec, slots, arg, p_ty) catch {
                return .{ .unsupported = "edge literal type unsupported in M01" };
            };
            edge_buf.appendAssumeCapacity(resolved);
        }
        for (dst_blk.params.items, edge_buf.items) |p_val, val| {
            slots[p_val.toIndex().?] = val;
        }
        cur_blk_id = edge.target;
    }
}

/// Executes a verified HIR function on the reference interpreter with checked abstract memory and explicit host imports.
pub fn runFunction(
    allocator: std.mem.Allocator,
    mod: *const module_mod.Module,
    func_name: []const u8,
    args: []const RuntimeValue,
    opts: InterpOptions,
) InterpError!ExecOutcome {
    if (!mod.isVerified()) return error.ModuleNotVerified;

    const target: target_mod.Target = if (opts.target) |t|
        t
    else if (mod.target_triple) |triple|
        try target_mod.Target.fromTriple(triple)
    else
        target_mod.Target.native() catch target_mod.Target.aarch64_macos;

    const sym = mod.symbols.lookup(func_name) orelse return error.FunctionNotFound;
    var target_func_idx: ?usize = null;
    for (mod.functions.items, 0..) |*f, idx| {
        if (ids.SymbolId.eql(f.name, sym)) {
            target_func_idx = idx;
            break;
        }
    }
    const f_idx = target_func_idx orelse return error.FunctionNotFound;
    const func = &mod.functions.items[f_idx];
    if (func.is_declaration) return error.FunctionIsDeclaration;

    if (args.len != func.params.items.len) return error.ArgumentCountMismatch;
    for (args, func.params.items) |arg, p_val| {
        const p_ty = func.values.items[p_val.toIndex().?].ty;
        if (!arg.matchesType(p_ty, &mod.types)) return error.ArgumentTypeMismatch;
    }

    const global_allocs = try allocator.alloc(memory_mod.AllocId, mod.globals.items.len);
    defer allocator.free(global_allocs);
    @memset(global_allocs, 0);

    var ec: ExecContext = .{
        .allocator = allocator,
        .mod = mod,
        .target = target,
        .mem = memory_mod.AbstractMemory.init(allocator, target.pointer_bits, opts.max_memory_bytes),
        .global_allocs = global_allocs,
        .host_imports = opts.host_imports,
        .max_steps = opts.max_steps orelse mod.ctx.limits.max_interp_steps,
        .max_call_depth = opts.max_call_depth,
    };
    defer ec.mem.deinit();

    if (try initializeGlobals(&ec)) |early_status| {
        return .{
            .allocator = allocator,
            .status = early_status,
            .steps_executed = ec.steps,
        };
    }

    const status = try executeFunctionFrame(&ec, func, args, 0);
    return .{
        .allocator = allocator,
        .status = status,
        .steps_executed = ec.steps,
    };
}

const context = @import("../core/context.zig");
const diag = @import("../core/diag.zig");
const parser = @import("../hir/parser.zig");
const verifier = @import("../hir/verifier.zig");

fn evalSrc(src: []const u8, func_name: []const u8, args: []const RuntimeValue, opts: InterpOptions) !ExecOutcome {
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    return try runFunction(std.testing.allocator, &mod, func_name, args, opts);
}

test "interpreter executes sum loop and parallel edge swap" {
    const sum_src =
        \\hir 0.1
        \\module @example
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
    var out = try evalSrc(sum_src, "sum", &.{.{ .i64_val = 10 }}, .{});
    defer out.deinit();
    try std.testing.expectEqual(@as(u64, 45), out.status.returned[0].i64_val);

    const swap_src =
        \\hir 0.1
        \\module @swap
        \\func @swap_once(%x: i32, %y: i32) -> (i32, i32) {
        \\entry:
        \\    jump loop(%x, %y, true)
        \\loop(%a: i32, %b: i32, %again: bool):
        \\    branch %again, do_swap, done
        \\do_swap:
        \\    jump loop(%b, %a, false)
        \\done:
        \\    ret %a, %b
        \\}
    ;
    var swap_out = try evalSrc(swap_src, "swap_once", &.{ .{ .i32_val = 11 }, .{ .i32_val = 22 } }, .{});
    defer swap_out.deinit();
    try std.testing.expectEqual(@as(u32, 22), swap_out.status.returned[0].i32_val);
    try std.testing.expectEqual(@as(u32, 11), swap_out.status.returned[1].i32_val);
}

test "interpreter integer wrapping, checked, trapping, saturating, div/rem, shifts, and bit ops" {
    const src =
        \\hir 0.1
        \\module @ints
        \\func @wrap_i8(%a: i8, %b: i8) -> (i8, i8) {
        \\entry:
        \\    %s = add %a, %b
        \\    %n = neg %a
        \\    ret %s, %n
        \\}
        \\func @checked_s(%a: i8, %b: i8) -> (i8, bool) {
        \\entry:
        \\    %v, %ov = add.checked.s %a, %b
        \\    ret %v, %ov
        \\}
        \\func @trap_u(%a: i8, %b: i8) -> i8 {
        \\entry:
        \\    %v = add.trap.u %a, %b
        \\    ret %v
        \\}
        \\func @sat_s(%a: i8, %b: i8) -> (i8, i8) {
        \\entry:
        \\    %s = add.saturating.s %a, %b
        \\    %m = mul.saturating.s %a, %b
        \\    ret %s, %m
        \\}
        \\func @sdiv_i8(%a: i8, %b: i8) -> i8 {
        \\entry:
        \\    %q = sdiv %a, %b
        \\    ret %q
        \\}
        \\func @srem_i8(%a: i8, %b: i8) -> i8 {
        \\entry:
        \\    %r = srem %a, %b
        \\    ret %r
        \\}
        \\func @shl_i8(%a: i8, %b: i8) -> i8 {
        \\entry:
        \\    %r = shl %a, %b
        \\    ret %r
        \\}
        \\func @bits_i16(%a: i16) -> (i16, i16, i16, i16, i16, i16) {
        \\entry:
        \\    %z = const.i16 0
        \\    %c0 = clz %z
        \\    %t0 = ctz %z
        \\    %pc = popcnt %a
        \\    %bs = bswap %a
        \\    %br = bitrev %a
        \\    %rt = rotl %a, 20
        \\    ret %c0, %t0, %pc, %bs, %br, %rt
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    {
        var out = try runFunction(std.testing.allocator, &mod, "wrap_i8", &.{ .{ .i8_val = 0x80 }, .{ .i8_val = 0xff } }, .{});
        defer out.deinit();
        try std.testing.expectEqual(@as(u8, 0x7f), out.status.returned[0].i8_val);
        try std.testing.expectEqual(@as(u8, 0x80), out.status.returned[1].i8_val);
    }
    {
        var out = try runFunction(std.testing.allocator, &mod, "checked_s", &.{ .{ .i8_val = 127 }, .{ .i8_val = 1 } }, .{});
        defer out.deinit();
        try std.testing.expectEqual(@as(u8, 0x80), out.status.returned[0].i8_val);
        try std.testing.expect(out.status.returned[1].bool_val);
    }
    {
        var out = try runFunction(std.testing.allocator, &mod, "trap_u", &.{ .{ .i8_val = 250 }, .{ .i8_val = 10 } }, .{});
        defer out.deinit();
        try std.testing.expectEqualStrings("integer_overflow", out.status.trapped);
    }
    {
        var out = try runFunction(std.testing.allocator, &mod, "sat_s", &.{ .{ .i8_val = 100 }, .{ .i8_val = 50 } }, .{});
        defer out.deinit();
        try std.testing.expectEqual(@as(u8, 127), out.status.returned[0].i8_val);
        try std.testing.expectEqual(@as(u8, 127), out.status.returned[1].i8_val);
    }
    {
        var out0 = try runFunction(std.testing.allocator, &mod, "sdiv_i8", &.{ .{ .i8_val = 10 }, .{ .i8_val = 0 } }, .{});
        defer out0.deinit();
        try std.testing.expectEqualStrings("division_by_zero", out0.status.trapped);

        var out1 = try runFunction(std.testing.allocator, &mod, "sdiv_i8", &.{ .{ .i8_val = 0x80 }, .{ .i8_val = 0xff } }, .{});
        defer out1.deinit();
        try std.testing.expectEqualStrings("integer_overflow", out1.status.trapped);

        var out2 = try runFunction(std.testing.allocator, &mod, "srem_i8", &.{ .{ .i8_val = 0x80 }, .{ .i8_val = 0xff } }, .{});
        defer out2.deinit();
        try std.testing.expectEqualStrings("integer_overflow", out2.status.trapped);

        var out3 = try runFunction(std.testing.allocator, &mod, "srem_i8", &.{ .{ .i8_val = @bitCast(@as(i8, -7)) }, .{ .i8_val = 3 } }, .{});
        defer out3.deinit();
        try std.testing.expectEqual(@as(i8, -1), @as(i8, @bitCast(out3.status.returned[0].i8_val)));
    }
    {
        var out_shl = try runFunction(std.testing.allocator, &mod, "shl_i8", &.{ .{ .i8_val = 1 }, .{ .i8_val = 8 } }, .{});
        defer out_shl.deinit();
        try std.testing.expectEqualStrings("invalid_shift", out_shl.status.trapped);

        var out_bits = try runFunction(std.testing.allocator, &mod, "bits_i16", &.{.{ .i16_val = 0x1234 }}, .{});
        defer out_bits.deinit();
        try std.testing.expectEqual(@as(u16, 16), out_bits.status.returned[0].i16_val);
        try std.testing.expectEqual(@as(u16, 16), out_bits.status.returned[1].i16_val);
        try std.testing.expectEqual(@as(u16, @popCount(@as(u16, 0x1234))), out_bits.status.returned[2].i16_val);
        try std.testing.expectEqual(@as(u16, 0x3412), out_bits.status.returned[3].i16_val);
        try std.testing.expectEqual(@as(u16, @bitReverse(@as(u16, 0x1234))), out_bits.status.returned[4].i16_val);
        try std.testing.expectEqual(@as(u16, std.math.rotl(u16, 0x1234, 4)), out_bits.status.returned[5].i16_val);
    }
}

test "interpreter exact FP rules, NaN payload preservation vs canonicalization, FMA, and conversions" {
    const src =
        \\hir 0.1
        \\module @fp
        \\func @nan_rules() -> (f32, f32, f32, f32, f32, bool, bool) {
        \\entry:
        \\    %qnan = const.f32 bits<f32>(0x7fc01234)
        \\    %neg_nan = fneg %qnan
        \\    %abs_nan = fabs %neg_nan
        \\    %one = const.f32 1.0
        \\    %arith_nan = fadd %qnan, %one
        \\    %pz = const.f32 0.0
        \\    %nz = const.f32 -0.0
        \\    %minz = fmin %pz, %nz
        \\    %maxz = fmax %nz, %pz
        \\    %ord = fcmp.ord %qnan, %one
        \\    %uno = fcmp.uno %qnan, %one
        \\    ret %neg_nan, %abs_nan, %arith_nan, %minz, %maxz, %ord, %uno
        \\}
        \\func @fma_vs_unfused() -> (f64, f64) {
        \\entry:
        \\    %a = const.f64 bits<f64>(0x3ff0000000000001)
        \\    %b = const.f64 bits<f64>(0x3ff0000000000002)
        \\    %c = const.f64 -1.0
        \\    %fused = fma %a, %b, %c
        \\    %mul = fmul %a, %b
        \\    %unfused = fadd %mul, %c
        \\    ret %fused, %unfused
        \\}
        \\func @conv_trap(%x: f32) -> i32 {
        \\entry:
        \\    %r = fptosi.i32 %x
        \\    ret %r
        \\}
        \\func @conv_sat(%x: f32) -> (i32, i32) {
        \\entry:
        \\    %s = fptosi.saturating.i32 %x
        \\    %u = fptoui.saturating.i32 %x
        \\    ret %s, %u
        \\}
        \\func @guard_switch(%x: i32) -> i32 {
        \\entry:
        \\    %ok = icmp.sge %x, 0
        \\    guard %ok, negative_input
        \\    switch %x, def, [0: c0, 1: c1]
        \\c0:
        \\    ret 100
        \\c1:
        \\    ret 200
        \\def:
        \\    ret 300
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    mod.verified_revision = null;
    try std.testing.expectError(error.ModuleNotVerified, runFunction(std.testing.allocator, &mod, "nan_rules", &.{}, .{}));
    mod.markVerified();

    {
        var out = try runFunction(std.testing.allocator, &mod, "nan_rules", &.{}, .{});
        defer out.deinit();
        try std.testing.expectEqual(@as(u32, 0xffc0_1234), out.status.returned[0].f32_bits);
        try std.testing.expectEqual(@as(u32, 0x7fc0_1234), out.status.returned[1].f32_bits);
        try std.testing.expectEqual(value_mod.canonical_f32_nan, out.status.returned[2].f32_bits);
        try std.testing.expectEqual(@as(u32, 0x8000_0000), out.status.returned[3].f32_bits);
        try std.testing.expectEqual(@as(u32, 0x0000_0000), out.status.returned[4].f32_bits);
        try std.testing.expect(!out.status.returned[5].bool_val);
        try std.testing.expect(out.status.returned[6].bool_val);
    }
    {
        var out = try runFunction(std.testing.allocator, &mod, "fma_vs_unfused", &.{}, .{});
        defer out.deinit();
        try std.testing.expect(out.status.returned[0].f64_bits != out.status.returned[1].f64_bits);
    }
    {
        var out_trap = try runFunction(std.testing.allocator, &mod, "conv_trap", &.{.{ .f32_bits = @bitCast(@as(f32, 2147483648.0)) }}, .{});
        defer out_trap.deinit();
        try std.testing.expectEqualStrings("invalid_conversion", out_trap.status.trapped);

        var out_sat = try runFunction(std.testing.allocator, &mod, "conv_sat", &.{.{ .f32_bits = @bitCast(-std.math.inf(f32)) }}, .{});
        defer out_sat.deinit();
        try std.testing.expectEqual(@as(u32, @bitCast(@as(i32, std.math.minInt(i32)))), out_sat.status.returned[0].i32_val);
        try std.testing.expectEqual(@as(u32, 0), out_sat.status.returned[1].i32_val);
    }
    {
        var out_g = try runFunction(std.testing.allocator, &mod, "guard_switch", &.{.{ .i32_val = @bitCast(@as(i32, -5)) }}, .{});
        defer out_g.deinit();
        try std.testing.expectEqualStrings("negative_input", out_g.status.trapped);

        var out_s = try runFunction(std.testing.allocator, &mod, "guard_switch", &.{.{ .i32_val = 1 }}, .{});
        defer out_s.deinit();
        try std.testing.expectEqual(@as(u32, 200), out_s.status.returned[0].i32_val);

        var out_lim = try runFunction(std.testing.allocator, &mod, "guard_switch", &.{.{ .i32_val = 1 }}, .{ .max_steps = 2 });
        defer out_lim.deinit();
        try std.testing.expectEqual(ExecStatus{ .resource_limit = .steps_exceeded }, out_lim.status);
    }
}

fn hostSumBytes(
    user_data: ?*anyopaque,
    mem: *memory_mod.AbstractMemory,
    args: []const RuntimeValue,
    out_results: []RuntimeValue,
) HostCallResult {
    _ = user_data;
    const ptr = args[0].ptr_val;
    const len: usize = @intCast(args[1].i32_val);
    var total: i32 = 0;
    var i: usize = 0;
    while (i < len) : (i += 1) {
        var b: [1]u8 = undefined;
        switch (mem.readBytes(mem.ptrAdd(ptr, @intCast(i)), &b, 1)) {
            .ok => total +%= b[0],
            .violation => |v| return .{ .memory_violation = v },
        }
    }
    out_results[0] = .{ .i32_val = @bitCast(total) };
    return .ok;
}

test "interpreter globals, stackalloc, fieldaddr, memory violations, calls, and host imports" {
    const src =
        \\hir 0.1
        \\module @mem_calls
        \\target "aarch64-apple-darwin"
        \\
        \\type @Pair = struct<i8, i64>
        \\global @counter: i64 [align(8)] = 41
        \\global @label: array<3, i8> [readonly] = [10, 20, 30]
        \\extern func @host_sum(%p: ptr, %n: i32) -> i32 [cc(c)]
        \\
        \\func @inc_and_sum() -> (i64, i32) {
        \\entry:
        \\    %pc = addr @counter
        \\    %cur = load.i64 %pc [align(8)]
        \\    %next = add %cur, 1
        \\    store %pc, %next [align(8)]
        \\    %pl = addr @label
        \\    %s = call @host_sum(%pl, 3)
        \\    %res = load.i64 %pc [align(8)]
        \\    ret %res, %s
        \\}
        \\func @write_readonly() -> void {
        \\entry:
        \\    %pl = addr @label
        \\    %v = const.i8 1
        \\    store %pl, %v
        \\    ret
        \\}
        \\func @struct_stack(%a: i8, %b: i64) -> i64 {
        \\entry:
        \\    %slot = stackalloc.@Pair 1 [align(8)]
        \\    %f0 = fieldaddr.@Pair %slot, 0
        \\    %f1 = fieldaddr.@Pair %slot, 1
        \\    store %f0, %a
        \\    store %f1, %b [align(8)]
        \\    %x = load.i8 %f0
        \\    %xw = sext.i64 %x
        \\    %y = load.i64 %f1 [align(8)]
        \\    %sum = add %xw, %y
        \\    ret %sum
        \\}
        \\func @read_uninit() -> i32 {
        \\entry:
        \\    %p = stackalloc.i32 1
        \\    %v = load.i32 %p
        \\    ret %v
        \\}
        \\func @invalid_bool_mem() -> bool {
        \\entry:
        \\    %p = stackalloc.i8 1
        \\    %bad = const.i8 2
        \\    store %p, %bad
        \\    %b = load.bool %p
        \\    ret %b
        \\}
        \\func @helper_escape() -> ptr {
        \\entry:
        \\    %p = stackalloc.i32 1
        \\    %z = const.i32 99
        \\    store %p, %z
        \\    ret %p
        \\}
        \\func @use_after_return() -> i32 {
        \\entry:
        \\    %p = call @helper_escape()
        \\    %v = load.i32 %p
        \\    ret %v
        \\}
        \\func @add_indirect(%x: i32) -> i32 {
        \\entry:
        \\    %r = add %x, 5
        \\    ret %r
        \\}
        \\func @call_fnptr(%x: i32) -> i32 {
        \\entry:
        \\    %fn = addr @add_indirect
        \\    %r = call.indirect %fn(%x)
        \\    ret %r
        \\}
        \\func @rec(%n: i32) -> i32 {
        \\entry:
        \\    %done = icmp.eq %n, 0
        \\    branch %done, base, step
        \\base:
        \\    ret 0
        \\step:
        \\    %m = sub %n, 1
        \\    %r = call @rec(%m)
        \\    %out = add %r, 1
        \\    ret %out
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    const host_imports = [_]HostImport{
        .{ .name = "host_sum", .func = hostSumBytes },
    };

    // Unregistered extern call returns unsupported; registered host import succeeds.
    {
        var out_unreg = try runFunction(std.testing.allocator, &mod, "inc_and_sum", &.{}, .{});
        defer out_unreg.deinit();
        try std.testing.expect(out_unreg.status == .unsupported);

        var out = try runFunction(std.testing.allocator, &mod, "inc_and_sum", &.{}, .{ .host_imports = &host_imports });
        defer out.deinit();
        try std.testing.expectEqual(@as(u64, 42), out.status.returned[0].i64_val);
        try std.testing.expectEqual(@as(u32, 60), out.status.returned[1].i32_val);
    }

    // Readonly write violation.
    {
        var out = try runFunction(std.testing.allocator, &mod, "write_readonly", &.{}, .{});
        defer out.deinit();
        try std.testing.expectEqual(ExecStatus{ .memory_violation = .readonly_write }, out.status);
    }

    // Stackalloc + fieldaddr + alignment + sext.
    {
        var out = try runFunction(std.testing.allocator, &mod, "struct_stack", &.{ .{ .i8_val = @bitCast(@as(i8, -2)) }, .{ .i64_val = 100 } }, .{});
        defer out.deinit();
        try std.testing.expectEqual(@as(u64, 98), out.status.returned[0].i64_val);
    }

    // Uninitialized read violation.
    {
        var out = try runFunction(std.testing.allocator, &mod, "read_uninit", &.{}, .{});
        defer out.deinit();
        try std.testing.expectEqual(ExecStatus{ .memory_violation = .uninitialized_read }, out.status);
    }

    // Invalid bool byte representation violation.
    {
        var out = try runFunction(std.testing.allocator, &mod, "invalid_bool_mem", &.{}, .{});
        defer out.deinit();
        try std.testing.expectEqual(ExecStatus{ .memory_violation = .invalid_bool_repr }, out.status);
    }

    // Stack frame escape use-after-free violation.
    {
        var out = try runFunction(std.testing.allocator, &mod, "use_after_return", &.{}, .{});
        defer out.deinit();
        try std.testing.expectEqual(ExecStatus{ .memory_violation = .use_after_free }, out.status);
    }

    // Indirect call through addr(@func).
    {
        var out = try runFunction(std.testing.allocator, &mod, "call_fnptr", &.{.{ .i32_val = 7 }}, .{});
        defer out.deinit();
        try std.testing.expectEqual(@as(u32, 12), out.status.returned[0].i32_val);
    }

    // Recursion and stack_overflow limit.
    {
        var ok_out = try runFunction(std.testing.allocator, &mod, "rec", &.{.{ .i32_val = 5 }}, .{ .max_call_depth = 10 });
        defer ok_out.deinit();
        try std.testing.expectEqual(@as(u32, 5), ok_out.status.returned[0].i32_val);

        var ovf_out = try runFunction(std.testing.allocator, &mod, "rec", &.{.{ .i32_val = 10 }}, .{ .max_call_depth = 4 });
        defer ovf_out.deinit();
        try std.testing.expectEqual(ExecStatus{ .resource_limit = .stack_overflow }, ovf_out.status);
    }
}
