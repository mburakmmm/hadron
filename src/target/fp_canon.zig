//! HIR §5.2 NaN canonicalization planning shared by native backends.
//!
//! Every FP operation that can produce a NaN must observably return the format's canonical
//! positive quiet NaN. Hardware does not: x86 SSE generates a negative default NaN and both x86 and
//! AArch64 (FPCR.DN = 0, the OS default) propagate input NaN payloads and signs. Backends therefore
//! canonicalize such results with an explicit `isnan ? canonical : x` sequence.
//!
//! A NaN's payload/sign is only observable through bit-preserving uses (stores, returns, calls,
//! bitcasts, lane moves, ...). A use that only depends on
//! whether the operand is NaN — arithmetic that itself canonicalizes, comparisons, classification,
//! FP-to-int conversions — yields identical results for every NaN encoding, so a value whose uses
//! are all of that kind may skip canonicalization. Sign operations and selects only pass the bits on:
//! they observe an operand when their own result is observed. Anything unknown counts as observing. Block
//! arguments copy bits without observing them; see `plan` for where canonicalization is placed.
const std = @import("std");
const module_mod = @import("../hir/module.zig");
const opcodes = @import("../hir/opcodes.zig");
const types_mod = @import("../hir/types.zig");
const ids = @import("../core/ids.zig");

pub const canonical_f32: u32 = 0x7fc0_0000;
pub const canonical_f64: u64 = 0x7ff8_0000_0000_0000;

/// Operations whose result may be a hardware NaN with a non-canonical encoding.
pub fn producesArithNan(op: opcodes.Opcode) bool {
    return switch (op) {
        .fadd, .fsub, .fmul, .fdiv, .fsqrt, .fma, .fmin, .fmax, .fminnum, .fmaxnum => true,
        .ffloor, .fceil, .ftrunc, .froundeven => true,
        .fpext, .fptrunc, .fpconvert => true,
        .reduce_fadd, .reduce_fmul, .reduce_fmin, .reduce_fmax => true,
        else => false,
    };
}

/// Uses whose observable result is identical for every NaN encoding of the operand.
pub fn nanInsensitiveUse(op: opcodes.Opcode) bool {
    if (producesArithNan(op)) return true;
    return switch (op) {
        .fcmp_oeq, .fcmp_one, .fcmp_olt, .fcmp_ole, .fcmp_ogt, .fcmp_oge, .fcmp_ord => true,
        .fcmp_ueq, .fcmp_une, .fcmp_ult, .fcmp_ule, .fcmp_ugt, .fcmp_uge, .fcmp_uno => true,
        .fisnan, .fisinf, .fisfinite => true,
        .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating => true,
        else => false,
    };
}

/// P6.R16d: whether `v` is a NaN (in the same lane) whenever `u` is one: `v` is computed from `u` by
/// lane-wise operations that hand a NaN operand on. Testing `v` then covers `u`.
pub fn followsNan(func: *const module_mod.Function, v: ids.ValueId, u: ids.ValueId, depth: u32) bool {
    const vi = v.toIndex() orelse return false;
    const def = func.values.items[vi].def;
    if (depth == 0 or def != .inst_result) return false;
    const iid = def.inst_result.inst;
    switch (opcodes.fromId(func.insts.items[iid.toIndex().?].opcode) orelse return false) {
        .fadd, .fsub, .fmul, .fdiv, .fma, .fneg => {},
        else => return false,
    }
    if (func.instRichOperands(iid)) |ops| {
        for (ops) |o| if (o == .value and (ids.ValueId.eql(o.value, u) or followsNan(func, o.value, u, depth - 1))) return true;
    } else if (func.instOperands(iid)) |vals| {
        for (vals) |o| if (ids.ValueId.eql(o, u) or followsNan(func, o, u, depth - 1)) return true;
    }
    return false;
}

/// P6.R2: whether operand `idx` of `op` only has its bits moved (possibly with a changed sign) into
/// the result. Such a use observes the operand's NaN encoding exactly when the result is observed.
/// The sign source of `fcopysign` is not one: its sign ends up on a number.
fn transparentOperand(op: opcodes.Opcode, idx: usize, lanes: bool) bool {
    return switch (op) {
        .fneg, .fabs => true,
        .fcopysign => idx == 0,
        .select => idx != 0,
        .shuffle => true,
        // P6.W2: x86-64 at O2 and O3; the shorter loop was slower on the M4 (`horner`).
        .extractlane => lanes and idx == 0,
        .insertlane => lanes and idx != 2,
        else => false,
    };
}

/// Element format of an FP scalar or FP vector type that native backends compute in f32/f64
/// registers; null for everything else (f16/bf16 results are canonicalized by their helpers).
pub fn fpFormat(pool: *const types_mod.TypePool, ty: anytype) ?enum { f32, f64 } {
    const td = pool.get(ty) orelse return null;
    const elem = switch (td) {
        .vec => |v| pool.get(v.elem) orelse return null,
        else => td,
    };
    return switch (elem) {
        .f32 => .f32,
        .f64 => .f64,
        else => null,
    };
}

pub const HoistNeeds = struct {
    f32_scalar: bool = false,
    f64_scalar: bool = false,
    f32_vec: bool = false,
    f64_vec: bool = false,

    pub fn any(self: HoistNeeds) bool {
        return self.f32_scalar or self.f64_scalar or self.f32_vec or self.f64_vec;
    }
};

fn blockOrderPos(order: []const ids.BlockId, target: ids.BlockId) ?usize {
    for (order, 0..) |b, i| {
        if (ids.BlockId.eql(b, target)) return i;
    }
    return null;
}

