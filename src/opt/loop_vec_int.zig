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
//! Interleaved channels, `a[s*i + k]`: see `vec_groups.zig`.
const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const cost_mod = @import("../target/cost.zig");
const va = @import("vec_analysis.zig");
const lv = @import("loop_vectorize.zig");
const groups = @import("vec_groups.zig");

const Operand = module_mod.Operand;
const Error = lv.Error;
const Reject = lv.Reject;
const T = types.TypePool;

const max_parts = groups.max_parts;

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
    /// A loaded value: its lanes are as wide as its type.
    whole: bool = false,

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

/// Narrowest lanes that can hold `r` where nothing is computed: 8 bits as well.
fn heldBits(r: ?Range, bits: u16) u16 {
    if (r) |x| if (bits > 8 and (x.fits(true, 8) or x.fits(false, 8))) return 8;
    return lowBits(r, bits);
}

/// What the reduction adds: `other`, or for `m ? p + x : p` the result of the select, which stands
/// for `m ? x : identity`.
fn addend(func: *const module_mod.Function, r: *const lv.Reduction) Operand {
    return if (r.cond_sel) |sel| .{ .value = func.instResults(sel).?[0] } else r.other;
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
    /// `select`s that compute an absolute value or difference.
    abs: std.AutoHashMapUnmanaged(u32, Abs) = .empty,
    /// `add`s and `sub`s of two products of words (x86-64).
    dots: std.AutoHashMapUnmanaged(u32, Dot) = .empty,
    /// Instructions whose result some vector operation reads, and those with an effect.
    needed: std.AutoHashMapUnmanaged(u32, void) = .empty,

    pub fn deinit(self: *IntPlan, a: std.mem.Allocator) void {
        self.abs.deinit(a);
        self.dots.deinit(a);
        self.needed.deinit(a);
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
        bits.* = @max(bits.*, heldBits(s.r, s.bits));
    }
    return true;
}

