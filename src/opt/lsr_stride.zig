//! P6.V2: pointers that advance by a value the loop does not change, e.g. one row of an image.
//!
//!   loop(%y):  %t = mul %y, %w; %q = ptrindex.T %a, %t; .. load %q ..; jump loop(%y + 1)
//!
//! becomes a pointer header parameter that starts at the first address and moves by `w * sizeof(T)`
//! bytes per trip. `lsr.zig` covers index factors that are constants; here the address may also be
//! built in several steps (`ptrindex`, `ptradd`).
//!
//! Semantics. Index arithmetic wraps modulo 2^64, so the difference between two trips is the same for
//! every trip and the addresses are bit-identical. As in `lsr.zig`, only an address that is read or
//! written in every trip that reaches the latch is replaced: consecutive values then lie in the same
//! allocation, and the first value of a loop without trips or the one after the last is not used.
//! The cloned start values have no side effects and no traps.

const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const cfg_mod = @import("cfg.zig");
const use_def_mod = @import("use_def.zig");
const analysis_mod = @import("analysis_manager.zig");
const budget_mod = @import("budget.zig");
const loops_mod = @import("loops.zig");
const lsr = @import("lsr.zig");
const va = @import("vec_analysis.zig");

const Operand = module_mod.Operand;
pub const pass_id = "O2-LSR-STRIDE";

/// Every pointer needs a register of its own for the whole loop.
const max_pointers = 4;
const max_chain = 24;

/// What a value grows by per trip: `k`, or `k * sym` with a value from outside the loop.
const Step = struct { k: u64 = 0, sym: ?ids.ValueId = null };

const Loop = struct {
    allocator: std.mem.Allocator,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    target: target_mod.Target,
    in_loop: []const bool,
    header: ids.BlockId,
    latch_args: []const Operand,
    /// Instructions of the loop that compute the address, operands first.
    chain: *std.ArrayList(ids.InstId),

    fn step(self: *Loop, op: Operand) error{OutOfMemory}!?Step {
        const v = switch (op) {
            .literal => return .{},
            .value => |x| x,
        };
        const vd = self.func.values.items[v.toIndex().?];
        const iid = switch (vd.def) {
            .func_param => return .{},
            .block_param => |bp| {
                if (!self.in_loop[bp.block.toIndex().?]) return .{};
                if (!ids.BlockId.eql(bp.block, self.header) or !ids.TypeId.eql(vd.ty, types.TypePool.isize_id)) return null;
                const next = switch (self.latch_args[bp.index]) {
                    .value => |x| va.defInst(self.func, x) orelse return null,
                    .literal => return null,
                };
                const add = va.opcodeOf(self.func, next);
                if (add != .add and add != .sub) return null;
                var scratch: [4]Operand = undefined;
                const ops = va.instOps(self.func, next, &scratch) orelse return null;
                if (ops[0] != .value or !ids.ValueId.eql(ops[0].value, v)) return null;
                const c = va.constIntOperand(self.func, ops[1]) orelse return null;
                return .{ .k = @bitCast(if (add == .add) c else 0 -% c) };
            },
            .inst_result => |ir| ir.inst,
        };
        if (!self.in_loop[self.func.insts.items[iid.toIndex().?].block.toIndex().?]) return .{};
        const code = va.opcodeOf(self.func, iid) orelse return null;
        var scratch: [4]Operand = undefined;
        const ops = va.instOps(self.func, iid, &scratch) orelse return null;
        const pointer = code == .ptrindex or code == .ptradd;
        if (code != .const_op) {
            if (ops.len != 2) return null;
            if (!pointer and !ids.TypeId.eql(vd.ty, types.TypePool.isize_id)) return null;
            if (ops[1] == .value and !ids.TypeId.eql(va.valueType(self.func, ops[1].value), types.TypePool.isize_id)) return null;
        }
        const r: Step = switch (code) {
            .const_op => .{},
            .add, .sub, .ptradd, .ptrindex => blk: {
                const a = (try self.step(ops[0])) orelse return null;
                var b = (try self.step(ops[1])) orelse return null;
                if (code == .sub) b.k = 0 -% b.k;
                if (code == .ptrindex) b.k *%= lsr.allocStride(self.mod, self.target, self.func.insts.items[iid.toIndex().?].ty) orelse return null;
                if (a.k == 0) break :blk b;
                if (b.k == 0) break :blk a;
                if ((a.sym == null) != (b.sym == null)) return null;
                if (a.sym) |s| if (!ids.ValueId.eql(s, b.sym.?)) return null;
                break :blk .{ .k = a.k +% b.k, .sym = a.sym };
            },
            .mul => blk: {
                const a = (try self.step(ops[0])) orelse return null;
                const b = (try self.step(ops[1])) orelse return null;
                if (a.k == 0 and b.k == 0) break :blk .{};
                if (a.k != 0 and b.k != 0) return null;
                const moving = if (a.k != 0) a else b;
                const factor = if (a.k != 0) ops[1] else ops[0];
                if (va.constIntOperand(self.func, factor)) |c| break :blk .{ .k = moving.k *% @as(u64, @bitCast(c)), .sym = moving.sym };
                if (moving.sym != null or self.inLoop(factor.value)) return null;
                break :blk .{ .k = moving.k, .sym = factor.value };
            },
            .shl => blk: {
                const a = (try self.step(ops[0])) orelse return null;
                const c = va.constIntOperand(self.func, ops[1]) orelse return null;
                if (c < 0 or c >= 64) return null;
                break :blk .{ .k = a.k << @intCast(c), .sym = a.sym };
            },
            else => return null,
        };
        if (std.mem.indexOfScalar(ids.InstId, self.chain.items, iid) == null) {
            if (self.chain.items.len == max_chain) return null;
            try self.chain.append(self.allocator, iid);
        }
        return r;
    }

    fn inLoop(self: *const Loop, v: ids.ValueId) bool {
        return switch (self.func.values.items[v.toIndex().?].def) {
            .func_param => false,
            .block_param => |bp| self.in_loop[bp.block.toIndex().?],
            .inst_result => |ir| self.in_loop[self.func.insts.items[ir.inst.toIndex().?].block.toIndex().?],
        };
    }
};