/// Decides which canonical-NaN constants should be materialized once in the function entry block
/// (M05P/P3.5). Zero heap allocation: hoists a kind when at least one canonicalization of that kind
/// sits inside a layout loop (back-edge interval) or when 2+ canonicalizations of that kind appear
/// in the function. Never hoists if any edge targets `block_order[0]` (entry loop header).
pub fn computeHoistNeeds(
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    nan_plan: []const bool,
) HoistNeeds {
    var any_needed = false;
    for (nan_plan) |v| {
        if (v) {
            any_needed = true;
            break;
        }
    }
    if (!any_needed) return .{};

    const Interval = struct { lo: usize, hi: usize };
    var intervals: [64]Interval = undefined;
    var interval_count: usize = 0;
    var overflow = false;

    const order = func.block_order.items;
    for (order, 0..) |bid, cur_pos| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            if (!func.insts.items[iid.toIndex().?].alive) continue;
            const checkEdge = struct {
                fn handle(
                    ord: []const ids.BlockId,
                    src_pos: usize,
                    target: ids.BlockId,
                    ivs: *[64]Interval,
                    cnt: *usize,
                    ovf: *bool,
                ) bool {
                    const t_pos = blockOrderPos(ord, target) orelse return true;
                    if (t_pos == 0) return false;
                    if (t_pos <= src_pos) {
                        if (cnt.* < ivs.len) {
                            ivs[cnt.*] = .{ .lo = t_pos, .hi = src_pos };
                            cnt.* += 1;
                        } else {
                            ovf.* = true;
                        }
                    }
                    return true;
                }
            }.handle;
            switch (func.instExtra(iid) orelse .none) {
                .jump => |edge| {
                    if (!checkEdge(order, cur_pos, edge.target, &intervals, &interval_count, &overflow)) return .{};
                },
                .branch => |br| {
                    if (!checkEdge(order, cur_pos, br.then_edge.target, &intervals, &interval_count, &overflow)) return .{};
                    if (!checkEdge(order, cur_pos, br.else_edge.target, &intervals, &interval_count, &overflow)) return .{};
                },
                .switch_data => |sw| {
                    if (!checkEdge(order, cur_pos, sw.default_edge.target, &intervals, &interval_count, &overflow)) return .{};
                    for (sw.cases.slice(module_mod.SwitchCase, func.switch_cases.items)) |c| {
                        if (!checkEdge(order, cur_pos, c.edge.target, &intervals, &interval_count, &overflow)) return .{};
                    }
                },
                else => {},
            }
        }
    }

    var counts: [4]u32 = .{ 0, 0, 0, 0 }; // f32_scalar, f64_scalar, f32_vec, f64_vec
    var in_loop_kind: [4]bool = .{ false, false, false, false };

    const recordValue = struct {
        fn add(
            m: *const module_mod.Module,
            f: *const module_mod.Function,
            plan_slice: []const bool,
            vid: ids.ValueId,
            in_lp: bool,
            cnts: *[4]u32,
            lp_k: *[4]bool,
        ) void {
            const idx = vid.toIndex() orelse return;
            if (idx >= plan_slice.len or !plan_slice[idx]) return;
            const td = m.types.get(f.values.items[idx].ty) orelse return;
            switch (td) {
                .f32 => {
                    cnts[0] += 1;
                    if (in_lp) lp_k[0] = true;
                },
                .f64 => {
                    cnts[1] += 1;
                    if (in_lp) lp_k[1] = true;
                },
                .vec => |v| {
                    const elem = m.types.get(v.elem) orelse return;
                    const eb: u32 = switch (elem) {
                        .f32 => 32,
                        .f64 => 64,
                        else => return,
                    };
                    const k: usize = if (eb == 64) 3 else 2;
                    cnts[k] += if (eb * v.lanes == 256) 2 else 1;
                    if (in_lp) lp_k[k] = true;
                },
                else => {},
            }
        }
    }.add;

    for (order, 0..) |bid, pos| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        var in_loop = false;
        if (overflow) {
            in_loop = pos > 0;
        } else {
            for (intervals[0..interval_count]) |iv| {
                if (iv.lo <= pos and pos <= iv.hi) {
                    in_loop = true;
                    break;
                }
            }
        }
        for (blk.params.items) |bp| recordValue(mod, func, nan_plan, bp, in_loop, &counts, &in_loop_kind);
        for (blk.insts.items) |iid| {
            if (!func.insts.items[iid.toIndex().?].alive) continue;
            const results = func.instResults(iid) orelse continue;
            for (results) |r| recordValue(mod, func, nan_plan, r, in_loop, &counts, &in_loop_kind);
        }
    }

    return .{
        .f32_scalar = in_loop_kind[0] or counts[0] >= 2,
        .f64_scalar = in_loop_kind[1] or counts[1] >= 2,
        .f32_vec = in_loop_kind[2] or counts[2] >= 2,
        .f64_vec = in_loop_kind[3] or counts[3] >= 2,
    };
}

/// Returns, per HIR value index, whether the backend must canonicalize that value. For the
/// result of a NaN-producing instruction the canonicalization goes right after its definition; for
/// a block parameter it goes at the start of its block, before the block's first instruction.
/// Caller owns the returned slice.
///
/// Placement (M05P/P3.5): an edge copies bits without observing them, so a possibly
/// non-canonical ("raw") value may travel through block parameters and be canonicalized only where
/// a bit-observing use reads it. Canonicalizing a parameter at block entry rewrites whatever
/// arrived, so it is only allowed for "canon-safe" parameters, whose every incoming argument is a
/// NaN-producing result, a literal that is not a non-canonical NaN, or another canon-safe
/// parameter. An argument flowing into any other parameter (e.g. one also fed by a load or a
/// bitcast, whose NaN bits must survive) is canonicalized at its definition when the parameter is
/// observed itself, directly or through further edges. A loop accumulator that is only combined arithmetically and then
/// returned after the loop is thus canonicalized once at the exit block, not on every iteration.
pub fn plan(allocator: std.mem.Allocator, mod: *const module_mod.Module, func: *const module_mod.Function) ![]bool {
    const p = try planUses(allocator, mod, func, .{});
    allocator.free(p.observed);
    return p.need;
}