const A = struct {
    ctx: *lv.Ctx,
    plan: *lv.Plan,
    vec_cost: u64 = 0,
    /// Vector operations by (class, lane width); costed once the vector factor is known.
    ops: std.ArrayList(struct { class: cost_mod.VecOpClass, bits: u16 }) = .empty,
    /// Widening sums, by the lanes added.
    sums: std.ArrayList(struct { bits: u16, wide: u16, signed: bool }) = .empty,
    /// Products of doubleword lanes that `pmaddwd` computes.
    word_muls: u32 = 0,
    convs: std.ArrayList(struct { from: u16, to: u16, signed: bool }) = .empty,
    min_bits: u16 = 64,
    max_bits: u16 = 8,

    fn deinit(self: *A) void {
        self.ops.deinit(self.ctx.allocator);
        self.convs.deinit(self.ctx.allocator);
        self.sums.deinit(self.ctx.allocator);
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
        if (r.elem.is_float) return .mixed_element_width;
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

    // `is_cmp`: an instruction that goes with the reduction itself.
    const Red = struct { r: *lv.Reduction, is_cmp: bool };
    const redOf = struct {
        fn f(p: *lv.Plan, iid: ids.InstId) ?Red {
            for (p.reductions.items) |*r| {
                if (ids.InstId.eql(r.inst, iid)) return .{ .r = r, .is_cmp = false };
                for ([_]?ids.InstId{ r.cmp, r.cond_sel }) |c| if (c != null and ids.InstId.eql(c.?, iid)) return .{ .r = r, .is_cmp = true };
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
            const x = a.val(red.r.other, red.r.elem.ty) orelse return .unsupported_carried_value;
            if (red.r.cond_sel != null) {
                if ((ip.vals.get(key(red.r.cond_mask)) orelse return .unsupported_inst).bits != 1) return .unsupported_inst;
                const id: i64 = @intCast(red.r.op.identity(64).int);
                try ip.vals.put(alloc, key(addend(func, red.r).value), .{ .bits = x.bits, .r = Range.join(x.r, .{ .lo = id, .hi = id }) });
            }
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
                    _ = a.val(ops[1], acc.elem_ty) orelse return .unsupported_carried_value;
                } else try ip.vals.put(alloc, key(res[0]), .{ .bits = bits, .whole = true });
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
            .booltoint => {
                if (ops[0] != .value or (ip.vals.get(key(ops[0].value)) orelse return .unsupported_inst).bits != 1) return .unsupported_inst;
                out.r = .{ .lo = 0, .hi = 1 };
            },
            .neg, .bit_not => {
                const x = a.val(ops[0], ty) orelse return .unsupported_inst;
                if (x.r) |r| out.r = if (op == .neg) Range.make(-r.hi, -r.lo) else Range.make(-r.hi - 1, -r.lo - 1);
            },
            .select => {
                if (ops[0] != .value or (ip.vals.get(key(ops[0].value)) orelse return .unsupported_inst).bits != 1) return .unsupported_inst;
                for (ops[1..]) |o| _ = a.val(o, ty) orelse return .unsupported_inst;
                out.r = selectRange(&a, ops, ty);
                if (absOf(&a, ops, ty)) |x| {
                    try ip.abs.put(alloc, @intCast(iid.toIndex().?), x);
                    const d = a.val(ops[1], ty).?.r;
                    const e = a.val(ops[2], ty).?.r;
                    // Both arms hold the difference, one of them negated.
                    if (Range.join(d, e)) |r| out.r = .{ .lo = 0, .hi = @max(@as(i128, @intCast(@abs(r.lo))), @as(i128, @intCast(@abs(r.hi)))) };
                    if (x.y != null) out.r = .{ .lo = 0, .hi = @min(Range.unsignedOf(x.bits).hi, if (out.r) |r| r.hi else Range.limit) };
                }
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
                if (dotOf(&a, op, ops, ty, out.r)) |d| try ip.dots.put(alloc, @intCast(iid.toIndex().?), d);
            },
            else => return .unsupported_inst,
        }
        try ip.vals.put(alloc, key(res[0]), out);
    }

    try markNeeded(ctx, plan, body);
    // Compares that are combined give their masks in lanes of one width.
    var joined: u16 = 0;
    for (body) |iid| {
        if (skip(ctx, plan, iid) or redOf(plan, iid) != null or !isIntCmp(va.opcodeOf(func, iid).?)) continue;
        if (!ip.needed.contains(@intCast(iid.toIndex().?))) continue;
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
            if (r.cond_sel != null) {
                const w = ip.vals.get(key(r.cond_mask)).?.lanes;
                try a.read(a.val(r.other, r.elem.ty).?, w, true);
                var leaves: u32 = 0;
                _ = lv.maskTree(func, r.cond_mask, b, lv.max_mask_depth, &leaves);
                for (0..leaves) |_| try a.op(.vselect, w);
                ip.vals.getPtr(key(addend(func, r).value)).?.lanes = w;
                scalar_cost += s.alu_cost;
            }
            const x = a.val(addend(func, r), r.elem.ty).?;
            r.acc = null;
            if (r.op.isIntMinMax()) {
                const signed = r.op == .min_s or r.op == .max_s;
                if (valueLanes(x, x, signed)) |l| {
                    const is_min = r.op == .min_s or r.op == .min_u;
                    r.acc = .{ .bits = l.bits, .signed = l.signed, .ty = intTy(l.bits), .op = if (is_min) (if (l.signed) .min_s else .min_u) else (if (l.signed) .max_s else .max_u) };
                }
                scalar_cost += 2 * s.alu_cost;
            } else scalar_cost += ctx.cm.scalarCost(r.op.costClass());
            if (sumSource(ctx, plan, r)) |n| {
                a.width(n.bits); // the sum itself is one vector, whatever its lanes
                try a.sums.append(alloc, .{ .bits = n.bits, .wide = r.elem.bits, .signed = n.signed });
                continue;
            }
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
        if (!ip.needed.contains(ii)) {
            // Part of an operation on the source.
            scalar_cost += if (op == .mul) ctx.cm.scalarCost(.int_mul) else s.alu_cost;
            continue;
        }
        if (ip.abs.get(ii)) |x| {
            const ty = va.valueType(func, res[0]);
            for ([_]?Operand{ x.x, x.y }) |o| if (o) |p| {
                const q = sameLow(ctx, plan, p, ty, x.bits);
                try a.read(a.val(q.o, q.ty).?, x.bits, true);
            };
            try a.op(.int_alu, x.bits);
            if (ctx.target.arch == .x86_64) {
                if (x.y != null) for (0..2) |_| try a.op(.int_alu, x.bits) else try a.op(.int_minmax, x.bits);
            }
            scalar_cost += s.alu_cost;
            out.lanes = x.bits;
            try ip.steps.put(alloc, ii, .{ .bits = x.bits, .op = op });
            continue;
        }
        if (ip.dots.get(ii)) |d| {
            const ty = va.valueType(func, res[0]);
            for (d.x ++ d.y, 0..) |o, i| if (i < 2 or d.c == null) {
                const q = sameLow(ctx, plan, o, ty, 16);
                try a.read(a.val(q.o, q.ty).?, 16, true);
            };
            a.width(16);
            a.width(32);
            a.word_muls += 1;
            if (d.c == null) try a.op(.int_alu, 32);
            scalar_cost += s.alu_cost;
            out.lanes = 32;
            try ip.steps.put(alloc, ii, .{ .bits = 32, .op = op });
            continue;
        }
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
                if (x.lanes == 8 and heldBits(out.r, out.bits) == 8) step.bits = 8;
                try a.read(x, step.bits, op == .sext);
                a.width(step.bits);
            },
            .booltoint => {
                step.bits = ip.vals.get(key(ops[0].value)).?.lanes;
                var leaves: u32 = 0;
                _ = lv.maskTree(func, ops[0].value, b, lv.max_mask_depth, &leaves);
                for (0..leaves) |_| try a.op(.int_alu, step.bits);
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
                    const words = op == .mul and step.bits == 32 and ctx.target.arch == .x86_64 and words: {
                        const p = x.r orelse break :words false;
                        const q = a.val(ops[1], ty).?.r orelse break :words false;
                        break :words p.fits(true, 16) and q.fits(true, 16) and (p.lo >= 0 or q.lo >= 0);
                    };
                    if (words) {
                        a.width(32);
                        a.word_muls += 1;
                    } else try a.op(if (op == .mul) .int_mul else .int_alu, step.bits);
                }
            },
        }
        scalar_cost += switch (op) {
            .mul => ctx.cm.scalarCost(.int_mul),
            else => s.alu_cost,
        };
        out.lanes = step.bits;
        if ((op == .select or op == .booltoint) and step.bits > out.bits) {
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

    if (groups.check(plan)) |why| return why;
    var vec_cost: u64 = 4 * s.alu_cost + s.branch_cost + groups.cost(ctx, plan) * s.alu_cost;
    var n_vec: u32 = 0;
    for (a.ops.items) |o| {
        const parts = vf * o.bits / vb;
        vec_cost += @as(u64, parts) * (ctx.cm.vectorCost(o.class, o.bits, false, vb / o.bits) orelse return .no_native_vector_op);
        if (vb == 256 and parts > 1 and (o.class == .load or o.class == .store)) vec_cost += parts * s.alu_cost;
        n_vec += parts;
    }
    for (a.sums.items) |o| {
        const parts = vf * o.bits / vb;
        vec_cost += @as(u64, parts) * (sumCost(ctx, o.bits, o.wide, o.signed) orelse return .no_native_vector_op);
        n_vec += parts;
    }
    vec_cost += @as(u64, a.word_muls) * (vf * 32 / vb) * (s.mul_cost + 1);
    n_vec += a.word_muls * (vf * 32 / vb);
    for (a.convs.items) |c| {
        var w = c.from;
        while (w < c.to) : (w *= 2) {
            vec_cost += @as(u64, vf * 2 * w / vb) * @as(u64, if (c.signed and ctx.target.arch == .x86_64) 2 else 1) * s.alu_cost;
            n_vec += vf * 2 * w / vb;
        }
        while (w > c.to) : (w /= 2) {
            vec_cost += @as(u64, vf * w / 2 / vb) * groups.packCost(ctx, 16) * s.alu_cost;
            n_vec += vf * w / 2 / vb;
        }
    }
    for (plan.reductions.items) |r| {
        const w = if (r.acc) |acc| acc.bits else r.elem.bits;
        if (r.op == .add) _ = ctx.cm.vectorCost(.reduce_add, w, false, vb / w) orelse return .no_native_vector_op;
    }
    vec_ops.* = n_vec;
    if (vec_cost >= scalar_cost * vf) return .unprofitable;
    plan.gain = scalar_cost * vf * 100 / vec_cost;
    return null;
}

