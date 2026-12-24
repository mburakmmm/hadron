//! M05P/P6.R6: what is known about the operands of scalar integer divisions, for both native
//! selectors.
//!
//! HIR divisions trap on a zero divisor and, when signed, on MIN / -1. A selector may leave a check
//! out only when it can never fail. Two sources prove that:
//! - known bits and ranges of the operands (`x | 1` is not zero, `x & 255` is not -1);
//! - a dominating test: every path to the division passes a branch edge on which the divisor was
//!   compared. A block parameter is not zero when each incoming argument is proven on its own edge,
//!   which covers Euclid's loop with the test at the top as well as at the bottom.
//!
//! - induction for the size of 64-bit operands: `x % y` never exceeds `x`, so numbers that enter
//!   Euclid's loop below 2^32 stay below it.
//!
//! It also pairs a quotient with the remainder of the same operands in the same block, for machines
//! whose divide yields both. The second of a pair cannot trap where the first did not.
const std = @import("std");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const cfg_mod = @import("cfg.zig");
const known_bits = @import("known_bits.zig");
const budget_mod = @import("budget.zig");

const Operand = module_mod.Operand;

pub const Fact = packed struct(u8) {
    /// The divisor is not zero.
    nonzero: bool = false,
    /// Not MIN / -1 (always set for unsigned divisions).
    no_overflow: bool = false,
    /// Both 64-bit operands are below 2^32: an unsigned 32-bit divide gives the result, signed or not.
    fits_u32: bool = false,
    _: u5 = 0,
};

pub const DivFacts = struct {
    /// Fact and partner per division, keyed by instruction index. Empty without divisions.
    map: std.AutoHashMapUnmanaged(u32, Entry) = .empty,

    pub const Entry = struct {
        fact: Fact,
        /// The division of the pair: the later one for the first, the earlier one for the second.
        partner: ids.InstId = .invalid,
        second: bool = false,
    };

    pub fn deinit(self: *DivFacts, allocator: std.mem.Allocator) void {
        self.map.deinit(allocator);
    }

    pub fn get(self: *const DivFacts, iid: ids.InstId) Entry {
        return self.map.get(@intCast(iid.toIndex().?)) orelse .{ .fact = .{} };
    }
};

fn isDivision(op: ?opcodes.Opcode) bool {
    return switch (op orelse return false) {
        .sdiv, .udiv, .srem, .urem => true,
        else => false,
    };
}

fn opOf(func: *const module_mod.Function, iid: ids.InstId) ?opcodes.Opcode {
    const inst = func.insts.items[iid.toIndex().?];
    return if (inst.alive) opcodes.fromId(inst.opcode) else null;
}

fn operandsOf(func: *const module_mod.Function, iid: ids.InstId, buf: *[2]Operand) ?[2]Operand {
    if (func.instRichOperands(iid)) |r| return if (r.len == 2) r[0..2].* else null;
    const v = func.instOperands(iid) orelse return null;
    if (v.len != 2) return null;
    buf.* = .{ .{ .value = v[0] }, .{ .value = v[1] } };
    return buf.*;
}

fn sameOperand(a: Operand, b: Operand) bool {
    return switch (a) {
        .value => |v| b == .value and ids.ValueId.eql(v, b.value),
        .literal => |l| b == .literal and l == .int and b.literal == .int and l.int == b.literal.int,
    };
}