/// `need` is the result of `plan`; `observed` tells the values whose NaN bits somebody sees.
pub const Plan = struct { need: []bool, observed: []bool };

pub const Uses = struct {
    raw: bool = false,
    /// Taking a lane out of a vector and putting one in only move bits.
    lanes: bool = false,
};

/// P6.R16d: with `uses.raw` the backend keeps the raw result of a canonicalized value and hands it
/// to the operands `mayReadRaw` names, block arguments included, so that a loop's chain of
/// dependent operations does not wait for the canonicalization of the value it stores.
pub fn planUses(allocator: std.mem.Allocator, mod: *const module_mod.Module, func: *const module_mod.Function, uses: Uses) !Plan {
    const n = func.values.items.len;
    const observed = try allocator.alloc(bool, n);
    errdefer allocator.free(observed);
    @memset(observed, false);
    const raw = try allocator.alloc(bool, n);
    defer allocator.free(raw);
    @memset(raw, false);
    const safe = try allocator.alloc(bool, n);
    defer allocator.free(safe);
    @memset(safe, false);
    // M05P/P4.2: `splat` copies its scalar's bits into every lane, so a splat is canon-safe exactly
    // while its operand is (refined with the parameters below). A vector accumulator started from
    // a splatted identity can then be canonicalized where it is observed, not on every iteration.
    const Splat = struct { res: ids.ValueId, op: module_mod.Operand };
    var splats: std.ArrayList(Splat) = .empty;
    defer splats.deinit(allocator);

    var transparent: std.ArrayList(ids.InstId) = .empty;
    defer transparent.deinit(allocator);

    // Direct uses, raw results and canon-safe definitions.
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.params.items) |bp| setValue(safe, bp, true); // optimistic; refined below
        for (blk.insts.items) |iid| {
            const inst = func.insts.items[iid.toIndex().?];
            if (!inst.alive) continue;
            const op = opcodes.fromId(inst.opcode) orelse return error.InvalidOpcode;
            const insensitive = nanInsensitiveUse(op);
            const rich = func.instRichOperands(iid);
            if (transparentOperand(op, 1, uses.lanes) or transparentOperand(op, 0, uses.lanes)) try transparent.append(allocator, iid);
            if (rich) |ops| {
                for (ops, 0..) |o, k| {
                    if (o == .value and !insensitive and !transparentOperand(op, k, uses.lanes)) markValue(observed, o.value);
                }
            } else if (func.instOperands(iid)) |vals| {
                if (!insensitive) for (vals, 0..) |v, k| {
                    if (!transparentOperand(op, k, uses.lanes)) markValue(observed, v);
                };
            }
            const results = func.instResults(iid) orelse &.{};
            if (producesArithNan(op)) {
                for (results) |r| {
                    setValue(safe, r, true);
                    if (r.toIndex()) |ri| {
                        if (ri < n and fpFormat(&mod.types, func.values.items[ri].ty) != null) raw[ri] = true;
                    }
                }
            } else if (op == .splat and results.len == 1 and rich != null and rich.?.len == 1) {
                setValue(safe, results[0], true); // optimistic; refined below
                try splats.append(allocator, .{ .res = results[0], .op = rich.?[0] });
            } else if (op == .const_op and results.len == 1) {
                const lit_ok = if (rich) |ops| ops.len == 1 and ops[0] == .literal and literalCanonSafe(&mod.types, ops[0].literal) else false;
                setValue(safe, results[0], lit_ok);
            }
        }
    }

    // Greatest fixpoint: a parameter stays canon-safe only while every incoming argument is, a
    // splat only while its operand is.
    var changed = true;
    while (changed) {
        changed = false;
        for (splats.items) |sp| {
            const ri = sp.res.toIndex() orelse continue;
            if (ri < n and safe[ri] and !operandSafe(&mod.types, safe, sp.op)) {
                safe[ri] = false;
                changed = true;
            }
        }
        var it: EdgeIter = .{ .func = func };
        while (try it.next()) |e| {
            for (e.args, e.params) |arg, p| {
                const pi = p.toIndex() orelse continue;
                if (pi < n and safe[pi] and !operandSafe(&mod.types, safe, arg)) {
                    safe[pi] = false;
                    changed = true;
                }
            }
        }
    }

    // An observed parameter that cannot be canonicalized at entry observes its arguments, and an
    // observed result of a bit-moving operation observes the moved operands. A parameter that is not
    // observed passes its values on only to such parameters and operations (a canon-safe parameter
    // takes none of its values), so a non-canonical NaN in it stays invisible. Operands are mostly
    // defined earlier in the order, so walking backwards settles in one or two rounds.
    changed = true;
    while (changed) {
        changed = false;
        var it: EdgeIter = .{ .func = func };
        while (try it.next()) |e| {
            for (e.args, e.params) |arg, p| {
                const pi = p.toIndex() orelse continue;
                if (pi >= n or safe[pi] or arg != .value or !isObserved(observed, p) or isObserved(observed, arg.value)) continue;
                markValue(observed, arg.value);
                changed = true;
            }
        }
        var t = transparent.items.len;
        while (t > 0) {
            t -= 1;
            const iid = transparent.items[t];
            const results = func.instResults(iid) orelse continue;
            if (results.len != 1 or !isObserved(observed, results[0])) continue;
            const op = opcodes.fromId(func.insts.items[iid.toIndex().?].opcode).?;
            if (func.instRichOperands(iid)) |ops| {
                for (ops, 0..) |o, k| {
                    if (o != .value or !transparentOperand(op, k, uses.lanes) or isObserved(observed, o.value)) continue;
                    markValue(observed, o.value);
                    changed = true;
                }
            } else if (func.instOperands(iid)) |vals| {
                for (vals, 0..) |v, k| {
                    if (!transparentOperand(op, k, uses.lanes) or isObserved(observed, v)) continue;
                    markValue(observed, v);
                    changed = true;
                }
            }
        }
    }

    // Propagate rawness to canon-safe parameters until nothing changes (monotone).
    changed = true;
    while (changed) {
        changed = false;
        var it: EdgeIter = .{ .func = func };
        while (try it.next()) |e| {
            for (e.args, e.params) |arg, p| {
                if (arg != .value) continue;
                const as_raw = uses.raw and !isObserved(observed, p) and arg.value.toIndex().? < n and raw[arg.value.toIndex().?];
                if (!as_raw and !rawOut(observed, raw, arg.value)) continue;
                const pi = p.toIndex() orelse continue;
                if (pi < n and safe[pi] and !raw[pi]) {
                    raw[pi] = true;
                    changed = true;
                }
            }
        }
    }

    const need = try allocator.alloc(bool, n);
    errdefer allocator.free(need);
    for (need, raw, observed) |*d, r, o| d.* = r and o;
    return .{ .need = need, .observed = observed };
}

