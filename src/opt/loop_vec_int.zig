//! P6.R11: loop vectorization of integer bodies whose values have different widths (`Plan.int`):
//! pixels, samples and packed records that are extended, computed with and stored narrow again.
//!
//! One trip runs `vf` iterations, the lanes of the narrowest value in one vector; a wider value is
//! held in 2 or 4 vectors (`parts`). Lanes need not be as wide as the type of the value:
//!
//! - every value gets the interval of an integer `x` that it equals modulo 2^T (T = the type's
//!   width), from extensions, constants, masks and shifts. `add`, `sub`, `mul`, `and`, `or`,
//!   `xor`, `shl`, `neg` and `not` need the low bits of their operands only, so they run in the
//!   narrowest lanes (16 bits or more) that hold the interval of the result;
//! - right shifts, compares and min/max reductions depend on the value itself: they run in lanes
//!   that hold the intervals of the operands under the signedness of the operation, else in T bits;
//! - a compare and the selects it controls share one lane width.
//!
//! A 256-bit trip is two 128-bit trips side by side: the lower halves (column 0) of all vectors hold
//! the first `vf / 2` iterations as a 128-bit trip would, the upper halves the others. Shuffles then
//! stay inside a column, as the AVX2 ones do; only loads and stores of values held in several parts
//! exchange halves.
//!
//! `a[s*i + k]` with s = 2 to 4 is accepted for loads when the body reads all s elements of a group,
//! so the vector loads touch no byte that the scalar loop would not.
const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const cost_mod = @import("../target/cost.zig");
const va = @import("vec_analysis.zig");
const lv = @import("loop_vectorize.zig");

const Operand = module_mod.Operand;
const Error = lv.Error;
const Reject = lv.Reject;
const T = types.TypePool;

const max_parts = 4;

/// Integers `lo..hi`, both included.
const Range = struct {
    lo: i128,
    hi: i128,

    const limit: i128 = 1 << 62;

    fn make(lo: i128, hi: i128) ?Range {
        return if (lo < -limit or hi > limit) null else .{ .lo = lo, .hi = hi };
    }
    fn signedOf(bits: u16) Range {
        const m = @as(i128, 1) << @intCast(bits - 1);
        return .{ .lo = -m, .hi = m - 1 };
    }
    fn unsignedOf(bits: u16) Range {
        return .{ .lo = 0, .hi = (@as(i128, 1) << @intCast(bits)) - 1 };
    }
    fn within(self: Range, o: Range) bool {
        return self.lo >= o.lo and self.hi <= o.hi;
    }
    fn fits(self: Range, signed: bool, bits: u16) bool {
        return self.within(if (signed) signedOf(bits) else unsignedOf(bits));
    }
    fn join(a: ?Range, b: ?Range) ?Range {
        const x = a orelse return null;
        const y = b orelse return null;
        return .{ .lo = @min(x.lo, y.lo), .hi = @max(x.hi, y.hi) };
    }
};

/// What is known of one operand or result.
const Val = struct {
    /// Width of the type.
    bits: u16,
    /// Interval of an integer the value equals modulo 2^bits; null when nothing is known.
    r: ?Range = null,
    /// Lane width of the vectors holding the value, at most `bits`; 0 for loop invariants (splat at any width).
    lanes: u16 = 0,
    /// Set for constants.
    c: ?i64 = null,

    /// The value read as a signed or unsigned integer.
    fn as(self: Val, signed: bool) ?Range {
        if (self.c) |c| {
            if (signed) return .{ .lo = c, .hi = c };
            const u: i128 = @as(i128, c) & Range.unsignedOf(self.bits).hi;
            return .{ .lo = u, .hi = u };
        }
        const r = self.r orelse return null;
        return if (r.fits(signed, self.bits)) r else null;
    }

    /// Whether widening beyond the type has to copy the sign when the value is read as `signed`.
    fn signFor(self: Val, signed: bool) bool {
        return signed and (if (self.as(true)) |r| r.lo < 0 else true);
    }
};

/// Narrowest lanes that hold `r` for operations on the low bits.
fn lowBits(r: ?Range, bits: u16) u16 {
    const x = r orelse return bits;
    for ([_]u16{ 16, 32 }) |b| if (b < bits and (x.fits(true, b) or x.fits(false, b))) return b;
    return bits;
}

/// How one instruction runs.
const Step = struct {
    /// Lane width of the operation.
    bits: u16,
    /// Opcode after a change of signedness.
    op: opcodes.Opcode,
};

pub const IntPlan = struct {
    vals: std.AutoHashMapUnmanaged(u32, Val) = .empty,
    steps: std.AutoHashMapUnmanaged(u32, Step) = .empty,
    vec_bits: u16 = 128,

    pub fn deinit(self: *IntPlan, a: std.mem.Allocator) void {
        self.vals.deinit(a);
        self.steps.deinit(a);
    }
};

fn key(v: ids.ValueId) u32 {
    return @intCast(v.toIndex().?);
}

fn intBits(ctx: *const lv.Ctx, ty: ids.TypeId) ?u16 {
    const ei = va.elemInfo(&ctx.mod.types, ctx.target, ty) orelse return null;
    return if (ei.is_float) null else ei.bits;
}

fn intTy(bits: u16) ids.TypeId {
    return switch (bits) {
        8 => T.i8_id,
        16 => T.i16_id,
        32 => T.i32_id,
        else => T.i64_id,
    };
}

fn isSignedCmp(op: opcodes.Opcode) bool {
    return switch (op) {
        .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge => true,
        else => false,
    };
}

fn cmpAs(op: opcodes.Opcode, signed: bool) opcodes.Opcode {
    return switch (op) {
        .icmp_slt, .icmp_ult => if (signed) .icmp_slt else .icmp_ult,
        .icmp_sle, .icmp_ule => if (signed) .icmp_sle else .icmp_ule,
        .icmp_sgt, .icmp_ugt => if (signed) .icmp_sgt else .icmp_ugt,
        .icmp_sge, .icmp_uge => if (signed) .icmp_sge else .icmp_uge,
        else => op,
    };
}

fn isIntCmp(op: opcodes.Opcode) bool {
    return isSignedCmp(op) or switch (op) {
        .icmp_eq, .icmp_ne, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge => true,
        else => false,
    };
}

const Lanes = struct { bits: u16, signed: bool };