pub fn compute(allocator: std.mem.Allocator, mod: *const module_mod.Module, func: *const module_mod.Function, target: target_mod.Target) error{OutOfMemory}!DivFacts {
    var out: DivFacts = .{};
    errdefer out.deinit(allocator);
    var found = false;
    scan: for (func.block_order.items) |bid| for (func.blocks.items[bid.toIndex().?].insts.items) |iid| {
        if (isDivision(opOf(func, iid))) {
            found = true;
            break :scan;
        }
    };
    if (!found) return out;

    var cfg = try cfg_mod.CfgAnalysis.compute(allocator, func);
    defer cfg.deinit(allocator);
    const f_idx = (@intFromPtr(func) - @intFromPtr(mod.functions.items.ptr)) / @sizeOf(module_mod.Function);
    var budget = budget_mod.WorkBudget.forOptLevel(2);
    var facts = known_bits.ValueFacts.compute(allocator, mod, @fromBackingInt(@intCast(f_idx)), &cfg, target, &budget) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.InvalidFunction => return out,
    };
    defer facts.deinit(allocator);
    const p: Prover = .{ .mod = mod, .func = func, .target = target, .cfg = &cfg, .facts = &facts };

    for (func.block_order.items) |bid| {
        if (!cfg.isReachable(bid)) continue;
        // The latest divisions of the block without a partner.
        var recent: [8]ids.InstId = undefined;
        var n: usize = 0;
        for (func.blocks.items[bid.toIndex().?].insts.items) |iid| {
            const op = opOf(func, iid);
            if (!isDivision(op)) continue;
            var buf: [2]Operand = undefined;
            const ops = operandsOf(func, iid, &buf) orelse continue;
            const ty = func.values.items[func.instResults(iid).?[0].toIndex().?].ty;
            const w = known_bits.bitWidthForType(mod, ty, target.pointer_bits) orelse continue;
            const signed = op == .sdiv or op == .srem;
            const a = p.factOf(ops[0], ty, w);
            const b = p.factOf(ops[1], ty, w);
            const mask = known_bits.widthMask(w);
            const limit = std.math.maxInt(u32); // as signed 64-bit numbers these are not negative either
            var entry: DivFacts.Entry = .{ .fact = .{
                .nonzero = p.nonZero(ops[1], ty, w, bid, 4),
                .no_overflow = !signed or b.range.umax < mask or b.kb.zeros & mask != 0 or
                    a.range.smin > known_bits.signedMinForWidth(w) or a.kb.zeros & known_bits.signBitMask(w) != 0 or a.kb.ones & (mask >> 1) != 0,
                .fits_u32 = w == 64 and p.below(ops[0], ty, limit) and p.below(ops[1], ty, limit),
            } };

            for (recent[0..n], 0..) |other, k| {
                const oop = opOf(func, other).?;
                const complement: opcodes.Opcode = switch (op.?) {
                    .sdiv => .srem,
                    .srem => .sdiv,
                    .udiv => .urem,
                    else => .udiv,
                };
                var obuf: [2]Operand = undefined;
                const oops = operandsOf(func, other, &obuf).?;
                const oty = func.values.items[func.instResults(other).?[0].toIndex().?].ty;
                if (oop != complement or !ids.TypeId.eql(oty, ty) or !sameOperand(oops[0], ops[0]) or !sameOperand(oops[1], ops[1])) continue;
                out.map.getPtr(@intCast(other.toIndex().?)).?.partner = iid;
                entry.partner = other;
                entry.second = true;
                std.mem.copyForwards(ids.InstId, recent[k .. n - 1], recent[k + 1 .. n]);
                n -= 1;
                break;
            }
            try out.map.put(allocator, @intCast(iid.toIndex().?), entry);
            if (entry.second) continue;
            if (n == recent.len) {
                std.mem.copyForwards(ids.InstId, recent[0 .. n - 1], recent[1..n]);
                n -= 1;
            }
            recent[n] = iid;
            n += 1;
        }
    }
    return out;
}

