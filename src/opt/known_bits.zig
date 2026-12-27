const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const value_mod = @import("../interp/value.zig");
const cfg_mod = @import("cfg.zig");
const analysis_mod = @import("analysis_manager.zig");
const budget_mod = @import("budget.zig");
const fold_mod = @import("fold.zig");
const addr_fold = @import("../target/addr_fold.zig");

pub fn widthMask(width: u8) u64 {
    if (width == 0) return 0;
    if (width >= 64) return std.math.maxInt(u64);
    return (@as(u64, 1) << @intCast(width)) - 1;
}

pub fn signBitMask(width: u8) u64 {
    if (width == 0) return 0;
    const clamped: u6 = @intCast(@min(@as(u8, 64), width) - 1);
    return @as(u64, 1) << clamped;
}

pub fn signExtendBits(raw: u64, width: u8) i64 {
    if (width == 0) return 0;
    const masked = raw & widthMask(width);
    if (width >= 64) return @bitCast(masked);
    const shift: u6 = @intCast(64 - width);
    return @as(i64, @bitCast(masked << shift)) >> shift;
}

pub fn signedMinForWidth(width: u8) i64 {
    if (width == 0) return 0;
    if (width >= 64) return std.math.minInt(i64);
    const shift: u6 = @intCast(width - 1);
    return -(@as(i64, 1) << shift);
}

pub fn signedMaxForWidth(width: u8) i64 {
    if (width == 0) return 0;
    if (width >= 64) return std.math.maxInt(i64);
    if (width == 1) return 0;
    const shift: u6 = @intCast(width - 1);
    return (@as(i64, 1) << shift) - 1;
}

pub fn bitWidthForType(mod: *const module_mod.Module, ty_id: ids.TypeId, pointer_bits: u16) ?u8 {
    const td = mod.types.get(ty_id) orelse return null;
    return switch (td) {
        .bool => 1,
        .i8 => 8,
        .i16 => 16,
        .i32 => 32,
        .i64 => 64,
        .isize => if (pointer_bits <= 64) @intCast(pointer_bits) else null,
        else => null,
    };
}

fn runtimeValueRawBits(rv: value_mod.RuntimeValue, width: u8) ?u64 {
    const raw: u64 = switch (rv) {
        .bool_val => |b| @intFromBool(b),
        .i8_val => |v| @as(u64, v),
        .i16_val => |v| @as(u64, v),
        .i32_val => |v| @as(u64, v),
        .i64_val => |v| v,
        .isize_val => |v| v,
        else => return null,
    };
    return raw & widthMask(width);
}

/// Bitwise lattice tracking known-zero and known-one bits over widths `1..64`.
/// Invariant: `(zeros & ones) == 0`, and all bits `>= width` are zero in both fields.
pub const KnownBits = struct {
    zeros: u64,
    ones: u64,
    width: u8,

    pub fn unknown(width: u8) KnownBits {
        return .{ .zeros = 0, .ones = 0, .width = width };
    }

    pub fn constant(width: u8, raw: u64) KnownBits {
        const m = widthMask(width);
        const v = raw & m;
        return .{
            .zeros = (~v) & m,
            .ones = v,
            .width = width,
        };
    }

    pub fn meet(a: KnownBits, b: KnownBits) KnownBits {
        std.debug.assert(a.width == b.width);
        const m = widthMask(a.width);
        return .{
            .zeros = (a.zeros & b.zeros) & m,
            .ones = (a.ones & b.ones) & m,
            .width = a.width,
        };
    }

    pub fn isConstant(self: KnownBits) ?u64 {
        const m = widthMask(self.width);
        if (((self.zeros | self.ones) & m) == m) {
            return self.ones & m;
        }
        return null;
    }

    pub fn isZero(self: KnownBits) bool {
        const m = widthMask(self.width);
        return (self.zeros & m) == m;
    }

    pub fn isNonZero(self: KnownBits) bool {
        const m = widthMask(self.width);
        return (self.ones & m) != 0;
    }

    pub fn isNegative(self: KnownBits) bool {
        return (self.ones & signBitMask(self.width)) != 0;
    }

    pub fn isNonNegative(self: KnownBits) bool {
        return (self.zeros & signBitMask(self.width)) != 0;
    }

    pub fn minUnsigned(self: KnownBits) u64 {
        return self.ones & widthMask(self.width);
    }

    pub fn maxUnsigned(self: KnownBits) u64 {
        return (~self.zeros) & widthMask(self.width);
    }
};