const Pointer = struct { inst: ids.InstId, value: ids.ValueId, step: Step };

/// The address operand of a load or store.
fn address(func: *const module_mod.Function, iid: ids.InstId) ?ids.ValueId {
    const op = va.opcodeOf(func, iid) orelse return null;
    if (op != .load and op != .store) return null;
    var scratch: [4]Operand = undefined;
    const ops = va.instOps(func, iid, &scratch) orelse return null;
    return if (ops[0] == .value) ops[0].value else null;
}

/// Fills `ptrs` and `chain` when the rewrite pays; `ptrs` stays empty otherwise.
fn analyze(l: *Loop, cfg: *const cfg_mod.CfgAnalysis, ud: *const use_def_mod.UseDefAnalysis, lp: loops_mod.NaturalLoop, ptrs: *std.ArrayList(Pointer)) error{OutOfMemory}!void {
    const func = l.func;
    const latch = lp.latches[0];
    for (lp.body_blocks) |bb| {
        if (!cfg.dominates(bb, latch)) continue;
        for (func.blocks.items[bb.toIndex().?].insts.items) |iid| {
            const p = address(func, iid) orelse continue;
            const def = va.defInst(func, p) orelse continue;
            if (!l.in_loop[func.insts.items[def.toIndex().?].block.toIndex().?]) continue;
            const known = for (ptrs.items) |x| {
                if (ids.ValueId.eql(x.value, p)) break true;
            } else false;
            if (known) continue;
            const len = l.chain.items.len;
            const s = try l.step(.{ .value = p }) orelse {
                l.chain.shrinkRetainingCapacity(len);
                continue;
            };
            if (s.sym == null or s.k == 0) {
                l.chain.shrinkRetainingCapacity(len);
                continue;
            }
            if (ptrs.items.len == max_pointers) return ptrs.clearRetainingCapacity();
            try ptrs.append(l.allocator, .{ .inst = def, .value = p, .step = s });
        }
    }
    if (ptrs.items.len == 0) return;
    var rewritten: [max_pointers]ids.InstId = undefined;
    for (ptrs.items, 0..) |p, k| rewritten[k] = p.inst;
    var rest: std.ArrayList(ids.InstId) = .empty;
    defer rest.deinit(l.allocator);
    for (l.chain.items) |c| {
        if (std.mem.indexOfScalar(ids.InstId, rewritten[0..ptrs.items.len], c) == null) try rest.append(l.allocator, c);
    }
    // Every pointer costs an addition per trip; a scaled last step would have been part of its access.
    const saved = try lsr.deadChainWeight(l.allocator, func, ud, rest.items, rewritten[0..ptrs.items.len]);
    if (saved <= ptrs.items.len) ptrs.clearRetainingCapacity();
}