const Prover = struct {
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    target: target_mod.Target,
    cfg: *const cfg_mod.CfgAnalysis,
    facts: *const known_bits.ValueFacts,

    fn factOf(p: *const Prover, o: Operand, ty: ids.TypeId, w: u8) known_bits.FactPair {
        return switch (o) {
            .value => |v| p.facts.get(v) orelse .unknownFor(w),
            .literal => p.facts.resolveOperandFact(p.mod, p.target, o, ty) orelse .unknownFor(w),
        };
    }

    /// Whether `o` is not zero whenever control is in block `at`.
    fn nonZero(p: *const Prover, o: Operand, ty: ids.TypeId, w: u8, at: ids.BlockId, depth: u32) bool {
        const f = p.factOf(o, ty, w);
        if (f.range.umin > 0 or f.kb.isNonZero()) return true;
        if (o != .value) return false;
        const v = o.value;
        // A test on the only edge into a dominator of `at`.
        var c = at;
        var steps: u32 = 0;
        while (steps < 16) : (steps += 1) {
            const preds = p.cfg.preds(c);
            if (preds.len == 1 and p.edgeTests(@fromBackingInt(preds[0]), c, v)) return true;
            const up = p.cfg.idom[c.toIndex().?];
            if (up >= p.cfg.num_blocks or up == c.toIndex().?) break;
            c = @fromBackingInt(up);
        }
        // A parameter: each edge brings a value that is not zero there.
        if (depth == 0) return false;
        const def = p.func.values.items[v.toIndex().?].def;
        if (def != .block_param) return false;
        const block = def.block_param.block;
        const preds = p.cfg.preds(block);
        if (preds.len == 0) return false;
        for (preds) |pi| {
            const pred: ids.BlockId = @fromBackingInt(pi);
            const args = p.onlyEdgeArgs(pred, block) orelse return false;
            const a = args[def.block_param.index];
            if (a == .value and ids.ValueId.eql(a.value, v)) continue; // unchanged on this edge
            if (a == .value and p.edgeTests(pred, block, a.value)) continue;
            if (!p.nonZero(a, ty, w, pred, depth - 1)) return false;
        }
        return true;
    }

    /// Whether `o` <= `limit` as an unsigned 64-bit number, where `limit` is 2^k - 1.
    fn below(p: *const Prover, o: Operand, ty: ids.TypeId, limit: u64) bool {
        var search: Below = .{ .p = p, .ty = ty, .limit = limit };
        return search.holds(o);
    }

    /// Induction over loops: a parameter whose proof is under way is assumed to hold. The first
    /// iteration does not use the assumption (its edges come from outside), later ones use it for
    /// the iteration before, and the result counts only when every parameter's proof completes.
    const Below = struct {
        p: *const Prover,
        ty: ids.TypeId,
        limit: u64,
        assumed: [16]ids.ValueId = undefined,
        n: usize = 0,
        steps: u32 = 0,

        fn holds(s: *Below, o: Operand) bool {
            const func = s.p.func;
            if (s.p.factOf(o, s.ty, 64).range.umax <= s.limit) return true;
            if (o != .value) return false;
            const v = o.value;
            for (s.assumed[0..s.n]) |x| if (ids.ValueId.eql(x, v)) return true;
            s.steps += 1;
            if (s.steps > 64) return false;
            switch (func.values.items[v.toIndex().?].def) {
                .block_param => |bp| {
                    const preds = s.p.cfg.preds(bp.block);
                    if (s.n == s.assumed.len or preds.len == 0) return false;
                    const mark = s.n;
                    s.assumed[s.n] = v;
                    s.n += 1;
                    for (preds) |pi| {
                        const args = s.p.onlyEdgeArgs(@fromBackingInt(pi), bp.block);
                        if (args == null or !s.holds(args.?[bp.index])) {
                            // Nothing may rest on `v` any more, nor on what was proven from it.
                            s.n = mark;
                            return false;
                        }
                    }
                    return true;
                },
                .inst_result => |ir| {
                    const op = opOf(func, ir.inst) orelse return false;
                    if (op == .select) {
                        const r = func.instRichOperands(ir.inst);
                        const vals = func.instOperands(ir.inst);
                        const x: Operand = if (r) |ops| ops[1] else .{ .value = vals.?[1] };
                        const y: Operand = if (r) |ops| ops[2] else .{ .value = vals.?[2] };
                        return s.holds(x) and s.holds(y);
                    }
                    var buf: [2]Operand = undefined;
                    const ops = operandsOf(func, ir.inst, &buf) orelse return false;
                    return switch (op) {
                        // The remainder is at most the dividend and below the divisor.
                        .urem => s.holds(ops[0]) or s.holds(ops[1]),
                        .udiv, .lshr => s.holds(ops[0]),
                        .bit_and => s.holds(ops[0]) or s.holds(ops[1]),
                        .bit_or, .bit_xor => s.holds(ops[0]) and s.holds(ops[1]),
                        else => false,
                    };
                },
                else => return false,
            }
        }
    };

    fn terminator(p: *const Prover, b: ids.BlockId) ?ids.InstId {
        const insts = p.func.blocks.items[b.toIndex().?].insts.items;
        return if (insts.len == 0) null else insts[insts.len - 1];
    }

    /// Arguments of the edge `from` -> `to`; null when there are two such edges or a switch.
    fn onlyEdgeArgs(p: *const Prover, from: ids.BlockId, to: ids.BlockId) ?[]const Operand {
        const edge: module_mod.Edge = switch (p.func.instExtra(p.terminator(from) orelse return null) orelse return null) {
            .jump => |e| e,
            .branch => |br| blk: {
                const t = ids.BlockId.eql(br.then_edge.target, to);
                if (t == ids.BlockId.eql(br.else_edge.target, to)) return null;
                break :blk if (t) br.then_edge else br.else_edge;
            },
            else => return null,
        };
        return edge.args.slice(Operand, p.func.edge_arg_pool.items);
    }

    /// Whether taking the edge `from` -> `to` implies that `v` is not zero.
    fn edgeTests(p: *const Prover, from: ids.BlockId, to: ids.BlockId, v: ids.ValueId) bool {
        const term = p.terminator(from) orelse return false;
        const extra = p.func.instExtra(term) orelse return false;
        if (extra != .branch) return false;
        const on_true = ids.BlockId.eql(extra.branch.then_edge.target, to);
        if (on_true == ids.BlockId.eql(extra.branch.else_edge.target, to)) return false;
        const cond: Operand = if (p.func.instRichOperands(term)) |r| r[0] else .{ .value = p.func.instOperands(term).?[0] };
        if (cond != .value) return false;
        const def = p.func.values.items[cond.value.toIndex().?].def;
        if (def != .inst_result) return false;
        const cmp = def.inst_result.inst;
        const op = opOf(p.func, cmp) orelse return false;
        var buf: [2]Operand = undefined;
        const ops = operandsOf(p.func, cmp, &buf) orelse return false;
        if (ops[0] != .value or !ids.ValueId.eql(ops[0].value, v)) return false;
        const ty = p.func.values.items[v.toIndex().?].ty;
        const w = known_bits.bitWidthForType(p.mod, ty, p.target.pointer_bits) orelse return false;
        const k = p.factOf(ops[1], ty, w);
        const zero = k.range.umax == 0;
        // The comparison that holds on this edge.
        const holds: opcodes.Opcode = if (on_true) op else switch (op) {
            .icmp_eq => .icmp_ne,
            .icmp_ne => .icmp_eq,
            .icmp_ule => .icmp_ugt,
            .icmp_ult => .icmp_uge,
            .icmp_sle => .icmp_sgt,
            .icmp_slt => .icmp_sge,
            .icmp_uge => .icmp_ult,
            .icmp_ugt => .icmp_ule,
            .icmp_sge => .icmp_slt,
            .icmp_sgt => .icmp_sle,
            else => return false,
        };
        return switch (holds) {
            .icmp_ne => zero,
            .icmp_eq => k.range.umin > 0,
            .icmp_ugt => true,
            .icmp_uge => k.range.umin > 0,
            .icmp_sgt => k.range.smin >= 0,
            .icmp_sge => k.range.smin > 0,
            .icmp_slt => k.range.smax <= 0,
            .icmp_sle => k.range.smax < 0,
            else => false,
        };
    }
};