/// Closed unsigned and signed integer bounds for widths `1..64`.
pub const IntRange = struct {
    umin: u64,
    umax: u64,
    smin: i64,
    smax: i64,
    width: u8,

    pub fn full(width: u8) IntRange {
        return .{
            .umin = 0,
            .umax = widthMask(width),
            .smin = signedMinForWidth(width),
            .smax = signedMaxForWidth(width),
            .width = width,
        };
    }

    pub fn constant(width: u8, raw: u64) IntRange {
        const m = raw & widthMask(width);
        const s = signExtendBits(m, width);
        return .{
            .umin = m,
            .umax = m,
            .smin = s,
            .smax = s,
            .width = width,
        };
    }

    pub fn unionWith(a: IntRange, b: IntRange) IntRange {
        std.debug.assert(a.width == b.width);
        return .{
            .umin = @min(a.umin, b.umin),
            .umax = @max(a.umax, b.umax),
            .smin = @min(a.smin, b.smin),
            .smax = @max(a.smax, b.smax),
            .width = a.width,
        };
    }

    pub fn tightenWithKnownBits(self: *IntRange, kb: KnownBits) void {
        const w = self.width;
        const kb_umin = kb.minUnsigned();
        const kb_umax = kb.maxUnsigned();

        if (kb_umin > self.umin) self.umin = kb_umin;
        if (kb_umax < self.umax) self.umax = kb_umax;
        if (self.umin > self.umax) {
            self.umin = kb_umin;
            self.umax = kb_umax;
        }

        if (kb.isNonNegative()) {
            const s_lo: i64 = @intCast(self.umin);
            const max_pos = signedMaxForWidth(w);
            const s_hi: i64 = @intCast(@min(self.umax, @as(u64, @intCast(max_pos))));
            if (s_lo > self.smin) self.smin = s_lo;
            if (s_hi < self.smax) self.smax = s_hi;
            if (self.smin > self.smax) {
                self.smin = 0;
                self.smax = max_pos;
            }
        } else if (kb.isNegative()) {
            const kb_smin = signExtendBits(kb_umin, w);
            const kb_smax = signExtendBits(kb_umax, w);
            if (kb_smin > self.smin) self.smin = kb_smin;
            if (kb_smax < self.smax) self.smax = kb_smax;
            if (self.smin > self.smax) {
                self.smin = kb_smin;
                self.smax = kb_smax;
            }
        }
    }

    /// Extracts common leading bits shared by every value in `[umin, umax]` into `KnownBits`.
    pub fn extractCommonPrefixBits(self: IntRange, kb: *KnownBits) void {
        const w = self.width;
        if (w == 0) return;
        const m = widthMask(w);
        const diff = (self.umin ^ self.umax) & m;
        if (diff == 0) {
            kb.* = KnownBits.constant(w, self.umin);
            return;
        }
        const lz: u32 = @clz(diff);
        // Any bit strictly above `63 - lz` is identical across [umin, umax].
        if (lz > 64 - w) {
            const unknown_low_bits: u7 = @intCast(64 - lz);
            const prefix_mask = if (unknown_low_bits >= 64) @as(u64, 0) else (m & ~((@as(u64, 1) << @intCast(unknown_low_bits)) - 1));
            const new_ones = self.umin & prefix_mask;
            const new_zeros = (~self.umin) & prefix_mask;
            if ((new_ones & kb.zeros) == 0 and (new_zeros & kb.ones) == 0) {
                kb.ones |= new_ones;
                kb.zeros |= new_zeros;
            }
        }
    }

    /// Soundly decides an integer comparison `lhs <pred> rhs` if provably constant.
    pub fn proveIcmp(
        pred: opcodes.Opcode,
        ra: IntRange,
        rb: IntRange,
        ka: KnownBits,
        kb: KnownBits,
    ) ?bool {
        std.debug.assert(ra.width == rb.width);
        const m = widthMask(ra.width);

        // Bitwise contradiction proves `a != b` even when ranges overlap.
        const bits_disjoint = (((ka.zeros & kb.ones) | (ka.ones & kb.zeros)) & m) != 0;
        const both_const_eq = if (ka.isConstant()) |ca| if (kb.isConstant()) |cb| (ca == cb) else null else null;

        return switch (pred) {
            .icmp_eq => blk: {
                if (both_const_eq) |eq| break :blk eq;
                if (bits_disjoint or ra.umax < rb.umin or rb.umax < ra.umin or ra.smax < rb.smin or rb.smax < ra.smin) break :blk false;
                break :blk null;
            },
            .icmp_ne => blk: {
                if (both_const_eq) |eq| break :blk !eq;
                if (bits_disjoint or ra.umax < rb.umin or rb.umax < ra.umin or ra.smax < rb.smin or rb.smax < ra.smin) break :blk true;
                break :blk null;
            },
            .icmp_ult => blk: {
                if (ra.umax < rb.umin) break :blk true;
                if (ra.umin >= rb.umax) break :blk false;
                break :blk null;
            },
            .icmp_ule => blk: {
                if (ra.umax <= rb.umin) break :blk true;
                if (ra.umin > rb.umax) break :blk false;
                break :blk null;
            },
            .icmp_ugt => blk: {
                if (ra.umin > rb.umax) break :blk true;
                if (ra.umax <= rb.umin) break :blk false;
                break :blk null;
            },
            .icmp_uge => blk: {
                if (ra.umin >= rb.umax) break :blk true;
                if (ra.umax < rb.umin) break :blk false;
                break :blk null;
            },
            .icmp_slt => blk: {
                if (ra.smax < rb.smin) break :blk true;
                if (ra.smin >= rb.smax) break :blk false;
                break :blk null;
            },
            .icmp_sle => blk: {
                if (ra.smax <= rb.smin) break :blk true;
                if (ra.smin > rb.smax) break :blk false;
                break :blk null;
            },
            .icmp_sgt => blk: {
                if (ra.smin > rb.smax) break :blk true;
                if (ra.smax <= rb.smin) break :blk false;
                break :blk null;
            },
            .icmp_sge => blk: {
                if (ra.smin >= rb.smax) break :blk true;
                if (ra.smax < rb.smin) break :blk false;
                break :blk null;
            },
            else => null,
        };
    }
};

pub const FactPair = struct {
    kb: KnownBits,
    range: IntRange,
    valid: bool = false,

    pub fn unknownFor(width: u8) FactPair {
        return .{
            .kb = KnownBits.unknown(width),
            .range = IntRange.full(width),
            .valid = true,
        };
    }

    pub fn constantFor(width: u8, raw: u64) FactPair {
        return .{
            .kb = KnownBits.constant(width, raw),
            .range = IntRange.constant(width, raw),
            .valid = true,
        };
    }

    pub fn finalize(self: *FactPair) void {
        if (!self.valid) return;
        self.range.tightenWithKnownBits(self.kb);
        // A non-negative value is the same number read as unsigned.
        if (self.range.smin >= 0) {
            const lo = @max(self.range.umin, @as(u64, @intCast(self.range.smin)));
            const hi = @min(self.range.umax, @as(u64, @intCast(self.range.smax)));
            if (lo <= hi) {
                self.range.umin = lo;
                self.range.umax = hi;
            }
        }
        self.range.extractCommonPrefixBits(&self.kb);
        self.range.tightenWithKnownBits(self.kb);
    }

    pub fn join(a: FactPair, b: FactPair) FactPair {
        if (!a.valid) return b;
        if (!b.valid) return a;
        var out = FactPair{
            .kb = KnownBits.meet(a.kb, b.kb),
            .range = IntRange.unionWith(a.range, b.range),
            .valid = true,
        };
        out.finalize();
        return out;
    }
};

fn transferAddSub(is_sub: bool, a: FactPair, b: FactPair) FactPair {
    const w = a.kb.width;
    const m = widthMask(w);
    const lhs_min: u128 = a.kb.ones & m;
    const lhs_max: u128 = (~a.kb.zeros) & m;

    const rhs_min: u128 = if (is_sub) (b.kb.zeros & m) else (b.kb.ones & m);
    const rhs_max: u128 = if (is_sub) ((~b.kb.ones) & m) else ((~b.kb.zeros) & m);
    const carry_in: u128 = if (is_sub) 1 else 0;

    const sum_min = lhs_min + rhs_min + carry_in;
    const sum_max = lhs_max + rhs_max + carry_in;
    const carry_min = sum_min ^ lhs_min ^ rhs_min;
    const carry_max = sum_max ^ lhs_max ^ rhs_max;

    const lhs_known = (a.kb.zeros | a.kb.ones) & m;
    const rhs_known = (b.kb.zeros | b.kb.ones) & m;
    const known_carries: u64 = @truncate(~(carry_min ^ carry_max));
    const known_mask: u64 = (lhs_known & rhs_known & known_carries) & m;
    const sum_bits: u64 = @truncate(sum_min);

    var out_kb = KnownBits{
        .zeros = (~sum_bits) & known_mask,
        .ones = sum_bits & known_mask,
        .width = w,
    };
    _ = &out_kb;

    var out_range = IntRange.full(w);
    if (!is_sub) {
        const u_hi: u128 = @as(u128, a.range.umax) + @as(u128, b.range.umax);
        if (u_hi <= m) {
            out_range.umin = a.range.umin + b.range.umin;
            out_range.umax = @intCast(u_hi);
        }
        const s_lo: i128 = @as(i128, a.range.smin) + @as(i128, b.range.smin);
        const s_hi: i128 = @as(i128, a.range.smax) + @as(i128, b.range.smax);
        if (s_lo >= signedMinForWidth(w) and s_hi <= signedMaxForWidth(w)) {
            out_range.smin = @intCast(s_lo);
            out_range.smax = @intCast(s_hi);
        }
    } else {
        if (a.range.umin >= b.range.umax) {
            out_range.umin = a.range.umin - b.range.umax;
            out_range.umax = a.range.umax - b.range.umin;
        }
        const s_lo: i128 = @as(i128, a.range.smin) - @as(i128, b.range.smax);
        const s_hi: i128 = @as(i128, a.range.smax) - @as(i128, b.range.smin);
        if (s_lo >= signedMinForWidth(w) and s_hi <= signedMaxForWidth(w)) {
            out_range.smin = @intCast(s_lo);
            out_range.smax = @intCast(s_hi);
        }
    }

    var fp = FactPair{ .kb = out_kb, .range = out_range, .valid = true };
    fp.finalize();
    return fp;
}