/// Whether every use `iid` makes of `v` may read any NaN encoding: `observed` comes from `planUses`.
pub fn mayReadRaw(func: *const module_mod.Function, iid: ids.InstId, op: opcodes.Opcode, v: ids.ValueId, observed: []const bool) !bool {
    var found = false;
    const unseen = blk: {
        const results = func.instResults(iid) orelse break :blk false;
        break :blk results.len == 1 and !isObserved(observed, results[0]);
    };
    if (func.instRichOperands(iid)) |ops| {
        for (ops, 0..) |o, k| {
            if (o != .value or !ids.ValueId.eql(o.value, v)) continue;
            if (!nanInsensitiveUse(op) and !(unseen and transparentOperand(op, k, false))) return false;
            found = true;
        }
    } else if (func.instOperands(iid)) |vals| {
        for (vals, 0..) |o, k| {
            if (!ids.ValueId.eql(o, v)) continue;
            if (!nanInsensitiveUse(op) and !(unseen and transparentOperand(op, k, false))) return false;
            found = true;
        }
    }
    var it: EdgeIter = .{ .func = func };
    it.load(iid);
    while (try it.current()) |e| {
        for (e.args, e.params) |arg, p| {
            if (arg != .value or !ids.ValueId.eql(arg.value, v)) continue;
            if (isObserved(observed, p)) return false;
            found = true;
        }
    }
    return found;
}

/// Iterates the (arguments, target parameters) pairs of every edge of the live blocks.
const EdgeIter = struct {
    func: *const module_mod.Function,
    blk_pos: usize = 0,
    inst_pos: usize = 0,
    edges: [2]module_mod.Edge = undefined,
    edge_count: usize = 0,
    edge_pos: usize = 0,
    cases: []const module_mod.SwitchCase = &.{},
    case_pos: usize = 0,

    const Item = struct { args: []const module_mod.Operand, params: []const ids.ValueId };

    fn next(self: *EdgeIter) !?Item {
        const f = self.func;
        while (true) {
            if (try self.current()) |e| return e;
            if (self.blk_pos >= f.block_order.items.len) return null;
            const blk = &f.blocks.items[f.block_order.items[self.blk_pos].toIndex().?];
            if (!blk.alive or self.inst_pos >= blk.insts.items.len) {
                self.blk_pos += 1;
                self.inst_pos = 0;
                continue;
            }
            const iid = blk.insts.items[self.inst_pos];
            self.inst_pos += 1;
            if (!f.insts.items[iid.toIndex().?].alive) continue;
            self.load(iid);
        }
    }

    /// Points the iterator at the edges of one instruction, `current` then returns them.
    fn load(self: *EdgeIter, iid: ids.InstId) void {
        self.edge_count = 0;
        self.edge_pos = 0;
        self.cases = &.{};
        self.case_pos = 0;
        switch (self.func.instExtra(iid) orelse .none) {
            .jump => |edge| {
                self.edges[0] = edge;
                self.edge_count = 1;
            },
            .branch => |br| {
                self.edges = .{ br.then_edge, br.else_edge };
                self.edge_count = 2;
            },
            .switch_data => |sw| {
                self.edges[0] = sw.default_edge;
                self.edge_count = 1;
                self.cases = sw.cases.slice(module_mod.SwitchCase, self.func.switch_cases.items);
            },
            else => {},
        }
    }

    fn current(self: *EdgeIter) !?Item {
        if (self.edge_pos < self.edge_count) {
            self.edge_pos += 1;
            return try item(self.func, self.edges[self.edge_pos - 1]);
        }
        if (self.case_pos < self.cases.len) {
            self.case_pos += 1;
            return try item(self.func, self.cases[self.case_pos - 1].edge);
        }
        return null;
    }

    fn item(f: *const module_mod.Function, edge: module_mod.Edge) !Item {
        const ti = edge.target.toIndex() orelse return error.InvalidEdge;
        if (ti >= f.blocks.items.len) return error.InvalidEdge;
        const params = f.blocks.items[ti].params.items;
        const args = edge.args.slice(module_mod.Operand, f.edge_arg_pool.items);
        if (args.len != params.len) return error.InvalidEdge;
        return .{ .args = args, .params = params };
    }
};