const Parts = groups.Parts;

const MaskPart = struct {
    masks: *const std.AutoHashMapUnmanaged(u32, Parts),
    part: usize,

    fn get(self: MaskPart, m: ids.ValueId) ?ids.ValueId {
        return (self.masks.get(key(m)) orelse return null)[self.part];
    }
};

/// The value `o` of type `ty` read in lanes of `to` bits, without extensions and truncations that
/// leave those bits alone.
fn sameLow(ctx: *const lv.Ctx, plan: *const lv.Plan, o0: Operand, ty0: ids.TypeId, to: u16) struct { o: Operand, ty: ids.TypeId } {
    var o = o0;
    var ty = ty0;
    while (o == .value and lv.definedInLoop(ctx.func, o.value, plan.header, plan.body)) {
        const d = va.defInst(ctx.func, o.value) orelse break;
        switch (va.opcodeOf(ctx.func, d) orelse break) {
            .zext, .sext, .trunc => {},
            else => break,
        }
        var os: [4]Operand = undefined;
        const src = va.instOps(ctx.func, d, &os).?[0];
        if (src != .value) break;
        const from = va.valueType(ctx.func, src.value);
        if (to > @min(intBits(ctx, ty) orelse break, intBits(ctx, from) orelse break)) break;
        o = src;
        ty = from;
    }
    return .{ .o = o, .ty = ty };
}