/// Forward intraprocedural KnownBits and IntRange facts over one function's RPO.
pub const ValueFacts = struct {
    facts: []FactPair,

    pub fn deinit(self: *ValueFacts, allocator: std.mem.Allocator) void {
        allocator.free(self.facts);
    }

    pub fn get(self: *const ValueFacts, vid: ids.ValueId) ?FactPair {
        const idx = vid.toIndex() orelse return null;
        if (idx >= self.facts.len) return null;
        if (!self.facts[idx].valid) return null;
        return self.facts[idx];
    }

    pub fn resolveOperandFact(
        self: *const ValueFacts,
        mod: *const module_mod.Module,
        target: target_mod.Target,
        op: module_mod.Operand,
        ty_id: ids.TypeId,
    ) ?FactPair {
        const w = bitWidthForType(mod, ty_id, target.pointer_bits) orelse return null;
        return switch (op) {
            .value => |v| self.get(v) orelse FactPair.unknownFor(w),
            .literal => |lit| blk: {
                const rv = value_mod.fromLiteralForTarget(lit, ty_id, &mod.types, target.pointer_bits) catch break :blk FactPair.unknownFor(w);
                const raw = runtimeValueRawBits(rv, w) orelse break :blk FactPair.unknownFor(w);
                break :blk FactPair.constantFor(w, raw);
            },
        };
    }

    const Remainder = struct { c: i64, signed: bool };

    /// Recognizes the operands of `x - (x / c) * c` with a constant `c > 0`.
    fn remainderOf(
        self: *const ValueFacts,
        mod: *const module_mod.Module,
        func: *const module_mod.Function,
        target: target_mod.Target,
        ops: []const module_mod.Operand,
        ty: ids.TypeId,
    ) ?Remainder {
        if (ops[0] != .value or ops[1] != .value) return null;
        var mb: [2]module_mod.Operand = undefined;
        const m = definition(func, ops[1].value, &mb) orelse return null;
        if (m.op != .mul) return null;
        for ([_]usize{ 0, 1 }) |k| {
            if (m.ops[k] != .value) continue;
            const c = (self.resolveOperandFact(mod, target, m.ops[1 - k], ty) orelse return null).kb.isConstant() orelse continue;
            const w = bitWidthForType(mod, ty, target.pointer_bits) orelse return null;
            const cs = signExtendBits(c, w);
            if (cs <= 0) continue;
            var db: [2]module_mod.Operand = undefined;
            const d = definition(func, m.ops[k].value, &db) orelse continue;
            if (d.op != .sdiv and d.op != .udiv) continue;
            if (d.ops[0] != .value or !ids.ValueId.eql(d.ops[0].value, ops[0].value)) continue;
            if ((self.resolveOperandFact(mod, target, d.ops[1], ty) orelse continue).kb.isConstant() != c) continue;
            return .{ .c = cs, .signed = d.op == .sdiv };
        }
        return null;
    }

    /// The live instruction with two operands that defines `v`.
    fn definition(func: *const module_mod.Function, v: ids.ValueId, buf: *[2]module_mod.Operand) ?struct { op: opcodes.Opcode, ops: [2]module_mod.Operand } {
        const def = func.values.items[v.toIndex() orelse return null].def;
        if (def != .inst_result) return null;
        const inst = func.insts.items[def.inst_result.inst.toIndex().?];
        if (!inst.alive) return null;
        const op = opcodes.fromId(inst.opcode) orelse return null;
        const ops = addr_fold.instOps(func, def.inst_result.inst, buf) orelse return null;
        if (ops.len != 2) return null;
        return .{ .op = op, .ops = .{ ops[0], ops[1] } };
    }

    fn edgeIncomingArgForPred(
        func: *const module_mod.Function,
        pred_id: ids.BlockId,
        target_id: ids.BlockId,
        param_idx: usize,
    ) ?module_mod.Operand {
        const p_blk = &func.blocks.items[pred_id.toIndex().?];
        if (!p_blk.alive or p_blk.insts.items.len == 0) return null;
        const term_id = p_blk.insts.items[p_blk.insts.items.len - 1];
        const extra = func.instExtra(term_id) orelse return null;
        switch (extra) {
            .jump => |e| if (ids.BlockId.eql(e.target, target_id)) {
                const args = e.args.slice(module_mod.Operand, func.edge_arg_pool.items);
                if (param_idx < args.len) return args[param_idx];
            },
            .branch => |b| {
                // If both edges go to the same block with different args, cannot pick uniquely; caller meets all edges if needed.
                const then_match = ids.BlockId.eql(b.then_edge.target, target_id);
                const else_match = ids.BlockId.eql(b.else_edge.target, target_id);
                if (then_match and !else_match) {
                    const args = b.then_edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);
                    if (param_idx < args.len) return args[param_idx];
                } else if (else_match and !then_match) {
                    const args = b.else_edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);
                    if (param_idx < args.len) return args[param_idx];
                }
            },
            else => {},
        }
        return null;
    }

    /// P6.S4: the smallest value of a loop counter that starts at or above zero and only grows.
    /// Parameter `pi` of `header` counts when every edge back brings the parameter itself or the
    /// parameter plus one, computed only where the parameter was found below another signed number:
    /// then the sum does not wrap, and by induction no value is below the first one.
    fn counterStart(
        self: *const ValueFacts,
        mod: *const module_mod.Module,
        func: *const module_mod.Function,
        cfg: *const cfg_mod.CfgAnalysis,
        target: target_mod.Target,
        header: ids.BlockId,
        pi: usize,
        visited: []const bool,
        w: u8,
    ) ?i64 {
        const v = func.blocks.items[header.toIndex().?].params.items[pi];
        const ty = func.values.items[v.toIndex().?].ty;
        var start: ?i64 = null;
        for (cfg.preds(header)) |p| {
            const arg = edgeIncomingArgForPred(func, @fromBackingInt(p), header, pi) orelse return null;
            if (visited[p]) {
                const f = self.resolveOperandFact(mod, target, arg, ty) orelse return null;
                if (f.range.width != w or f.range.smin < 0) return null;
                start = @min(start orelse f.range.smin, f.range.smin);
                continue;
            }
            if (arg != .value) return null;
            if (ids.ValueId.eql(arg.value, v)) continue;
            const def = func.values.items[arg.value.toIndex().?].def;
            if (def != .inst_result) return null;
            const sum = func.insts.items[def.inst_result.inst.toIndex().?];
            if ((opcodes.fromId(sum.opcode) orelse return null) != .add) return null;
            const ops = func.instRichOperands(def.inst_result.inst) orelse return null;
            const by_one = for (0..2) |k| {
                const c = addr_fold.intConstOf(func, ops[1 - k]) orelse continue;
                if (c == 1 and ops[k] == .value and ids.ValueId.eql(ops[k].value, v)) break true;
            } else false;
            if (!by_one or !belowSomething(func, cfg, header, @fromBackingInt(p), v)) return null;
        }
        return start;
    }

    /// Whether control reaches the end of `at` only over an edge, inside the loop of `header`, on
    /// which `v` is less than another signed number.
    fn belowSomething(func: *const module_mod.Function, cfg: *const cfg_mod.CfgAnalysis, header: ids.BlockId, at: ids.BlockId, v: ids.ValueId) bool {
        var b = at;
        for (0..16) |_| {
            if (ids.BlockId.eql(b, header)) return false;
            const preds = cfg.preds(b);
            if (preds.len == 1) {
                const insts = func.blocks.items[preds[0]].insts.items;
                if (func.instExtra(insts[insts.len - 1])) |extra| if (extra == .branch) {
                    const br = extra.branch;
                    const on_true = ids.BlockId.eql(br.then_edge.target, b);
                    if (on_true != ids.BlockId.eql(br.else_edge.target, b)) {
                        if (isBelow(func, insts[insts.len - 1], v, on_true)) return true;
                    }
                };
            }
            const up = cfg.idom[b.toIndex().?];
            if (up >= cfg.num_blocks or up == b.toIndex().?) return false;
            b = @fromBackingInt(up);
        }
        return false;
    }

    /// Whether the condition of `branch` being `taken` means `v` < x, signed.
    fn isBelow(func: *const module_mod.Function, branch: ids.InstId, v: ids.ValueId, taken: bool) bool {
        const cond: ids.ValueId = if (func.instRichOperands(branch)) |r|
            (if (r.len > 0 and r[0] == .value) r[0].value else return false)
        else if (func.instOperands(branch)) |o| (if (o.len > 0) o[0] else return false) else return false;
        const def = func.values.items[cond.toIndex().?].def;
        if (def != .inst_result) return false;
        const iid = def.inst_result.inst;
        const op = opcodes.fromId(func.insts.items[iid.toIndex().?].opcode) orelse return false;
        const first = switch (op) {
            .icmp_slt => taken,
            .icmp_sge => !taken,
            .icmp_sgt, .icmp_sle => false,
            else => return false,
        };
        const second = (op == .icmp_sgt and taken) or (op == .icmp_sle and !taken);
        if (!first and !second) return false;
        const k: usize = if (first) 0 else 1;
        if (func.instRichOperands(iid)) |r| return r[k] == .value and ids.ValueId.eql(r[k].value, v);
        const o = func.instOperands(iid) orelse return false;
        return ids.ValueId.eql(o[k], v);
    }

    pub fn compute(
        allocator: std.mem.Allocator,
        mod: *const module_mod.Module,
        func_id: ids.FuncId,
        cfg: *const cfg_mod.CfgAnalysis,
        target: target_mod.Target,
        budget: *budget_mod.WorkBudget,
    ) error{ InvalidFunction, OutOfMemory }!ValueFacts {
        const f_idx = func_id.toIndex() orelse return error.InvalidFunction;
        const func = &mod.functions.items[f_idx];
        const num_vals = func.values.items.len;

        const facts = try allocator.alloc(FactPair, num_vals);
        errdefer allocator.free(facts);
        for (facts) |*f| f.* = .{ .kb = KnownBits.unknown(64), .range = IntRange.full(64), .valid = false };

        var out = ValueFacts{ .facts = facts };

        // Function parameters start unknown over their full width.
        for (func.params.items) |pv| {
            const vi = pv.toIndex().?;
            const ty = func.values.items[vi].ty;
            if (bitWidthForType(mod, ty, target.pointer_bits)) |w| {
                out.facts[vi] = FactPair.unknownFor(w);
            }
        }

        const pbits = target.pointer_bits;
        var visited_blk = try allocator.alloc(bool, cfg.num_blocks);
        defer allocator.free(visited_blk);
        @memset(visited_blk, false);

        // Single forward pass over RPO. Loop headers / backedges fall back safely to unknown/full.
        for (cfg.rpo) |b_idx| {
            const bid: ids.BlockId = @fromBackingInt(b_idx);
            const blk = &func.blocks.items[b_idx];
            if (!blk.alive) continue;

            // Block parameters
            if (blk.params.items.len > 0) {
                const preds = cfg.preds(bid);
                var all_preds_visited = preds.len > 0;
                for (preds) |p| {
                    if (!visited_blk[p]) {
                        all_preds_visited = false;
                        break;
                    }
                }
                for (blk.params.items, 0..) |bp, pi| {
                    const vi = bp.toIndex().?;
                    const bp_ty = func.values.items[vi].ty;
                    const w = bitWidthForType(mod, bp_ty, pbits) orelse continue;
                    if (!all_preds_visited) {
                        out.facts[vi] = FactPair.unknownFor(w);
                        if (out.counterStart(mod, func, cfg, target, bid, pi, visited_blk, w)) |start| {
                            out.facts[vi].range.smin = start;
                            out.facts[vi].finalize();
                        }
                        continue;
                    }
                    var joined: ?FactPair = null;
                    var exact = true;
                    for (preds) |p| {
                        const arg = edgeIncomingArgForPred(func, @fromBackingInt(p), bid, pi) orelse {
                            exact = false;
                            break;
                        };
                        const af = out.resolveOperandFact(mod, target, arg, bp_ty) orelse {
                            exact = false;
                            break;
                        };
                        joined = if (joined) |cur| FactPair.join(cur, af) else af;
                    }
                    out.facts[vi] = if (exact and joined != null) joined.? else FactPair.unknownFor(w);
                }
            }

            visited_blk[b_idx] = true;

            for (blk.insts.items) |iid| {
                if (!budget.consumeAnalysisStep(1)) return out;
                const inst = func.insts.items[iid.toIndex().?];
                if (!inst.alive) continue;
                const res = func.instResults(iid) orelse continue;
                if (res.len == 0) continue;

                const hop = opcodes.fromId(inst.opcode) orelse continue;
                const r0 = res[0];
                const r0_idx = r0.toIndex().?;
                const r0_ty = func.values.items[r0_idx].ty;
                const r_width = bitWidthForType(mod, r0_ty, pbits) orelse continue;

                var scratch: [4]module_mod.Operand = undefined;
                const ops: []const module_mod.Operand = if (func.instRichOperands(iid)) |rich|
                    rich
                else blk_ops: {
                    const v_ops = func.instOperands(iid) orelse {
                        out.facts[r0_idx] = FactPair.unknownFor(r_width);
                        continue;
                    };
                    if (v_ops.len > scratch.len) {
                        out.facts[r0_idx] = FactPair.unknownFor(r_width);
                        continue;
                    }
                    for (v_ops, 0..) |v, k| scratch[k] = .{ .value = v };
                    break :blk_ops scratch[0..v_ops.len];
                };

                var fact = FactPair.unknownFor(r_width);
                switch (hop) {
                    .const_op => {
                        if (ops.len >= 1) {
                            fact = out.resolveOperandFact(mod, target, ops[0], r0_ty) orelse FactPair.unknownFor(r_width);
                        }
                    },
                    .bit_and => {
                        if (ops.len >= 2) {
                            const fa = out.resolveOperandFact(mod, target, ops[0], r0_ty).?;
                            const fb = out.resolveOperandFact(mod, target, ops[1], r0_ty).?;
                            const m = widthMask(r_width);
                            fact.kb = .{
                                .zeros = (fa.kb.zeros | fb.kb.zeros) & m,
                                .ones = (fa.kb.ones & fb.kb.ones) & m,
                                .width = r_width,
                            };
                            fact.range = IntRange.full(r_width);
                            fact.range.umax = @min(fa.range.umax, fb.range.umax);
                            fact.finalize();
                        }
                    },
                    .bit_or => {
                        if (ops.len >= 2) {
                            const fa = out.resolveOperandFact(mod, target, ops[0], r0_ty).?;
                            const fb = out.resolveOperandFact(mod, target, ops[1], r0_ty).?;
                            const m = widthMask(r_width);
                            fact.kb = .{
                                .zeros = (fa.kb.zeros & fb.kb.zeros) & m,
                                .ones = (fa.kb.ones | fb.kb.ones) & m,
                                .width = r_width,
                            };
                            fact.range = IntRange.full(r_width);
                            fact.range.umin = @max(fa.range.umin, fb.range.umin);
                            fact.finalize();
                        }
                    },
                    .bit_xor => {
                        if (ops.len >= 2) {
                            const fa = out.resolveOperandFact(mod, target, ops[0], r0_ty).?;
                            const fb = out.resolveOperandFact(mod, target, ops[1], r0_ty).?;
                            const m = widthMask(r_width);
                            fact.kb = .{
                                .zeros = ((fa.kb.zeros & fb.kb.zeros) | (fa.kb.ones & fb.kb.ones)) & m,
                                .ones = ((fa.kb.zeros & fb.kb.ones) | (fa.kb.ones & fb.kb.zeros)) & m,
                                .width = r_width,
                            };
                            fact.finalize();
                        }
                    },
                    .bit_not => {
                        if (ops.len >= 1) {
                            const fa = out.resolveOperandFact(mod, target, ops[0], r0_ty).?;
                            const m = widthMask(r_width);
                            fact.kb = .{
                                .zeros = fa.kb.ones & m,
                                .ones = fa.kb.zeros & m,
                                .width = r_width,
                            };
                            fact.finalize();
                        }
                    },
                    .shl => {
                        if (ops.len >= 2) {
                            const fa = out.resolveOperandFact(mod, target, ops[0], r0_ty).?;
                            const fb = out.resolveOperandFact(mod, target, ops[1], r0_ty).?;
                            if (fb.kb.isConstant()) |sh| {
                                if (sh < r_width) {
                                    const s: u6 = @intCast(sh);
                                    const m = widthMask(r_width);
                                    const low_zeros = if (sh == 0) @as(u64, 0) else ((@as(u64, 1) << s) - 1);
                                    fact.kb = .{
                                        .zeros = ((fa.kb.zeros << s) | low_zeros) & m,
                                        .ones = (fa.kb.ones << s) & m,
                                        .width = r_width,
                                    };
                                    fact.finalize();
                                }
                            }
                        }
                    },
                    .lshr => {
                        if (ops.len >= 2) {
                            const fa = out.resolveOperandFact(mod, target, ops[0], r0_ty).?;
                            const fb = out.resolveOperandFact(mod, target, ops[1], r0_ty).?;
                            if (fb.kb.isConstant()) |sh| {
                                if (sh < r_width) {
                                    const s: u6 = @intCast(sh);
                                    const m = widthMask(r_width);
                                    const hi_zeros = m & ~(m >> s);
                                    fact.kb = .{
                                        .zeros = ((fa.kb.zeros >> s) | hi_zeros) & m,
                                        .ones = (fa.kb.ones >> s) & m,
                                        .width = r_width,
                                    };
                                    fact.range.umax = fa.range.umax >> s;
                                    fact.finalize();
                                }
                            }
                        }
                    },
                    .ashr => {
                        if (ops.len >= 2) {
                            const fa = out.resolveOperandFact(mod, target, ops[0], r0_ty).?;
                            const fb = out.resolveOperandFact(mod, target, ops[1], r0_ty).?;
                            if (fb.kb.isConstant()) |sh| {
                                if (sh < r_width) {
                                    const s: u6 = @intCast(sh);
                                    const m = widthMask(r_width);
                                    const hi_mask = m & ~(m >> s);
                                    fact.kb = .{
                                        .zeros = ((fa.kb.zeros >> s) | (if (fa.kb.isNonNegative()) hi_mask else 0)) & m,
                                        .ones = ((fa.kb.ones >> s) | (if (fa.kb.isNegative()) hi_mask else 0)) & m,
                                        .width = r_width,
                                    };
                                    fact.finalize();
                                }
                            }
                        }
                    },
                    .add, .add_trap_s, .add_trap_u => {
                        if (ops.len >= 2) {
                            const fa = out.resolveOperandFact(mod, target, ops[0], r0_ty).?;
                            const fb = out.resolveOperandFact(mod, target, ops[1], r0_ty).?;
                            fact = transferAddSub(false, fa, fb);
                        }
                    },
                    .sub, .sub_trap_s, .sub_trap_u => {
                        if (ops.len >= 2) {
                            const fa = out.resolveOperandFact(mod, target, ops[0], r0_ty).?;
                            const fb = out.resolveOperandFact(mod, target, ops[1], r0_ty).?;
                            fact = transferAddSub(true, fa, fb);
                            if (out.remainderOf(mod, func, target, ops, r0_ty)) |m| {
                                // `x - (x / c) * c` lies strictly between -c and c, on the side of x.
                                fact.range.smax = @min(fact.range.smax, if (!m.signed or fa.range.smax > 0) m.c - 1 else 0);
                                fact.range.smin = @max(fact.range.smin, if (!m.signed or fa.range.smin >= 0) 0 else 1 - m.c);
                                fact.finalize();
                            }
                        }
                    },
                    .mul, .mul_trap_s, .mul_trap_u => {
                        if (ops.len >= 2) {
                            const fa = out.resolveOperandFact(mod, target, ops[0], r0_ty).?;
                            const fb = out.resolveOperandFact(mod, target, ops[1], r0_ty).?;
                            const hi = @as(u128, fa.range.umax) * fb.range.umax;
                            if (hi <= widthMask(r_width)) {
                                fact.range.umin = fa.range.umin * fb.range.umin;
                                fact.range.umax = @intCast(hi);
                            }
                            // The extremes of a product are products of extremes.
                            var lo: i128 = std.math.maxInt(i128);
                            var up: i128 = std.math.minInt(i128);
                            for ([_]i64{ fa.range.smin, fa.range.smax }) |x| for ([_]i64{ fb.range.smin, fb.range.smax }) |y| {
                                lo = @min(lo, @as(i128, x) * y);
                                up = @max(up, @as(i128, x) * y);
                            };
                            if (lo >= signedMinForWidth(r_width) and up <= signedMaxForWidth(r_width)) {
                                fact.range.smin = @intCast(lo);
                                fact.range.smax = @intCast(up);
                            }
                            fact.finalize();
                        }
                    },
                    .sdiv, .srem => {
                        // Constant divisors only: they cannot trap or overflow unless 0 or -1.
                        if (ops.len >= 2) {
                            const fa = out.resolveOperandFact(mod, target, ops[0], r0_ty).?;
                            const fb = out.resolveOperandFact(mod, target, ops[1], r0_ty).?;
                            const d = if (fb.kb.isConstant()) |c| signExtendBits(c, r_width) else 0;
                            if (d > 0) {
                                if (hop == .sdiv) {
                                    fact.range.smin = @divTrunc(fa.range.smin, d);
                                    fact.range.smax = @divTrunc(fa.range.smax, d);
                                } else {
                                    fact.range.smin = @max(@min(fa.range.smin, 0), 1 - d);
                                    fact.range.smax = @min(@max(fa.range.smax, 0), d - 1);
                                }
                                fact.finalize();
                            }
                        }
                    },
                    .udiv => {
                        if (ops.len >= 2) {
                            const fa = out.resolveOperandFact(mod, target, ops[0], r0_ty).?;
                            const fb = out.resolveOperandFact(mod, target, ops[1], r0_ty).?;
                            fact.range.umax = fa.range.umax / @max(fb.range.umin, 1);
                            fact.finalize();
                        }
                    },
                    .urem => {
                        if (ops.len >= 2) {
                            const fa = out.resolveOperandFact(mod, target, ops[0], r0_ty).?;
                            const fb = out.resolveOperandFact(mod, target, ops[1], r0_ty).?;
                            if (fb.range.umax > 0) {
                                fact.range.umin = 0;
                                fact.range.umax = @min(fa.range.umax, fb.range.umax - 1);
                                fact.finalize();
                            }
                        }
                    },
                    .zext => {
                        if (ops.len >= 1 and ops[0] == .value) {
                            const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                            if (out.resolveOperandFact(mod, target, ops[0], src_ty)) |fa| {
                                const src_w = fa.kb.width;
                                if (src_w <= r_width) {
                                    const m = widthMask(r_width);
                                    const src_m = widthMask(src_w);
                                    fact.kb = .{
                                        .zeros = (fa.kb.zeros | (m & ~src_m)) & m,
                                        .ones = fa.kb.ones & src_m,
                                        .width = r_width,
                                    };
                                    fact.range.umin = fa.range.umin;
                                    fact.range.umax = fa.range.umax;
                                    if (r_width > src_w) {
                                        fact.range.smin = @intCast(fa.range.umin);
                                        fact.range.smax = @intCast(fa.range.umax);
                                    }
                                    fact.finalize();
                                }
                            }
                        }
                    },
                    .sext => {
                        if (ops.len >= 1 and ops[0] == .value) {
                            const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                            if (out.resolveOperandFact(mod, target, ops[0], src_ty)) |fa| {
                                const src_w = fa.kb.width;
                                if (src_w <= r_width) {
                                    const m = widthMask(r_width);
                                    const src_m = widthMask(src_w);
                                    const ext_mask = m & ~src_m;
                                    fact.kb = .{
                                        .zeros = (fa.kb.zeros | (if (fa.kb.isNonNegative()) ext_mask else 0)) & m,
                                        .ones = (fa.kb.ones | (if (fa.kb.isNegative()) ext_mask else 0)) & m,
                                        .width = r_width,
                                    };
                                    fact.range.smin = fa.range.smin;
                                    fact.range.smax = fa.range.smax;
                                    fact.finalize();
                                }
                            }
                        }
                    },
                    .trunc => {
                        if (ops.len >= 1 and ops[0] == .value) {
                            const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                            if (out.resolveOperandFact(mod, target, ops[0], src_ty)) |fa| {
                                const m = widthMask(r_width);
                                fact.kb = .{
                                    .zeros = fa.kb.zeros & m,
                                    .ones = fa.kb.ones & m,
                                    .width = r_width,
                                };
                                if (fa.range.umax <= m) {
                                    fact.range.umin = fa.range.umin;
                                    fact.range.umax = fa.range.umax;
                                }
                                fact.finalize();
                            }
                        }
                    },
                    .booltoint => {
                        if (ops.len >= 1) {
                            const fa = out.resolveOperandFact(mod, target, ops[0], types.TypePool.bool_id) orelse FactPair.unknownFor(1);
                            const m = widthMask(r_width);
                            fact.kb = .{
                                .zeros = (m & ~@as(u64, 1)) | (fa.kb.zeros & 1),
                                .ones = fa.kb.ones & 1,
                                .width = r_width,
                            };
                            fact.range.umin = if (fa.kb.isNonZero()) 1 else 0;
                            fact.range.umax = if (fa.kb.isZero()) 0 else 1;
                            if (r_width > 1) {
                                fact.range.smin = @intCast(fact.range.umin);
                                fact.range.smax = @intCast(fact.range.umax);
                            }
                            fact.finalize();
                        }
                    },
                    .inttobool => {
                        if (ops.len >= 1 and ops[0] == .value) {
                            const src_ty = func.values.items[ops[0].value.toIndex().?].ty;
                            if (out.resolveOperandFact(mod, target, ops[0], src_ty)) |fa| {
                                if (fa.kb.isZero() or fa.range.umax == 0) {
                                    fact = FactPair.constantFor(1, 0);
                                } else if (fa.kb.isNonZero() or fa.range.umin > 0) {
                                    fact = FactPair.constantFor(1, 1);
                                }
                            }
                        }
                    },
                    .select => {
                        if (ops.len >= 3) {
                            const fc = out.resolveOperandFact(mod, target, ops[0], types.TypePool.bool_id) orelse FactPair.unknownFor(1);
                            const ft = out.resolveOperandFact(mod, target, ops[1], r0_ty).?;
                            const ff = out.resolveOperandFact(mod, target, ops[2], r0_ty).?;
                            if (fc.kb.isConstant()) |c| {
                                fact = if (c != 0) ft else ff;
                            } else {
                                fact = FactPair.join(ft, ff);
                            }
                        }
                    },
                    .clz => {
                        if (ops.len >= 1) {
                            const fa = out.resolveOperandFact(mod, target, ops[0], r0_ty).?;
                            const min_lz = if (r_width == 0) 0 else blk_clz: {
                                const high_known_z: u32 = @clz(~fa.kb.zeros & widthMask(r_width));
                                const adj = high_known_z -| @as(u32, 64 - r_width);
                                break :blk_clz @min(adj, r_width);
                            };
                            const max_lz: u64 = if ((fa.kb.ones & widthMask(r_width)) == 0)
                                r_width
                            else blk_max: {
                                const top_one: u32 = @clz(fa.kb.ones & widthMask(r_width));
                                break :blk_max top_one -| @as(u32, 64 - r_width);
                            };
                            fact.range.umin = min_lz;
                            fact.range.umax = max_lz;
                            if (r_width > 1) {
                                fact.range.smin = @intCast(fact.range.umin);
                                fact.range.smax = @intCast(@min(fact.range.umax, @as(u64, @intCast(signedMaxForWidth(r_width)))));
                            }
                            fact.finalize();
                        }
                    },
                    .ctz => {
                        if (ops.len >= 1) {
                            const fa = out.resolveOperandFact(mod, target, ops[0], r0_ty).?;
                            const low_known_z: u32 = @ctz(~fa.kb.zeros & widthMask(r_width));
                            const min_tz = @min(low_known_z, r_width);
                            const max_tz: u64 = if ((fa.kb.ones & widthMask(r_width)) == 0)
                                r_width
                            else
                                @ctz(fa.kb.ones & widthMask(r_width));
                            fact.range.umin = min_tz;
                            fact.range.umax = max_tz;
                            if (r_width > 1) {
                                fact.range.smin = @intCast(fact.range.umin);
                                fact.range.smax = @intCast(@min(fact.range.umax, @as(u64, @intCast(signedMaxForWidth(r_width)))));
                            }
                            fact.finalize();
                        }
                    },
                    .popcnt => {
                        if (ops.len >= 1) {
                            const fa = out.resolveOperandFact(mod, target, ops[0], r0_ty).?;
                            const m = widthMask(r_width);
                            fact.range.umin = @popCount(fa.kb.ones & m);
                            fact.range.umax = @popCount((~fa.kb.zeros) & m);
                            if (r_width > 1) {
                                fact.range.smin = @intCast(fact.range.umin);
                                fact.range.smax = @intCast(@min(fact.range.umax, @as(u64, @intCast(signedMaxForWidth(r_width)))));
                            }
                            fact.finalize();
                        }
                    },
                    .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => {
                        if (ops.len >= 2) {
                            if (resolveCompareOperandType(func, ops[0], ops[1])) |cmp_ty| {
                                if (out.resolveOperandFact(mod, target, ops[0], cmp_ty)) |fa| {
                                    if (out.resolveOperandFact(mod, target, ops[1], cmp_ty)) |fb| {
                                        if (IntRange.proveIcmp(hop, fa.range, fb.range, fa.kb, fb.kb)) |b| {
                                            fact = FactPair.constantFor(1, @intFromBool(b));
                                        }
                                    }
                                }
                            }
                        }
                    },
                    else => {},
                }
                out.facts[r0_idx] = fact;
            }
        }

        return out;
    }

    fn resolveCompareOperandType(
        func: *const module_mod.Function,
        op0: module_mod.Operand,
        op1: module_mod.Operand,
    ) ?ids.TypeId {
        if (op0 == .value) return func.values.items[op0.value.toIndex().?].ty;
        if (op1 == .value) return func.values.items[op1.value.toIndex().?].ty;
        return null;
    }
};