/// Whether canonicalizing a value equal to this literal is the identity: anything but a
/// non-canonical f32/f64 NaN (integer, boolean, null and f16/bf16 literals are never canonicalized
/// by this plan).
fn literalCanonSafe(pool: *const types_mod.TypePool, lit: module_mod.Literal) bool {
    return switch (lit) {
        .float_f64 => |f| !std.math.isNan(f) or @as(u64, @bitCast(f)) == canonical_f64,
        .float_bits => |fb| switch (fpFormat(pool, fb.ty) orelse return true) {
            .f32 => blk: {
                if (fb.bits >> 32 != 0) break :blk false;
                const b: u32 = @truncate(fb.bits);
                break :blk !std.math.isNan(@as(f32, @bitCast(b))) or b == canonical_f32;
            },
            .f64 => !std.math.isNan(@as(f64, @bitCast(fb.bits))) or fb.bits == canonical_f64,
        },
        else => true,
    };
}

fn operandSafe(pool: *const types_mod.TypePool, safe: []const bool, o: module_mod.Operand) bool {
    return switch (o) {
        .value => |v| blk: {
            const vi = v.toIndex() orelse break :blk false;
            break :blk vi < safe.len and safe[vi];
        },
        .literal => |lit| literalCanonSafe(pool, lit),
    };
}

fn setValue(arr: []bool, v: anytype, x: bool) void {
    const vi = v.toIndex() orelse return;
    if (vi < arr.len) arr[vi] = x;
}

/// A value leaves its definition (or block entry) still raw when it is raw and nothing there
/// canonicalizes it, i.e. it has no bit-observing use of its own.
fn rawOut(observed: []const bool, raw: []const bool, v: anytype) bool {
    const vi = v.toIndex() orelse return false;
    return vi < raw.len and raw[vi] and !observed[vi];
}

fn isObserved(observed: []const bool, v: ids.ValueId) bool {
    const vi = v.toIndex() orelse return true;
    return vi >= observed.len or observed[vi]; // unknown values count as observed
}

fn markValue(observed: []bool, v: anytype) void {
    const vi = v.toIndex() orelse return;
    if (vi < observed.len) observed[vi] = true;
}

/// Test helper: plans `src` (one function) and returns `need` in definition order — for each
/// block in layout order its parameters, then its instruction results.
fn planInOrder(src: [:0]const u8, out: []bool) !usize {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const diag = @import("../core/diag.zig");
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    const func = &mod.functions.items[0];
    const need = try plan(std.testing.allocator, &mod, func);
    defer std.testing.allocator.free(need);
    var k: usize = 0;
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        for (blk.params.items) |p| {
            out[k] = need[p.toIndex().?];
            k += 1;
        }
        for (blk.insts.items) |iid| {
            for (func.instResults(iid) orelse &.{}) |r| {
                out[k] = need[r.toIndex().?];
                k += 1;
            }
        }
    }
    return k;
}

fn expectPlan(src: [:0]const u8, expected: []const bool) !void {
    var got: [64]bool = undefined;
    const k = try planInOrder(src, &got);
    try std.testing.expectEqual(expected.len, k);
    try std.testing.expectEqualSlices(bool, expected, got[0..k]);
}

test "P6.R11 a raw value may enter a parameter fed by a load while nobody reads its bits" {
    // Order: y x (entry), s c (head), t (body), r q (done). `%s` starts from a load, so it cannot be
    // canonicalized at entry; only the divided result is returned.
    try expectPlan(
        \\hir 0.1
        \\module @canon
        \\func @f(%p: ptr<host>, %n: isize) -> f64 {
        \\entry:
        \\    %y = load.f64 %p [align(8)]
        \\    %x = load.f64 %p [align(8)]
        \\    jump head(%x)
        \\head(%s: f64):
        \\    %c = fcmp.olt %s, %y
        \\    branch %c, body, done(%s)
        \\body:
        \\    %t = fsub %s, %y
        \\    jump head(%t)
        \\done(%r: f64):
        \\    %q = fdiv %r, %y
        \\    ret %q
        \\}
    , &.{ false, false, false, false, false, false, true });
    // Order as above, without `%q`: the returned `%r` observes `%s` through one more edge, and that
    // observes `%t`.
    try expectPlan(
        \\hir 0.1
        \\module @canon
        \\func @f(%p: ptr<host>, %n: isize) -> f64 {
        \\entry:
        \\    %y = load.f64 %p [align(8)]
        \\    %x = load.f64 %p [align(8)]
        \\    jump head(%x)
        \\head(%s: f64):
        \\    %c = fcmp.olt %s, %y
        \\    branch %c, body, done(%s)
        \\body:
        \\    %t = fsub %s, %y
        \\    jump head(%t)
        \\done(%r: f64):
        \\    ret %r
        \\}
    , &.{ false, false, false, false, true, false });
}

test "plan canonicalizes only NaN-producing FP values with bit-observing uses" {
    // Order: m s c q n r k t (entry), v (x param), w.
    // %s and %t only reach %v, which is merely added: no canonicalization on the edges (P3.5).
    // %r only reaches the fadd through a negation (P6.R2).
    try expectPlan(
        \\hir 0.1
        \\module @canon
        \\func @f(%a: f64, %b: f64, %p: ptr<host>) -> f64 {
        \\entry:
        \\    %m = fmul %a, %b
        \\    %s = fadd %m, %a
        \\    %c = fcmp.olt %s, %b
        \\    %q = fdiv %a, %b
        \\    store %p, %q [align(8)]
        \\    %n = fneg %a
        \\    %r = fsub %a, %b
        \\    %k = fneg %r
        \\    %t = fsqrt %a
        \\    branch %c, x(%t), x(%s)
        \\x(%v: f64):
        \\    %w = fadd %v, %k
        \\    ret %w
        \\}
    , &.{ false, false, false, true, false, false, false, false, false, true });
}