/// The loaded value that `o` extends, and whether its sign goes with it.
fn loadedSource(ctx: *const lv.Ctx, plan: *const lv.Plan, o0: Operand) ?struct { o: Operand, signed: bool } {
    var o = o0;
    var signed: ?bool = null;
    while (o == .value) {
        if (plan.int.?.vals.get(key(o.value))) |v| if (v.whole) return if (signed) |g| .{ .o = o, .signed = g } else null;
        const d = va.defInst(ctx.func, o.value) orelse return null;
        switch (va.opcodeOf(ctx.func, d) orelse return null) {
            // The sign of a zero-extended value is clear.
            .zext => signed = false,
            .sext => signed = if (signed == false) return null else true,
            else => return null,
        }
        var os: [4]Operand = undefined;
        o = va.instOps(ctx.func, d, &os).?[0];
    }
    return null;
}

/// The narrow value that the sum `r` adds, when it adds an extended one: its lanes and how they extend.
fn sumSource(ctx: *const lv.Ctx, plan: *const lv.Plan, r: *const lv.Reduction) ?struct { o: Operand, ty: ids.TypeId, bits: u16, signed: bool } {
    const other = addend(ctx.func, r);
    if (r.op != .add or other != .value) return null;
    const vals = &plan.int.?.vals;
    const x = vals.get(key(other.value)) orelse return null;
    if (loadedSource(ctx, plan, other)) |u| return .{ .o = u.o, .ty = va.valueType(ctx.func, u.o.value), .bits = vals.get(key(u.o.value)).?.bits, .signed = u.signed };
    if (x.lanes == 0 or x.lanes >= r.elem.bits) return null;
    return .{ .o = other, .ty = r.elem.ty, .bits = x.lanes, .signed = x.r.?.lo < 0 or (ctx.target.arch == .x86_64 and x.lanes == 16 and x.r.?.fits(true, 16)) };
}

/// Cost of adding one vector of `bits`-bit lanes to a sum in lanes of `wide` bits.
fn sumCost(ctx: *const lv.Ctx, bits: u16, wide: u16, signed: bool) ?u32 {
    const s = ctx.cm.scalar;
    if (ctx.target.arch == .x86_64) {
        if (bits == 8 and !signed) return 2 * s.alu_cost + 1; // `psadbw`
        if (bits == 16 and wide == 32 and signed) return s.mul_cost + s.alu_cost; // `pmaddwd` by ones
    }
    return ctx.cm.wideSumCost(bits, wide, 1, .{ signed, signed }, ctx.vec_bits);
}

/// `|x - y|` or `|x|`.
const Abs = struct { x: Operand, y: ?Operand = null, bits: u16 };

/// The absolute value that `select` `ops` of type `ty` computes: `d < 0 ? -d : d` for `d = x - y`, or
/// `x < y ? y - x : x - y`. As a difference when `x` and `y` are unsigned and narrow.
fn absOf(a: *A, ops: []const Operand, ty: ids.TypeId) ?Abs {
    const func = a.ctx.func;
    const B = struct {
        fn of(f: *const module_mod.Function, o: Operand, op: opcodes.Opcode, buf: *[4]Operand) ?[]const Operand {
            if (o != .value) return null;
            const d = va.defInst(f, o.value) orelse return null;
            if (va.opcodeOf(f, d) != op) return null;
            return va.instOps(f, d, buf);
        }
        fn same(p: Operand, q: Operand) bool {
            return p == .value and q == .value and ids.ValueId.eql(p.value, q.value);
        }
    };
    const cmp = va.defInst(func, ops[0].value) orelse return null;
    var cb: [4]Operand = undefined;
    const c = va.instOps(func, cmp, &cb) orelse return null;
    if (c.len != 2 or c[0] != .value) return null;
    const pred = va.opcodeOf(func, cmp).?;
    const below = switch (pred) {
        .icmp_slt, .icmp_sle, .icmp_ult, .icmp_ule => true,
        .icmp_sgt, .icmp_sge, .icmp_ugt, .icmp_uge => false,
        else => return null,
    };
    // `neg` is chosen when the value is below zero, `pos` when it is above.
    const neg = ops[if (below) 1 else 2];
    const pos = ops[if (below) 2 else 1];
    var nb: [4]Operand = undefined;
    var pb: [4]Operand = undefined;
    var out: Abs = .{ .x = pos, .bits = 0 };
    const p = B.of(func, pos, .sub, &pb);
    if (B.of(func, neg, .neg, &nb)) |n| {
        if (!B.same(n[0], pos) or !B.same(c[0], pos) or !isSignedCmp(pred)) return null;
        const k = va.constIntOperand(func, c[1]) orelse return null;
        // At zero both arms are equal.
        if (k != 0 and !(k == -1 and (pred == .icmp_sgt or pred == .icmp_sle)) and !(k == 1 and (pred == .icmp_slt or pred == .icmp_sge))) return null;
    } else {
        const n = B.of(func, neg, .sub, &nb) orelse return null;
        const q = p orelse return null;
        if (!B.same(n[0], q[1]) or !B.same(n[1], q[0]) or !B.same(c[0], q[0]) or !B.same(c[1], q[1])) return null;
    }
    const d = a.val(pos, ty) orelse return null;
    if (p) |q| diff: {
        const x = a.val(q[0], ty) orelse break :diff;
        const y = a.val(q[1], ty) orelse break :diff;
        const both = Range.join(x.as(false), y.as(false)) orelse break :diff;
        // The compare and the difference have to see the integers themselves.
        if (!both.fits(true, d.bits)) break :diff;
        for ([_]u16{ 8, 16 }) |w| if (w < d.bits and both.fits(false, w)) return .{ .x = q[0], .y = q[1], .bits = w };
    }
    if (B.of(func, neg, .neg, &nb) == null) return null;
    const r = d.as(true) orelse return null;
    if (r.lo == Range.signedOf(d.bits).lo) return null;
    out.bits = @max(lowBits(.{ .lo = @min(r.lo, -r.hi), .hi = @max(r.hi, -r.lo) }, d.bits), 16);
    if (out.bits > d.bits or !(Range{ .lo = @min(r.lo, -r.hi), .hi = @max(r.hi, -r.lo) }).fits(true, out.bits)) return null;
    return out;
}