fn mapped(map: *const std.AutoHashMapUnmanaged(u32, Operand), op: Operand) Operand {
    return switch (op) {
        .value => |v| map.get(@intCast(v.toIndex().?)) orelse op,
        .literal => op,
    };
}

/// The result when the constants decide it: loops start at constants more often than not.
fn folded(func: *const module_mod.Function, op: opcodes.Opcode, ops: []const Operand) ?Operand {
    const b = va.constIntOperand(func, ops[ops.len - 1]);
    if (op == .const_op) return .{ .literal = .{ .int = b orelse return null } };
    if (b == 0 and op != .mul) return ops[0];
    if (op == .ptradd or op == .ptrindex) return null;
    const a = va.constIntOperand(func, ops[0]);
    if (op == .add and a == 0) return ops[1];
    if (op == .mul and (a == 0 or b == 0)) return .{ .literal = .{ .int = 0 } };
    const x = a orelse return null;
    const y = b orelse return null;
    return .{ .literal = .{ .int = switch (op) {
        .add => x +% y,
        .sub => x -% y,
        .mul => x *% y,
        .shl => x << @intCast(y),
        else => return null,
    } } };
}

fn rewrite(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, lp: loops_mod.NaturalLoop, pre: ids.BlockId, chain: []const ids.InstId, ptrs: []const Pointer) module_mod.ModuleError!void {
    const isz = types.TypePool.isize_id;
    const latch = lp.latches[0];
    var map: std.AutoHashMapUnmanaged(u32, Operand) = .empty;
    defer map.deinit(allocator);
    for (func.blocks.items[lp.header.toIndex().?].params.items, lsr.edgeArgs(func, pre, lp.header).?) |p, a| try map.put(allocator, @intCast(p.toIndex().?), a);

    // The addresses of the first trip, in front of the loop.
    var pb: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = pre, .cursor = func.blocks.items[pre.toIndex().?].insts.items.len - 1 };
    for (chain) |iid| {
        var scratch: [4]Operand = undefined;
        var ops: [2]Operand = undefined;
        const old = va.instOps(func, iid, &scratch).?;
        for (old, ops[0..old.len]) |o, *n| n.* = mapped(&map, o);
        const res = func.instResults(iid).?[0];
        const op = va.opcodeOf(func, iid).?;
        const new: Operand = folded(func, op, ops[0..old.len]) orelse
            .{ .value = try pb.value(op, func.insts.items[iid.toIndex().?].ty, ops[0..old.len], va.valueType(func, res), .none) };
        try map.put(allocator, @intCast(res.toIndex().?), new);
    }

    var first: [max_pointers]Operand = undefined;
    var next: [max_pointers]Operand = undefined;
    var bytes: [max_pointers]ids.ValueId = undefined;
    var lb: va.Builder = .{ .allocator = allocator, .mod = mod, .func = func, .block = latch, .cursor = func.blocks.items[latch.toIndex().?].insts.items.len - 1 };
    for (ptrs, 0..) |p, k| {
        first[k] = mapped(&map, .{ .value = p.value });
        bytes[k] = for (ptrs[0..k], bytes[0..k]) |q, b| {
            if (q.step.k == p.step.k and ids.ValueId.eql(q.step.sym.?, p.step.sym.?)) break b;
        } else if (p.step.k == 1) p.step.sym.? else try pb.binop(.mul, .{ .value = p.step.sym.? }, .{ .literal = .{ .int = @as(i64, @bitCast(p.step.k)) } }, isz);
        const ty = va.valueType(func, p.value);
        const param = try func.addBlockParam(allocator, lp.header, ty, &mod.types, mod.ctx.limits);
        next[k] = .{ .value = try lb.value(.ptradd, types.TypePool.void_id, &.{ .{ .value = param }, .{ .value = bytes[k] } }, ty, .none) };
        _ = use_def_mod.replaceAllUses(func, p.value, param);
        va.eraseInst(func, p.inst);
        lb.cursor = func.blocks.items[latch.toIndex().?].insts.items.len - 1;
    }
    try lsr.extendEdge(allocator, func, pre, lp.header, first[0..ptrs.len]);
    try lsr.extendEdge(allocator, func, latch, lp.header, next[0..ptrs.len]);
}