test "P3.5 plan: loop accumulator is canonicalized once at the exit block, not per iteration" {
    // Order: z (entry), i acc go (lp), px xv m acc1 i1 (body), r bits (done): only %r.
    try expectPlan(
        \\hir 0.1
        \\module @dot
        \\func @f(%a: ptr<host>, %n: isize) -> i64 {
        \\entry:
        \\    %z = const.f64 0.0
        \\    jump lp(0, %z)
        \\lp(%i: isize, %acc: f64):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done(%acc)
        \\body:
        \\    %px = ptrindex.f64 %a, %i
        \\    %xv = load.f64 %px [align(8)]
        \\    %m = fmul %xv, %xv
        \\    %acc1 = fadd %acc, %m
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %acc1)
        \\done(%r: f64):
        \\    %bits = bitcast.i64 %r
        \\    ret %bits
        \\}
    , &.{ false, false, false, false, false, false, false, false, false, true, false });
}

test "M05P/P4.2 plan: a vector accumulator started from a splatted identity is canonicalized once after the loop; a splat of bit-preserved data is not canon-safe" {
    // Order: inf sp (entry), i acc go (lp), px x m i1 (body), r b (done): only %r.
    try expectPlan(
        \\hir 0.1
        \\module @vmin
        \\func @f(%a: ptr<host>, %n: isize) -> vec<4, f32> {
        \\entry:
        \\    %inf = const.f32 inf
        \\    %sp = splat.vec<4, f32> %inf
        \\    jump lp(0, %sp)
        \\lp(%i: isize, %acc: vec<4, f32>):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done(%acc)
        \\body:
        \\    %px = ptrindex.f32 %a, %i
        \\    %x = load.vec<4, f32> %px [align(4)]
        \\    %m = fmin %acc, %x
        \\    %i1 = add %i, 4
        \\    jump lp(%i1, %m)
        \\done(%r: vec<4, f32>):
        \\    ret %r
        \\}
    , &.{ false, false, false, false, false, false, false, false, false, true });
    // The splat of a loaded scalar carries that scalar's NaN bits: the accumulator parameter is not
    // canon-safe, so the `fmin` result is canonicalized at its definition (the edge observes it).
    try expectPlan(
        \\hir 0.1
        \\module @vmin2
        \\func @f(%a: ptr<host>, %n: isize) -> vec<4, f32> {
        \\entry:
        \\    %s0 = load.f32 %a [align(4)]
        \\    %sp = splat.vec<4, f32> %s0
        \\    jump lp(0, %sp)
        \\lp(%i: isize, %acc: vec<4, f32>):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done(%acc)
        \\body:
        \\    %px = ptrindex.f32 %a, %i
        \\    %x = load.vec<4, f32> %px [align(4)]
        \\    %m = fmin %acc, %x
        \\    %i1 = add %i, 4
        \\    jump lp(%i1, %m)
        \\done(%r: vec<4, f32>):
        \\    ret %r
        \\}
    , &.{ false, false, false, false, false, false, false, true, false, false });
}

test "P3.5 plan: a parameter observed inside the loop is canonicalized at the loop header" {
    // Order: z (entry), i acc go (lp), px (body: store observes %acc), acc1 i1, r bits (done).
    try expectPlan(
        \\hir 0.1
        \\module @hdr
        \\func @f(%a: ptr<host>, %n: isize) -> i64 {
        \\entry:
        \\    %z = const.f64 0.0
        \\    jump lp(0, %z)
        \\lp(%i: isize, %acc: f64):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done(%acc)
        \\body:
        \\    %px = ptrindex.f64 %a, %i
        \\    store %px, %acc [align(8)]
        \\    %acc1 = fadd %acc, %acc
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %acc1)
        \\done(%r: f64):
        \\    %bits = bitcast.i64 %r
        \\    ret %bits
        \\}
    , &.{ false, false, true, false, false, false, false, false, false });
}

test "P3.5 plan: a parameter also fed by bit-preserved data is never canonicalized at entry" {
    // %x carries an input NaN payload that HIR requires to survive the edge, so %v is not
    // canon-safe: the raw %s is canonicalized at its definition instead.
    // Order: x s (entry), v bits (j).
    try expectPlan(
        \\hir 0.1
        \\module @mixed
        \\func @f(%a: i64, %c: bool) -> i64 {
        \\entry:
        \\    %x = bitcast.f64 %a
        \\    %s = fadd %x, %x
        \\    branch %c, j(%s), j(%x)
        \\j(%v: f64):
        \\    %bits = bitcast.i64 %v
        \\    ret %bits
        \\}
    , &.{ false, true, false, false });
}

test "P3.5 plan: non-canonical NaN literals block entry canonicalization, canonical ones do not" {
    // Order: lp(i acc) go, body(acc1 i1), done(r bits). Entry has no values.
    const tmpl_bad =
        \\hir 0.1
        \\module @lit
        \\func @f(%n: i64) -> i32 {
        \\entry:
        \\    jump lp(0, bits<f32>(0x7fc00001))
        \\lp(%i: i64, %acc: f32):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done(%acc)
        \\body:
        \\    %acc1 = fadd %acc, %acc
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %acc1)
        \\done(%r: f32):
        \\    %bits = bitcast.i32 %r
        \\    ret %bits
        \\}
    ;
    // The payload literal must reach %r unchanged when %n <= 0: %acc1 canonicalized per def.
    try expectPlan(tmpl_bad, &.{ false, false, false, true, false, false, false });
    const tmpl_ok =
        \\hir 0.1
        \\module @lit
        \\func @f(%n: i64) -> i32 {
        \\entry:
        \\    jump lp(0, bits<f32>(0x7fc00000))
        \\lp(%i: i64, %acc: f32):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done(%acc)
        \\body:
        \\    %acc1 = fadd %acc, %acc
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %acc1)
        \\done(%r: f32):
        \\    %bits = bitcast.i32 %r
        \\    ret %bits
        \\}
    ;
    try expectPlan(tmpl_ok, &.{ false, false, false, false, false, true, false });
}