/// `x[0] * y[0] + x[1] * y[1]` in 32-bit lanes with factors that are signed words; `y` may be constant.
/// `pmaddwd` multiplies and adds the interleaved factors.
const Dot = struct { x: [2]Operand, y: [2]Operand, c: ?[2]i64 };

fn dotOf(a: *A, op: opcodes.Opcode, ops: []const Operand, ty: ids.TypeId, out: ?Range) ?Dot {
    const func = a.ctx.func;
    if (a.ctx.target.arch != .x86_64 or (op != .add and op != .sub)) return null;
    const bits = intBits(a.ctx, ty) orelse return null;
    if (bits < 32 or lowBits(out, bits) != 32) return null;
    var d: Dot = undefined;
    var cs: [2]?i64 = .{ null, null };
    for (ops, 0..) |o, i| {
        if (o != .value or !lv.definedInLoop(func, o.value, a.plan.header, a.plan.body)) return null;
        const m = va.defInst(func, o.value) orelse return null;
        if (va.opcodeOf(func, m) != .mul or a.ctx.ud.usesOf(o.value).len != 1) return null;
        var os: [4]Operand = undefined;
        const f = va.instOps(func, m, &os).?;
        for (f) |v| if (!((a.val(v, ty) orelse return null).r orelse return null).fits(true, 16)) return null;
        if (va.constIntOperand(func, f[0]) != null) return null;
        d.x[i] = f[0];
        d.y[i] = f[1];
        cs[i] = va.constIntOperand(func, f[1]);
    }
    if ((cs[0] == null) != (cs[1] == null)) return null;
    d.c = if (cs[0]) |c| .{ c, if (op == .sub) -cs[1].? else cs[1].? } else if (op == .add) null else return null;
    return if (d.c != null and d.c.?[1] == 32768) null else d;
}

/// Marks the instructions of the body whose results are needed in vectors.
fn markNeeded(ctx: *lv.Ctx, plan: *lv.Plan, body: []const ids.InstId) Error!void {
    const func = ctx.func;
    const ip = &plan.int.?;
    const M = struct {
        fn mark(c: *lv.Ctx, set: *std.AutoHashMapUnmanaged(u32, void), o: Operand) Error!void {
            if (o != .value) return;
            const d = va.defInst(c.func, o.value) orelse return;
            try set.put(c.allocator, @intCast(d.toIndex().?), {});
        }
    };
    var k = body.len;
    while (k > 0) {
        k -= 1;
        const iid = body[k];
        const ii: u32 = @intCast(iid.toIndex().?);
        if (!func.insts.items[ii].alive) continue;
        const red = for (plan.reductions.items) |*r| {
            if (ids.InstId.eql(r.inst, iid)) break r;
        } else null;
        if (red) |r| {
            try ip.needed.put(ctx.allocator, ii, {});
            // The source of a widening sum is what its extensions read.
            const o = if (r.op == .add and r.cond_sel == null) (if (loadedSource(ctx, plan, r.other)) |u| u.o else r.other) else r.other;
            try M.mark(ctx, &ip.needed, o);
            if (r.cond_sel != null) try M.mark(ctx, &ip.needed, .{ .value = r.cond_mask });
            continue;
        }
        const op = va.opcodeOf(func, iid) orelse continue;
        if (op != .store and !ip.needed.contains(ii)) continue;
        try ip.needed.put(ctx.allocator, ii, {});
        if (ip.abs.get(ii)) |x| {
            const ty = va.valueType(func, func.instResults(iid).?[0]);
            try M.mark(ctx, &ip.needed, sameLow(ctx, plan, x.x, ty, x.bits).o);
            if (x.y) |y| try M.mark(ctx, &ip.needed, sameLow(ctx, plan, y, ty, x.bits).o);
            continue;
        }
        if (ip.dots.get(ii)) |d| {
            const ty = va.valueType(func, func.instResults(iid).?[0]);
            for (d.x) |o| try M.mark(ctx, &ip.needed, sameLow(ctx, plan, o, ty, 16).o);
            if (d.c == null) for (d.y) |o| try M.mark(ctx, &ip.needed, sameLow(ctx, plan, o, ty, 16).o);
            continue;
        }
        var os: [4]Operand = undefined;
        const ops = va.instOps(func, iid, &os) orelse continue;
        for (ops) |o| try M.mark(ctx, &ip.needed, o);
    }
}