/// Lanes in which `a` and `b` compare as they do under `signed`; null when the full width is needed.
fn valueLanes(a: Val, b: Val, signed: bool) ?Lanes {
    const x = Range.join(a.as(signed), b.as(signed)) orelse return null;
    for ([_]u16{ 8, 16, 32 }) |w| {
        if (w >= a.bits or (w == 8 and a.bits > 8)) continue;
        if (x.fits(true, w)) return .{ .bits = w, .signed = true };
        if (x.fits(false, w)) return .{ .bits = w, .signed = false };
    }
    return null;
}

/// Lanes and predicate of compare `iid`: wide enough for its operands and for the selects by it.
fn cmpStep(a: *A, iid: ids.InstId) ?Step {
    const func = a.ctx.func;
    const op = va.opcodeOf(func, iid).?;
    var os: [4]Operand = undefined;
    const ops = va.instOps(func, iid, &os).?;
    const cty = va.valueType(func, (if (ops[0] == .value) ops[0] else ops[1]).value);
    const x = a.val(ops[0], cty) orelse return null;
    const y = a.val(ops[1], cty) orelse return null;
    const eq = op == .icmp_eq or op == .icmp_ne;
    const l = valueLanes(x, y, isSignedCmp(op)) orelse if (eq) valueLanes(x, y, true) else null;
    var step: Step = .{ .bits = x.bits, .op = op };
    if (l) |n| step = .{ .bits = n.bits, .op = cmpAs(op, n.signed) };
    return if (selectBits(a, func.instResults(iid).?[0], &step.bits)) step else null;
}

/// Raises `bits` to the lanes of every select by condition `v`.
fn selectBits(a: *A, v: ids.ValueId, bits: *u16) bool {
    const func = a.ctx.func;
    for (a.ctx.ud.usesOf(v)) |site| {
        const r = func.instResults(site.inst).?[0];
        if (lv.maskOp(func, site.inst) != null) {
            if (!selectBits(a, r, bits)) return false;
            continue;
        }
        const s = a.plan.int.?.vals.get(key(r)) orelse return false;
        bits.* = @max(bits.*, lowBits(s.r, s.bits));
    }
    return true;
}

const A = struct {
    ctx: *lv.Ctx,
    plan: *lv.Plan,
    vec_cost: u64 = 0,
    /// Vector operations by (class, lane width); costed once the vector factor is known.
    ops: std.ArrayList(struct { class: cost_mod.VecOpClass, bits: u16 }) = .empty,
    convs: std.ArrayList(struct { from: u16, to: u16, signed: bool }) = .empty,
    min_bits: u16 = 64,
    max_bits: u16 = 8,

    fn deinit(self: *A) void {
        self.ops.deinit(self.ctx.allocator);
        self.convs.deinit(self.ctx.allocator);
    }

    fn val(self: *A, o: Operand, ty: ids.TypeId) ?Val {
        const bits = intBits(self.ctx, ty) orelse return null;
        if (va.constIntOperand(self.ctx.func, o)) |c| {
            const sh: u7 = @intCast(128 - bits);
            const s: i64 = @intCast((@as(i128, c) << sh) >> sh);
            return .{ .bits = bits, .r = .{ .lo = s, .hi = s }, .c = s };
        }
        if (o != .value) return null;
        if (self.plan.int.?.vals.get(key(o.value))) |v| return v;
        if (lv.definedInLoop(self.ctx.func, o.value, self.plan.header, self.plan.body)) return null;
        return .{ .bits = bits };
    }

    fn width(self: *A, bits: u16) void {
        self.min_bits = @min(self.min_bits, bits);
        self.max_bits = @max(self.max_bits, bits);
    }

    fn op(self: *A, class: cost_mod.VecOpClass, bits: u16) !void {
        self.width(bits);
        try self.ops.append(self.ctx.allocator, .{ .class = class, .bits = bits });
    }

    /// Notes the cost of reading `v` in lanes of `to` bits.
    fn read(self: *A, v: Val, to: u16, signed: bool) !void {
        if (v.lanes == 0 or v.lanes == to) return;
        const s = if (v.lanes < v.bits) v.r.?.lo < 0 else v.signFor(signed);
        try self.convs.append(self.ctx.allocator, .{ .from = v.lanes, .to = to, .signed = s });
    }
};

/// Range of `x` in the arm of `select (x pred c)` where the compare is `holds`.
fn refine(x: Val, pred: opcodes.Opcode, c: i64, holds: bool) ?Range {
    var r = x.as(true) orelse if (x.r == null) Range.signedOf(x.bits) else return x.r;
    const lt: struct { below: bool, k: i128 } = switch (pred) {
        .icmp_slt => .{ .below = holds, .k = if (holds) @as(i128, c) - 1 else c },
        .icmp_sle => .{ .below = holds, .k = if (holds) c else @as(i128, c) + 1 },
        .icmp_sgt => .{ .below = !holds, .k = if (holds) @as(i128, c) + 1 else c },
        .icmp_sge => .{ .below = !holds, .k = if (holds) c else @as(i128, c) - 1 },
        else => return x.r,
    };
    if (lt.below) r.hi = @min(r.hi, lt.k) else r.lo = @max(r.lo, lt.k);
    // An arm that is never taken: any single value will do.
    if (r.lo > r.hi) return .{ .lo = c, .hi = c };
    return r;
}

fn selectRange(a: *A, ops: []const Operand, ty: ids.TypeId) ?Range {
    const func = a.ctx.func;
    var out: [2]?Range = undefined;
    const cmp = va.defInst(func, ops[0].value);
    var cs: [4]Operand = undefined;
    const cops = if (cmp) |c| va.instOps(func, c, &cs) else null;
    for (ops[1..3], 0..) |o, arm| {
        const v = a.val(o, ty) orelse return null;
        out[arm] = v.r;
        const c = cops orelse continue;
        if (c.len != 2 or o != .value or c[0] != .value or !ids.ValueId.eql(c[0].value, o.value)) continue;
        if (va.constIntOperand(func, c[1])) |k| out[arm] = refine(v, va.opcodeOf(func, cmp.?).?, k, arm == 0);
    }
    return Range.join(out[0], out[1]);
}