/// A product of two values and an address: without them no loop qualifies.
fn mayApply(func: *const module_mod.Function) bool {
    var addr = false;
    var product = false;
    for (func.insts.items, 0..) |inst, i| {
        if (!inst.alive) continue;
        const iid: ids.InstId = @fromBackingInt(@intCast(i));
        switch (va.opcodeOf(func, iid) orelse continue) {
            .ptrindex, .ptradd => addr = true,
            .mul => {
                var scratch: [4]Operand = undefined;
                const ops = va.instOps(func, iid, &scratch) orelse continue;
                if (va.constIntOperand(func, ops[0]) == null and va.constIntOperand(func, ops[1]) == null and
                    ids.TypeId.eql(va.valueType(func, func.instResults(iid).?[0]), types.TypePool.isize_id)) product = true;
            },
            else => {},
        }
        if (addr and product) return true;
    }
    return false;
}

/// Returns the number of loops rewritten.
pub fn run(
    allocator: std.mem.Allocator,
    am: *analysis_mod.AnalysisManager,
    mod: *module_mod.Module,
    func_id: ids.FuncId,
    target: target_mod.Target,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) module_mod.ModuleError!u32 {
    const func = &mod.functions.items[func_id.toIndex().?];
    if (func.is_declaration or budget.exhausted or !mayApply(func)) return 0;
    var done: std.AutoHashMapUnmanaged(u32, void) = .empty;
    defer done.deinit(allocator);
    var n: u32 = 0;
    outer: while (!budget.exhausted) {
        const cfg = try am.getCfg(mod, func_id);
        if (cfg.is_irreducible or !cfg.has_cycle) break;
        var li = try loops_mod.LoopInfo.compute(allocator, func, cfg);
        defer li.deinit(allocator);
        if (li.skipped_irreducible) break;
        const in_loop = try allocator.alloc(bool, cfg.num_blocks);
        defer allocator.free(in_loop);
        for (li.loops) |lp| {
            const hk: u32 = @intCast(lp.header.toIndex().?);
            if (done.contains(hk)) continue;
            try done.put(allocator, hk, {});
            if (!budget.consumeVisit(1)) break :outer;
            if (lp.latches.len != 1) continue;
            const args = lsr.edgeArgs(func, lp.latches[0], lp.header) orelse continue;
            if (args.len != func.blocks.items[hk].params.items.len) continue;
            @memset(in_loop, false);
            for (lp.body_blocks) |bb| in_loop[bb.toIndex().?] = true;

            var chain: std.ArrayList(ids.InstId) = .empty;
            defer chain.deinit(allocator);
            var ptrs: std.ArrayList(Pointer) = .empty;
            defer ptrs.deinit(allocator);
            const ud = try am.getUseDef(mod, func_id);
            var l: Loop = .{ .allocator = allocator, .mod = mod, .func = func, .target = target, .in_loop = in_loop, .header = lp.header, .latch_args = args, .chain = &chain };
            try analyze(&l, cfg, ud, lp, &ptrs);
            if (ptrs.items.len == 0) continue;
            if (!budget.consumeRewrite(ptrs.items.len)) break :outer;
            const pre = lp.preheader orelse (try loops_mod.insertPreheader(allocator, mod, func, cfg, lp, in_loop)) orelse continue;
            try rewrite(allocator, mod, func, lp, pre, chain.items, ptrs.items);
            _ = mod.bumpRevision();
            n += 1;
            if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = func_id, .kind = .applied, .reason = "pointer advances by a loop-invariant stride" });
            continue :outer;
        }
        break;
    }
    return n;
}