test "P3.5 plan: rawness flows through a chain of parameters to the observing one" {
    // Order: s (entry), p (b1), q bits (b2).
    try expectPlan(
        \\hir 0.1
        \\module @chain
        \\func @f(%x: f32) -> i32 {
        \\entry:
        \\    %s = fsqrt %x
        \\    jump b1(%s)
        \\b1(%p: f32):
        \\    jump b2(%p)
        \\b2(%q: f32):
        \\    %bits = bitcast.i32 %q
        \\    ret %bits
        \\}
    , &.{ false, false, true, false });
}

test "M05P/P3.5 computeHoistNeeds: single exit skipped, in-loop & repeated hoisted, entry-loop guarded" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const diag = @import("../core/diag.zig");

    const analyze = struct {
        fn run(src: [:0]const u8) !HoistNeeds {
            var ctx = context.Context.init(std.testing.allocator, .{});
            defer ctx.deinit() catch unreachable;
            var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
            defer diags.deinit();
            var mod = try parser.parse(&ctx, src, &diags);
            defer mod.deinit();
            try verifier.verify(&mod, &diags, .{});
            const func = &mod.functions.items[0];
            const p = try plan(std.testing.allocator, &mod, func);
            defer std.testing.allocator.free(p);
            return computeHoistNeeds(&mod, func, p);
        }
    }.run;

    // 1. Single exit-block canonicalization -> NOT hoisted (acc starts from canonical literal 0.0).
    const h_exit = try analyze(
        \\hir 0.1
        \\module @t1
        \\func @f(%n: i64, %x: f64) -> i64 {
        \\entry:
        \\    jump lp(0, 0.0)
        \\lp(%i: i64, %acc: f64):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done(%acc)
        \\body:
        \\    %acc1 = fadd %acc, %x
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %acc1)
        \\done(%r: f64):
        \\    %bits = bitcast.i64 %r
        \\    ret %bits
        \\}
    );
    try std.testing.expect(!h_exit.any());

    // 2. In-loop canonicalization (observed via bitcast inside loop) -> hoisted.
    const h_loop = try analyze(
        \\hir 0.1
        \\module @t2
        \\func @f(%n: i64, %x: f32) -> i32 {
        \\entry:
        \\    jump lp(0, 0)
        \\lp(%i: i64, %sum: i32):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done(%sum)
        \\body:
        \\    %s = fadd %x, %x
        \\    %bs = bitcast.i32 %s
        \\    %sum1 = add %sum, %bs
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %sum1)
        \\done(%r: i32):
        \\    ret %r
        \\}
    );
    try std.testing.expect(h_loop.f32_scalar);
    try std.testing.expect(!h_loop.f64_scalar and !h_loop.f32_vec and !h_loop.f64_vec);

    // 3. Two non-loop canonicalizations -> hoisted.
    const h_two = try analyze(
        \\hir 0.1
        \\module @t3
        \\func @f(%x: f64, %y: f64) -> i64 {
        \\entry:
        \\    %a = fadd %x, %x
        \\    %b = fadd %y, %y
        \\    %ba = bitcast.i64 %a
        \\    %bb = bitcast.i64 %b
        \\    %s = add %ba, %bb
        \\    ret %s
        \\}
    );
    try std.testing.expect(h_two.f64_scalar);

    // 4. In-loop vec<4, f32> canonicalization -> hoisted.
    const h_vec = try analyze(
        \\hir 0.1
        \\module @t4
        \\requires [simd]
        \\func @f(%n: i64, %x: vec<4, f32>) -> i32 {
        \\entry:
        \\    jump lp(0, 0)
        \\lp(%i: i64, %sum: i32):
        \\    %go = icmp.slt %i, %n
        \\    branch %go, body, done(%sum)
        \\body:
        \\    %s = fadd %x, %x
        \\    %e = extractlane %s, 0
        \\    %be = bitcast.i32 %e
        \\    %sum1 = add %sum, %be
        \\    %i1 = add %i, 1
        \\    jump lp(%i1, %sum1)
        \\done(%r: i32):
        \\    ret %r
        \\}
    );
    try std.testing.expect(h_vec.f32_vec);

    // 5. Defensive guard: even if a CFG has a back-edge targeting block_order[0], NEVER hoist.
    {
        var ctx = context.Context.init(std.testing.allocator, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx,
            \\hir 0.1
            \\module @t5
            \\func @f(%n: i64, %x: f32) -> i32 {
            \\entry:
            \\    jump lp(0, 0)
            \\lp(%i: i64, %sum: i32):
            \\    %go = icmp.slt %i, %n
            \\    branch %go, body, done(%sum)
            \\body:
            \\    %s = fadd %x, %x
            \\    %bs = bitcast.i32 %s
            \\    %sum1 = add %sum, %bs
            \\    %i1 = add %i, 1
            \\    jump lp(%i1, %sum1)
            \\done(%r: i32):
            \\    ret %r
            \\}
        , &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        const func = &mod.functions.items[0];
        const p = try plan(std.testing.allocator, &mod, func);
        defer std.testing.allocator.free(p);
        // Point the latch jump in `body` at block_order[0] (`entry`) to exercise the t_pos == 0 guard.
        const entry_bid = func.block_order.items[0];
        for (func.blocks.items[func.block_order.items[2].toIndex().?].insts.items) |iid| {
            const idx = iid.toIndex().?;
            if (func.inst_extras.items[idx] == .jump) {
                func.inst_extras.items[idx].jump.target = entry_bid;
            }
        }
        const h_entry = computeHoistNeeds(&mod, func, p);
        try std.testing.expect(!h_entry.any());
    }
}