/// Interval of the result of `op` on operands of the type of the result.
fn binRange(op: opcodes.Opcode, x: Val, y: Val) ?Range {
    switch (op) {
        .add, .sub, .mul => {
            const p = x.r orelse return null;
            const q = y.r orelse return null;
            switch (op) {
                .add => return Range.make(p.lo + q.lo, p.hi + q.hi),
                .sub => return Range.make(p.lo - q.hi, p.hi - q.lo),
                else => {
                    var r: Range = .{ .lo = std.math.maxInt(i128), .hi = std.math.minInt(i128) };
                    for ([_]i128{ p.lo, p.hi }) |m| for ([_]i128{ q.lo, q.hi }) |n| {
                        r.lo = @min(r.lo, m * n);
                        r.hi = @max(r.hi, m * n);
                    };
                    return Range.make(r.lo, r.hi);
                },
            }
        },
        .bit_and => {
            // One operand that is not negative bounds the result, whatever the other is.
            var hi: ?i128 = null;
            for ([_]Val{ x, y }) |v| if (v.as(false)) |r| if (r.hi <= Range.limit) {
                hi = @min(hi orelse r.hi, r.hi);
            };
            return .{ .lo = 0, .hi = hi orelse return null };
        },
        .bit_or, .bit_xor => {
            const p = x.as(false) orelse return null;
            const q = y.as(false) orelse return null;
            const m: u128 = @intCast(@max(p.hi, q.hi));
            const n: u7 = @intCast(128 - @as(u32, @clz(m)));
            return Range.make(0, (@as(i128, 1) << n) - 1);
        },
        .shl => {
            const p = x.r orelse return null;
            const f = @as(i128, 1) << @intCast(y.c.?);
            return if (y.c.? >= 62) null else Range.make(p.lo * f, p.hi * f);
        },
        .lshr => {
            const p = x.as(false) orelse Range.unsignedOf(x.bits);
            return Range.make(p.lo >> @intCast(y.c.?), p.hi >> @intCast(y.c.?));
        },
        .ashr => {
            const p = x.as(true) orelse Range.signedOf(x.bits);
            return Range.make(p.lo >> @intCast(y.c.?), p.hi >> @intCast(y.c.?));
        },
        else => return null,
    }
}