/// Simplifies `icmp.*` instructions whose outcome is statically proven by KnownBits and IntRange.
pub fn simplifyKnownComparisons(
    allocator: std.mem.Allocator,
    am: *analysis_mod.AnalysisManager,
    mod: *module_mod.Module,
    func_id: ids.FuncId,
    target: target_mod.Target,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) error{ InvalidFunction, IdOverflow, OutOfMemory }!bool {
    const f_idx = func_id.toIndex() orelse return error.InvalidFunction;
    const func = &mod.functions.items[f_idx];
    if (func.is_declaration or budget.exhausted) return false;

    const cfg = try am.getCfg(mod, func_id);
    var facts = try ValueFacts.compute(allocator, mod, func_id, cfg, target, budget);
    defer facts.deinit(allocator);

    var changed = false;
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            if (!budget.consumeVisit(1)) break;
            const i_idx = iid.toIndex().?;
            const inst = func.insts.items[i_idx];
            if (!inst.alive) continue;
            const hop = opcodes.fromId(inst.opcode) orelse continue;
            switch (hop) {
                .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => {},
                else => continue,
            }
            const res = func.instResults(iid) orelse continue;
            if (res.len != 1) continue;
            const rf = facts.get(res[0]) orelse continue;
            if (rf.kb.isConstant()) |c| {
                if (!budget.consumeRewrite(1)) break;
                const b = c != 0;
                const r_ty = func.values.items[res[0].toIndex().?].ty;
                if (try fold_mod.rewriteInstToConst(allocator, func, iid, r_ty, .{ .bool_val = b })) {
                    changed = true;
                    if (remarks) |rl| try rl.record(.{ .pass_id = "O1-KNOWNBITS", .func = func_id, .kind = .applied, .reason = "icmp proved constant" });
                }
            }
        }
    }

    if (changed) _ = mod.bumpRevision();
    return changed;
}