test "P6.V2 pointers that advance by an invariant stride; interpreter differential; negatives untouched" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    const value_mod = @import("../interp/value.zig");
    const testing = std.testing;
    const alloc = testing.allocator;

    // `rows`: two rows of a matrix with `%w` columns, one address built in three steps. `down`: a
    // negative step. Untouched: `cond` (read only in some trips), `square` (the stride changes),
    // `mixed` (the step is a sum of two values).
    const src =
        \\hir 0.1
        \\module @stride_test
        \\func @rows(%n: isize, %w: isize, %x: isize) -> isize {
        \\entry:
        \\    %buf = stackalloc.i32 256 [align(4)]
        \\    jump fill(0)
        \\fill(%i: isize):
        \\    %fc = icmp.slt %i, 256
        \\    branch %fc, fb, lk(0, 0)
        \\fb:
        \\    %fp = ptrindex.i32 %buf, %i
        \\    %fv = trunc.i32 %i
        \\    %fw = mul %fv, %fv
        \\    store %fp, %fw [align(4)]
        \\    %i1 = add %i, 1
        \\    jump fill(%i1)
        \\lk(%k: isize, %a: isize):
        \\    %kc = icmp.slt %k, %n
        \\    branch %kc, kb, done
        \\kb:
        \\    %y = add %k, 1
        \\    %t = mul %y, %w
        \\    %p = ptrindex.i32 %buf, %t
        \\    %q = ptrindex.i32 %p, %x
        \\    %r = ptrindex.i8 %q, 4
        \\    %v0 = load.i32 %r [align(4)]
        \\    %t2 = mul %k, %w
        \\    %q2 = ptrindex.i32 %buf, %t2
        \\    %v1 = load.i32 %q2 [align(4)]
        \\    %v = sub %v0, %v1
        \\    %e = sext.isize %v
        \\    %m = mul %a, 3
        \\    %a2 = add %m, %e
        \\    %k1 = add %k, 1
        \\    jump lk(%k1, %a2)
        \\done:
        \\    ret %a
        \\}
        \\func @down(%n: isize, %w: isize, %x: isize) -> isize {
        \\entry:
        \\    %buf = stackalloc.i32 256 [align(4)]
        \\    jump fill(0)
        \\fill(%i: isize):
        \\    %fc = icmp.slt %i, 256
        \\    branch %fc, fb, lk(%n, 0)
        \\fb:
        \\    %fp = ptrindex.i32 %buf, %i
        \\    %fv = trunc.i32 %i
        \\    %fw = mul %fv, %fv
        \\    store %fp, %fw [align(4)]
        \\    %i1 = add %i, 1
        \\    jump fill(%i1)
        \\lk(%k: isize, %a: isize):
        \\    %kc = icmp.sge %k, 0
        \\    branch %kc, kb, done
        \\kb:
        \\    %t = mul %w, %k
        \\    %u = shl %t, 1
        \\    %s = sub %u, %x
        \\    %z = add %s, 9
        \\    %p = ptrindex.i32 %buf, %z
        \\    %v = load.i32 %p [align(4)]
        \\    %e = sext.isize %v
        \\    %m = mul %a, 3
        \\    %a2 = add %m, %e
        \\    %k1 = sub %k, 2
        \\    jump lk(%k1, %a2)
        \\done:
        \\    ret %a
        \\}
        \\func @cond(%n: isize, %w: isize, %x: isize) -> isize {
        \\entry:
        \\    %buf = stackalloc.i32 256 [align(4)]
        \\    jump fill(0)
        \\fill(%i: isize):
        \\    %fc = icmp.slt %i, 256
        \\    branch %fc, fb, lk(0, 0)
        \\fb:
        \\    %fp = ptrindex.i32 %buf, %i
        \\    %fv = trunc.i32 %i
        \\    %fw = mul %fv, %fv
        \\    store %fp, %fw [align(4)]
        \\    %i1 = add %i, 1
        \\    jump fill(%i1)
        \\lk(%k: isize, %a: isize):
        \\    %kc = icmp.slt %k, %n
        \\    branch %kc, kb, done
        \\kb:
        \\    %t = mul %k, %w
        \\    %p = ptrindex.i32 %buf, %t
        \\    %c = icmp.ne %k, %x
        \\    branch %c, ld, join(%a)
        \\ld:
        \\    %v = load.i32 %p [align(4)]
        \\    %e = sext.isize %v
        \\    %m = mul %a, 3
        \\    %a2 = add %m, %e
        \\    jump join(%a2)
        \\join(%a3: isize):
        \\    %k1 = add %k, 1
        \\    jump lk(%k1, %a3)
        \\done:
        \\    ret %a
        \\}
        \\func @square(%n: isize, %w: isize, %x: isize) -> isize {
        \\entry:
        \\    %buf = stackalloc.i32 256 [align(4)]
        \\    jump fill(0)
        \\fill(%i: isize):
        \\    %fc = icmp.slt %i, 256
        \\    branch %fc, fb, lk(0, 0)
        \\fb:
        \\    %fp = ptrindex.i32 %buf, %i
        \\    %fv = trunc.i32 %i
        \\    %fw = mul %fv, %fv
        \\    store %fp, %fw [align(4)]
        \\    %i1 = add %i, 1
        \\    jump fill(%i1)
        \\lk(%k: isize, %a: isize):
        \\    %kc = icmp.slt %k, %n
        \\    branch %kc, kb, done
        \\kb:
        \\    %t = mul %k, %k
        \\    %p = ptrindex.i32 %buf, %t
        \\    %v = load.i32 %p [align(4)]
        \\    %e = sext.isize %v
        \\    %m = mul %a, 3
        \\    %a2 = add %m, %e
        \\    %k1 = add %k, 1
        \\    jump lk(%k1, %a2)
        \\done:
        \\    ret %a
        \\}
        \\func @mixed(%n: isize, %w: isize, %x: isize) -> isize {
        \\entry:
        \\    %buf = stackalloc.i32 256 [align(4)]
        \\    jump fill(0)
        \\fill(%i: isize):
        \\    %fc = icmp.slt %i, 256
        \\    branch %fc, fb, lk(0, 0)
        \\fb:
        \\    %fp = ptrindex.i32 %buf, %i
        \\    %fv = trunc.i32 %i
        \\    %fw = mul %fv, %fv
        \\    store %fp, %fw [align(4)]
        \\    %i1 = add %i, 1
        \\    jump fill(%i1)
        \\lk(%k: isize, %a: isize):
        \\    %kc = icmp.slt %k, %n
        \\    branch %kc, kb, done
        \\kb:
        \\    %t = mul %k, %w
        \\    %z = add %t, %k
        \\    %p = ptrindex.i32 %buf, %z
        \\    %v = load.i32 %p [align(4)]
        \\    %e = sext.isize %v
        \\    %m = mul %a, 3
        \\    %a2 = add %m, %e
        \\    %k1 = add %k, 1
        \\    jump lk(%k1, %a2)
        \\done:
        \\    ret %a
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    const tgt = target_mod.Target.aarch64_macos;
    var base = try parser.parse(&ctx, src, &diags);
    defer base.deinit();
    try verifier.verify(&base, &diags, .{});
    var opt = try parser.parse(&ctx, src, &diags);
    defer opt.deinit();
    try verifier.verify(&opt, &diags, .{});
    var am = analysis_mod.AnalysisManager.init(alloc);
    defer am.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(2);
    const names = [_][]const u8{ "rows", "down", "cond", "square", "mixed" };
    for ([_]u32{ 1, 1, 0, 0, 0 }, 0..) |want, fi| {
        try testing.expectEqual(want, try run(alloc, &am, &opt, @fromBackingInt(@intCast(fi)), tgt, &budget, null));
    }
    try verifier.verify(&opt, &diags, .{});
    // Trips, columns, offset. The last trip of the first two ends at the edge of the buffer.
    for ([_][3]i64{ .{ 0, 5, 1 }, .{ 1, 7, 2 }, .{ 6, 9, 0 }, .{ 8, 28, 2 }, .{ 13, 8, 4 } }) |c| {
        var args: [3]value_mod.RuntimeValue = undefined;
        for (c, &args) |x, *a| a.* = .{ .isize_val = @bitCast(x) };
        for (names) |name| {
            if (c[0] == 8 and !std.mem.eql(u8, name, "rows")) continue; // out of bounds for the others
            var r0 = try interp.runFunction(alloc, &base, name, &args, .{ .target = tgt });
            defer r0.deinit();
            var r1 = try interp.runFunction(alloc, &opt, name, &args, .{ .target = tgt });
            defer r1.deinit();
            try testing.expect(r0.status == .returned and r1.status == .returned);
            try testing.expectEqual(r0.status.returned[0].isize_val, r1.status.returned[0].isize_val);
        }
    }
}