test "P6.R2 plan: sign operations and selects observe their operands only when their result is observed" {
    // %m only reaches the fsub through fneg/fabs/select/copysign magnitude; %r is stored.
    try expectPlan(
        \\hir 0.1
        \\module @t
        \\func @f(%a: f32, %b: f32, %k: bool, %o: ptr) -> void {
        \\entry:
        \\    %m = fmul %a, %b
        \\    %n = fneg %m
        \\    %u = fabs %n
        \\    %s = select %k, %u, %a
        \\    %c = fcopysign %s, %b
        \\    %r = fsub %c, %b
        \\    store %o, %r [align(4)]
        \\    ret
        \\}
    , &.{ false, false, false, false, false, true });
    // Observed at the end of the chain: the source is canonicalized. A sign source always is.
    try expectPlan(
        \\hir 0.1
        \\module @t
        \\func @f(%a: f32, %b: f32, %o: ptr) -> void {
        \\entry:
        \\    %m = fmul %a, %b
        \\    %n = fneg %m
        \\    %u = fabs %n
        \\    store %o, %u [align(4)]
        \\    %d = fdiv %a, %b
        \\    %c = fcopysign %a, %d
        \\    %r = fsub %c, %b
        \\    store %o, %r [align(4)]
        \\    ret
        \\}
    , &.{ true, false, false, true, false, true });
    // Passed on an edge: the parameter cannot be canonicalized (its NaN may be negative), so the
    // edge observes the negation and with it the product.
    try expectPlan(
        \\hir 0.1
        \\module @t
        \\func @f(%a: f32, %b: f32) -> f32 {
        \\entry:
        \\    %m = fmul %a, %b
        \\    %n = fneg %m
        \\    jump out(%n)
        \\out(%x: f32):
        \\    ret %x
        \\}
    , &.{ true, false, false });
}

test "P6.W2 plan: a vector whose lanes are only computed with needs no canonicalization" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const diag = @import("../core/diag.zig");
    const alloc = std.testing.allocator;
    const Case = struct { body: []const u8, lanes: bool = true, need: bool };
    for ([_]Case{
        .{ .body = "    %r = fadd %l, %x\n", .need = false },
        .{ .body = "    %r = fadd %l, %x\n", .lanes = false, .need = true },
        .{ .body = "    %r = fneg %l\n", .need = true }, // stored below
        .{ .body = "    %z = insertlane %w, %x, 1\n    store %p, %z [align(8)]\n    %r = fadd %l, %x\n", .need = true },
        .{ .body = "    %z = insertlane %w, %x, 1\n    %m = extractlane %z, 1\n    %r = fadd %l, %m\n", .need = false },
    }, 0..) |c, k| {
        errdefer std.debug.print("case {d}\n", .{k});
        const text = try std.fmt.allocPrint(alloc, "hir 0.1\nmodule @t\nfunc @f(%p: ptr, %v: vec<2, f64>, %x: f64) -> void {{\nentry:\n    %w = fmul %v, %v\n    %l = extractlane %w, 0\n{s}    store %p, %r [align(8)]\n    ret\n}}\n", .{c.body});
        defer alloc.free(text);
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, text, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        const func = &mod.functions.items[0];
        const p = try planUses(alloc, &mod, func, .{ .lanes = c.lanes });
        defer alloc.free(p.need);
        defer alloc.free(p.observed);
        const w = func.instResults(func.blocks.items[0].insts.items[0]).?[0];
        try std.testing.expectEqual(c.need, p.need[w.toIndex().?]);
    }
}

test "P6.R16d raw uses: a stored result goes on as it is where nobody sees its bits" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const diag = @import("../core/diag.zig");
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%p: ptr, %a: f64, %n: i64) -> f64 {
        \\entry:
        \\    %z = const.f64 0.0
        \\    jump lp(0, %z)
        \\lp(%i: i64, %s: f64):
        \\    %x = fadd %s, %a
        \\    store %p, %x [align(8)]
        \\    %m = fneg %x
        \\    %y = fmul %m, %a
        \\    store %p, %y [align(8)]
        \\    %i1 = add %i, 1
        \\    %c = icmp.slt %i1, %n
        \\    branch %c, lp(%i1, %x), out(%x)
        \\out(%r: f64):
        \\    ret %r
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 8);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    const func = &mod.functions.items[0];
    const p = try planUses(alloc, &mod, func, .{ .raw = true });
    defer alloc.free(p.need);
    defer alloc.free(p.observed);
    const body = &func.blocks.items[func.block_order.items[1].toIndex().?];
    const Find = struct {
        fn result(f: *const module_mod.Function, b: anytype, op: opcodes.Opcode) struct { ids.InstId, ids.ValueId } {
            for (b.insts.items) |iid| if (opcodes.fromId(f.insts.items[iid.toIndex().?].opcode) == op) return .{ iid, (f.instResults(iid) orelse unreachable)[0] };
            unreachable;
        }
    };
    const x = Find.result(func, body, .fadd)[1];
    const neg = Find.result(func, body, .fneg);
    const y = Find.result(func, body, .fmul)[1];
    try std.testing.expect(p.need[x.toIndex().?] and p.need[y.toIndex().?]);
    try std.testing.expect(!p.need[body.params.items[1].toIndex().?]);
    // The sign change is read by arithmetic only.
    try std.testing.expect(try mayReadRaw(func, neg[0], .fneg, x, p.observed));
    // The branch passes %x to the loop, unseen, and to the returned parameter, seen.
    const last = body.insts.items[body.insts.items.len - 1];
    try std.testing.expect(!try mayReadRaw(func, last, .branch, x, p.observed));
    for (body.insts.items) |iid| if (opcodes.fromId(func.insts.items[iid.toIndex().?].opcode) == .store) {
        try std.testing.expect(!try mayReadRaw(func, iid, .store, x, p.observed));
        try std.testing.expect(!try mayReadRaw(func, iid, .store, y, p.observed));
    };
    try std.testing.expect(followsNan(func, y, x, 4));
    try std.testing.expect(!followsNan(func, y, x, 1));
    try std.testing.expect(!followsNan(func, x, y, 8));
}