test "known bits and integer range prove bounded comparisons and stay sound across loops" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @kb_test
        \\func @bounded(%x: i64, %b: i8) -> bool {
        \\entry:
        \\    %m = and %x, 7
        \\    %c0 = icmp.ult %m, 8
        \\    %nz = or %x, 1
        \\    %c1 = icmp.ne %nz, 0
        \\    %zb = zext.i64 %b
        \\    %p1 = add %m, 1
        \\    %c2 = icmp.ule %p1, 8
        \\    %c3 = icmp.ule %zb, 255
        \\    %t0 = and %c0, %c1
        \\    %t1 = and %c2, %c3
        \\    %out = and %t0, %t1
        \\    ret %out
        \\}
        \\func @loop_guard(%n: i64) -> i64 {
        \\entry:
        \\    jump lp(0)
        \\lp(%i: i64):
        \\    %cond = icmp.ult %i, 100
        \\    branch %cond, step, done(%i)
        \\step:
        \\    %ni = add %i, 1
        \\    jump lp(%ni)
        \\done(%res: i64):
        \\    ret %res
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    var am = analysis_mod.AnalysisManager.init(std.testing.allocator);
    defer am.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(1);
    const tgt = target_mod.Target.aarch64_macos;

    const changed_bounded = try simplifyKnownComparisons(std.testing.allocator, &am, &mod, @fromBackingInt(0), tgt, &budget, null);
    try std.testing.expect(changed_bounded);
    try verifier.verify(&mod, &diags, .{});

    // All 4 icmps in @bounded must have been rewritten to const.bool true!
    const f0 = &mod.functions.items[0];
    try std.testing.expectEqual(opcodes.Opcode.const_op, opcodes.fromId(f0.insts.items[1].opcode).?);
    try std.testing.expectEqual(opcodes.Opcode.const_op, opcodes.fromId(f0.insts.items[3].opcode).?);
    try std.testing.expectEqual(opcodes.Opcode.const_op, opcodes.fromId(f0.insts.items[6].opcode).?);
    try std.testing.expectEqual(opcodes.Opcode.const_op, opcodes.fromId(f0.insts.items[7].opcode).?);

    // @loop_guard: loop-carried %i must remain conservative (not proven < 100).
    const changed_loop = try simplifyKnownComparisons(std.testing.allocator, &am, &mod, @fromBackingInt(1), tgt, &budget, null);
    try std.testing.expect(!changed_loop);
    const f1 = &mod.functions.items[1];
    try std.testing.expectEqual(opcodes.Opcode.icmp_ult, opcodes.fromId(f1.insts.items[1].opcode).?);
}