test "P6.R6 div_facts: checks go only where no path can fail them; quotient and remainder pair up" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    const Case = struct { body: []const u8, z: bool = false, o: bool = true, f: bool = false, pairs: u32 = 0 };
    const cases = [_]Case{
        // Nothing known; a signed division may also overflow.
        .{ .body = "entry:\n %r = udiv %x, %y\n ret %r" },
        .{ .body = "entry:\n %r = sdiv %x, %y\n ret %r", .o = false },
        .{ .body = "entry:\n %r = udiv %x, 0\n ret %r" },
        // Known bits of either operand.
        .{ .body = "entry:\n %d = or %y, 1\n %r = sdiv %x, %d\n ret %r", .z = true, .o = false },
        .{ .body = "entry:\n %d = and %y, 254\n %r = sdiv %x, %d\n ret %r" },
        .{ .body = "entry:\n %n = lshr %x, 1\n %r = srem %n, %y\n ret %r" },
        .{ .body = "entry:\n %r = sdiv %x, -1\n ret %r", .z = true, .o = false },
        .{ .body = "entry:\n %r = sdiv %x, -2\n ret %r", .z = true },
        // Tests on the edge into the division, both senses, and through a dominating block.
        .{ .body = "entry:\n %c = icmp.ne %y, 0\n branch %c, a, b\na:\n %r = udiv %x, %y\n ret %r\nb:\n ret 0", .z = true },
        .{ .body = "entry:\n %c = icmp.eq %y, 0\n branch %c, b, a\na:\n %r = udiv %x, %y\n ret %r\nb:\n ret 0", .z = true },
        .{ .body = "entry:\n %c = icmp.sgt %y, 0\n branch %c, a, b\na:\n %k = icmp.eq %x, 3\n branch %k, d, e\nd:\n jump e\ne:\n %r = udiv %x, %y\n ret %r\nb:\n ret 0", .z = true },
        .{ .body = "entry:\n %c = icmp.slt %y, 0\n branch %c, a, b\na:\n %r = udiv %x, %y\n ret %r\nb:\n ret 0", .z = true },
        // Not enough: the other edge, a comparison that zero passes, another value, a join, equality with 5 excluded.
        .{ .body = "entry:\n %c = icmp.ne %y, 0\n branch %c, b, a\na:\n %r = udiv %x, %y\n ret %r\nb:\n ret 0" },
        .{ .body = "entry:\n %c = icmp.sge %y, 0\n branch %c, a, b\na:\n %r = udiv %x, %y\n ret %r\nb:\n ret 0" },
        .{ .body = "entry:\n %c = icmp.slt %y, 1\n branch %c, a, b\na:\n %r = udiv %x, %y\n ret %r\nb:\n ret 0" },
        .{ .body = "entry:\n %c = icmp.ne %x, 0\n branch %c, a, b\na:\n %r = udiv %x, %y\n ret %r\nb:\n ret 0" },
        .{ .body = "entry:\n %c = icmp.ne %y, 0\n branch %c, a, b\na:\n jump b\nb:\n %r = udiv %x, %y\n ret %r" },
        .{ .body = "entry:\n %c = icmp.ne %y, 0\n branch %c, b, a\na:\n jump b\nb:\n %r = udiv %x, %y\n ret %r" },
        .{ .body = "entry:\n %c = icmp.ne %y, 5\n branch %c, a, b\na:\n %r = udiv %x, %y\n ret %r\nb:\n ret 0" },
        .{ .body = "entry:\n %c = icmp.ne %y, 0\n branch %c, a, a\na:\n %r = udiv %x, %y\n ret %r" },
        // Euclid, test at the top and at the bottom.
        .{ .body = "entry:\n jump l(%x, %y)\nl(%a: i64, %b: i64):\n %c = icmp.ne %b, 0\n branch %c, s, e\ns:\n %t = urem %a, %b\n jump l(%b, %t)\ne:\n ret %a", .z = true },
        .{ .body = "entry:\n %c = icmp.ne %y, 0\n branch %c, s(%x, %y), e(%x)\ns(%a: i64, %b: i64):\n %t = urem %a, %b\n %d = icmp.ne %t, 0\n branch %d, s(%b, %t), e(%b)\ne(%r: i64):\n ret %r", .z = true },
        // The back edge brings a value nobody tested.
        .{ .body = "entry:\n %c = icmp.ne %y, 0\n branch %c, s(%x, %y), e(%x)\ns(%a: i64, %b: i64):\n %t = urem %a, %b\n %d = icmp.ne %a, 0\n branch %d, s(%b, %t), e(%b)\ne(%r: i64):\n ret %r" },
        // Size: exact limits, induction, and a dividend that is too large.
        .{ .body = "entry:\n %a = and %x, 0xffffffff\n %b = lshr %y, 32\n %r = udiv %a, %b\n ret %r", .f = true },
        .{ .body = "entry:\n %a = and %x, 0xffffffff\n %b = lshr %y, 32\n %r = sdiv %a, %b\n ret %r", .f = true },
        .{ .body = "entry:\n %a = and %x, 0x1ffffffff\n %b = lshr %y, 32\n %r = udiv %a, %b\n ret %r" },
        .{ .body = "entry:\n %a = and %x, 0xffffffff\n %b = lshr %y, 31\n %r = udiv %a, %b\n ret %r" },
        .{ .body = "entry:\n %p = lshr %x, 32\n %q = lshr %y, 32\n jump l(%p, %q)\nl(%a: i64, %b: i64):\n %c = icmp.ne %b, 0\n branch %c, s, e\ns:\n %t = urem %a, %b\n jump l(%b, %t)\ne:\n ret %a", .z = true, .f = true },
        // %p is large on entry. Its failed proof must not leave it assumed for the proof of %q.
        .{ .body = "entry:\n jump l(%x, 7)\nl(%p: i64, %q: i64):\n %t = or %p, %q\n %m = and %p, %q\n %w = or %m, %p\n %r = udiv %w, 3\n %c = icmp.ugt %r, 9\n branch %c, l(%q, %p), e\ne:\n ret %t", .z = true },
        // Pairs: either order, over other instructions. Not: exchanged operands, other signedness, other block.
        .{ .body = "entry:\n %q = sdiv %x, %y\n %k = add %q, 1\n %r = srem %x, %y\n %s = add %k, %r\n ret %s", .o = false, .pairs = 1 },
        .{ .body = "entry:\n %q = urem %x, %y\n %r = udiv %x, %y\n %s = add %q, %r\n ret %s", .pairs = 1 },
        .{ .body = "entry:\n %q = udiv %x, %y\n %r = urem %y, %x\n %s = add %q, %r\n ret %s" },
        .{ .body = "entry:\n %q = udiv %x, %y\n %r = urem %x, 7\n %s = add %q, %r\n ret %s" },
        .{ .body = "entry:\n %q = udiv %x, %y\n %r = srem %x, %y\n %s = add %q, %r\n ret %s" },
        .{ .body = "entry:\n %q = udiv %x, %y\n jump a\na:\n %r = urem %x, %y\n %s = add %q, %r\n ret %s" },
        .{ .body = "entry:\n %q = udiv %x, 10\n %r = urem %x, 10\n %q2 = udiv %x, 7\n %r2 = urem %x, 7\n %a = add %q, %r\n %b = add %q2, %r2\n %s = add %a, %b\n ret %s", .z = true, .pairs = 2 },
    };
    for (cases, 0..) |c, i| {
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 8);
        defer diags.deinit();
        const src = try std.fmt.allocPrintSentinel(alloc, "hir 0.1\nmodule @t\nfunc @f(%x: i64, %y: i64) -> i64 {{\n{s}\n}}\n", .{c.body}, 0);
        defer alloc.free(src);
        errdefer std.debug.print("case {d}:\n{s}\n", .{ i, src });
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        const func = &mod.functions.items[0];
        var facts = try compute(alloc, &mod, func, target_mod.Target.x86_64_linux);
        defer facts.deinit(alloc);
        var pairs: u32 = 0;
        var first: ?Fact = null;
        for (func.block_order.items) |bid| for (func.blocks.items[bid.toIndex().?].insts.items) |iid| {
            if (!isDivision(opOf(func, iid))) continue;
            const e = facts.get(iid);
            if (first == null) first = e.fact;
            if (e.second) {
                pairs += 1;
                const back = facts.get(e.partner);
                try std.testing.expect(!back.second and ids.InstId.eql(back.partner, iid));
            }
        };
        try std.testing.expectEqual(Fact{ .nonzero = c.z, .no_overflow = c.o, .fits_u32 = c.f }, first.?);
        try std.testing.expectEqual(c.pairs, pairs);
    }
}