/// Classifies the body in `plan` (induction variable, reductions and index instructions are known)
/// and sets `plan.vf`, `elem_bits` and `accesses`. `vec_ops` receives the vector operations per trip.
pub fn analyze(ctx: *lv.Ctx, plan: *lv.Plan, vec_ops: *u32) Error!?Reject {
    const func = ctx.func;
    // The bitcasts between lane widths assume that lane 0 is at the lowest address.
    if (ctx.target.endian != .little) return .mixed_element_width;
    const vb: u32 = ctx.vec_bits;
    if (plan.iv_direct_ty != null) return .iv_used_as_data;
    for (plan.reductions.items) |*r| {
        if (r.elem.is_float or r.cond_sel != null) return .mixed_element_width;
        r.wide = null;
    }
    plan.wide_insts.clearRetainingCapacity();
    plan.int = .{ .vec_bits = ctx.vec_bits };
    const ip = &plan.int.?;
    const alloc = ctx.allocator;
    const b = plan.body;
    const all = func.blocks.items[b.toIndex().?].insts.items;
    const body = all[0 .. all.len - 1];
    var a: A = .{ .ctx = ctx, .plan = plan };
    defer a.deinit();
    const s = ctx.cm.scalar;
    var scalar_cost: u64 = 2 * s.alu_cost + s.branch_cost;

    const Red = struct { r: *lv.Reduction, is_cmp: bool };
    const redOf = struct {
        fn f(p: *lv.Plan, iid: ids.InstId) ?Red {
            for (p.reductions.items) |*r| {
                if (ids.InstId.eql(r.inst, iid)) return .{ .r = r, .is_cmp = false };
                if (r.cmp) |c| if (ids.InstId.eql(c, iid)) return .{ .r = r, .is_cmp = true };
            }
            return null;
        }
    }.f;
    const skip = struct {
        fn f(c: *lv.Ctx, p: *const lv.Plan, iid: ids.InstId) bool {
            const ii: u32 = @intCast(iid.toIndex().?);
            return !c.func.insts.items[ii].alive or ids.InstId.eql(iid, p.iv.inc_inst) or p.index_off.contains(ii);
        }
    }.f;

    // Legality and intervals.
    for (body, 0..) |iid, pos| {
        if (skip(ctx, plan, iid)) continue;
        const op = va.opcodeOf(func, iid) orelse return .unsupported_inst;
        var os: [4]Operand = undefined;
        const ops = va.instOps(func, iid, &os) orelse return .unsupported_inst;
        const res = func.instResults(iid) orelse return .unsupported_inst;
        if (redOf(plan, iid)) |red| {
            if (red.is_cmp) continue;
            _ = a.val(red.r.other, red.r.elem.ty) orelse return .unsupported_carried_value;
            continue;
        }
        switch (op) {
            .const_op => continue,
            .ptrindex, .ptradd => {
                if (try lv.noteAddress(ctx, plan, iid, ops)) |why| return why;
                scalar_cost += s.alu_cost;
                continue;
            },
            .load, .store => {
                var bits: u16 = 0;
                if (try lv.noteAccess(ctx, plan, iid, ops, @intCast(pos), &bits)) |why| return why;
                const acc = plan.accesses.items[plan.accesses.items.len - 1];
                if (acc.stride == 0) return .non_affine_address;
                if (acc.reverse or intBits(ctx, acc.elem_ty) == null) return .mixed_element_width;
                if (op == .store) {
                    if (acc.stride != 1) return .non_affine_address;
                    _ = a.val(ops[1], acc.elem_ty) orelse return .unsupported_carried_value;
                } else try ip.vals.put(alloc, key(res[0]), .{ .bits = bits });
                continue;
            },
            else => {},
        }
        if (res.len != 1) return .unsupported_inst;
        for (ops) |o| if (o == .value and ids.ValueId.eql(o.value, plan.iv.param)) return .iv_used_as_data;
        if (lv.maskOp(func, iid) != null) {
            var leaves: u32 = 0;
            if (!lv.feedsSelects(func, ctx.ud, res[0], b) or !lv.maskTree(func, res[0], b, lv.max_mask_depth, &leaves)) return .unsupported_inst;
            try ip.vals.put(alloc, key(res[0]), .{ .bits = 1 });
            continue;
        }
        if (isIntCmp(op)) {
            if (!lv.feedsSelects(func, ctx.ud, res[0], b)) return .unsupported_inst;
            const ty = va.valueType(func, (if (ops[0] == .value) ops[0] else if (ops[1] == .value) ops[1] else return .unsupported_inst).value);
            for (ops) |o| _ = a.val(o, ty) orelse return .unsupported_inst;
            try ip.vals.put(alloc, key(res[0]), .{ .bits = 1 });
            continue;
        }
        const ty = va.valueType(func, res[0]);
        const bits = intBits(ctx, ty) orelse return .unsupported_inst;
        var out: Val = .{ .bits = bits };
        switch (op) {
            .zext, .sext, .trunc => {
                if (ops[0] != .value) return .unsupported_inst;
                const x = a.val(ops[0], va.valueType(func, ops[0].value)) orelse return .unsupported_inst;
                const signed = op == .sext;
                out.r = if (op == .trunc) x.r else x.as(signed) orelse (if (signed) Range.signedOf(x.bits) else if (x.bits < 64) Range.unsignedOf(x.bits) else null);
            },
            .neg, .bit_not => {
                const x = a.val(ops[0], ty) orelse return .unsupported_inst;
                if (x.r) |r| out.r = if (op == .neg) Range.make(-r.hi, -r.lo) else Range.make(-r.hi - 1, -r.lo - 1);
            },
            .select => {
                if (ops[0] != .value or (ip.vals.get(key(ops[0].value)) orelse return .unsupported_inst).bits != 1) return .unsupported_inst;
                for (ops[1..]) |o| _ = a.val(o, ty) orelse return .unsupported_inst;
                out.r = selectRange(&a, ops, ty);
            },
            .add, .sub, .mul, .bit_and, .bit_or, .bit_xor, .shl, .lshr, .ashr => {
                const x = a.val(ops[0], ty) orelse return .unsupported_inst;
                var y = a.val(ops[1], ty) orelse return .unsupported_inst;
                if (op == .shl or op == .lshr or op == .ashr) {
                    const c = (y.as(false) orelse return .variable_shift_amount).lo;
                    if (y.c == null or c >= bits) return .variable_shift_amount;
                    y.c = @intCast(c);
                }
                out.r = binRange(op, x, y);
            },
            else => return .unsupported_inst,
        }
        try ip.vals.put(alloc, key(res[0]), out);
    }

    // Compares that are combined give their masks in lanes of one width.
    var joined: u16 = 0;
    for (body) |iid| {
        if (skip(ctx, plan, iid) or redOf(plan, iid) != null or !isIntCmp(va.opcodeOf(func, iid).?)) continue;
        const combined = for (ctx.ud.usesOf(func.instResults(iid).?[0])) |site| {
            if (lv.maskOp(func, site.inst) != null) break true;
        } else false;
        if (combined) joined = @max(joined, (cmpStep(&a, iid) orelse return .unsupported_inst).bits);
    }

    // Lane widths.
    for (body) |iid| {
        if (skip(ctx, plan, iid)) continue;
        const ii: u32 = @intCast(iid.toIndex().?);
        const op = va.opcodeOf(func, iid).?;
        var os: [4]Operand = undefined;
        const ops = va.instOps(func, iid, &os).?;
        const res = func.instResults(iid).?;
        if (redOf(plan, iid)) |red| {
            if (red.is_cmp) continue;
            const r = red.r;
            const x = a.val(r.other, r.elem.ty).?;
            r.acc = null;
            if (r.op.isIntMinMax()) {
                const signed = r.op == .min_s or r.op == .max_s;
                if (valueLanes(x, x, signed)) |l| {
                    const is_min = r.op == .min_s or r.op == .min_u;
                    r.acc = .{ .bits = l.bits, .signed = l.signed, .ty = intTy(l.bits), .op = if (is_min) (if (l.signed) .min_s else .min_u) else (if (l.signed) .max_s else .max_u) };
                }
                scalar_cost += 2 * s.alu_cost;
            } else scalar_cost += ctx.cm.scalarCost(r.op.costClass());
            const w = if (r.acc) |acc| acc.bits else r.elem.bits;
            try a.read(x, w, true);
            try a.op(r.op.costClass(), w);
            continue;
        }
        switch (op) {
            .const_op, .ptrindex, .ptradd => continue,
            .load => {
                const v = ip.vals.getPtr(key(res[0])).?;
                v.lanes = v.bits;
                try a.op(.load, v.bits);
                scalar_cost += ctx.cm.scalarCost(.load);
                continue;
            },
            .store => {
                const v = a.val(ops[1], lv.accessType(func, iid).?).?;
                try a.read(v, v.bits, false);
                try a.op(.store, v.bits);
                scalar_cost += ctx.cm.scalarCost(.store);
                continue;
            },
            else => {},
        }
        const out = ip.vals.getPtr(key(res[0])).?;
        if (lv.maskOp(func, iid) != null) {
            out.lanes = joined;
            scalar_cost += s.alu_cost;
            continue;
        }
        const ty = va.valueType(func, res[0]);
        var step: Step = .{ .bits = lowBits(out.r, out.bits), .op = op };
        if (isIntCmp(op)) {
            const cty = va.valueType(func, (if (ops[0] == .value) ops[0] else ops[1]).value);
            step = cmpStep(&a, iid) orelse return .unsupported_inst;
            for (ctx.ud.usesOf(res[0])) |site| if (lv.maskOp(func, site.inst) != null) {
                step.bits = joined;
            };
            for (ops) |o| try a.read(a.val(o, cty).?, step.bits, isSignedCmp(op));
            try a.op(.vcmp, step.bits);
        } else switch (op) {
            .zext, .sext, .trunc => {
                const x = a.val(ops[0], va.valueType(func, ops[0].value)).?;
                try a.read(x, step.bits, op == .sext);
                a.width(step.bits);
            },
            .select => {
                step.bits = ip.vals.get(key(ops[0].value)).?.lanes;
                for (ops[1..]) |o| try a.read(a.val(o, ty).?, step.bits, true);
                var leaves: u32 = 0;
                _ = lv.maskTree(func, ops[0].value, b, lv.max_mask_depth, &leaves);
                for (0..leaves) |_| try a.op(.vselect, step.bits);
            },
            .neg, .bit_not => {
                try a.read(a.val(ops[0], ty).?, step.bits, true);
                try a.op(.int_alu, step.bits);
            },
            else => {
                const x = a.val(ops[0], ty).?;
                if (op == .lshr or op == .ashr or op == .shl) {
                    const c = a.val(ops[1], ty).?.as(false).?.lo;
                    if (op != .shl) {
                        const r = x.as(op == .ashr);
                        const logical = r != null and r.?.lo >= 0;
                        if (logical) step.op = .lshr;
                        step.bits = x.bits;
                        if (r) |q| for ([_]u16{ 32, 16 }) |w| {
                            if (w < x.bits and q.fits(!logical, w)) step.bits = w;
                        };
                    }
                    while (c >= step.bits) step.bits *= 2;
                    if (step.bits == x.bits) step.op = op;
                    try a.read(x, step.bits, step.op == .ashr);
                    try a.op(if (step.op == .ashr) .ashr_imm else .shift_imm, step.bits);
                } else {
                    try a.read(x, step.bits, true);
                    try a.read(a.val(ops[1], ty).?, step.bits, true);
                    try a.op(if (op == .mul) .int_mul else .int_alu, step.bits);
                }
            },
        }
        scalar_cost += switch (op) {
            .mul => ctx.cm.scalarCost(.int_mul),
            else => s.alu_cost,
        };
        out.lanes = step.bits;
        if (op == .select and step.bits > out.bits) {
            // Chosen by a compare in wider lanes.
            try a.read(.{ .bits = 64, .lanes = step.bits, .r = .{ .lo = 0, .hi = 0 } }, out.bits, false);
            out.lanes = out.bits;
        }
        try ip.steps.put(alloc, ii, step);
    }
    if (plan.accesses.items.len == 0 or a.min_bits > a.max_bits) return .unsupported_inst;
    if (a.max_bits > max_parts * a.min_bits) return .mixed_element_width;
    const vf: u32 = vb / a.min_bits;
    plan.vf = vf;
    plan.elem_bits = a.min_bits;

    // Groups of strided loads.
    var vec_cost: u64 = 4 * s.alu_cost + s.branch_cost;
    for (plan.accesses.items) |x| {
        if (x.stride == 1) continue;
        const lo = groupStart(plan, x);
        for (0..x.stride) |k| {
            for (plan.accesses.items) |y| {
                if (sameGroup(x, y) and y.offset == lo + @as(i64, @intCast(k))) break;
            } else return .non_affine_address;
        }
        for (plan.accesses.items) |y| if (sameGroup(x, y) and y.offset >= lo + x.stride) return .non_affine_address;
        const n: u64 = vf * x.size * 8 / vb;
        if (vb == 256) vec_cost += n * x.stride * s.alu_cost; // column exchange
        vec_cost += n * @as(u64, if (x.stride != 3) packCost(ctx) * (x.stride / 2) else 2 * std.math.log2_int(u64, 16 / x.size)) * s.alu_cost;
    }
    var n_vec: u32 = 0;
    for (a.ops.items) |o| {
        const parts = vf * o.bits / vb;
        vec_cost += @as(u64, parts) * (ctx.cm.vectorCost(o.class, o.bits, false, vb / o.bits) orelse return .no_native_vector_op);
        if (vb == 256 and parts > 1 and (o.class == .load or o.class == .store)) vec_cost += parts * s.alu_cost;
        n_vec += parts;
    }
    for (a.convs.items) |c| {
        var w = c.from;
        while (w < c.to) : (w *= 2) {
            vec_cost += @as(u64, vf * 2 * w / vb) * @as(u64, if (c.signed) 2 else 1) * s.alu_cost;
            n_vec += vf * 2 * w / vb;
        }
        while (w > c.to) : (w /= 2) {
            vec_cost += @as(u64, vf * w / 2 / vb) * packCost(ctx) * s.alu_cost;
            n_vec += vf * w / 2 / vb;
        }
    }
    for (plan.reductions.items) |r| {
        const w = if (r.acc) |acc| acc.bits else r.elem.bits;
        if (r.op == .add) _ = ctx.cm.vectorCost(.reduce_add, w, false, vb / w) orelse return .no_native_vector_op;
    }
    vec_ops.* = n_vec;
    if (vec_cost >= scalar_cost * vf) return .unprofitable;
    return null;
}