test "P6.R5 ranges of signed quotients, remainders and products, also of remainders written out" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const alloc = std.testing.allocator;
    // %x is in [-40000, 159999]; `%odd` multiplies by another constant and says nothing.
    const src =
        \\hir 0.1
        \\module @m
        \\func @f(%a: i64) -> i64 {
        \\entry:
        \\    %u = urem %a, 200000
        \\    %x = sub %u, 40000
        \\    %q = sdiv %x, 7
        \\    %r = srem %x, 7
        \\    %p = mul %q, -3
        \\    %qm = mul %q, 7
        \\    %w = sub %x, %qm
        \\    %uq = udiv %a, 10
        \\    %um = mul 10, %uq
        \\    %uw = sub %a, %um
        \\    %pos = sdiv %u, 9
        \\    %pm = mul %pos, 9
        \\    %pw = sub %u, %pm
        \\    %om = mul %q, 6
        \\    %odd = sub %a, %om
        \\    %neg = sdiv %x, -7
        \\    ret %x
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    var am = analysis_mod.AnalysisManager.init(alloc);
    defer am.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(2);
    const fid: ids.FuncId = @fromBackingInt(0);
    var facts = try ValueFacts.compute(alloc, &mod, fid, try am.getCfg(&mod, fid), .x86_64_linux, &budget);
    defer facts.deinit(alloc);
    const full = IntRange.full(64);
    const want = [_][2]i64{
        .{ 0, 199999 }, .{ -40000, 159999 },         .{ -5714, 22857 },         .{ -6, 6 },                .{ -68571, 17142 }, .{ -39998, 159999 },
        .{ -6, 6 },     .{ 0, 1844674407370955161 }, .{ 0, full.smax },         .{ 0, 9 },                 .{ 0, 22222 },      .{ 0, 199998 },
        .{ 0, 8 },      .{ -34284, 137142 },         .{ full.smin, full.smax }, .{ full.smin, full.smax },
    };
    const insts = mod.functions.items[0].insts.items;
    for (want, 0..) |w, i| {
        const v = mod.functions.items[0].instResults(@fromBackingInt(@intCast(i))).?[0];
        const r = facts.get(v).?.range;
        if (i == 8) continue; // a multiple of ten below 2^64: no signed bound
        errdefer std.debug.print("inst {d} of {d}: [{d}, {d}]\n", .{ i, insts.len, r.smin, r.smax });
        try std.testing.expectEqual(w[0], r.smin);
        try std.testing.expectEqual(w[1], r.smax);
    }
}