const E = struct {
    ctx: *lv.Ctx,
    plan: *const lv.Plan,
    vpre: *va.Builder,
    vb: *va.Builder,
    perm: groups.Perm,
    inv: *std.AutoHashMapUnmanaged(u32, ids.ValueId),
    /// Vectors of a value, by value and lane width; `signed` tells the two extensions of a value
    /// to lanes wider than its type apart.
    map: std.AutoHashMapUnmanaged(struct { v: u32, bits: u16, signed: bool }, Parts) = .empty,
    masks: std.AutoHashMapUnmanaged(u32, Parts) = .empty,

    fn n(self: *const E, bits: u16) u32 {
        return self.plan.vf * bits / self.ctx.vec_bits;
    }
    fn vecTy(self: *E, bits: u16) Error!ids.TypeId {
        return self.ctx.mod.types.internVec(self.ctx.vec_bits / bits, intTy(bits));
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
                const z = try self.perm.cast(try self.perm.zip(p[i], hi, bits, @intCast(half)), wide);
                out[2 * i + half] = if (shift) try self.vb.binop(.ashr, .{ .value = z }, .{ .value = by }, wide) else z;
            }
        }
        return out;
    }
    fn narrow(self: *E, p: Parts, bits: u16) Error!Parts {
        const ty = try self.vecTy(bits / 2);
        var out: Parts = undefined;
        for (0..self.n(bits) / 2) |i| out[i] = try self.perm.unzip(try self.perm.cast(p[2 * i], ty), try self.perm.cast(p[2 * i + 1], ty), bits / 2, 0);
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
        const low = sameLow(self.ctx, self.plan, o, ty, to);
        if (low.o != .value or key(low.o.value) != k) return self.get(low.o, low.ty, to, signed);
        var bits = val.lanes;
        var p = self.map.get(.{ .v = k, .bits = bits, .signed = false }).?;
        while (bits > to) : (bits /= 2) p = try self.narrow(p, bits);
        // Lanes narrower than the type hold the whole interval; from the width of the type on, the
        // reader decides how the value is read.
        while (bits < to) : (bits *= 2) p = try self.widen(p, bits, if (bits < tbits) val.r.?.lo < 0 else val.signFor(signed));
        try self.map.put(alloc, .{ .v = k, .bits = to, .signed = ext and signed }, p);
        return p;
    }
    /// The factor `c` as one half of the lanes of a vector of `bits / 2`-bit constants, extended like
    /// `x`: `smull` and `umull` take it from there. Null when `x` is not a value in such lanes.
    fn longFactor(self: *E, x: Operand, xty: ids.TypeId, c: i64, bits: u16) Error!?Parts {
        if (self.ctx.target.arch != .aarch64 or bits < 16 or x != .value) return null;
        const v = self.plan.int.?.vals.get(key(x.value)) orelse return null;
        const half = bits / 2;
        const src = sameLow(self.ctx, self.plan, x, xty, half);
        if (src.o != .value) return null;
        const u = self.plan.int.?.vals.get(key(src.o.value)) orelse return null;
        // The extension that `get` makes, or that an earlier instruction made.
        if (u.lanes != half and v.lanes != half) return null;
        const signed = (v.r orelse return null).lo < 0;
        if (!(Range{ .lo = c, .hi = c }).fits(signed, half) or !v.r.?.fits(signed, half)) return null;
        const st: u7 = @intCast(128 - half);
        const narrow_c = try lv.constSplat(self.ctx, self.vpre, try self.vecTy(half), intTy(half), @intCast((@as(i128, c) << st) >> st));
        return try self.widen(@splat(narrow_c), half, signed);
    }
    fn set(self: *E, v: ids.ValueId, bits: u16, p: Parts) Error!void {
        try self.map.put(self.ctx.allocator, .{ .v = key(v), .bits = bits, .signed = false }, p);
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
    var e: E = .{ .ctx = ctx, .plan = plan, .vpre = vpre, .vb = vb, .perm = .{ .ctx = ctx, .plan = plan, .vb = vb, .vec_bits = vbits }, .inv = inv_cache };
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
            func.workFor(iid);
            const ii: u32 = @intCast(iid.toIndex().?);
            if (!func.insts.items[ii].alive or ids.InstId.eql(iid, plan.iv.inc_inst) or plan.index_off.contains(ii)) continue;
            const op = va.opcodeOf(func, iid).?;
            var os: [4]Operand = undefined;
            var buf: [4]Operand = undefined;
            const src = va.instOps(func, iid, &os).?;
            @memcpy(buf[0..src.len], src);
            const ops = buf[0..src.len];
            for (plan.reductions.items, 0..) |r, ri| {
                for ([_]?ids.InstId{ r.cmp, r.cond_sel }) |c| if (c != null and ids.InstId.eql(c.?, iid)) continue :body;
                if (!ids.InstId.eql(r.inst, iid)) continue;
                if (r.cond_sel != null) {
                    const w = ip.vals.get(key(r.cond_mask)).?.lanes;
                    const id = try lv.constSplat(ctx, vpre, try e.vecTy(w), intTy(w), @intCast(r.op.identity(64).int));
                    const x = try e.get(r.other, r.elem.ty, w, true);
                    var q: Parts = undefined;
                    for (0..e.n(w)) |i| {
                        const t: Operand = .{ .value = x[i] };
                        const f: Operand = .{ .value = id };
                        q[i] = try lv.emitMaskSelect(vb, r.cond_mask, if (r.cond_true) t else f, if (r.cond_true) f else t, try e.vecTy(w), MaskPart{ .masks = &e.masks, .part = i }, MaskPart.get);
                    }
                    try e.set(addend(func, &r).value, w, q);
                }
                const bits = if (r.acc) |a| a.bits else r.elem.bits;
                const rop = if (r.acc) |a| a.op else r.op;
                const vt = try e.vecTy(bits);
                if (sumSource(ctx, plan, &r)) |from| {
                    const slot = ri * copies + u;
                    var acc = cur_vaccs[slot];
                    const p = try e.get(from.o, from.ty, from.bits, from.signed);
                    var rr = r;
                    rr.wide = .{ .src = .{ from.o, from.o }, .elem = from.ty, .n = 1, .bits = from.bits, .signed = .{ from.signed, from.signed } };
                    if (ctx.target.arch == .x86_64 and from.bits == 8 and !from.signed) {
                        // `psadbw` gives sums in 64-bit lanes, far below 2^32: narrower lanes add them as well.
                        rr.elem.ty = T.i64_id;
                        rr.elem.bits = 64;
                        for (p[0..e.n(8)]) |x| {
                            const sum = try lv.emitWideSum(ctx, vpre, vb, rr, &.{x}, null);
                            acc = try vb.binop(.add, .{ .value = acc }, .{ .value = try e.perm.cast(sum, vt) }, vt);
                        }
                    } else for (p[0..e.n(from.bits)]) |x| {
                        acc = try lv.emitWideSum(ctx, vpre, vb, rr, &.{x}, acc);
                    }
                    acc_next.items[slot] = .{ .value = acc };
                    continue :body;
                }
                var p = try e.get(addend(func, &r), r.elem.ty, bits, true);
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
                        if (!groups.leads(plan, x)) continue;
                        const np = e.n(bits);
                        var ch: [4]Parts = undefined;
                        if (op == .load) {
                            try e.perm.load(x, cur_vi, first, np, &ch);
                            for (plan.accesses.items) |y| if (!y.is_store and groups.sameWindow(plan, x, y)) try e.set(func.instResults(y.inst).?[0], bits, ch[groups.channel(plan, y)]);
                        } else {
                            for (plan.accesses.items) |y| if (y.is_store and groups.sameWindow(plan, x, y)) {
                                var ys: [4]Operand = undefined;
                                const v = va.instOps(func, y.inst, &ys).?[1];
                                ch[groups.channel(plan, y)] = try e.get(v, y.elem_ty, bits, false);
                            };
                            try e.perm.store(x, cur_vi, first, np, &ch);
                        }
                        continue;
                    }
                    const vt = try e.vecTy(bits);
                    const np = e.n(bits);
                    var p: Parts = if (op == .store) try e.get(ops[1], x.elem_ty, bits, false) else undefined;
                    if (op == .store and vbits == 256) {
                        const in = p;
                        try e.perm.fromColumns(in[0..np], p[0..np], bits);
                    }
                    for (p[0..np], 0..) |*v, i| {
                        const addr = try e.perm.address(x, cur_vi, x.offset + first + @as(i64, @intCast(i)) * (vbits / bits));
                        if (op == .load) {
                            v.* = try vb.value(.load, vt, &.{.{ .value = addr }}, vt, .{ .mem_attrs = x.mem });
                        } else _ = try vb.emit(.store, T.void_id, &.{ .{ .value = addr }, .{ .value = v.* } }, null, .{ .mem_attrs = x.mem });
                    }
                    if (op == .load and vbits == 256) {
                        const in = p;
                        try e.perm.toColumns(in[0..np], p[0..np], bits);
                    }
                    if (op == .load) try e.set(func.instResults(iid).?[0], bits, p);
                    continue;
                },
                else => {},
            }
            const res = func.instResults(iid).?[0];
            if (lv.maskOp(func, iid) != null or !ip.needed.contains(ii)) continue;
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
            if (ip.abs.get(ii)) |a| {
                const x = try e.get(a.x, ty, bits, true);
                if (a.y) |yo| {
                    const y = try e.get(yo, ty, bits, true);
                    for (0..n) |i| {
                        const p = try vb.binop(.sub_saturating_u, .{ .value = x[i] }, .{ .value = y[i] }, vt);
                        const q = try vb.binop(.sub_saturating_u, .{ .value = y[i] }, .{ .value = x[i] }, vt);
                        out[i] = try vb.binop(.bit_or, .{ .value = p }, .{ .value = q }, vt);
                    }
                } else {
                    for (0..n) |i| {
                        const m = try vb.value(.neg, T.void_id, &.{.{ .value = x[i] }}, vt, .none);
                        out[i] = try lv.emitCombine(vb, .max_s, .{ .value = x[i] }, .{ .value = m }, vt, vbits / bits);
                    }
                }
                try e.set(res, bits, out);
                continue;
            }
            if (ip.dots.get(ii)) |d| {
                const x = [2]Parts{ try e.get(d.x[0], ty, 16, true), try e.get(d.x[1], ty, 16, true) };
                var y: [2]Parts = undefined;
                const amt: Operand = .{ .value = try lv.constSplat(ctx, vpre, vt, T.i32_id, 16) };
                if (d.c) |c| {
                    const both: i32 = @bitCast((@as(u32, @as(u16, @bitCast(@as(i16, @intCast(c[1]))))) << 16) | @as(u16, @bitCast(@as(i16, @intCast(c[0])))));
                    y[0] = @splat(try lv.constSplat(ctx, vpre, vt, T.i32_id, both));
                } else for (d.y, &y) |o, *v| {
                    v.* = try e.get(o, ty, 16, true);
                }
                for (0..n) |i| {
                    const half: u32 = @intCast(i % 2);
                    const f = [2]ids.ValueId{
                        try e.perm.cast(try e.perm.zip(x[0][i / 2], x[1][i / 2], 16, half), vt),
                        if (d.c != null) y[0][0] else try e.perm.cast(try e.perm.zip(y[0][i / 2], y[1][i / 2], 16, half), vt),
                    };
                    var lo: [2]ids.ValueId = undefined;
                    var hi: [2]ids.ValueId = undefined;
                    for (f, 0..) |v, j| {
                        lo[j] = try vb.binop(.ashr, .{ .value = try vb.binop(.shl, .{ .value = v }, amt, vt) }, amt, vt);
                        hi[j] = try vb.binop(.ashr, .{ .value = v }, amt, vt);
                    }
                    const p = try vb.binop(.mul, .{ .value = lo[0] }, .{ .value = lo[1] }, vt);
                    const q = try vb.binop(.mul, .{ .value = hi[0] }, .{ .value = hi[1] }, vt);
                    out[i] = try vb.binop(.add, .{ .value = p }, .{ .value = q }, vt);
                }
                try e.set(res, 32, out);
                continue;
            }
            switch (op) {
                .zext, .sext, .trunc => out = try e.get(ops[0], va.valueType(func, ops[0].value), bits, op == .sext),
                .booltoint => {
                    const one = try lv.constSplat(ctx, vpre, vt, intTy(bits), 1);
                    const zero = try lv.constSplat(ctx, vpre, vt, intTy(bits), 0);
                    for (0..n) |i| out[i] = try lv.emitMaskSelect(vb, ops[0].value, .{ .value = one }, .{ .value = zero }, vt, MaskPart{ .masks = &e.masks, .part = i }, MaskPart.get);
                },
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
                    const y = if (op == .mul and va.constIntOperand(func, ops[1]) != null)
                        try e.longFactor(ops[0], ty, va.constIntOperand(func, ops[1]).?, bits) orelse try e.get(ops[1], ty, bits, true)
                    else
                        try e.get(ops[1], ty, bits, true);
                    for (0..n) |i| out[i] = try vb.binop(step.op, .{ .value = x[i] }, .{ .value = y[i] }, vt);
                },
            }
            var held = bits;
            while (held > ip.vals.get(key(res)).?.lanes) : (held /= 2) out = try e.narrow(out, held);
            try e.set(res, held, out);
        }
    }
}