/// Cost of joining the even lanes of two vectors (`uzp1`; x86-64 masks or shifts both, then packs).
fn packCost(ctx: *const lv.Ctx) u32 {
    return if (ctx.target.arch == .aarch64) 1 else 5;
}

fn sameGroup(x: lv.Access, y: lv.Access) bool {
    const same_off = if (x.base_off) |p| (if (y.base_off) |q| ids.ValueId.eql(p, q) else false) else y.base_off == null;
    return x.stride == y.stride and same_off and ids.ValueId.eql(x.base, y.base) and x.size == y.size;
}

fn groupStart(plan: *const lv.Plan, x: lv.Access) i64 {
    var lo = x.offset;
    for (plan.accesses.items) |y| {
        if (sameGroup(x, y)) lo = @min(lo, y.offset);
    }
    return lo;
}

const Parts = [max_parts]ids.ValueId;

const MaskPart = struct {
    masks: *const std.AutoHashMapUnmanaged(u32, Parts),
    part: usize,

    fn get(self: MaskPart, m: ids.ValueId) ?ids.ValueId {
        return (self.masks.get(key(m)) orelse return null)[self.part];
    }
};

const E = struct {
    ctx: *lv.Ctx,
    plan: *const lv.Plan,
    vpre: *va.Builder,
    vb: *va.Builder,
    inv: *std.AutoHashMapUnmanaged(u32, ids.ValueId),
    /// Vectors of a value, by value and lane width; `signed` tells the two extensions of a value
    /// to lanes wider than its type apart.
    map: std.AutoHashMapUnmanaged(struct { v: u32, bits: u16, signed: bool }, Parts) = .empty,
    /// Elements of the strided groups of this copy, by the access.
    masks: std.AutoHashMapUnmanaged(u32, Parts) = .empty,

    fn n(self: *const E, bits: u16) u32 {
        return self.plan.vf * bits / self.ctx.vec_bits;
    }
    fn vecTy(self: *E, bits: u16) Error!ids.TypeId {
        return self.ctx.mod.types.internVec(self.ctx.vec_bits / bits, intTy(bits));
    }
    /// Shuffles each column of `x` and `y` by `lanes`, the mask of a 128-bit vector.
    fn columns(self: *E, x: ids.ValueId, y: ids.ValueId, ty: ids.TypeId, lanes: []const u32) Error!ids.ValueId {
        if (self.ctx.vec_bits == 128) return self.shuffle(x, y, ty, lanes);
        const l: u32 = @intCast(lanes.len);
        var m: [32]u32 = undefined;
        for (0..2) |c| for (lanes, 0..) |k, i| {
            const col = @as(u32, @intCast(c)) * l;
            m[col + i] = col + if (k < l) k else k + l;
        };
        return self.shuffle(x, y, ty, m[0 .. 2 * lanes.len]);
    }
    /// The vector of column `cx` of `x` and column `cy` of `y`.
    fn join(self: *E, x: ids.ValueId, cx: u32, y: ids.ValueId, cy: u32, bits: u16) Error!ids.ValueId {
        const l: u32 = 128 / @as(u32, bits);
        var m: [32]u32 = undefined;
        for (0..l) |i| {
            m[i] = @as(u32, @intCast(i)) + cx * l;
            m[l + i] = @as(u32, @intCast(i)) + (2 + cy) * l;
        }
        return self.shuffle(x, y, try self.vecTy(bits), m[0 .. 2 * l]);
    }
    /// Memory order <-> columns: `in` holds `2 * in.len` consecutive 16-byte pieces. Vector k of the
    /// result holds pieces k and `in.len + k`.
    fn toColumns(self: *E, in: []const ids.ValueId, out: []ids.ValueId, bits: u16) Error!void {
        const l: u32 = @intCast(in.len);
        for (out[0..l], 0..) |*o, i| {
            const k: u32 = @intCast(i);
            o.* = if (l == 1) in[0] else try self.join(in[k / 2], k % 2, in[(l + k) / 2], (l + k) % 2, bits);
        }
    }
    fn fromColumns(self: *E, in: []const ids.ValueId, out: []ids.ValueId, bits: u16) Error!void {
        const l: u32 = @intCast(in.len);
        for (out[0..l], 0..) |*o, i| {
            const p: u32 = @intCast(2 * i);
            o.* = if (l == 1) in[0] else try self.join(in[p % l], p / l, in[(p + 1) % l], (p + 1) / l, bits);
        }
    }
    fn shuffle(self: *E, x: ids.ValueId, y: ids.ValueId, ty: ids.TypeId, lanes: []const u32) Error!ids.ValueId {
        const func = self.ctx.func;
        const start = func.shuffle_indices.items.len;
        try func.shuffle_indices.appendSlice(self.ctx.allocator, lanes);
        return self.vb.value(.shuffle, T.void_id, &.{ .{ .value = x }, .{ .value = y } }, ty, .{ .shuffle_mask = .{ .start = @intCast(start), .len = @intCast(lanes.len) } });
    }
    fn cast(self: *E, x: ids.ValueId, ty: ids.TypeId) Error!ids.ValueId {
        if (ids.TypeId.eql(va.valueType(self.vb.func, x), ty)) return x;
        return self.vb.value(.bitcast, ty, &.{.{ .value = x }}, ty, .none);
    }
    /// Lanes of the lower (`half` = 0) or upper halves of `x` and `y`, in turn.
    fn zip(self: *E, x: ids.ValueId, y: ids.ValueId, bits: u16, half: u32) Error!ids.ValueId {
        const lanes: u32 = 128 / bits;
        var m: [16]u32 = undefined;
        for (0..lanes) |i| m[i] = @as(u32, @intCast(i / 2)) + half * lanes / 2 + @as(u32, @intCast(i % 2)) * lanes;
        return self.columns(x, y, try self.vecTy(bits), m[0..lanes]);
    }
    /// Even (`odd` = 0) or odd lanes of `x`, then of `y`.
    fn unzip(self: *E, x: ids.ValueId, y: ids.ValueId, bits: u16, odd: u32) Error!ids.ValueId {
        const lanes: u32 = 128 / bits;
        var m: [16]u32 = undefined;
        for (0..lanes) |i| m[i] = 2 * @as(u32, @intCast(i)) + odd;
        return self.columns(x, y, try self.vecTy(bits), m[0..lanes]);
    }
    fn widen(self: *E, p: Parts, bits: u16, signed: bool) Error!Parts {
        const wide = try self.vecTy(2 * bits);
        var out: Parts = undefined;
        // SSE2 has no 64-bit arithmetic shift: there the upper halves come from the sign mask.
        const shift = signed and bits != 32;
        const narrow_ty = try self.vecTy(bits);
        const by: ids.ValueId = if (shift)
            try lv.constSplat(self.ctx, self.vpre, wide, intTy(2 * bits), bits)
        else
            try lv.constSplat(self.ctx, self.vpre, narrow_ty, intTy(bits), if (signed) 31 else 0);
        for (0..self.n(bits)) |i| {
            const hi = if (shift) p[i] else if (signed) try self.vb.binop(.ashr, .{ .value = p[i] }, .{ .value = by }, narrow_ty) else by;
            for (0..2) |half| {
                const z = try self.cast(try self.zip(p[i], hi, bits, @intCast(half)), wide);
                out[2 * i + half] = if (shift) try self.vb.binop(.ashr, .{ .value = z }, .{ .value = by }, wide) else z;
            }
        }
        return out;
    }
    fn narrow(self: *E, p: Parts, bits: u16) Error!Parts {
        const ty = try self.vecTy(bits / 2);
        var out: Parts = undefined;
        for (0..self.n(bits) / 2) |i| out[i] = try self.unzip(try self.cast(p[2 * i], ty), try self.cast(p[2 * i + 1], ty), bits / 2, 0);
        return out;
    }
    /// The value of `o` in lanes of `to` bits; `signed` extends a value of which nothing is known.
    fn get(self: *E, o: Operand, ty: ids.TypeId, to: u16, signed: bool) Error!Parts {
        const func = self.ctx.func;
        const alloc = self.ctx.allocator;
        const ety = intTy(to);
        const tbits = intBits(self.ctx, ty).?;
        if (va.constIntOperand(func, o)) |c| {
            // Sign-extended from its type, except where the operation reads it as unsigned.
            const sh: u7 = @intCast(128 - tbits);
            const shl = @as(i128, c) << sh;
            const x: i128 = if (signed or to <= tbits) shl >> sh else @intCast(@as(u128, @bitCast(shl)) >> sh);
            const st: u7 = @intCast(128 - to);
            const v = try lv.constSplat(self.ctx, self.vpre, try self.vecTy(to), ety, @intCast((x << st) >> st));
            return @splat(v);
        }
        const k = key(o.value);
        const ext = to > tbits;
        const val = self.plan.int.?.vals.get(k) orelse {
            const ck = k * 8 + 2 * @as(u32, std.math.log2_int(u16, to / 8)) + @intFromBool(ext and signed);
            if (self.inv.get(ck)) |v| return @splat(v);
            const x = if (to == tbits) o.value else try self.vpre.value(if (to < tbits) .trunc else if (signed) .sext else .zext, ety, &.{o}, ety, .none);
            const v = try self.vpre.splat(try self.vecTy(to), x);
            try self.inv.put(alloc, ck, v);
            return @splat(v);
        };
        if (self.map.get(.{ .v = k, .bits = to, .signed = ext and signed })) |p| return p;
        var bits = val.lanes;
        var p = self.map.get(.{ .v = k, .bits = bits, .signed = false }).?;
        while (bits > to) : (bits /= 2) p = try self.narrow(p, bits);
        // Lanes narrower than the type hold the whole interval; from the width of the type on, the
        // reader decides how the value is read.
        while (bits < to) : (bits *= 2) p = try self.widen(p, bits, if (bits < tbits) val.r.?.lo < 0 else val.signFor(signed));
        try self.map.put(alloc, .{ .v = k, .bits = to, .signed = ext and signed }, p);
        return p;
    }
    fn set(self: *E, v: ids.ValueId, bits: u16, p: Parts) Error!void {
        try self.map.put(self.ctx.allocator, .{ .v = key(v), .bits = bits, .signed = false }, p);
    }

    fn address(self: *E, x: anytype, elem_ty: ids.TypeId, addr_ty: ids.TypeId, vi: ids.ValueId, off: i64) Error!ids.ValueId {
        const iv_ty = self.plan.iv.ty;
        var idx = vi;
        if (x.stride != 1) idx = try self.vb.binop(.mul, .{ .value = idx }, .{ .literal = .{ .int = x.stride } }, iv_ty);
        if (x.base_off) |bo| idx = try self.vb.binop(.add, .{ .value = bo }, .{ .value = idx }, iv_ty);
        if (off != 0) idx = try self.vb.binop(.add, .{ .value = idx }, .{ .literal = .{ .int = off } }, iv_ty);
        return self.vb.value(.ptrindex, elem_ty, &.{ .{ .value = x.base }, .{ .value = idx } }, addr_ty, .none);
    }

    /// Loads the group of `x` for the iterations from `vi + first` and records all its elements.
    fn loadGroup(self: *E, x: lv.Access, vi: ids.ValueId, first: u32) Error!void {
        const bits: u16 = @intCast(8 * x.size);
        const ty = try self.vecTy(bits);
        const lanes: u32 = 128 / bits;
        const st = x.stride;
        const lo = groupStart(self.plan, x);
        var out: [4]Parts = undefined;
        const total = self.n(bits) * st;
        var mem: [4 * max_parts]ids.ValueId = undefined;
        for (mem[0..total], 0..) |*o, k| {
            const at = lo + @as(i64, st) * first + @as(i64, self.ctx.vec_bits / bits) * @as(i64, @intCast(k));
            const addr = try self.address(x, x.elem_ty, x.addr_res_ty, vi, at);
            o.* = try self.vb.value(.load, ty, &.{.{ .value = addr }}, ty, .{ .mem_attrs = x.mem });
        }
        if (self.ctx.vec_bits == 256) {
            const in = mem;
            try self.toColumns(in[0..total], mem[0..total], bits);
        }
        for (0..self.n(bits)) |p| {
            var v: [4]ids.ValueId = undefined;
            for (v[0..st], 0..) |*o, k| o.* = mem[p * st + k];
            if (st == 2) {
                for (0..2) |k| out[k][p] = try self.unzip(v[0], v[1], bits, @intCast(k));
                continue;
            }
            if (st == 4) {
                for (0..2) |k| {
                    const lo2 = try self.unzip(v[0], v[1], bits, @intCast(k));
                    const hi2 = try self.unzip(v[2], v[3], bits, @intCast(k));
                    for (0..2) |q| out[k + 2 * q][p] = try self.unzip(lo2, hi2, bits, @intCast(q));
                }
                continue;
            }
            // One round interleaves the first and the second half of the 3 * lanes elements: element
            // p moves to 2p mod (3 * lanes - 1). After log2(lanes) rounds, element 3i + k is at
            // i + lanes * k.
            for (0..std.math.log2_int(u32, lanes)) |_| {
                const pairs = [3][2]u8{ .{ 0, 1 }, .{ 0, 2 }, .{ 1, 2 } };
                var w: [3]ids.ValueId = undefined;
                for (&w, pairs, 0..) |*o, q, k| {
                    const upper: usize = if (k == 1) 0 else 1; // which of the two gives its upper half
                    if (lanes == 2) {
                        o.* = try self.columns(v[q[0]], v[q[1]], ty, if (k == 1) &.{ 1, 2 } else &.{ 0, 3 });
                        continue;
                    }
                    const words = try self.vecTy(64);
                    const u = try self.cast(v[q[upper]], words);
                    var in = [2]ids.ValueId{ v[q[0]], v[q[1]] };
                    in[upper] = try self.cast(try self.columns(u, u, words, &.{ 1, 1 }), ty);
                    o.* = try self.zip(in[0], in[1], bits, 0);
                }
                v[0..3].* = w;
            }
            for (0..3) |k| out[k][p] = v[k];
        }
        for (self.plan.accesses.items) |y| {
            if (sameGroup(x, y)) try self.set(self.ctx.func.instResults(y.inst).?[0], bits, out[@intCast(y.offset - lo)]);
        }
    }
};