test "P6.S4 a counter below a signed bound is not negative; every weaker loop proves nothing" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    const Case = struct { start: []const u8 = "0", go: []const u8 = "icmp.slt %i, %n", step: []const u8 = "1", first: []const u8 = "body", second: []const u8 = "done", proves: bool };
    for ([_]Case{
        .{ .proves = true },
        .{ .start = "5", .go = "icmp.sgt %n, %i", .proves = true },
        .{ .go = "icmp.sge %i, %n", .first = "done", .second = "body", .proves = true },
        .{ .start = "-1", .proves = false },
        .{ .start = "%n", .proves = false },
        .{ .go = "icmp.sle %i, %n", .proves = false }, // i = n = max wraps
        .{ .go = "icmp.ne %i, %n", .proves = false },
        .{ .go = "icmp.ult %i, %n", .proves = false },
        .{ .step = "2", .proves = false },
        .{ .step = "-1", .proves = false },
        .{ .first = "done", .second = "body", .proves = false },
    }) |c| {
        const src = try std.fmt.allocPrint(alloc,
            \\hir 0.1
            \\module @t
            \\func @f(%n: i64) -> i64 {{
            \\entry:
            \\    jump lp({s}, 0)
            \\lp(%i: i64, %s: i64):
            \\    %go = {s}
            \\    branch %go, {s}, {s}
            \\body:
            \\    %pos = icmp.sge %i, 0
            \\    %s1 = select %pos, %i, %s
            \\    %i1 = add %i, {s}
            \\    jump lp(%i1, %s1)
            \\done:
            \\    ret %s
            \\}}
        , .{ c.start, c.go, c.first, c.second, c.step });
        defer alloc.free(src);
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var am = analysis_mod.AnalysisManager.init(alloc);
        defer am.deinit();
        var budget = budget_mod.WorkBudget.forOptLevel(1);
        try std.testing.expectEqual(c.proves, try simplifyKnownComparisons(alloc, &am, &mod, @fromBackingInt(0), target_mod.Target.aarch64_macos, &budget, null));
    }
}
