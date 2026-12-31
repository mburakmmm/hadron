const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const layout_mod = @import("../target/layout.zig");
const memory_mod = @import("memory.zig");
const value_mod = @import("value.zig");
const math_helpers = @import("../target/math_helpers.zig");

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
    vec_arena: std.heap.ArenaAllocator,
    status: ExecStatus,
    steps_executed: u64,

    pub fn deinit(self: *ExecOutcome) void {
        switch (self.status) {
            .returned => |vals| self.allocator.free(vals),
            else => {},
        }
        self.vec_arena.deinit();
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

pub const IntResult128 = union(enum) {
    one: u128,
    two: struct { val: u128, flag: bool },
    cmp: bool,
    trapped: []const u8,
};

const ExecContext = struct {
    allocator: std.mem.Allocator,
    vec_arena: std.heap.ArenaAllocator,
    mod: *const module_mod.Module,
    target: target_mod.Target,
    mem: memory_mod.AbstractMemory,
    global_allocs: []memory_mod.AllocId,
    host_imports: []const HostImport,
    max_steps: u64,
    max_call_depth: u32,
    steps: u64 = 0,
    /// Set by a `tailcall`: the frame that ran it is left, then this call takes its place.
    tail: ?struct { func_idx: usize, args: []RuntimeValue } = null,

    fn allocVecLanes(self: *ExecContext, lanes: usize) error{OutOfMemory}![]RuntimeValue {
        return try self.vec_arena.allocator().alloc(RuntimeValue, lanes);
    }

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
    return switch (execIntBinopTypedWide(U, S, op, a_raw, b_raw)) {
        .one => |v| .{ .one = @truncate(v) },
        .two => |pair| .{ .two = .{ .val = @truncate(pair.val), .flag = pair.flag } },
        .cmp => |c| .{ .cmp = c },
        .trapped => |t| .{ .trapped = t },
    };
}

pub fn execIntBinopTypedWide(comptime U: type, comptime S: type, op: opcodes.Opcode, a_raw: u128, b_raw: u128) IntResult128 {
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
            const ov = @mulWithOverflow(sa, sb);
            if (ov[1] == 0) break :blk .{ .one = @as(U, @bitCast(ov[0])) };
            const same_sign = (sa < 0) == (sb < 0);
            const clamped: S = if (same_sign) std.math.maxInt(S) else std.math.minInt(S);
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
    return @truncate(execIntUnopTypedWide(U, op, a_raw));
}

pub fn execIntUnopTypedWide(comptime U: type, op: opcodes.Opcode, a_raw: u128) u128 {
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
    return packIntValueWide(ty_data, raw, pointer_bits);
}

pub fn packIntValueWide(ty_data: types.TypeData, raw: u128, pointer_bits: u16) RuntimeValue {
    return switch (ty_data) {
        .i8 => .{ .i8_val = @truncate(raw) },
        .i16 => .{ .i16_val = @truncate(raw) },
        .i32 => .{ .i32_val = @truncate(raw) },
        .i64 => .{ .i64_val = @truncate(raw) },
        .i128 => .{ .i128_val = raw },
        .isize => .{ .isize_val = value_mod.maskForBits(@truncate(raw), pointer_bits) },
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

pub fn unpackIntBitsWide(val: RuntimeValue, pointer_bits: u16) ?struct { ty_data: types.TypeData, raw: u128, bits: u16 } {
    return switch (val) {
        .i8_val => |v| .{ .ty_data = .i8, .raw = v, .bits = 8 },
        .i16_val => |v| .{ .ty_data = .i16, .raw = v, .bits = 16 },
        .i32_val => |v| .{ .ty_data = .i32, .raw = v, .bits = 32 },
        .i64_val => |v| .{ .ty_data = .i64, .raw = v, .bits = 64 },
        .i128_val => |v| .{ .ty_data = .i128, .raw = v, .bits = 128 },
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

pub fn signExtendToI128(val: RuntimeValue, pointer_bits: u16) i128 {
    return switch (val) {
        .i8_val => |v| @as(i8, @bitCast(v)),
        .i16_val => |v| @as(i16, @bitCast(v)),
        .i32_val => |v| @as(i32, @bitCast(v)),
        .i64_val => |v| @as(i64, @bitCast(v)),
        .i128_val => |v| @bitCast(v),
        .isize_val => |v| if (pointer_bits == 32) @as(i32, @bitCast(@as(u32, @truncate(v)))) else @as(i64, @bitCast(v)),
        else => unreachable,
    };
}

fn sameSignature(mod: *const module_mod.Module, f: *const module_mod.Function, params: ids.IndexSpan, results: ids.IndexSpan) bool {
    const ps = mod.types.listSlice(params);
    if (ps.len != f.params.items.len) return false;
    for (ps, f.params.items) |t, v| if (!ids.TypeId.eql(t, f.values.items[v.toIndex().?].ty)) return false;
    return std.mem.eql(ids.TypeId, mod.types.listSlice(results), f.result_types.items);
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

pub fn zeroExtendToU128(val: RuntimeValue) u128 {
    return switch (val) {
        .i8_val => |v| v,
        .i16_val => |v| v,
        .i32_val => |v| v,
        .i64_val => |v| v,
        .i128_val => |v| v,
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

const ScalarIntBinopOutcome = union(enum) {
    one: RuntimeValue,
    two: struct { val: RuntimeValue, flag: bool },
    trapped: []const u8,
    unsupported: []const u8,
};

const ScalarValOutcome = union(enum) {
    ok: RuntimeValue,
    trapped: []const u8,
    unsupported: []const u8,
};

fn execScalarIntBinop(op: opcodes.Opcode, pointer_bits: u16, va: RuntimeValue, vb: RuntimeValue) ScalarIntBinopOutcome {
    if (va == .bool_val) {
        const ba = va.bool_val;
        const bb = vb.bool_val;
        const bres: bool = switch (op) {
            .bit_and => ba and bb,
            .bit_or => ba or bb,
            .bit_xor => ba != bb,
            .icmp_eq => ba == bb,
            .icmp_ne => ba != bb,
            else => return .{ .unsupported = "invalid bool binary op" },
        };
        return .{ .one = .{ .bool_val = bres } };
    }
    const info_a = unpackIntBitsWide(va, pointer_bits) orelse {
        return .{ .unsupported = "integer width unsupported in interpreter" };
    };
    const info_b = unpackIntBitsWide(vb, pointer_bits) orelse {
        return .{ .unsupported = "integer width unsupported in interpreter" };
    };
    const res: IntResult128 = switch (effectiveIntTyData(info_a.ty_data, pointer_bits)) {
        .i8 => execIntBinopTypedWide(u8, i8, op, info_a.raw, info_b.raw),
        .i16 => execIntBinopTypedWide(u16, i16, op, info_a.raw, info_b.raw),
        .i32 => execIntBinopTypedWide(u32, i32, op, info_a.raw, info_b.raw),
        .i64 => execIntBinopTypedWide(u64, i64, op, info_a.raw, info_b.raw),
        .i128 => execIntBinopTypedWide(u128, i128, op, info_a.raw, info_b.raw),
        else => unreachable,
    };
    return switch (res) {
        .one => |raw| .{ .one = packIntValueWide(info_a.ty_data, raw, pointer_bits) },
        .two => |pair_res| .{ .two = .{ .val = packIntValueWide(info_a.ty_data, pair_res.val, pointer_bits), .flag = pair_res.flag } },
        .cmp => |flag| .{ .one = .{ .bool_val = flag } },
        .trapped => |msg| .{ .trapped = msg },
    };
}

fn execScalarIntUnop(op: opcodes.Opcode, pointer_bits: u16, val: RuntimeValue) ScalarValOutcome {
    if (val == .bool_val) {
        if (op != .bit_not) return .{ .unsupported = "invalid bool unary op" };
        return .{ .ok = .{ .bool_val = !val.bool_val } };
    }
    const info_a = unpackIntBitsWide(val, pointer_bits) orelse {
        return .{ .unsupported = "integer width unsupported in interpreter" };
    };
    const raw = switch (effectiveIntTyData(info_a.ty_data, pointer_bits)) {
        .i8 => execIntUnopTypedWide(u8, op, info_a.raw),
        .i16 => execIntUnopTypedWide(u16, op, info_a.raw),
        .i32 => execIntUnopTypedWide(u32, op, info_a.raw),
        .i64 => execIntUnopTypedWide(u64, op, info_a.raw),
        .i128 => execIntUnopTypedWide(u128, op, info_a.raw),
        else => unreachable,
    };
    return .{ .ok = packIntValueWide(info_a.ty_data, raw, pointer_bits) };
}

fn evalFp64Binop(op: opcodes.Opcode, af: f64, bf: f64) f64 {
    return switch (op) {
        .fadd => af + bf,
        .fsub => af - bf,
        .fmul => af * bf,
        .fdiv => af / bf,
        else => unreachable,
    };
}

fn evalFp64Unop(op: opcodes.Opcode, af: f64) f64 {
    return switch (op) {
        .fsqrt => @sqrt(af),
        .ffloor => @floor(af),
        .fceil => @ceil(af),
        .ftrunc => @trunc(af),
        else => unreachable,
    };
}

fn execScalarFpBinop(op: opcodes.Opcode, va: RuntimeValue, vb: RuntimeValue) ScalarValOutcome {
    return switch (va) {
        .f16_bits => |ab| blk: {
            const bb = vb.f16_bits;
            const out_bits: u16 = switch (op) {
                .fadd, .fsub, .fmul, .fdiv => math_helpers.f64BitsToF16(@bitCast(evalFp64Binop(op, @bitCast(math_helpers.f16ToF64Bits(ab)), @bitCast(math_helpers.f16ToF64Bits(bb))))),
                .fcopysign => (ab & 0x7fff) | (bb & 0x8000),
                .fmin => math_helpers.f16MinMax(ab, bb, false, false),
                .fmax => math_helpers.f16MinMax(ab, bb, true, false),
                .fminnum => math_helpers.f16MinMax(ab, bb, false, true),
                .fmaxnum => math_helpers.f16MinMax(ab, bb, true, true),
                else => unreachable,
            };
            break :blk .{ .ok = .{ .f16_bits = out_bits } };
        },
        .bf16_bits => |ab| blk: {
            const bb = vb.bf16_bits;
            const out_bits: u16 = switch (op) {
                .fadd, .fsub, .fmul, .fdiv => math_helpers.f64BitsToBf16(@bitCast(evalFp64Binop(op, @bitCast(math_helpers.bf16ToF64Bits(ab)), @bitCast(math_helpers.bf16ToF64Bits(bb))))),
                .fcopysign => (ab & 0x7fff) | (bb & 0x8000),
                .fmin => math_helpers.bf16MinMax(ab, bb, false, false),
                .fmax => math_helpers.bf16MinMax(ab, bb, true, false),
                .fminnum => math_helpers.bf16MinMax(ab, bb, false, true),
                .fmaxnum => math_helpers.bf16MinMax(ab, bb, true, true),
                else => unreachable,
            };
            break :blk .{ .ok = .{ .bf16_bits = out_bits } };
        },
        .f32_bits => |ab| blk: {
            const bb = vb.f32_bits;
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
            break :blk .{ .ok = .{ .f32_bits = out_bits } };
        },
        .f64_bits => |ab| blk: {
            const bb = vb.f64_bits;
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
            break :blk .{ .ok = .{ .f64_bits = out_bits } };
        },
        else => .{ .unsupported = "FP width unsupported in interpreter (f128 is reserved)" },
    };
}

fn execScalarFma(va: RuntimeValue, vb: RuntimeValue, vc: RuntimeValue) ScalarValOutcome {
    return switch (va) {
        .f16_bits => |ab| .{ .ok = .{ .f16_bits = math_helpers.f64BitsToF16(@bitCast(@mulAdd(
            f64,
            @bitCast(math_helpers.f16ToF64Bits(ab)),
            @bitCast(math_helpers.f16ToF64Bits(vb.f16_bits)),
            @bitCast(math_helpers.f16ToF64Bits(vc.f16_bits)),
        ))) } },
        .bf16_bits => |ab| .{ .ok = .{ .bf16_bits = math_helpers.f64BitsToBf16(@bitCast(@mulAdd(
            f64,
            @bitCast(math_helpers.bf16ToF64Bits(ab)),
            @bitCast(math_helpers.bf16ToF64Bits(vb.bf16_bits)),
            @bitCast(math_helpers.bf16ToF64Bits(vc.bf16_bits)),
        ))) } },
        .f32_bits => |ab| .{ .ok = .{ .f32_bits = value_mod.canonicalizeF32(@mulAdd(f32, @bitCast(ab), @bitCast(vb.f32_bits), @bitCast(vc.f32_bits))) } },
        .f64_bits => |ab| .{ .ok = .{ .f64_bits = value_mod.canonicalizeF64(@mulAdd(f64, @bitCast(ab), @bitCast(vb.f64_bits), @bitCast(vc.f64_bits))) } },
        else => .{ .unsupported = "FP width unsupported in interpreter" },
    };
}

fn execScalarFpUnop(op: opcodes.Opcode, val: RuntimeValue) ScalarValOutcome {
    return switch (val) {
        .f16_bits => |ab| blk: {
            const af: f64 = @bitCast(math_helpers.f16ToF64Bits(ab));
            break :blk .{ .ok = switch (op) {
                .fsqrt, .ffloor, .fceil, .ftrunc => .{ .f16_bits = math_helpers.f64BitsToF16(@bitCast(evalFp64Unop(op, af))) },
                .fneg => .{ .f16_bits = ab ^ 0x8000 },
                .fabs => .{ .f16_bits = ab & 0x7fff },
                .froundeven => .{ .f16_bits = math_helpers.f16RoundEven(ab) },
                .fisnan => .{ .bool_val = math_helpers.f16IsNan(ab) },
                .fisinf => .{ .bool_val = math_helpers.f16IsInf(ab) },
                .fisfinite => .{ .bool_val = math_helpers.f16IsFinite(ab) },
                .fsignbit => .{ .bool_val = (ab & 0x8000) != 0 },
                else => unreachable,
            } };
        },
        .bf16_bits => |ab| blk: {
            const af: f64 = @bitCast(math_helpers.bf16ToF64Bits(ab));
            break :blk .{ .ok = switch (op) {
                .fsqrt, .ffloor, .fceil, .ftrunc => .{ .bf16_bits = math_helpers.f64BitsToBf16(@bitCast(evalFp64Unop(op, af))) },
                .fneg => .{ .bf16_bits = ab ^ 0x8000 },
                .fabs => .{ .bf16_bits = ab & 0x7fff },
                .froundeven => .{ .bf16_bits = math_helpers.bf16RoundEven(ab) },
                .fisnan => .{ .bool_val = math_helpers.bf16IsNan(ab) },
                .fisinf => .{ .bool_val = math_helpers.bf16IsInf(ab) },
                .fisfinite => .{ .bool_val = math_helpers.bf16IsFinite(ab) },
                .fsignbit => .{ .bool_val = (ab & 0x8000) != 0 },
                else => unreachable,
            } };
        },
        .f32_bits => |ab| blk: {
            const af: f32 = @bitCast(ab);
            break :blk .{ .ok = switch (op) {
                .fsqrt => .{ .f32_bits = value_mod.canonicalizeF32(@sqrt(af)) },
                .fneg => .{ .f32_bits = ab ^ 0x8000_0000 },
                .fabs => .{ .f32_bits = ab & 0x7fff_ffff },
                .ffloor => .{ .f32_bits = value_mod.canonicalizeF32(@floor(af)) },
                .fceil => .{ .f32_bits = value_mod.canonicalizeF32(@ceil(af)) },
                .ftrunc => .{ .f32_bits = value_mod.canonicalizeF32(@trunc(af)) },
                .froundeven => .{ .f32_bits = value_mod.roundEvenF32(ab) },
                .fisnan => .{ .bool_val = std.math.isNan(af) },
                .fisinf => .{ .bool_val = std.math.isInf(af) },
                .fisfinite => .{ .bool_val = std.math.isFinite(af) },
                .fsignbit => .{ .bool_val = (ab & 0x8000_0000) != 0 },
                else => unreachable,
            } };
        },
        .f64_bits => |ab| blk: {
            const af: f64 = @bitCast(ab);
            break :blk .{ .ok = switch (op) {
                .fsqrt => .{ .f64_bits = value_mod.canonicalizeF64(@sqrt(af)) },
                .fneg => .{ .f64_bits = ab ^ 0x8000_0000_0000_0000 },
                .fabs => .{ .f64_bits = ab & 0x7fff_ffff_ffff_ffff },
                .ffloor => .{ .f64_bits = value_mod.canonicalizeF64(@floor(af)) },
                .fceil => .{ .f64_bits = value_mod.canonicalizeF64(@ceil(af)) },
                .ftrunc => .{ .f64_bits = value_mod.canonicalizeF64(@trunc(af)) },
                .froundeven => .{ .f64_bits = value_mod.roundEvenF64(ab) },
                .fisnan => .{ .bool_val = std.math.isNan(af) },
                .fisinf => .{ .bool_val = std.math.isInf(af) },
                .fisfinite => .{ .bool_val = std.math.isFinite(af) },
                .fsignbit => .{ .bool_val = (ab & 0x8000_0000_0000_0000) != 0 },
                else => unreachable,
            } };
        },
        else => .{ .unsupported = "FP width unsupported in interpreter (f128 is reserved)" },
    };
}

fn execScalarFpCmp(op: opcodes.Opcode, va: RuntimeValue, vb: RuntimeValue) ScalarValOutcome {
    const flag: bool = switch (va) {
        .f16_bits => |ab| execFpCompare(f64, op, @bitCast(math_helpers.f16ToF64Bits(ab)), @bitCast(math_helpers.f16ToF64Bits(vb.f16_bits))),
        .bf16_bits => |ab| execFpCompare(f64, op, @bitCast(math_helpers.bf16ToF64Bits(ab)), @bitCast(math_helpers.bf16ToF64Bits(vb.bf16_bits))),
        .f32_bits => |ab| execFpCompare(f32, op, @bitCast(ab), @bitCast(vb.f32_bits)),
        .f64_bits => |ab| execFpCompare(f64, op, @bitCast(ab), @bitCast(vb.f64_bits)),
        else => return .{ .unsupported = "FP width unsupported in interpreter" },
    };
    return .{ .ok = .{ .bool_val = flag } };
}

pub fn evalFpToFpCast(src: RuntimeValue, dst_data: types.TypeData) ?RuntimeValue {
    const src_f64_bits: u64 = switch (src) {
        .f16_bits => |h| return switch (dst_data) {
            .f16 => .{ .f16_bits = if (math_helpers.f16IsNan(h)) math_helpers.canonical_f16_nan else h },
            .bf16 => .{ .bf16_bits = math_helpers.f16ToBf16(h) },
            .f32 => .{ .f32_bits = math_helpers.f16ToF32Bits(h) },
            .f64 => .{ .f64_bits = math_helpers.f16ToF64Bits(h) },
            else => null,
        },
        .bf16_bits => |b| return switch (dst_data) {
            .bf16 => .{ .bf16_bits = if (math_helpers.bf16IsNan(b)) math_helpers.canonical_bf16_nan else b },
            .f16 => .{ .f16_bits = math_helpers.bf16ToF16(b) },
            .f32 => .{ .f32_bits = math_helpers.bf16ToF32Bits(b) },
            .f64 => .{ .f64_bits = math_helpers.bf16ToF64Bits(b) },
            else => null,
        },
        .f32_bits => |b| return switch (dst_data) {
            .f16 => .{ .f16_bits = math_helpers.f32BitsToF16(b) },
            .bf16 => .{ .bf16_bits = math_helpers.f32BitsToBf16(b) },
            .f32 => .{ .f32_bits = value_mod.canonicalizeF32(@bitCast(b)) },
            .f64 => .{ .f64_bits = value_mod.canonicalizeF64(@floatCast(@as(f32, @bitCast(b)))) },
            else => null,
        },
        .f64_bits => |b| b,
        else => return null,
    };
    return switch (dst_data) {
        .f16 => .{ .f16_bits = math_helpers.f64BitsToF16(src_f64_bits) },
        .bf16 => .{ .bf16_bits = math_helpers.f64BitsToBf16(src_f64_bits) },
        .f32 => .{ .f32_bits = value_mod.canonicalizeF32(@floatCast(@as(f64, @bitCast(src_f64_bits)))) },
        .f64 => .{ .f64_bits = value_mod.canonicalizeF64(@bitCast(src_f64_bits)) },
        else => null,
    };
}

fn fpToIntDispatch(
    comptime F: type,
    val: F,
    eff_dst: types.TypeData,
    signed: bool,
    saturating: bool,
) !u128 {
    return switch (eff_dst) {
        .i8 => if (signed) @as(u8, @bitCast(try value_mod.fpToSignedInt(F, i8, val, saturating))) else try value_mod.fpToUnsignedInt(F, u8, val, saturating),
        .i16 => if (signed) @as(u16, @bitCast(try value_mod.fpToSignedInt(F, i16, val, saturating))) else try value_mod.fpToUnsignedInt(F, u16, val, saturating),
        .i32 => if (signed) @as(u32, @bitCast(try value_mod.fpToSignedInt(F, i32, val, saturating))) else try value_mod.fpToUnsignedInt(F, u32, val, saturating),
        .i64 => if (signed) @as(u64, @bitCast(try value_mod.fpToSignedInt(F, i64, val, saturating))) else try value_mod.fpToUnsignedInt(F, u64, val, saturating),
        .i128 => if (signed) @as(u128, @bitCast(try value_mod.fpToSignedInt(F, i128, val, saturating))) else try value_mod.fpToUnsignedInt(F, u128, val, saturating),
        else => error.UnsupportedDest,
    };
}

/// `x` in f64 rounded to odd, so that rounding once more to a narrow format is exact (HIR §5.3:
/// conversions round once).
fn oddF64(x: u128) f64 {
    const bits: u8 = 128 - @clz(x);
    if (bits <= 53) return @floatFromInt(x);
    const shift: u7 = @intCast(bits - 53);
    const lost = x & ((@as(u128, 1) << shift) - 1);
    return @floatFromInt(((x >> shift) | @intFromBool(lost != 0)) << shift);
}

test "half floats from wide integers round once" {
    // 2^62 + 2^54 + 1 is just above the middle of two bf16 values; f64 drops the 1.
    const r = execScalarCast(.uitofp, .{ .i64_val = (1 << 62) + (1 << 54) + 1 }, .bf16, 64);
    try std.testing.expectEqual(math_helpers.f64BitsToBf16(@bitCast(@as(f64, 0x1p62))) + 1, r.ok.bf16_bits);
}

fn execScalarCast(
    op: opcodes.Opcode,
    src: RuntimeValue,
    dst_data: types.TypeData,
    pointer_bits: u16,
) ScalarValOutcome {
    switch (op) {
        .trunc, .zext => {
            if (unpackIntBitsWide(src, pointer_bits) == null) return .{ .unsupported = "integer width unsupported in interpreter" };
            const raw = zeroExtendToU128(src);
            return switch (dst_data) {
                .i8, .i16, .i32, .i64, .i128, .isize => .{ .ok = packIntValueWide(dst_data, raw, pointer_bits) },
                else => .{ .unsupported = "destination integer width unsupported in interpreter" },
            };
        },
        .sext => {
            if (unpackIntBitsWide(src, pointer_bits) == null) return .{ .unsupported = "integer width unsupported in interpreter" };
            const s_val: u128 = @bitCast(signExtendToI128(src, pointer_bits));
            return switch (dst_data) {
                .i8, .i16, .i32, .i64, .i128, .isize => .{ .ok = packIntValueWide(dst_data, s_val, pointer_bits) },
                else => .{ .unsupported = "destination integer width unsupported in interpreter" },
            };
        },
        .booltoint => {
            const bit: u128 = if (src.bool_val) 1 else 0;
            return switch (dst_data) {
                .i8, .i16, .i32, .i64, .i128, .isize => .{ .ok = packIntValueWide(dst_data, bit, pointer_bits) },
                else => .{ .unsupported = "booltoint destination width unsupported in interpreter" },
            };
        },
        .inttobool => {
            if (unpackIntBitsWide(src, pointer_bits) == null) return .{ .unsupported = "inttobool width unsupported in interpreter" };
            return .{ .ok = .{ .bool_val = zeroExtendToU128(src) != 0 } };
        },
        .sitofp, .uitofp => {
            if (unpackIntBitsWide(src, pointer_bits) == null) return .{ .unsupported = "integer width unsupported in interpreter" };
            const as_f64: f64 = if (op == .sitofp)
                @floatFromInt(signExtendToI128(src, pointer_bits))
            else
                @floatFromInt(zeroExtendToU128(src));
            const s128 = signExtendToI128(src, pointer_bits);
            const odd: f64 = if (op == .sitofp) std.math.copysign(oddF64(@abs(s128)), if (s128 < 0) @as(f64, -1) else 1) else oddF64(zeroExtendToU128(src));
            return switch (dst_data) {
                .f16 => .{ .ok = .{ .f16_bits = math_helpers.f64BitsToF16(@bitCast(odd)) } },
                .bf16 => .{ .ok = .{ .bf16_bits = math_helpers.f64BitsToBf16(@bitCast(odd)) } },
                .f32 => .{ .ok = .{ .f32_bits = if (op == .sitofp) @bitCast(@as(f32, @floatFromInt(signExtendToI128(src, pointer_bits)))) else @bitCast(@as(f32, @floatFromInt(zeroExtendToU128(src)))) } },
                .f64 => .{ .ok = .{ .f64_bits = @bitCast(as_f64) } },
                else => .{ .unsupported = "FP destination width unsupported in interpreter (f128 is reserved)" },
            };
        },
        .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating => {
            const eff_dst = effectiveIntTyData(dst_data, pointer_bits);
            const saturating = (op == .fptosi_saturating or op == .fptoui_saturating);
            const signed = (op == .fptosi or op == .fptosi_saturating);
            const out_raw: u128 = switch (src) {
                .f16_bits => |h| fpToIntDispatch(f64, @bitCast(math_helpers.f16ToF64Bits(h)), eff_dst, signed, saturating) catch |err| {
                    return if (err == error.UnsupportedDest) .{ .unsupported = "integer destination width unsupported in interpreter" } else .{ .trapped = "invalid_conversion" };
                },
                .bf16_bits => |b| fpToIntDispatch(f64, @bitCast(math_helpers.bf16ToF64Bits(b)), eff_dst, signed, saturating) catch |err| {
                    return if (err == error.UnsupportedDest) .{ .unsupported = "integer destination width unsupported in interpreter" } else .{ .trapped = "invalid_conversion" };
                },
                .f32_bits => |ab| fpToIntDispatch(f32, @bitCast(ab), eff_dst, signed, saturating) catch |err| {
                    return if (err == error.UnsupportedDest) .{ .unsupported = "integer destination width unsupported in interpreter" } else .{ .trapped = "invalid_conversion" };
                },
                .f64_bits => |ab| fpToIntDispatch(f64, @bitCast(ab), eff_dst, signed, saturating) catch |err| {
                    return if (err == error.UnsupportedDest) .{ .unsupported = "integer destination width unsupported in interpreter" } else .{ .trapped = "invalid_conversion" };
                },
                else => return .{ .unsupported = "FP source width unsupported in interpreter (f128 is reserved)" },
            };
            return .{ .ok = packIntValueWide(dst_data, out_raw, pointer_bits) };
        },
        .fpext, .fptrunc, .fpconvert => {
            if (dst_data == .f128) return .{ .unsupported = "f128 binary128 precision is reserved and unsupported" };
            const rv = evalFpToFpCast(src, dst_data) orelse {
                return .{ .unsupported = "FP conversion format unsupported in interpreter (f128 is reserved)" };
            };
            return .{ .ok = rv };
        },
        else => unreachable,
    }
}

fn encodeAnyToBytes(
    val: RuntimeValue,
    target: target_mod.Target,
    out_buf: []u8,
    out_tag: *?memory_mod.StoredPtrTag,
) error{UnsupportedType}!usize {
    switch (val) {
        .vec_val => |vv| {
            var pos: usize = 0;
            out_tag.* = null;
            for (vv.lanes) |lane| {
                var lane_tag: ?memory_mod.StoredPtrTag = null;
                const wrote = try value_mod.encodeScalarBytes(lane, target, out_buf[pos..], &lane_tag);
                pos += wrote;
            }
            return pos;
        },
        else => return value_mod.encodeScalarBytes(val, target, out_buf, out_tag),
    }
}

const Moved = union(enum) { ok: RuntimeValue, violation: MemoryViolation, unsupported: []const u8 };

/// Type and byte offset of field or element `i`.
fn memberOf(ec: *const ExecContext, ty_id: ids.TypeId, i: usize) ?struct { ty: ids.TypeId, off: i64 } {
    const pool = &ec.mod.types;
    switch (pool.get(ty_id).?) {
        .struct_type => |s| {
            const off = layout_mod.fieldOffset(ec.target, pool, ty_id, @intCast(i)) catch return null;
            return .{ .ty = pool.listSlice(s.fields)[i], .off = std.math.cast(i64, off) orelse return null };
        },
        .array => |a| {
            const l = layout_mod.layoutOf(ec.target, pool, a.elem) catch return null;
            const stride = std.mem.alignForward(u64, l.size, l.@"align");
            return .{ .ty = a.elem, .off = std.math.cast(i64, stride * i) orelse return null };
        },
        else => unreachable,
    }
}

fn isAggregate(ec: *const ExecContext, ty_id: ids.TypeId) bool {
    const d = ec.mod.types.get(ty_id) orelse return false;
    return d == .struct_type or d == .array;
}

/// HIR §3.1: aggregate loads are fieldwise and never look at padding.
fn loadMember(ec: *ExecContext, ty_id: ids.TypeId, p: memory_mod.PointerVal) error{OutOfMemory}!Moved {
    if (isAggregate(ec, ty_id)) {
        const n: u64 = switch (ec.mod.types.get(ty_id).?) {
            .struct_type => |s| s.fields.len,
            .array => |a| a.len,
            else => unreachable,
        };
        if (n > ec.mod.ctx.limits.max_aggregate_fields) return .{ .unsupported = "aggregate value has too many fields" };
        const fields = try ec.allocVecLanes(@intCast(n));
        for (fields, 0..) |*f, i| {
            const m = memberOf(ec, ty_id, i) orelse return .{ .unsupported = "aggregate has no static layout" };
            switch (try loadMember(ec, m.ty, ec.mem.ptrAdd(p, m.off))) {
                .ok => |v| f.* = v,
                else => |e| return e,
            }
        }
        return .{ .ok = .{ .agg_val = .{ .ty = ty_id, .fields = fields } } };
    }
    const tl = layout_mod.layoutOf(ec.target, &ec.mod.types, ty_id) catch return .{ .unsupported = "field has no static layout" };
    var buf: [64]u8 = undefined;
    if (tl.size > buf.len) return .{ .unsupported = "field is too large" };
    const bytes = buf[0..@intCast(tl.size)];
    return switch (ec.mem.readBytes(p, bytes, 1)) {
        .violation => |mv| .{ .violation = mv },
        .ok => |tag| switch (try decodeAnyFromBytes(ec, ty_id, bytes, tag)) {
            .ok => |v| .{ .ok = v },
            .violation => |mv| .{ .violation = mv },
            .unsupported => |msg| .{ .unsupported = msg },
        },
    };
}

/// Null when stored; `ok` never comes back.
fn storeMember(ec: *ExecContext, val: RuntimeValue, p: memory_mod.PointerVal) error{OutOfMemory}!?Moved {
    if (val == .agg_val) {
        for (val.agg_val.fields, 0..) |f, i| {
            const m = memberOf(ec, val.agg_val.ty, i) orelse return .{ .unsupported = "aggregate has no static layout" };
            if (try storeMember(ec, f, ec.mem.ptrAdd(p, m.off))) |e| return e;
        }
        return null;
    }
    var buf: [64]u8 = undefined;
    if (val == .vec_val and val.vec_val.lanes.len > 4) return .{ .unsupported = "field is too large" };
    var tag: ?memory_mod.StoredPtrTag = null;
    const len = encodeAnyToBytes(val, ec.target, &buf, &tag) catch return .{ .unsupported = "field type unsupported" };
    return switch (try ec.mem.writeBytes(p, buf[0..len], 1, tag)) {
        .ok => null,
        .violation => |mv| .{ .violation = mv },
    };
}

fn decodeAnyFromBytes(
    ec: *ExecContext,
    ty_id: ids.TypeId,
    data: []const u8,
    tag: ?memory_mod.StoredPtrTag,
) error{OutOfMemory}!union(enum) {
    ok: RuntimeValue,
    violation: MemoryViolation,
    unsupported: []const u8,
} {
    const ty_data = ec.mod.types.get(ty_id) orelse return .{ .unsupported = "unknown type" };
    if (ty_data == .vec) {
        const v = ty_data.vec;
        const elem_data = ec.mod.types.get(v.elem) orelse return .{ .unsupported = "unknown vector element type" };
        const elem_tl = layout_mod.layoutOf(ec.target, &ec.mod.types, v.elem) catch return .{ .unsupported = "vector element has no static layout" };
        const elem_size: usize = @intCast(elem_tl.size);
        const lanes = try ec.allocVecLanes(v.lanes);
        for (0..v.lanes) |i| {
            const slice = data[i * elem_size ..][0..elem_size];
            switch (value_mod.decodeScalarBytes(elem_data, ec.target, slice, null)) {
                .ok => |rv| lanes[i] = rv,
                .violation => |mv| return .{ .violation = mv },
                .unsupported => |msg| return .{ .unsupported = msg },
            }
        }
        return .{ .ok = .{ .vec_val = .{ .elem_ty = v.elem, .lanes = lanes } } };
    }
    return switch (value_mod.decodeScalarBytes(ty_data, ec.target, data, tag)) {
        .ok => |rv| .{ .ok = rv },
        .violation => |mv| .{ .violation = mv },
        .unsupported => |msg| .{ .unsupported = msg },
    };
}

fn execIntReduce(comptime U: type, comptime S: type, op: opcodes.Opcode, lanes: []const RuntimeValue) U {
    var acc: U = @truncate(zeroExtendToU128(lanes[0]));
    for (lanes[1..]) |lane| {
        const cur: U = @truncate(zeroExtendToU128(lane));
        acc = switch (op) {
            .reduce_add => acc +% cur,
            .reduce_mul => acc *% cur,
            .reduce_and => acc & cur,
            .reduce_or => acc | cur,
            .reduce_xor => acc ^ cur,
            .reduce_min_s => if (@as(S, @bitCast(cur)) < @as(S, @bitCast(acc))) cur else acc,
            .reduce_min_u => if (cur < acc) cur else acc,
            .reduce_max_s => if (@as(S, @bitCast(cur)) > @as(S, @bitCast(acc))) cur else acc,
            .reduce_max_u => if (cur > acc) cur else acc,
            else => unreachable,
        };
    }
    return acc;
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
        .addr_sym => |a| {
            const sym = a.sym;
            var rv: RuntimeValue = undefined;
            if (ec.findGlobalIndex(sym)) |g_idx| {
                const aid = ec.global_allocs[g_idx];
                rv = .{ .ptr_val = if (aid != 0) ec.mem.ptrAdd(ec.mem.pointerFromAlloc(aid), a.offset) else .null_ptr };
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

fn invokeCallee(ec: *ExecContext, func_idx: usize, arg_vals: []const RuntimeValue, depth: u32) error{OutOfMemory}!ExecStatus {
    var status = try invokeOnce(ec, func_idx, arg_vals, depth);
    while (ec.tail) |t| {
        ec.tail = null;
        defer ec.allocator.free(t.args);
        ec.allocator.free(status.returned);
        status = try invokeOnce(ec, t.func_idx, t.args, depth);
    }
    return status;
}

fn invokeOnce(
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
                return .{ .unsupported = "operand type unsupported in interpreter" };
            };
            if (pair.va == .vec_val) {
                const va = pair.va.vec_val;
                const vb = pair.vb.vec_val;
                const is_checked = switch (op) {
                    .add_checked_s, .add_checked_u, .sub_checked_s, .sub_checked_u, .mul_checked_s, .mul_checked_u => true,
                    else => false,
                };
                const is_cmp = switch (op) {
                    .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => true,
                    else => false,
                };
                const out_elem_ty = if (is_cmp) types.TypePool.bool_id else va.elem_ty;
                const out_lanes = try ec.allocVecLanes(va.lanes.len);
                const out_flags: ?[]RuntimeValue = if (is_checked) try ec.allocVecLanes(va.lanes.len) else null;
                for (va.lanes, vb.lanes, 0..) |la, lb, i| {
                    switch (execScalarIntBinop(op, ec.target.pointer_bits, la, lb)) {
                        .one => |v| out_lanes[i] = v,
                        .two => |p2| {
                            out_lanes[i] = p2.val;
                            out_flags.?[i] = .{ .bool_val = p2.flag };
                        },
                        .trapped => |msg| return .{ .trapped = msg },
                        .unsupported => |msg| return .{ .unsupported = msg },
                    }
                }
                slots[results[0].toIndex().?] = .{ .vec_val = .{ .elem_ty = out_elem_ty, .lanes = out_lanes } };
                if (out_flags) |flags| {
                    slots[results[1].toIndex().?] = .{ .vec_val = .{ .elem_ty = types.TypePool.bool_id, .lanes = flags } };
                }
                return .next;
            }
            switch (execScalarIntBinop(op, ec.target.pointer_bits, pair.va, pair.vb)) {
                .one => |v| slots[results[0].toIndex().?] = v,
                .two => |p2| {
                    slots[results[0].toIndex().?] = p2.val;
                    slots[results[1].toIndex().?] = .{ .bool_val = p2.flag };
                },
                .trapped => |msg| return .{ .trapped = msg },
                .unsupported => |msg| return .{ .unsupported = msg },
            }
            return .next;
        },

        .neg, .bit_not, .popcnt, .clz, .ctz, .bswap, .bitrev => {
            const val = slots[ops[0].value.toIndex().?].?;
            if (val == .vec_val) {
                const v = val.vec_val;
                const out_lanes = try ec.allocVecLanes(v.lanes.len);
                for (v.lanes, 0..) |lane, i| {
                    switch (execScalarIntUnop(op, ec.target.pointer_bits, lane)) {
                        .ok => |rv| out_lanes[i] = rv,
                        .trapped => |msg| return .{ .trapped = msg },
                        .unsupported => |msg| return .{ .unsupported = msg },
                    }
                }
                slots[results[0].toIndex().?] = .{ .vec_val = .{ .elem_ty = v.elem_ty, .lanes = out_lanes } };
                return .next;
            }
            switch (execScalarIntUnop(op, ec.target.pointer_bits, val)) {
                .ok => |rv| slots[results[0].toIndex().?] = rv,
                .trapped => |msg| return .{ .trapped = msg },
                .unsupported => |msg| return .{ .unsupported = msg },
            }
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
                return .{ .unsupported = "FP width unsupported in interpreter" };
            };
            if (pair.va == .vec_val) {
                const va = pair.va.vec_val;
                const vb = pair.vb.vec_val;
                const out_lanes = try ec.allocVecLanes(va.lanes.len);
                for (va.lanes, vb.lanes, 0..) |la, lb, i| {
                    switch (execScalarFpBinop(op, la, lb)) {
                        .ok => |rv| out_lanes[i] = rv,
                        .trapped => |msg| return .{ .trapped = msg },
                        .unsupported => |msg| return .{ .unsupported = msg },
                    }
                }
                slots[results[0].toIndex().?] = .{ .vec_val = .{ .elem_ty = va.elem_ty, .lanes = out_lanes } };
                return .next;
            }
            switch (execScalarFpBinop(op, pair.va, pair.vb)) {
                .ok => |rv| slots[results[0].toIndex().?] = rv,
                .trapped => |msg| return .{ .trapped = msg },
                .unsupported => |msg| return .{ .unsupported = msg },
            }
            return .next;
        },

        .fma => {
            const ty_id = func.values.items[ops[0].value.toIndex().?].ty;
            const va = slots[ops[0].value.toIndex().?].?;
            const vb = resolveOperand(ec, slots, ops[1], ty_id) catch return .{ .unsupported = "FP width unsupported in interpreter" };
            const vc = resolveOperand(ec, slots, ops[2], ty_id) catch return .{ .unsupported = "FP width unsupported in interpreter" };
            if (va == .vec_val) {
                const vva = va.vec_val;
                const vvb = vb.vec_val;
                const vvc = vc.vec_val;
                const out_lanes = try ec.allocVecLanes(vva.lanes.len);
                for (vva.lanes, vvb.lanes, vvc.lanes, 0..) |la, lb, lc, i| {
                    switch (execScalarFma(la, lb, lc)) {
                        .ok => |rv| out_lanes[i] = rv,
                        .trapped => |msg| return .{ .trapped = msg },
                        .unsupported => |msg| return .{ .unsupported = msg },
                    }
                }
                slots[results[0].toIndex().?] = .{ .vec_val = .{ .elem_ty = vva.elem_ty, .lanes = out_lanes } };
                return .next;
            }
            switch (execScalarFma(va, vb, vc)) {
                .ok => |rv| slots[results[0].toIndex().?] = rv,
                .trapped => |msg| return .{ .trapped = msg },
                .unsupported => |msg| return .{ .unsupported = msg },
            }
            return .next;
        },

        .fsqrt, .fneg, .fabs, .ffloor, .fceil, .ftrunc, .froundeven, .fisnan, .fisinf, .fisfinite, .fsignbit => {
            const val = slots[ops[0].value.toIndex().?].?;
            if (val == .vec_val) {
                const v = val.vec_val;
                const is_pred = (op == .fisnan or op == .fisinf or op == .fisfinite or op == .fsignbit);
                const out_elem_ty = if (is_pred) types.TypePool.bool_id else v.elem_ty;
                const out_lanes = try ec.allocVecLanes(v.lanes.len);
                for (v.lanes, 0..) |lane, i| {
                    switch (execScalarFpUnop(op, lane)) {
                        .ok => |rv| out_lanes[i] = rv,
                        .trapped => |msg| return .{ .trapped = msg },
                        .unsupported => |msg| return .{ .unsupported = msg },
                    }
                }
                slots[results[0].toIndex().?] = .{ .vec_val = .{ .elem_ty = out_elem_ty, .lanes = out_lanes } };
                return .next;
            }
            switch (execScalarFpUnop(op, val)) {
                .ok => |rv| slots[results[0].toIndex().?] = rv,
                .trapped => |msg| return .{ .trapped = msg },
                .unsupported => |msg| return .{ .unsupported = msg },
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
                return .{ .unsupported = "FP width unsupported in interpreter" };
            };
            if (pair.va == .vec_val) {
                const va = pair.va.vec_val;
                const vb = pair.vb.vec_val;
                const out_lanes = try ec.allocVecLanes(va.lanes.len);
                for (va.lanes, vb.lanes, 0..) |la, lb, i| {
                    switch (execScalarFpCmp(op, la, lb)) {
                        .ok => |rv| out_lanes[i] = rv,
                        .trapped => |msg| return .{ .trapped = msg },
                        .unsupported => |msg| return .{ .unsupported = msg },
                    }
                }
                slots[results[0].toIndex().?] = .{ .vec_val = .{ .elem_ty = types.TypePool.bool_id, .lanes = out_lanes } };
                return .next;
            }
            switch (execScalarFpCmp(op, pair.va, pair.vb)) {
                .ok => |rv| slots[results[0].toIndex().?] = rv,
                .trapped => |msg| return .{ .trapped = msg },
                .unsupported => |msg| return .{ .unsupported = msg },
            }
            return .next;
        },

        .trunc, .zext, .sext, .booltoint, .inttobool, .sitofp, .uitofp, .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating, .fpext, .fptrunc, .fpconvert => {
            const src = slots[ops[0].value.toIndex().?].?;
            const dst_data = ec.mod.types.get(inst.ty).?;
            if (src == .vec_val) {
                if (dst_data != .vec) return .{ .unsupported = "vector cast destination must be fixed vector" };
                const dst_elem_ty = dst_data.vec.elem;
                const dst_elem_data = ec.mod.types.get(dst_elem_ty).?;
                const v = src.vec_val;
                const out_lanes = try ec.allocVecLanes(v.lanes.len);
                for (v.lanes, 0..) |lane, i| {
                    switch (execScalarCast(op, lane, dst_elem_data, ec.target.pointer_bits)) {
                        .ok => |rv| out_lanes[i] = rv,
                        .trapped => |msg| return .{ .trapped = msg },
                        .unsupported => |msg| return .{ .unsupported = msg },
                    }
                }
                slots[results[0].toIndex().?] = .{ .vec_val = .{ .elem_ty = dst_elem_ty, .lanes = out_lanes } };
                return .next;
            }
            switch (execScalarCast(op, src, dst_data, ec.target.pointer_bits)) {
                .ok => |rv| slots[results[0].toIndex().?] = rv,
                .trapped => |msg| return .{ .trapped = msg },
                .unsupported => |msg| return .{ .unsupported = msg },
            }
            return .next;
        },

        .bitcast => {
            const src = slots[ops[0].value.toIndex().?].?;
            const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
            const src_tl = layout_mod.layoutOf(ec.target, &ec.mod.types, src_ty) catch {
                return .{ .unsupported = "bitcast source type has no static layout" };
            };
            const dst_tl = layout_mod.layoutOf(ec.target, &ec.mod.types, inst.ty) catch {
                return .{ .unsupported = "bitcast target type has no static layout" };
            };
            if (src_tl.size != dst_tl.size) {
                return .{ .unsupported = "bitcast byte size mismatch" };
            }
            const byte_len: usize = std.math.cast(usize, src_tl.size) orelse return .{ .resource_limit = .memory_limit_exceeded };
            var stack_buf: [64]u8 = undefined;
            const heap_buf: ?[]u8 = if (byte_len > stack_buf.len) try ec.allocator.alloc(u8, byte_len) else null;
            defer if (heap_buf) |hb| ec.allocator.free(hb);
            const buf: []u8 = heap_buf orelse stack_buf[0..byte_len];
            var dummy_tag: ?memory_mod.StoredPtrTag = null;
            _ = encodeAnyToBytes(src, ec.target, buf, &dummy_tag) catch {
                return .{ .unsupported = "bitcast source value unsupported" };
            };
            switch (try decodeAnyFromBytes(ec, inst.ty, buf, null)) {
                .ok => |rv| slots[results[0].toIndex().?] = rv,
                .violation => |mv| return .{ .memory_violation = mv },
                .unsupported => |msg| return .{ .unsupported = msg },
            }
            return .next;
        },

        .ptrtoint => {
            const addr = switch (slots[ops[0].value.toIndex().?].?) {
                .fnptr_val => |f| f.address(),
                else => |p| ec.mem.ptrToInt(p.ptr_val),
            };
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
            if (ec.mod.types.get(inst.ty).? == .fnptr) {
                const f: memory_mod.FnPtrVal = .at(raw);
                if (raw != 0 and f.func_idx >= ec.mod.functions.items.len) {
                    return .{ .unsupported = "inttoptr of a number that is no function address" };
                }
                slots[results[0].toIndex().?] = .{ .fnptr_val = f };
                return .next;
            }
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
            if (isAggregate(ec, inst.ty)) {
                switch (try loadMember(ec, inst.ty, p)) {
                    .ok => |v| slots[results[0].toIndex().?] = v,
                    .violation => |mv| return .{ .memory_violation = mv },
                    .unsupported => |msg| return .{ .unsupported = msg },
                }
                return .next;
            }
            const tl = layout_mod.layoutOf(ec.target, &ec.mod.types, inst.ty) catch {
                return .{ .unsupported = "load type has no static layout" };
            };
            if (ty_data != .vec and tl.size > 16) return .{ .unsupported = "aggregate load unsupported in M01 scalar interpreter" };
            const size_usize: usize = std.math.cast(usize, tl.size) orelse return .{ .resource_limit = .memory_limit_exceeded };
            const access_align: u32 = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null)
                extra.mem_attrs.align_bytes.?
            else
                1;

            var stack_buf: [64]u8 = undefined;
            const heap_buf: ?[]u8 = if (size_usize > stack_buf.len) try ec.allocator.alloc(u8, size_usize) else null;
            defer if (heap_buf) |hb| ec.allocator.free(hb);
            const buf: []u8 = heap_buf orelse stack_buf[0..size_usize];

            switch (ec.mem.readBytes(p, buf, access_align)) {
                .ok => |tag| {
                    if (ty_data == .vec) {
                        const v = ty_data.vec;
                        const elem_data = ec.mod.types.get(v.elem).?;
                        const elem_tl = layout_mod.layoutOf(ec.target, &ec.mod.types, v.elem) catch {
                            return .{ .unsupported = "vector element type has no static layout" };
                        };
                        const elem_size: usize = @intCast(elem_tl.size);
                        if (elem_data == .ptr or elem_data == .fnptr) {
                            const lanes = try ec.allocVecLanes(v.lanes);
                            for (0..v.lanes) |i| {
                                var lane_buf: [16]u8 = undefined;
                                const lane_ptr = ec.mem.ptrAdd(p, @intCast(i * elem_size));
                                switch (ec.mem.readBytes(lane_ptr, lane_buf[0..elem_size], 1)) {
                                    .ok => |ltag| switch (value_mod.decodeScalarBytes(elem_data, ec.target, lane_buf[0..elem_size], ltag)) {
                                        .ok => |rv| lanes[i] = rv,
                                        .violation => |mv| return .{ .memory_violation = mv },
                                        .unsupported => |msg| return .{ .unsupported = msg },
                                    },
                                    .violation => |mv| return .{ .memory_violation = mv },
                                }
                            }
                            slots[results[0].toIndex().?] = .{ .vec_val = .{ .elem_ty = v.elem, .lanes = lanes } };
                            return .next;
                        }
                    }
                    switch (try decodeAnyFromBytes(ec, inst.ty, buf, tag)) {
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
            if (val == .agg_val) {
                if (try storeMember(ec, val, p)) |e| switch (e) {
                    .ok => unreachable,
                    .violation => |mv| return .{ .memory_violation = mv },
                    .unsupported => |msg| return .{ .unsupported = msg },
                };
                return .next;
            }
            const access_align: u32 = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null)
                extra.mem_attrs.align_bytes.?
            else
                1;

            const val_ty = func.values.items[ops[1].value.toIndex().?].ty;
            const tl = layout_mod.layoutOf(ec.target, &ec.mod.types, val_ty) catch {
                return .{ .unsupported = "store value type has no static layout" };
            };
            const size_usize: usize = std.math.cast(usize, tl.size) orelse return .{ .resource_limit = .memory_limit_exceeded };
            var stack_buf: [64]u8 = undefined;
            const heap_buf: ?[]u8 = if (size_usize > stack_buf.len) try ec.allocator.alloc(u8, size_usize) else null;
            defer if (heap_buf) |hb| ec.allocator.free(hb);
            const buf: []u8 = heap_buf orelse stack_buf[0..size_usize];

            var tag: ?memory_mod.StoredPtrTag = null;
            const len = encodeAnyToBytes(val, ec.target, buf, &tag) catch {
                return .{ .unsupported = "store value type unsupported" };
            };
            switch (try ec.mem.writeBytes(p, buf[0..len], access_align, tag)) {
                .ok => {},
                .violation => |mv| return .{ .memory_violation = mv },
            }
            if (val == .vec_val) {
                const vv = val.vec_val;
                const elem_data = ec.mod.types.get(vv.elem_ty).?;
                if (elem_data == .ptr or elem_data == .fnptr) {
                    const elem_tl = layout_mod.layoutOf(ec.target, &ec.mod.types, vv.elem_ty) catch unreachable;
                    const elem_size: usize = @intCast(elem_tl.size);
                    for (vv.lanes, 0..) |lane, i| {
                        var lane_buf: [16]u8 = undefined;
                        var ltag: ?memory_mod.StoredPtrTag = null;
                        const llen = value_mod.encodeScalarBytes(lane, ec.target, &lane_buf, &ltag) catch unreachable;
                        const lane_ptr = ec.mem.ptrAdd(p, @intCast(i * elem_size));
                        switch (try ec.mem.writeBytes(lane_ptr, lane_buf[0..llen], 1, ltag)) {
                            .ok => {},
                            .violation => |mv| return .{ .memory_violation = mv },
                        }
                    }
                }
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
            const more = ec.mod.types.varargTypes(if (callee.variadic) inst.ty else .invalid);
            const roots = ops[ops.len - ec.mod.types.rootCount(inst.ty) ..];
            for (ops[0 .. ops.len - roots.len], 0..) |arg_op, k| {
                const n = callee.params.items.len;
                const p_ty = if (k < n) callee.values.items[callee.params.items[k].toIndex().?].ty else more[k - n];
                const rv = resolveOperand(ec, slots, arg_op, p_ty) catch {
                    return .{ .unsupported = "call argument type unsupported" };
                };
                call_args.appendAssumeCapacity(rv);
            }
            if (ec.mod.types.isTailCall(inst.ty)) {
                ec.tail = .{ .func_idx = f_idx, .args = try call_args.toOwnedSlice(ec.allocator) };
                return .{ .ret_vals = &.{} };
            }
            const status = try invokeCallee(ec, f_idx, call_args.items, depth + 1);
            switch (status) {
                .returned => |vals| {
                    defer ec.allocator.free(vals);
                    for (results[0..vals.len], vals) |res_id, v| {
                        slots[res_id.toIndex().?] = v;
                    }
                    // No collector runs here, so every reference stays what it was.
                    for (results[vals.len..], roots) |res_id, r| {
                        slots[res_id.toIndex().?] = resolveOperand(ec, slots, r, types.TypePool.ptr_host_id) catch unreachable;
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
            // Only a pointer that went through a number or raw memory can name another signature.
            const sig = ec.mod.types.get(func.values.items[ops[0].value.toIndex().?].ty).?.fnptr;
            if (!sameSignature(ec.mod, callee, sig.params, sig.results)) {
                return .{ .unsupported = "call.indirect of a function with another signature" };
            }
            var call_args: std.ArrayList(RuntimeValue) = .empty;
            defer call_args.deinit(ec.allocator);
            try call_args.ensureUnusedCapacity(ec.allocator, ops.len - 1);
            const more = ec.mod.types.varargTypes(if (callee.variadic) inst.ty else .invalid);
            const roots = ops[ops.len - ec.mod.types.rootCount(inst.ty) ..];
            for (ops[1 .. ops.len - roots.len], 0..) |arg_op, k| {
                const n = callee.params.items.len;
                const p_ty = if (k < n) callee.values.items[callee.params.items[k].toIndex().?].ty else more[k - n];
                const rv = resolveOperand(ec, slots, arg_op, p_ty) catch {
                    return .{ .unsupported = "call.indirect argument type unsupported" };
                };
                call_args.appendAssumeCapacity(rv);
            }
            if (ec.mod.types.isTailCall(inst.ty)) {
                ec.tail = .{ .func_idx = fn_val.func_idx, .args = try call_args.toOwnedSlice(ec.allocator) };
                return .{ .ret_vals = &.{} };
            }
            const status = try invokeCallee(ec, fn_val.func_idx, call_args.items, depth + 1);
            switch (status) {
                .returned => |vals| {
                    defer ec.allocator.free(vals);
                    for (results[0..vals.len], vals) |res_id, v| {
                        slots[res_id.toIndex().?] = v;
                    }
                    // No collector runs here, so every reference stays what it was.
                    for (results[vals.len..], roots) |res_id, r| {
                        slots[res_id.toIndex().?] = resolveOperand(ec, slots, r, types.TypePool.ptr_host_id) catch unreachable;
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

        .splat => {
            const dst_td = ec.mod.types.get(inst.ty).?.vec;
            const elem_val = resolveOperand(ec, slots, ops[0], dst_td.elem) catch {
                return .{ .unsupported = "splat operand unsupported" };
            };
            const lanes = try ec.allocVecLanes(dst_td.lanes);
            @memset(lanes, elem_val);
            slots[results[0].toIndex().?] = .{ .vec_val = .{ .elem_ty = dst_td.elem, .lanes = lanes } };
            return .next;
        },

        .extractlane => {
            const v = slots[ops[0].value.toIndex().?].?.vec_val;
            const idx_val = switch (ops[1]) {
                .value => |iv| slots[iv.toIndex().?].?,
                .literal => resolveOperand(ec, slots, ops[1], types.TypePool.isize_id) catch return .{ .unsupported = "extractlane index unsupported" },
            };
            const idx = zeroExtendToU64(idx_val);
            if (idx >= v.lanes.len) return .{ .trapped = "invalid_lane" };
            slots[results[0].toIndex().?] = v.lanes[@intCast(idx)];
            return .next;
        },

        .insertlane => {
            const v = slots[ops[0].value.toIndex().?].?.vec_val;
            const elem_val = resolveOperand(ec, slots, ops[1], v.elem_ty) catch {
                return .{ .unsupported = "insertlane element unsupported" };
            };
            const idx_val = switch (ops[2]) {
                .value => |iv| slots[iv.toIndex().?].?,
                .literal => resolveOperand(ec, slots, ops[2], types.TypePool.isize_id) catch return .{ .unsupported = "insertlane index unsupported" },
            };
            const idx = zeroExtendToU64(idx_val);
            if (idx >= v.lanes.len) return .{ .trapped = "invalid_lane" };
            const lanes = try ec.allocVecLanes(v.lanes.len);
            @memcpy(lanes, v.lanes);
            lanes[@intCast(idx)] = elem_val;
            slots[results[0].toIndex().?] = .{ .vec_val = .{ .elem_ty = v.elem_ty, .lanes = lanes } };
            return .next;
        },

        .shuffle => {
            const va = slots[ops[0].value.toIndex().?].?.vec_val;
            const vb = slots[ops[1].value.toIndex().?].?.vec_val;
            const mask = extra.shuffle_mask.slice(u32, func.shuffle_indices.items);
            const n = va.lanes.len;
            const lanes = try ec.allocVecLanes(mask.len);
            for (mask, 0..) |m_idx, i| {
                lanes[i] = if (m_idx < n) va.lanes[m_idx] else vb.lanes[m_idx - n];
            }
            slots[results[0].toIndex().?] = .{ .vec_val = .{ .elem_ty = va.elem_ty, .lanes = lanes } };
            return .next;
        },

        .vselect => {
            const mask = slots[ops[0].value.toIndex().?].?.vec_val;
            const pair = resolveBinaryOperands(ec, func, slots, ops[1], ops[2]) catch {
                return .{ .unsupported = "vselect operand type unsupported" };
            };
            const va = pair.va.vec_val;
            const vb = pair.vb.vec_val;
            const lanes = try ec.allocVecLanes(va.lanes.len);
            for (mask.lanes, va.lanes, vb.lanes, 0..) |m, la, lb, i| {
                lanes[i] = if (m.bool_val) la else lb;
            }
            slots[results[0].toIndex().?] = .{ .vec_val = .{ .elem_ty = va.elem_ty, .lanes = lanes } };
            return .next;
        },

        .reduce_add, .reduce_mul, .reduce_min_s, .reduce_min_u, .reduce_max_s, .reduce_max_u, .reduce_and, .reduce_or, .reduce_xor => {
            const v = slots[ops[0].value.toIndex().?].?.vec_val;
            if (v.lanes[0] == .bool_val) {
                var acc = v.lanes[0].bool_val;
                for (v.lanes[1..]) |lane| {
                    acc = switch (op) {
                        .reduce_and => acc and lane.bool_val,
                        .reduce_or => acc or lane.bool_val,
                        .reduce_xor => acc != lane.bool_val,
                        else => return .{ .unsupported = "invalid bool vector reduction" },
                    };
                }
                slots[results[0].toIndex().?] = .{ .bool_val = acc };
                return .next;
            }
            if (v.lanes[0] == .i128_val) {
                slots[results[0].toIndex().?] = .{ .i128_val = execIntReduce(u128, i128, op, v.lanes) };
                return .next;
            }
            const info0 = unpackIntBits(v.lanes[0], ec.target.pointer_bits) orelse {
                return .{ .unsupported = "integer vector reduction width unsupported" };
            };
            const raw_acc: u64 = switch (effectiveIntTyData(info0.ty_data, ec.target.pointer_bits)) {
                .i8 => execIntReduce(u8, i8, op, v.lanes),
                .i16 => execIntReduce(u16, i16, op, v.lanes),
                .i32 => execIntReduce(u32, i32, op, v.lanes),
                .i64 => execIntReduce(u64, i64, op, v.lanes),
                else => unreachable,
            };
            slots[results[0].toIndex().?] = packIntValue(info0.ty_data, raw_acc, ec.target.pointer_bits);
            return .next;
        },

        .reduce_any, .reduce_all => {
            const v = slots[ops[0].value.toIndex().?].?.vec_val;
            var acc = (op == .reduce_all);
            for (v.lanes) |lane| {
                acc = if (op == .reduce_all) (acc and lane.bool_val) else (acc or lane.bool_val);
            }
            slots[results[0].toIndex().?] = .{ .bool_val = acc };
            return .next;
        },

        .reduce_fadd, .reduce_fmul, .reduce_fmin, .reduce_fmax => {
            const v = slots[ops[0].value.toIndex().?].?.vec_val;
            switch (v.lanes[0]) {
                .f16_bits => |acc0| {
                    var acc_bits = acc0;
                    for (v.lanes[1..]) |lane| {
                        const lb = lane.f16_bits;
                        acc_bits = switch (op) {
                            .reduce_fadd => math_helpers.f64BitsToF16(@bitCast(@as(f64, @bitCast(math_helpers.f16ToF64Bits(acc_bits))) + @as(f64, @bitCast(math_helpers.f16ToF64Bits(lb))))),
                            .reduce_fmul => math_helpers.f64BitsToF16(@bitCast(@as(f64, @bitCast(math_helpers.f16ToF64Bits(acc_bits))) * @as(f64, @bitCast(math_helpers.f16ToF64Bits(lb))))),
                            .reduce_fmin => math_helpers.f16MinMax(acc_bits, lb, false, false),
                            .reduce_fmax => math_helpers.f16MinMax(acc_bits, lb, true, false),
                            else => unreachable,
                        };
                    }
                    slots[results[0].toIndex().?] = .{ .f16_bits = acc_bits };
                },
                .bf16_bits => |acc0| {
                    var acc_bits = acc0;
                    for (v.lanes[1..]) |lane| {
                        const lb = lane.bf16_bits;
                        acc_bits = switch (op) {
                            .reduce_fadd => math_helpers.f64BitsToBf16(@bitCast(@as(f64, @bitCast(math_helpers.bf16ToF64Bits(acc_bits))) + @as(f64, @bitCast(math_helpers.bf16ToF64Bits(lb))))),
                            .reduce_fmul => math_helpers.f64BitsToBf16(@bitCast(@as(f64, @bitCast(math_helpers.bf16ToF64Bits(acc_bits))) * @as(f64, @bitCast(math_helpers.bf16ToF64Bits(lb))))),
                            .reduce_fmin => math_helpers.bf16MinMax(acc_bits, lb, false, false),
                            .reduce_fmax => math_helpers.bf16MinMax(acc_bits, lb, true, false),
                            else => unreachable,
                        };
                    }
                    slots[results[0].toIndex().?] = .{ .bf16_bits = acc_bits };
                },
                .f32_bits => |acc0| {
                    var acc_bits = acc0;
                    for (v.lanes[1..]) |lane| {
                        const lb = lane.f32_bits;
                        acc_bits = switch (op) {
                            .reduce_fadd => value_mod.canonicalizeF32(@as(f32, @bitCast(acc_bits)) + @as(f32, @bitCast(lb))),
                            .reduce_fmul => value_mod.canonicalizeF32(@as(f32, @bitCast(acc_bits)) * @as(f32, @bitCast(lb))),
                            .reduce_fmin => value_mod.fminF32(acc_bits, lb, false),
                            .reduce_fmax => value_mod.fmaxF32(acc_bits, lb, false),
                            else => unreachable,
                        };
                    }
                    slots[results[0].toIndex().?] = .{ .f32_bits = acc_bits };
                },
                .f64_bits => |acc0| {
                    var acc_bits = acc0;
                    for (v.lanes[1..]) |lane| {
                        const lb = lane.f64_bits;
                        acc_bits = switch (op) {
                            .reduce_fadd => value_mod.canonicalizeF64(@as(f64, @bitCast(acc_bits)) + @as(f64, @bitCast(lb))),
                            .reduce_fmul => value_mod.canonicalizeF64(@as(f64, @bitCast(acc_bits)) * @as(f64, @bitCast(lb))),
                            .reduce_fmin => value_mod.fminF64(acc_bits, lb, false),
                            .reduce_fmax => value_mod.fmaxF64(acc_bits, lb, false),
                            else => unreachable,
                        };
                    }
                    slots[results[0].toIndex().?] = .{ .f64_bits = acc_bits };
                },
                else => return .{ .unsupported = "FP vector reduction width unsupported" },
            }
            return .next;
        },

        .vload_masked => {
            const base = slots[ops[0].value.toIndex().?].?.ptr_val;
            const mask = slots[ops[1].value.toIndex().?].?.vec_val;
            const passthru = slots[ops[2].value.toIndex().?].?.vec_val;
            const elem_ty = passthru.elem_ty;
            const elem_data = ec.mod.types.get(elem_ty).?;
            const elem_tl = layout_mod.layoutOf(ec.target, &ec.mod.types, elem_ty) catch {
                return .{ .unsupported = "vload.masked element has no static layout" };
            };
            const elem_size: usize = @intCast(elem_tl.size);
            const access_align: u32 = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null)
                extra.mem_attrs.align_bytes.?
            else
                1;

            const lanes = try ec.allocVecLanes(mask.lanes.len);
            var checked_base_align = false;
            for (mask.lanes, passthru.lanes, 0..) |m, pt, i| {
                if (!m.bool_val) {
                    lanes[i] = pt;
                    continue;
                }
                const lane_ptr = ec.mem.ptrAdd(base, @intCast(i * elem_size));
                var elem_buf: [16]u8 = undefined;
                switch (ec.mem.readBytes(lane_ptr, elem_buf[0..elem_size], 1)) {
                    .ok => |tag| {
                        if (!checked_base_align) {
                            checked_base_align = true;
                            if (access_align > 1 and base.addr % access_align != 0) {
                                return .{ .memory_violation = .misaligned_access };
                            }
                        }
                        switch (value_mod.decodeScalarBytes(elem_data, ec.target, elem_buf[0..elem_size], tag)) {
                            .ok => |rv| lanes[i] = rv,
                            .violation => |mv| return .{ .memory_violation = mv },
                            .unsupported => |msg| return .{ .unsupported = msg },
                        }
                    },
                    .violation => |mv| return .{ .memory_violation = mv },
                }
            }
            slots[results[0].toIndex().?] = .{ .vec_val = .{ .elem_ty = elem_ty, .lanes = lanes } };
            return .next;
        },

        .vstore_masked => {
            const base = slots[ops[0].value.toIndex().?].?.ptr_val;
            const val_vec = slots[ops[1].value.toIndex().?].?.vec_val;
            const mask = slots[ops[2].value.toIndex().?].?.vec_val;
            const elem_tl = layout_mod.layoutOf(ec.target, &ec.mod.types, val_vec.elem_ty) catch {
                return .{ .unsupported = "vstore.masked element has no static layout" };
            };
            const elem_size: usize = @intCast(elem_tl.size);
            const access_align: u32 = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null)
                extra.mem_attrs.align_bytes.?
            else
                1;

            var checked_base_align = false;
            for (mask.lanes, val_vec.lanes, 0..) |m, v_lane, i| {
                if (!m.bool_val) continue;
                const lane_ptr = ec.mem.ptrAdd(base, @intCast(i * elem_size));
                if (!checked_base_align) {
                    checked_base_align = true;
                    switch (try ec.mem.writeBytes(lane_ptr, &.{}, 1, null)) {
                        .ok => {},
                        .violation => |mv| return .{ .memory_violation = mv },
                    }
                    if (access_align > 1 and base.addr % access_align != 0) {
                        return .{ .memory_violation = .misaligned_access };
                    }
                }
                var elem_buf: [16]u8 = undefined;
                var ltag: ?memory_mod.StoredPtrTag = null;
                const llen = value_mod.encodeScalarBytes(v_lane, ec.target, &elem_buf, &ltag) catch {
                    return .{ .unsupported = "vstore.masked element unsupported" };
                };
                switch (try ec.mem.writeBytes(lane_ptr, elem_buf[0..llen], 1, ltag)) {
                    .ok => {},
                    .violation => |mv| return .{ .memory_violation = mv },
                }
            }
            return .next;
        },

        .gather => {
            const base = slots[ops[0].value.toIndex().?].?.ptr_val;
            const offsets = slots[ops[1].value.toIndex().?].?.vec_val;
            const mask = slots[ops[2].value.toIndex().?].?.vec_val;
            const passthru = slots[ops[3].value.toIndex().?].?.vec_val;
            const elem_ty = passthru.elem_ty;
            const elem_data = ec.mod.types.get(elem_ty).?;
            const elem_tl = layout_mod.layoutOf(ec.target, &ec.mod.types, elem_ty) catch {
                return .{ .unsupported = "gather element has no static layout" };
            };
            const elem_size: usize = @intCast(elem_tl.size);
            const access_align: u32 = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null)
                extra.mem_attrs.align_bytes.?
            else
                1;

            const lanes = try ec.allocVecLanes(mask.lanes.len);
            for (mask.lanes, offsets.lanes, passthru.lanes, 0..) |m, off_val, pt, i| {
                if (!m.bool_val) {
                    lanes[i] = pt;
                    continue;
                }
                const disp = signExtendToI64(off_val, ec.target.pointer_bits);
                const lane_ptr = ec.mem.ptrAdd(base, disp);
                var elem_buf: [16]u8 = undefined;
                switch (ec.mem.readBytes(lane_ptr, elem_buf[0..elem_size], access_align)) {
                    .ok => |tag| switch (value_mod.decodeScalarBytes(elem_data, ec.target, elem_buf[0..elem_size], tag)) {
                        .ok => |rv| lanes[i] = rv,
                        .violation => |mv| return .{ .memory_violation = mv },
                        .unsupported => |msg| return .{ .unsupported = msg },
                    },
                    .violation => |mv| return .{ .memory_violation = mv },
                }
            }
            slots[results[0].toIndex().?] = .{ .vec_val = .{ .elem_ty = elem_ty, .lanes = lanes } };
            return .next;
        },

        .atomic_load => {
            if (extra != .atomic_attrs or extra.atomic_attrs.scope != .system) {
                return .{ .unsupported = "unsupported atomic scope" };
            }
            const p = slots[ops[0].value.toIndex().?].?.ptr_val;
            const elem_size = atomicElemBytes(ec.mod.types.get(inst.ty) orelse .void) orelse {
                return .{ .unsupported = "unsupported atomic load width" };
            };
            const align_bytes = extra.atomic_attrs.align_bytes orelse elem_size;
            var buf: [8]u8 = undefined;
            switch (ec.mem.readBytes(p, buf[0..elem_size], align_bytes)) {
                .ok => |tag| {
                    switch (try decodeAnyFromBytes(ec, inst.ty, buf[0..elem_size], tag)) {
                        .ok => |rv| slots[results[0].toIndex().?] = rv,
                        .violation => |mv| return .{ .memory_violation = mv },
                        .unsupported => |msg| return .{ .unsupported = msg },
                    }
                },
                .violation => |mv| return .{ .memory_violation = mv },
            }
            return .next;
        },

        .atomic_store => {
            if (extra != .atomic_attrs or extra.atomic_attrs.scope != .system) {
                return .{ .unsupported = "unsupported atomic scope" };
            }
            const p = slots[ops[0].value.toIndex().?].?.ptr_val;
            const val = slots[ops[1].value.toIndex().?].?;
            const val_ty = func.values.items[ops[1].value.toIndex().?].ty;
            const elem_size = atomicElemBytes(ec.mod.types.get(val_ty) orelse .void) orelse {
                return .{ .unsupported = "unsupported atomic store width" };
            };
            const align_bytes = extra.atomic_attrs.align_bytes orelse elem_size;
            var buf: [8]u8 = undefined;
            var tag: ?memory_mod.StoredPtrTag = null;
            const len = encodeAnyToBytes(val, ec.target, &buf, &tag) catch {
                return .{ .unsupported = "unsupported atomic store value" };
            };
            switch (try ec.mem.writeBytes(p, buf[0..len], align_bytes, tag)) {
                .ok => {},
                .violation => |mv| return .{ .memory_violation = mv },
            }
            return .next;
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
            if (extra != .atomic_attrs or extra.atomic_attrs.scope != .system) {
                return .{ .unsupported = "unsupported atomic scope" };
            }
            const p = slots[ops[0].value.toIndex().?].?.ptr_val;
            const rhs_rv = slots[ops[1].value.toIndex().?].?;
            const val_ty = func.values.items[ops[1].value.toIndex().?].ty;
            const elem_size = atomicElemBytes(ec.mod.types.get(val_ty) orelse .void) orelse {
                return .{ .unsupported = "unsupported atomic RMW width" };
            };
            const align_bytes = extra.atomic_attrs.align_bytes orelse elem_size;

            var buf: [8]u8 = undefined;
            var old_rv: RuntimeValue = undefined;
            switch (ec.mem.readBytes(p, buf[0..elem_size], align_bytes)) {
                .ok => |tag| {
                    switch (try decodeAnyFromBytes(ec, val_ty, buf[0..elem_size], tag)) {
                        .ok => |rv| old_rv = rv,
                        .violation => |mv| return .{ .memory_violation = mv },
                        .unsupported => |msg| return .{ .unsupported = msg },
                    }
                },
                .violation => |mv| return .{ .memory_violation = mv },
            }

            const new_rv = evalAtomicRmw(op, old_rv, rhs_rv);
            var wbuf: [8]u8 = undefined;
            var wtag: ?memory_mod.StoredPtrTag = null;
            const wlen = encodeAnyToBytes(new_rv, ec.target, &wbuf, &wtag) catch unreachable;
            switch (try ec.mem.writeBytes(p, wbuf[0..wlen], align_bytes, wtag)) {
                .ok => {},
                .violation => |mv| return .{ .memory_violation = mv },
            }
            slots[results[0].toIndex().?] = old_rv;
            return .next;
        },

        .atomic_cmpxchg, .atomic_cmpxchg_weak => {
            if (extra != .atomic_attrs or extra.atomic_attrs.scope != .system) {
                return .{ .unsupported = "unsupported atomic scope" };
            }
            const p = slots[ops[0].value.toIndex().?].?.ptr_val;
            const exp_rv = slots[ops[1].value.toIndex().?].?;
            const des_rv = slots[ops[2].value.toIndex().?].?;
            const val_ty = func.values.items[ops[1].value.toIndex().?].ty;
            const elem_size = atomicElemBytes(ec.mod.types.get(val_ty) orelse .void) orelse {
                return .{ .unsupported = "unsupported atomic cmpxchg width" };
            };
            const align_bytes = extra.atomic_attrs.align_bytes orelse elem_size;

            var buf: [8]u8 = undefined;
            var obs_rv: RuntimeValue = undefined;
            switch (ec.mem.readBytes(p, buf[0..elem_size], align_bytes)) {
                .ok => |tag| {
                    switch (try decodeAnyFromBytes(ec, val_ty, buf[0..elem_size], tag)) {
                        .ok => |rv| obs_rv = rv,
                        .violation => |mv| return .{ .memory_violation = mv },
                        .unsupported => |msg| return .{ .unsupported = msg },
                    }
                },
                .violation => |mv| return .{ .memory_violation = mv },
            }

            const matched = zeroExtendToU64(obs_rv) == zeroExtendToU64(exp_rv);
            if (matched) {
                var wbuf: [8]u8 = undefined;
                var wtag: ?memory_mod.StoredPtrTag = null;
                const wlen = encodeAnyToBytes(des_rv, ec.target, &wbuf, &wtag) catch unreachable;
                switch (try ec.mem.writeBytes(p, wbuf[0..wlen], align_bytes, wtag)) {
                    .ok => {},
                    .violation => |mv| return .{ .memory_violation = mv },
                }
            }
            slots[results[0].toIndex().?] = obs_rv;
            slots[results[1].toIndex().?] = .{ .bool_val = matched };
            return .next;
        },

        .fence => {
            if (extra != .atomic_attrs or extra.atomic_attrs.scope != .system) {
                return .{ .unsupported = "unsupported fence scope" };
            }
            return .next;
        },

        .scatter => {
            const base = slots[ops[0].value.toIndex().?].?.ptr_val;
            const offsets = slots[ops[1].value.toIndex().?].?.vec_val;
            const val_vec = slots[ops[2].value.toIndex().?].?.vec_val;
            const mask = slots[ops[3].value.toIndex().?].?.vec_val;
            const access_align: u32 = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null)
                extra.mem_attrs.align_bytes.?
            else
                1;

            // Ascending lane order 0..N-1 per HIR §8.
            for (mask.lanes, offsets.lanes, val_vec.lanes) |m, off_val, v_lane| {
                if (!m.bool_val) continue;
                const disp = signExtendToI64(off_val, ec.target.pointer_bits);
                const lane_ptr = ec.mem.ptrAdd(base, disp);
                var elem_buf: [16]u8 = undefined;
                var ltag: ?memory_mod.StoredPtrTag = null;
                const llen = value_mod.encodeScalarBytes(v_lane, ec.target, &elem_buf, &ltag) catch {
                    return .{ .unsupported = "scatter element unsupported" };
                };
                switch (try ec.mem.writeBytes(lane_ptr, elem_buf[0..llen], access_align, ltag)) {
                    .ok => {},
                    .violation => |mv| return .{ .memory_violation = mv },
                }
            }
            return .next;
        },
    }
}

fn atomicElemBytes(td: types.TypeData) ?u32 {
    return switch (td) {
        .i8 => 1,
        .i16 => 2,
        .i32 => 4,
        .i64 => 8,
        else => null,
    };
}

fn evalAtomicRmw(op: opcodes.Opcode, old_rv: RuntimeValue, rhs_rv: RuntimeValue) RuntimeValue {
    const u_old = zeroExtendToU64(old_rv);
    const u_rhs = zeroExtendToU64(rhs_rv);
    const s_old = signExtendToI64(old_rv, 64);
    const s_rhs = signExtendToI64(rhs_rv, 64);

    return switch (old_rv) {
        .i8_val => .{ .i8_val = blk: {
            const a: u8 = @truncate(u_old);
            const b: u8 = @truncate(u_rhs);
            const sa: i8 = @truncate(s_old);
            const sb: i8 = @truncate(s_rhs);
            break :blk switch (op) {
                .atomic_rmw_xchg => b,
                .atomic_rmw_add => a +% b,
                .atomic_rmw_sub => a -% b,
                .atomic_rmw_and => a & b,
                .atomic_rmw_or => a | b,
                .atomic_rmw_xor => a ^ b,
                .atomic_rmw_min_s => @bitCast(@min(sa, sb)),
                .atomic_rmw_min_u => @min(a, b),
                .atomic_rmw_max_s => @bitCast(@max(sa, sb)),
                .atomic_rmw_max_u => @max(a, b),
                else => unreachable,
            };
        } },
        .i16_val => .{ .i16_val = blk: {
            const a: u16 = @truncate(u_old);
            const b: u16 = @truncate(u_rhs);
            const sa: i16 = @truncate(s_old);
            const sb: i16 = @truncate(s_rhs);
            break :blk switch (op) {
                .atomic_rmw_xchg => b,
                .atomic_rmw_add => a +% b,
                .atomic_rmw_sub => a -% b,
                .atomic_rmw_and => a & b,
                .atomic_rmw_or => a | b,
                .atomic_rmw_xor => a ^ b,
                .atomic_rmw_min_s => @bitCast(@min(sa, sb)),
                .atomic_rmw_min_u => @min(a, b),
                .atomic_rmw_max_s => @bitCast(@max(sa, sb)),
                .atomic_rmw_max_u => @max(a, b),
                else => unreachable,
            };
        } },
        .i32_val => .{ .i32_val = blk: {
            const a: u32 = @truncate(u_old);
            const b: u32 = @truncate(u_rhs);
            const sa: i32 = @truncate(s_old);
            const sb: i32 = @truncate(s_rhs);
            break :blk switch (op) {
                .atomic_rmw_xchg => b,
                .atomic_rmw_add => a +% b,
                .atomic_rmw_sub => a -% b,
                .atomic_rmw_and => a & b,
                .atomic_rmw_or => a | b,
                .atomic_rmw_xor => a ^ b,
                .atomic_rmw_min_s => @bitCast(@min(sa, sb)),
                .atomic_rmw_min_u => @min(a, b),
                .atomic_rmw_max_s => @bitCast(@max(sa, sb)),
                .atomic_rmw_max_u => @max(a, b),
                else => unreachable,
            };
        } },
        .i64_val => .{ .i64_val = switch (op) {
            .atomic_rmw_xchg => u_rhs,
            .atomic_rmw_add => u_old +% u_rhs,
            .atomic_rmw_sub => u_old -% u_rhs,
            .atomic_rmw_and => u_old & u_rhs,
            .atomic_rmw_or => u_old | u_rhs,
            .atomic_rmw_xor => u_old ^ u_rhs,
            .atomic_rmw_min_s => @bitCast(@min(s_old, s_rhs)),
            .atomic_rmw_min_u => @min(u_old, u_rhs),
            .atomic_rmw_max_s => @bitCast(@max(s_old, s_rhs)),
            .atomic_rmw_max_u => @max(u_old, u_rhs),
            else => unreachable,
        } },
        else => unreachable,
    };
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
        .vec_arena = std.heap.ArenaAllocator.init(allocator),
        .mod = mod,
        .target = target,
        .mem = memory_mod.AbstractMemory.init(allocator, target.pointer_bits, opts.max_memory_bytes),
        .global_allocs = global_allocs,
        .host_imports = opts.host_imports,
        .max_steps = opts.max_steps orelse mod.ctx.limits.max_interp_steps,
        .max_call_depth = opts.max_call_depth,
    };
    defer ec.mem.deinit();
    errdefer ec.vec_arena.deinit();

    if (try initializeGlobals(&ec)) |early_status| {
        return .{
            .allocator = allocator,
            .vec_arena = ec.vec_arena,
            .status = early_status,
            .steps_executed = ec.steps,
        };
    }

    const status = try invokeCallee(&ec, target_func_idx.?, args, 0);
    return .{
        .allocator = allocator,
        .vec_arena = ec.vec_arena,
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

test "interpreter executes V01 fixed vectors, masks, shuffles, strict FP reductions, and masked/gather/scatter memory" {
    const src =
        \\hir 0.1
        \\module @vec_v01
        \\requires [simd]
        \\
        \\func @vec_arith_and_select(%idx: i32) -> (i32, i32, bool) {
        \\entry:
        \\    %v0 = splat.vec<4, i32> 10
        \\    %v1 = insertlane %v0, 25, 1
        \\    %v2 = insertlane %v1, 2147483647, 2
        \\    %one = splat.vec<4, i32> 1
        \\    %sum, %ovf = add.checked.s %v2, %one
        \\    %r0 = extractlane %sum, 1
        \\    %f2 = extractlane %ovf, 2
        \\    %mask = splat.vec<4, bool> false
        \\    %m1 = insertlane %mask, true, 1
        \\    %sel = vselect %m1, %v1, %one
        \\    %r1 = extractlane %sel, %idx
        \\    ret %r0, %r1, %f2
        \\}
        \\
        \\func @vec_bad_lane(%idx: i32) -> i32 {
        \\entry:
        \\    %v = splat.vec<4, i32> 7
        \\    %r = extractlane %v, %idx
        \\    ret %r
        \\}
        \\
        \\func @vec_shuffle_and_bitcast() -> (i32, i32, i32) {
        \\entry:
        \\    %a0 = splat.vec<4, i8> 0
        \\    %a1 = insertlane %a0, 120, 0
        \\    %a2 = insertlane %a1, 86, 1
        \\    %a3 = insertlane %a2, 52, 2
        \\    %a4 = insertlane %a3, 18, 3
        \\    %bc = bitcast.i32 %a4
        \\    %x0 = splat.vec<4, i32> 1
        \\    %x1 = insertlane %x0, 2, 1
        \\    %y0 = splat.vec<4, i32> 10
        \\    %y1 = insertlane %y0, 20, 3
        \\    %sh = shuffle %x1, %y1, [0, 1, 4, 7, 1, 0]
        \\    %s_sum = reduce.add %sh
        \\    %s_min = reduce.min.s %sh
        \\    ret %bc, %s_sum, %s_min
        \\}
        \\
        \\func @vec_strict_fp_reduce(%a: f64, %b: f64, %c: f64) -> (f64, f64) {
        \\entry:
        \\    %z0 = splat.vec<3, f64> %a
        \\    %z1 = insertlane %z0, %b, 1
        \\    %z2 = insertlane %z1, %c, 2
        \\    %s_left = reduce.fadd %z2
        \\    %m_left = reduce.fmin %z2
        \\    ret %s_left, %m_left
        \\}
        \\
        \\func @vec_mem_and_masked() -> (i32, i32, i32, i32) {
        \\entry:
        \\    %nullp = const.ptr<host> null
        \\    %all_off = splat.vec<4, bool> false
        \\    %pt = splat.vec<4, i32> 99
        \\    %ignored = vload.masked.vec<4, i32> %nullp, %all_off, %pt [align(16)]
        \\    vstore.masked %nullp, %ignored, %all_off [align(16)]
        \\    %buf = stackalloc.i32 4 [align(16)]
        \\    %p0 = splat.vec<4, i32> 10
        \\    %p1 = insertlane %p0, 20, 1
        \\    %p2 = insertlane %p1, 30, 2
        \\    %p3 = insertlane %p2, 40, 3
        \\    store %buf, %p3 [align(16)]
        \\    %loaded = load.vec<4, i32> %buf [align(16)]
        \\    %newv = splat.vec<4, i32> 77
        \\    %m0 = insertlane %all_off, true, 1
        \\    %m1 = insertlane %m0, true, 3
        \\    vstore.masked %buf, %newv, %m1 [align(16)]
        \\    %after = vload.masked.vec<4, i32> %buf, %m1, %loaded [align(16)]
        \\    %r0 = extractlane %after, 0
        \\    %r1 = extractlane %after, 1
        \\    %r2 = extractlane %after, 2
        \\    %r3 = extractlane %after, 3
        \\    ret %r0, %r1, %r2, %r3
        \\}
        \\
        \\func @vec_gather_scatter() -> (i32, i32, bool, bool) {
        \\entry:
        \\    %arr = stackalloc.i32 4 [align(16)]
        \\    %zero4 = splat.vec<4, i32> 0
        \\    store %arr, %zero4 [align(16)]
        \\    %mid = ptrindex.i32 %arr, 1
        \\    %offs0 = splat.vec<4, isize> 0
        \\    %offs1 = insertlane %offs0, -4, 0
        \\    %offs2 = insertlane %offs1, 0, 1
        \\    %offs3 = insertlane %offs2, 0, 2
        \\    %offs4 = insertlane %offs3, 8, 3
        \\    %vals0 = splat.vec<4, i32> 111
        \\    %vals1 = insertlane %vals0, 222, 1
        \\    %vals2 = insertlane %vals1, 333, 2
        \\    %vals3 = insertlane %vals2, 444, 3
        \\    %mask0 = splat.vec<4, bool> true
        \\    scatter %mid, %offs4, %vals3, %mask0 [align(4)]
        \\    %g = gather.vec<4, i32> %mid, %offs4, %mask0, %zero4 [align(4)]
        \\    %gf = sitofp.vec<4, f32> %g
        \\    %fzero = splat.vec<4, f32> 200.0
        \\    %cmp = fcmp.ogt %gf, %fzero
        \\    %any_gt = reduce.any %cmp
        \\    %all_gt = reduce.all %cmp
        \\    %g0 = extractlane %g, 0
        \\    %g1 = extractlane %g, 1
        \\    ret %g0, %g1, %any_gt, %all_gt
        \\}
    ;

    var o1 = try evalSrc(src, "vec_arith_and_select", &.{.{ .i32_val = 2 }}, .{ .target = target_mod.Target.aarch64_linux });
    defer o1.deinit();
    try std.testing.expectEqual(@as(u32, 26), o1.status.returned[0].i32_val);
    try std.testing.expectEqual(@as(u32, 1), o1.status.returned[1].i32_val);
    try std.testing.expect(o1.status.returned[2].bool_val);

    // Negative signed i32 index becomes unsigned u32 >= 4 -> traps invalid_lane.
    var o_bad = try evalSrc(src, "vec_bad_lane", &.{.{ .i32_val = @bitCast(@as(i32, -1)) }}, .{});
    defer o_bad.deinit();
    try std.testing.expectEqualStrings("invalid_lane", o_bad.status.trapped);

    var o_sh = try evalSrc(src, "vec_shuffle_and_bitcast", &.{}, .{ .target = target_mod.Target.x86_64_linux });
    defer o_sh.deinit();
    try std.testing.expectEqual(@as(u32, 0x1234_5678), o_sh.status.returned[0].i32_val);
    try std.testing.expectEqual(@as(u32, 36), o_sh.status.returned[1].i32_val);
    try std.testing.expectEqual(@as(u32, 1), o_sh.status.returned[2].i32_val);

    // Non-associative strict left-fold FP reduction: ((1e16 + (-1e16)) + 1.0) == 1.0.
    var o_fp = try evalSrc(src, "vec_strict_fp_reduce", &.{
        .{ .f64_bits = @bitCast(@as(f64, 1.0e16)) },
        .{ .f64_bits = @bitCast(@as(f64, -1.0e16)) },
        .{ .f64_bits = @bitCast(@as(f64, 1.0)) },
    }, .{});
    defer o_fp.deinit();
    try std.testing.expectEqual(@as(f64, 1.0), @as(f64, @bitCast(o_fp.status.returned[0].f64_bits)));
    try std.testing.expectEqual(@as(f64, -1.0e16), @as(f64, @bitCast(o_fp.status.returned[1].f64_bits)));

    // -0.0 preservation in strict left fold: ((-0.0) + (-0.0)) + (-0.0) == -0.0.
    const neg_zero_bits: u64 = 0x8000_0000_0000_0000;
    var o_nz = try evalSrc(src, "vec_strict_fp_reduce", &.{
        .{ .f64_bits = neg_zero_bits },
        .{ .f64_bits = neg_zero_bits },
        .{ .f64_bits = neg_zero_bits },
    }, .{});
    defer o_nz.deinit();
    try std.testing.expectEqual(neg_zero_bits, o_nz.status.returned[0].f64_bits);

    var o_mem = try evalSrc(src, "vec_mem_and_masked", &.{}, .{});
    defer o_mem.deinit();
    try std.testing.expectEqual(@as(u32, 10), o_mem.status.returned[0].i32_val);
    try std.testing.expectEqual(@as(u32, 77), o_mem.status.returned[1].i32_val);
    try std.testing.expectEqual(@as(u32, 30), o_mem.status.returned[2].i32_val);
    try std.testing.expectEqual(@as(u32, 77), o_mem.status.returned[3].i32_val);

    // Overlapping active scatter lanes 1 and 2 write in ascending order (lane 2 wins: 333).
    var o_gs = try evalSrc(src, "vec_gather_scatter", &.{}, .{});
    defer o_gs.deinit();
    try std.testing.expectEqual(@as(u32, 111), o_gs.status.returned[0].i32_val);
    try std.testing.expectEqual(@as(u32, 333), o_gs.status.returned[1].i32_val);
    try std.testing.expect(o_gs.status.returned[2].bool_val);
    try std.testing.expect(!o_gs.status.returned[3].bool_val);
}

test "interpreter V03 i128, f16, bf16, fpconvert, strict f64 FMA, and f128 rejection" {
    const src =
        \\hir 0.1
        \\module @v03_interp requires [simd]
        \\
        \\func @i128_ops(%a: i128, %b: i128) -> (i128, i128, i128, bool, i32, i32) {
        \\entry:
        \\    %sum = add %a, %b
        \\    %diff = sub %a, %b
        \\    %prod = mul %a, %b
        \\    %cmp = icmp.sgt %a, %b
        \\    %lz = clz %a
        \\    %tz = ctz %b
        \\    %lz32 = trunc.i32 %lz
        \\    %tz32 = trunc.i32 %tz
        \\    ret %sum, %diff, %prod, %cmp, %lz32, %tz32
        \\}
        \\
        \\func @i128_trap_div(%a: i128, %b: i128) -> i128 {
        \\entry:
        \\    %q = sdiv %a, %b
        \\    ret %q
        \\}
        \\
        \\func @half_and_bf16(%hb: i16, %bfb: i16) -> (i16, i16, f64, i16) {
        \\entry:
        \\    %h = bitcast.f16 %hb
        \\    %bf = bitcast.bf16 %bfb
        \\    %h2 = fadd %h, %h
        \\    %h_to_bf = fpconvert.bf16 %h2
        \\    %bf_to_h = fpconvert.f16 %bf
        \\    %h64 = fpext.f64 %bf_to_h
        \\    %vec4 = splat.vec<4, f16> %h
        \\    %vec4_bf = fpconvert.vec<4, bf16> %vec4
        \\    %v0 = extractlane %vec4_bf, 0
        \\    %o0 = bitcast.i16 %h_to_bf
        \\    %o1 = bitcast.i16 %bf_to_h
        \\    %o2 = bitcast.i16 %v0
        \\    ret %o0, %o1, %h64, %o2
        \\}
        \\
        \\func @strict_f64_fma_cancel(%x: f64, %y: f64, %z: f64) -> (f64, f64) {
        \\entry:
        \\    %f = fma %x, %y, %z
        \\    %r = froundeven %f
        \\    ret %f, %r
        \\}
        \\
        \\func @reserved_f128() -> void {
        \\entry:
        \\    %p = stackalloc.f128 1 [align(16)]
        \\    memset %p, 0, 16
        \\    %v = load.f128 %p [align(16)]
        \\    ret
        \\}
    ;

    // 1. i128 128-bit arithmetic, signed compare, and bit-count checks across 64-bit boundary.
    const a128: u128 = (@as(u128, 1) << 64) + 5;
    const b128: u128 = (@as(u128, 1) << 64) - 2; // 2^64 - 2
    var oi = try evalSrc(src, "i128_ops", &.{
        .{ .i128_val = a128 },
        .{ .i128_val = b128 },
    }, .{});
    defer oi.deinit();
    try std.testing.expectEqual(a128 +% b128, oi.status.returned[0].i128_val);
    try std.testing.expectEqual(@as(u128, 7), oi.status.returned[1].i128_val);
    try std.testing.expectEqual(a128 *% b128, oi.status.returned[2].i128_val);
    try std.testing.expect(oi.status.returned[3].bool_val);
    try std.testing.expectEqual(@as(u32, 63), oi.status.returned[4].i32_val);
    try std.testing.expectEqual(@as(u32, 1), oi.status.returned[5].i32_val);

    // Signed i128 MIN / -1 traps cleanly.
    const min_i128: u128 = @bitCast(@as(i128, std.math.minInt(i128)));
    const neg_one_128: u128 = @bitCast(@as(i128, -1));
    var o_div = try evalSrc(src, "i128_trap_div", &.{
        .{ .i128_val = min_i128 },
        .{ .i128_val = neg_one_128 },
    }, .{});
    defer o_div.deinit();
    try std.testing.expectEqualStrings("integer_overflow", o_div.status.trapped);

    // 2. f16/bf16 scalar + vector fpconvert & fadd.
    var oh = try evalSrc(src, "half_and_bf16", &.{
        .{ .i16_val = 0x3c00 }, // f16 1.0 -> 2.0 (0x4000) -> bf16 2.0 (0x4000)
        .{ .i16_val = 0xbfc0 }, // bf16 -1.5 -> f16 -1.5 (0xbe00) -> f64 -1.5
    }, .{});
    defer oh.deinit();
    try std.testing.expectEqual(@as(u16, 0x4000), oh.status.returned[0].i16_val);
    try std.testing.expectEqual(@as(u16, 0xbe00), oh.status.returned[1].i16_val);
    try std.testing.expectEqual(@as(f64, -1.5), @as(f64, @bitCast(oh.status.returned[2].f64_bits)));
    try std.testing.expectEqual(@as(u16, 0x3f80), oh.status.returned[3].i16_val);

    // 3. Single-rounding f64 FMA cancellation test:
    // (1.0 + 2^-30) * (1.0 - 2^-30) + (-1.0) = -2^-60 (would lose precision / cancel to 0 if split into fmul+fadd!)
    const px: f64 = 1.0 + std.math.ldexp(@as(f64, 1.0), -30);
    const py: f64 = 1.0 - std.math.ldexp(@as(f64, 1.0), -30);
    var ofma = try evalSrc(src, "strict_f64_fma_cancel", &.{
        .{ .f64_bits = @bitCast(px) },
        .{ .f64_bits = @bitCast(py) },
        .{ .f64_bits = @bitCast(@as(f64, -1.0)) },
    }, .{});
    defer ofma.deinit();
    try std.testing.expectEqual(-std.math.ldexp(@as(f64, 1.0), -60), @as(f64, @bitCast(ofma.status.returned[0].f64_bits)));
    try std.testing.expectEqual(@as(u64, 0x8000_0000_0000_0000), ofma.status.returned[1].f64_bits);

    // 4. Reserved f128 cleanly returns .unsupported.
    var o128 = try evalSrc(src, "reserved_f128", &.{}, .{});
    defer o128.deinit();
    try std.testing.expect(o128.status == .unsupported);
}

test "M05-V04 interpreter executes atomic load, store, RMW, cmpxchg, fence, and traps unaligned access" {
    const src =
        \\hir 0.1
        \\module @atomics_interp
        \\requires [atomics]
        \\
        \\func @test_i32(%init: i32, %neg: i32) -> (i32, i32, i32, bool, bool) {
        \\entry:
        \\    %p = stackalloc.i32 1 [align(4)]
        \\    %c5 = const.i32 5
        \\    %c1 = const.i32 1
        \\    %c999 = const.i32 999
        \\    %c77 = const.i32 77
        \\    %c42 = const.i32 42
        \\    atomic.store %p, %init [order(release), align(4)]
        \\    %r0 = atomic.rmw.add %p, %c5 [order(acq_rel), align(4)]
        \\    %r1 = atomic.rmw.min.s %p, %neg [order(seq_cst), align(4)]
        \\    %r2 = atomic.rmw.max.u %p, %c1 [order(relaxed), align(4)]
        \\    %obs0, %ok0 = atomic.cmpxchg %p, %c999, %c77 [success(acq_rel), failure(acquire), align(4)]
        \\    %obs1, %ok1 = atomic.cmpxchg.weak %p, %neg, %c42 [success(seq_cst), failure(seq_cst), align(4)]
        \\    fence [order(seq_cst)]
        \\    %fin = atomic.load.i32 %p [order(acquire), align(4)]
        \\    ret %r0, %r1, %fin, %ok0, %ok1
        \\}
        \\
        \\func @test_i8_mask() -> (i8, i8) {
        \\entry:
        \\    %p = stackalloc.i8 1 [align(1)]
        \\    %ff = const.i8 255
        \\    %c0f = const.i8 15
        \\    %c1 = const.i8 1
        \\    atomic.store %p, %ff [order(seq_cst), align(1)]
        \\    %a0 = atomic.rmw.and %p, %c0f [order(acq_rel), align(1)]
        \\    %a1 = atomic.rmw.xor %p, %c1 [order(relaxed), align(1)]
        \\    %fin = atomic.load.i8 %p [order(acquire), align(1)]
        \\    ret %a0, %fin
        \\}
        \\
        \\func @unaligned_atomic() -> i64 {
        \\entry:
        \\    %buf = stackalloc.i8 16 [align(8)]
        \\    %odd = ptradd %buf, 1
        \\    %v = atomic.load.i64 %odd [order(acquire), align(8)]
        \\    ret %v
        \\}
    ;

    var o1 = try evalSrc(src, "test_i32", &.{
        .{ .i32_val = 10 },
        .{ .i32_val = @bitCast(@as(i32, -3)) },
    }, .{});
    defer o1.deinit();
    try std.testing.expectEqual(@as(u32, 10), o1.status.returned[0].i32_val);
    try std.testing.expectEqual(@as(u32, 15), o1.status.returned[1].i32_val);
    try std.testing.expectEqual(@as(u32, 42), o1.status.returned[2].i32_val);
    try std.testing.expect(!o1.status.returned[3].bool_val);
    try std.testing.expect(o1.status.returned[4].bool_val);

    var o2 = try evalSrc(src, "test_i8_mask", &.{}, .{});
    defer o2.deinit();
    try std.testing.expectEqual(@as(u8, 255), o2.status.returned[0].i8_val);
    try std.testing.expectEqual(@as(u8, 14), o2.status.returned[1].i8_val);

    var o3 = try evalSrc(src, "unaligned_atomic", &.{}, .{});
    defer o3.deinit();
    try std.testing.expect(o3.status == .memory_violation);
    try std.testing.expectEqual(memory_mod.MemoryViolation.misaligned_access, o3.status.memory_violation);
}