/// Emits `copies` vector trips of the body for the iterations from `cur_vi`.
pub fn emitCopies(
    ctx: *lv.Ctx,
    plan: *const lv.Plan,
    vpre: *va.Builder,
    vb: *va.Builder,
    inv_cache: *std.AutoHashMapUnmanaged(u32, ids.ValueId),
    cur_vi: ids.ValueId,
    cur_vaccs: []const ids.ValueId,
    copies: u32,
    acc_next: *std.ArrayList(Operand),
) Error!void {
    const func = ctx.func;
    const alloc = ctx.allocator;
    const ip = &plan.int.?;
    const vbits: u32 = ctx.vec_bits;
    var e: E = .{ .ctx = ctx, .plan = plan, .vpre = vpre, .vb = vb, .inv = inv_cache };
    defer e.map.deinit(alloc);
    defer e.masks.deinit(alloc);
    try acc_next.resize(alloc, plan.reductions.items.len * copies);
    const n_body = func.blocks.items[plan.body.toIndex().?].insts.items.len - 1;
    for (0..copies) |u| {
        e.map.clearRetainingCapacity();
        e.masks.clearRetainingCapacity();
        const first: u32 = @as(u32, @intCast(u)) * plan.vf;
        body: for (0..n_body) |k| {
            const iid = func.blocks.items[plan.body.toIndex().?].insts.items[k];
            const ii: u32 = @intCast(iid.toIndex().?);
            if (!func.insts.items[ii].alive or ids.InstId.eql(iid, plan.iv.inc_inst) or plan.index_off.contains(ii)) continue;
            const op = va.opcodeOf(func, iid).?;
            var os: [4]Operand = undefined;
            var buf: [4]Operand = undefined;
            const src = va.instOps(func, iid, &os).?;
            @memcpy(buf[0..src.len], src);
            const ops = buf[0..src.len];
            for (plan.reductions.items, 0..) |r, ri| {
                if (r.cmp) |c| if (ids.InstId.eql(c, iid)) continue :body;
                if (!ids.InstId.eql(r.inst, iid)) continue;
                const bits = if (r.acc) |a| a.bits else r.elem.bits;
                const rop = if (r.acc) |a| a.op else r.op;
                const vt = try e.vecTy(bits);
                var p = try e.get(r.other, r.elem.ty, bits, true);
                var n = e.n(bits);
                while (n > 1) : (n /= 2) for (0..n / 2) |i| {
                    p[i] = try lv.emitCombine(vb, rop, .{ .value = p[2 * i] }, .{ .value = p[2 * i + 1] }, vt, vbits / bits);
                };
                const slot = ri * copies + u;
                acc_next.items[slot] = .{ .value = try lv.emitCombine(vb, rop, .{ .value = cur_vaccs[slot] }, .{ .value = p[0] }, vt, vbits / bits) };
                continue :body;
            }
            switch (op) {
                .const_op, .ptrindex, .ptradd => continue,
                .load, .store => {
                    const x = for (plan.accesses.items) |acc| {
                        if (ids.InstId.eql(acc.inst, iid)) break acc;
                    } else unreachable;
                    const bits: u16 = @intCast(8 * x.size);
                    if (x.stride != 1) {
                        if (!e.map.contains(.{ .v = key(func.instResults(iid).?[0]), .bits = bits, .signed = false })) try e.loadGroup(x, cur_vi, first);
                        continue;
                    }
                    const vt = try e.vecTy(bits);
                    const np = e.n(bits);
                    var p: Parts = if (op == .store) try e.get(ops[1], x.elem_ty, bits, false) else undefined;
                    if (op == .store and vbits == 256) {
                        const in = p;
                        try e.fromColumns(in[0..np], p[0..np], bits);
                    }
                    for (p[0..np], 0..) |*v, i| {
                        const addr = try e.address(x, x.elem_ty, x.addr_res_ty, cur_vi, x.offset + first + @as(i64, @intCast(i)) * (vbits / bits));
                        if (op == .load) {
                            v.* = try vb.value(.load, vt, &.{.{ .value = addr }}, vt, .{ .mem_attrs = x.mem });
                        } else _ = try vb.emit(.store, T.void_id, &.{ .{ .value = addr }, .{ .value = v.* } }, null, .{ .mem_attrs = x.mem });
                    }
                    if (op == .load and vbits == 256) {
                        const in = p;
                        try e.toColumns(in[0..np], p[0..np], bits);
                    }
                    if (op == .load) try e.set(func.instResults(iid).?[0], bits, p);
                    continue;
                },
                else => {},
            }
            const res = func.instResults(iid).?[0];
            if (lv.maskOp(func, iid) != null) continue;
            const step = ip.steps.get(ii).?;
            const bits = step.bits;
            const n = e.n(bits);
            const vt = try e.vecTy(bits);
            const ty = va.valueType(func, res);
            var out: Parts = undefined;
            if (isIntCmp(op)) {
                const cty = va.valueType(func, (if (ops[0] == .value) ops[0] else ops[1]).value);
                const signed = isSignedCmp(op);
                const x = try e.get(ops[0], cty, bits, signed);
                const y = try e.get(ops[1], cty, bits, signed);
                const mt = try ctx.mod.types.internVec(vbits / bits, T.bool_id);
                for (0..n) |i| out[i] = try vb.binop(step.op, .{ .value = x[i] }, .{ .value = y[i] }, mt);
                try e.masks.put(alloc, key(res), out);
                continue;
            }
            switch (op) {
                .zext, .sext, .trunc => out = try e.get(ops[0], va.valueType(func, ops[0].value), bits, op == .sext),
                .select => {
                    const x = try e.get(ops[1], ty, bits, true);
                    const y = try e.get(ops[2], ty, bits, true);
                    for (0..n) |i| out[i] = try lv.emitMaskSelect(vb, ops[0].value, .{ .value = x[i] }, .{ .value = y[i] }, vt, MaskPart{ .masks = &e.masks, .part = i }, MaskPart.get);
                },
                .neg, .bit_not => {
                    const x = try e.get(ops[0], ty, bits, true);
                    for (0..n) |i| out[i] = try vb.value(op, T.void_id, &.{.{ .value = x[i] }}, vt, .none);
                },
                else => {
                    const x = try e.get(ops[0], ty, bits, step.op != .lshr);
                    const y = try e.get(ops[1], ty, bits, true);
                    for (0..n) |i| out[i] = try vb.binop(step.op, .{ .value = x[i] }, .{ .value = y[i] }, vt);
                },
            }
            var held = bits;
            while (held > ip.vals.get(key(res)).?.lanes) : (held /= 2) out = try e.narrow(out, held);
            try e.set(res, held, out);
        }
    }
}
