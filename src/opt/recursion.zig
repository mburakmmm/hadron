//! M05P/P6.R3: self-recursive calls in tail position become loops.
//!
//! - `r = call @f(args); ret r` inside `@f` jumps to a loop header that carries the parameters.
//! - `r = call @f(args); s = op r, x; ret s` with an associative and commutative integer `op`
//!   (modulo 2^W, so exact) also becomes a jump: an accumulator collects the `x`, and every other
//!   return yields `op(acc, v)`. Nothing between the call and the return may be observable, so only
//!   the `op` itself is accepted there. Floating point is never reassociated.
//! - A pair `@f` -> `@g` -> `@f` of tail calls is reduced to the first case by inlining `@g` at the
//!   tail calls in `@f`.
//!
//! Traps, memory effects and their order stay as they were; only stack use shrinks (HIR §9.1 allows
//! a proven tail transfer). Functions with `stackalloc` are skipped: every activation owns a
//! distinct allocation that lives until its return.
const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const budget_mod = @import("budget.zig");
const effects_mod = @import("effects.zig");
const inliner_mod = @import("inliner.zig");
const use_def_mod = @import("use_def.zig");
const diag_mod = @import("../core/diag.zig");

const Operand = module_mod.Operand;
pub const pass_id = "O1-TAILREC";

pub const Config = struct {
    /// Inline the partner of a mutually tail-recursive pair (code growth; speed levels only).
    mutual: bool = false,
    max_partner_insts: u32 = 32,
    max_partner_blocks: u32 = 8,
    max_partner_inlines: u32 = 4,
};

/// A call whose result is returned, directly or through one accumulator operation.
const TailSite = struct {
    block: ids.BlockId,
    /// Position of the call in the block's instruction list.
    pos: usize,
    call: ids.InstId,
    /// The operation applied to the result before it is returned, and its other operand.
    acc: ?struct { op: opcodes.Opcode, x: Operand } = null,
};

fn instOp(func: *const module_mod.Function, iid: ids.InstId) ?opcodes.Opcode {
    return opcodes.fromId(func.insts.items[iid.toIndex().?].opcode);
}

fn isAlive(func: *const module_mod.Function, iid: ids.InstId) bool {
    return func.insts.items[iid.toIndex().?].alive;
}

/// None for a call with `roots`: a stack walk may start in its callee, and the roots are results.
fn calledSymbol(mod: *const module_mod.Module, func: *const module_mod.Function, iid: ids.InstId) ?ids.SymbolId {
    if (instOp(func, iid) != .call or mod.types.safepointRoots(func.insts.items[iid.toIndex().?].ty) != null) return null;
    const extra = func.instExtra(iid) orelse return null;
    return if (extra == .symbol) extra.symbol else null;
}

fn operandCount(func: *const module_mod.Function, iid: ids.InstId) usize {
    if (func.instRichOperands(iid)) |r| return r.len;
    if (func.instOperands(iid)) |o| return o.len;
    return 0;
}

fn operandAt(func: *const module_mod.Function, iid: ids.InstId, k: usize) Operand {
    if (func.instRichOperands(iid)) |r| return r[k];
    return .{ .value = func.instOperands(iid).?[k] };
}

fn isValue(op: Operand, v: ids.ValueId) bool {
    return op == .value and ids.ValueId.eql(op.value, v);
}

/// Whether `term` returns exactly `vals`: a `ret`, or a jump to a block that only returns its parameters.
pub fn returnsValues(func: *const module_mod.Function, term: ids.InstId, vals: []const ids.ValueId) bool {
    return func.returnsValues(term, vals);
}

fn accumulates(op: opcodes.Opcode) bool {
    return switch (op) {
        .add, .mul, .bit_and, .bit_or, .bit_xor => true,
        else => false,
    };
}

fn identityOf(op: opcodes.Opcode) i128 {
    return switch (op) {
        .add, .bit_or, .bit_xor => 0,
        .mul => 1,
        .bit_and => -1,
        else => unreachable,
    };
}

/// The call at `pos` as a tail site, or null when something else depends on its activation.
fn tailSiteAt(mod: *const module_mod.Module, func: *const module_mod.Function, bid: ids.BlockId, pos: usize) ?TailSite {
    const insts = func.blocks.items[bid.toIndex().?].insts.items;
    const call = insts[pos];
    const results = func.instResults(call) orelse &.{};
    var after: [2]ids.InstId = undefined;
    var n: usize = 0;
    for (insts[pos + 1 ..]) |iid| {
        if (!isAlive(func, iid)) continue;
        if (n == after.len) return null;
        after[n] = iid;
        n += 1;
    }
    if (n == 1) {
        return if (returnsValues(func, after[0], results)) .{ .block = bid, .pos = pos, .call = call } else null;
    }
    if (n != 2 or results.len != 1) return null;
    const op = instOp(func, after[0]) orelse return null;
    if (!accumulates(op) or operandCount(func, after[0]) != 2) return null;
    const ty = mod.types.get(func.values.items[results[0].toIndex().?].ty) orelse return null;
    switch (ty) {
        .i8, .i16, .i32, .i64, .i128, .isize => {},
        else => return null,
    }
    const sum = (func.instResults(after[0]) orelse return null);
    if (sum.len != 1 or !returnsValues(func, after[1], sum)) return null;
    const a = operandAt(func, after[0], 0);
    const b = operandAt(func, after[0], 1);
    if (isValue(a, results[0]) == isValue(b, results[0])) return null; // f(x) + f(x) needs the value twice
    return .{ .block = bid, .pos = pos, .call = call, .acc = .{ .op = op, .x = if (isValue(a, results[0])) b else a } };
}

const Shape = struct { insts: u32 = 0, blocks: u32 = 0, stackalloc: bool = false, calls_self: bool = false };

fn shapeOf(mod: *const module_mod.Module, func: *const module_mod.Function) Shape {
    var s: Shape = .{};
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        s.blocks += 1;
        for (blk.insts.items) |iid| {
            if (!isAlive(func, iid)) continue;
            s.insts += 1;
            if (effects_mod.classifyInst(func, iid).is_allocation) s.stackalloc = true;
            if (calledSymbol(mod, func, iid)) |sym| {
                if (sym.raw() == func.name.raw()) s.calls_self = true;
            }
        }
    }
    return s;
}

fn collectSites(
    allocator: std.mem.Allocator,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    callee: ids.SymbolId,
    out: *std.ArrayList(TailSite),
) error{OutOfMemory}!void {
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.insts.items, 0..) |iid, pos| {
            if (!isAlive(func, iid)) continue;
            const sym = calledSymbol(mod, func, iid) orelse continue;
            if (sym.raw() != callee.raw()) continue;
            if (tailSiteAt(mod, func, bid, pos)) |site| try out.append(allocator, site);
        }
    }
}

/// Runs over every function; true when the module changed (it is then unverified).
pub fn run(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    cfg: Config,
    total: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) module_mod.ModuleError!bool {
    var sym_to_func: std.AutoHashMapUnmanaged(u32, usize) = .empty;
    defer sym_to_func.deinit(allocator);
    var sites: std.ArrayList(TailSite) = .empty;
    defer sites.deinit(allocator);
    var changed = false;

    if (cfg.mutual) for (mod.functions.items, 0..) |f, fi| try sym_to_func.put(allocator, f.name.raw(), fi);
    for (0..mod.functions.items.len) |fi| {
        if (mod.functions.items[fi].is_declaration) continue;
        var own = total.renewed();
        defer total.record(own);
        var touched = false;
        if (cfg.mutual and try inlinePartners(allocator, mod, fi, &sym_to_func, cfg, &own, &sites, remarks)) touched = true;

        const func = &mod.functions.items[fi];
        sites.clearRetainingCapacity();
        try collectSites(allocator, mod, func, func.name, &sites);
        if (sites.items.len > 0 and !shapeOf(mod, func).stackalloc and own.consumeRewrite(sites.items.len)) {
            try makeLoop(allocator, mod, fi, &sites);
            touched = true;
            if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = @fromBackingInt(@intCast(fi)), .kind = .applied, .reason = "tail recursion became a loop" });
        }
        if (touched) {
            changed = true;
            _ = mod.bumpRevision();
            try mod.functions.items[fi].trimSlack(mod.ctx.allocator);
        }
    }
    return changed;
}

/// Inlines `@g` at the tail calls in function `fi` when `@g` tail-calls it back.
fn inlinePartners(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    fi: usize,
    sym_to_func: *const std.AutoHashMapUnmanaged(u32, usize),
    cfg: Config,
    budget: *budget_mod.WorkBudget,
    scratch: *std.ArrayList(TailSite),
    remarks: ?*budget_mod.RemarkLog,
) module_mod.ModuleError!bool {
    var inlined: u32 = 0;
    const n_blocks = mod.functions.items[fi].blocks.items.len; // cloned blocks only hold calls back to `fi`
    var bi: usize = 0;
    while (bi < n_blocks and inlined < cfg.max_partner_inlines) : (bi += 1) {
        const func = &mod.functions.items[fi];
        const blk = &func.blocks.items[bi];
        if (!blk.alive) continue;
        const bid: ids.BlockId = @fromBackingInt(@intCast(bi));
        // A tail call is among the last live instructions; later ones cannot be calls.
        var pos = blk.insts.items.len;
        const at: usize = while (pos > 0) {
            pos -= 1;
            if (isAlive(func, blk.insts.items[pos]) and calledSymbol(mod, func, blk.insts.items[pos]) != null) break pos;
        } else continue;
        const call = blk.insts.items[at];
        const gi = sym_to_func.get(calledSymbol(mod, func, call).?.raw()) orelse continue;
        if (gi == fi) continue;
        const partner = &mod.functions.items[gi];
        if (partner.is_declaration) continue;
        const site = tailSiteAt(mod, func, bid, at) orelse continue;
        if (site.acc != null) continue;

        scratch.clearRetainingCapacity();
        try collectSites(allocator, mod, partner, func.name, scratch);
        if (scratch.items.len == 0) continue;
        const shape = shapeOf(mod, partner);
        if (shape.stackalloc or shape.calls_self or shape.insts > cfg.max_partner_insts or shape.blocks > cfg.max_partner_blocks) {
            if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = @fromBackingInt(@intCast(fi)), .kind = .missed, .reason = "mutual recursion: partner too large, self-recursive or with stackalloc" });
            continue;
        }
        if (shapeOf(mod, func).stackalloc) return inlined > 0; // the loop could not be formed
        if (!budget.consumeGrowth(shape.insts) or !budget.consumeRewrite(1)) break;
        try inliner_mod.inlineCallSite(allocator, mod, fi, bid, at, call, gi);
        inlined += 1;
        if (remarks) |rl| try rl.record(.{ .pass_id = pass_id, .func = @fromBackingInt(@intCast(fi)), .kind = .applied, .reason = "inlined the partner of a mutual tail recursion" });
    }
    return inlined > 0;
}

/// Rewrites the tail sites of function `fi` into jumps to a new loop header.
fn makeLoop(allocator: std.mem.Allocator, mod: *module_mod.Module, fi: usize, sites: *std.ArrayList(TailSite)) module_mod.ModuleError!void {
    const func = &mod.functions.items[fi];
    const limits = mod.ctx.limits;
    const void_id = types.TypePool.void_id;

    // One accumulator operation per function; sites with another one keep their call.
    var acc_op: ?opcodes.Opcode = null;
    var kept: usize = 0;
    for (sites.items) |s| {
        if (s.acc) |a| {
            if (acc_op) |o| {
                if (o != a.op) continue;
            } else acc_op = a.op;
        }
        sites.items[kept] = s;
        kept += 1;
    }
    sites.shrinkRetainingCapacity(kept);

    // Parameters passed on unchanged at every site stay function parameters.
    const n_params = func.params.items.len;
    const varies = try allocator.alloc(bool, n_params);
    defer allocator.free(varies);
    for (varies, 0..) |*v, k| {
        v.* = for (sites.items) |s| {
            if (!isValue(operandAt(func, s.call, k), func.params.items[k])) break true;
        } else false;
    }

    // The header takes over the entry block's instructions.
    const entry = func.block_order.items[0];
    const header = try func.createBlock(allocator, limits);
    _ = func.block_order.pop();
    try func.block_order.insert(allocator, 1, header);
    const entry_blk = &func.blocks.items[entry.toIndex().?];
    const header_blk = &func.blocks.items[header.toIndex().?];
    std.mem.swap(std.ArrayList(ids.InstId), &entry_blk.insts, &header_blk.insts);
    for (header_blk.insts.items) |iid| func.insts.items[iid.toIndex().?].block = header;

    var args: std.ArrayList(Operand) = .empty;
    defer args.deinit(allocator);
    for (0..n_params) |k| {
        if (!varies[k]) continue;
        const p = func.params.items[k];
        const hp = try func.addBlockParam(allocator, header, func.values.items[p.toIndex().?].ty, &mod.types, limits);
        _ = use_def_mod.replaceAllUses(func, p, hp);
        for (sites.items) |*s| if (s.acc) |*a| {
            if (isValue(a.x, p)) a.x = .{ .value = hp };
        };
        try args.append(allocator, .{ .value = p });
    }
    var acc: ids.ValueId = .invalid;
    if (acc_op) |op| {
        acc = try func.addBlockParam(allocator, header, func.result_types.items[0], &mod.types, limits);
        try args.append(allocator, .{ .literal = .{ .int = identityOf(op) } });
    }
    try appendJump(allocator, mod, func, entry, header, args.items, .{});

    for (sites.items) |s| {
        args.clearRetainingCapacity();
        for (0..n_params) |k| if (varies[k]) try args.append(allocator, operandAt(func, s.call, k));
        const span = func.spanOf(s.call);
        // The entry block's instructions moved to the header.
        const bid = if (ids.BlockId.eql(s.block, entry)) header else s.block;
        const insts = &func.blocks.items[bid.toIndex().?].insts;
        for (insts.items[s.pos..]) |iid| func.insts.items[iid.toIndex().?].alive = false;
        insts.shrinkRetainingCapacity(s.pos);
        if (acc_op) |op| {
            const next: Operand = if (s.acc) |a| .{ .value = try appendAcc(allocator, mod, func, bid, op, acc, a.x, span) } else .{ .value = acc };
            try args.append(allocator, next);
        }
        try appendJump(allocator, mod, func, bid, header, args.items, span);
    }

    // Every remaining return adds what the accumulator holds.
    const op = acc_op orelse return;
    for (0..func.blocks.items.len) |bi| {
        const blk = &func.blocks.items[bi];
        if (!blk.alive) continue;
        const ret = for (blk.insts.items, 0..) |iid, pos| {
            if (isAlive(func, iid) and instOp(func, iid) == .ret) break pos;
        } else continue;
        const old = blk.insts.items[ret];
        const v = operandAt(func, old, 0);
        const span = func.spanOf(old);
        func.insts.items[old.toIndex().?].alive = false;
        blk.insts.shrinkRetainingCapacity(ret);
        const bid: ids.BlockId = @fromBackingInt(@intCast(bi));
        const sum = try appendAcc(allocator, mod, func, bid, op, acc, v, span);
        _ = try func.appendRichInst(allocator, bid, opcodes.info(.ret).id, void_id, &.{.{ .value = sum }}, &.{}, &.{}, .none, span, false, &mod.types, limits);
    }
}

fn appendAcc(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, bid: ids.BlockId, op: opcodes.Opcode, acc: ids.ValueId, x: Operand, span: diag_mod.SourceSpan) module_mod.ModuleError!ids.ValueId {
    const ty = func.result_types.items[0];
    const iid = try func.appendRichInst(allocator, bid, opcodes.info(op).id, ty, &.{ .{ .value = acc }, x }, &.{ty}, &.{}, .none, span, false, &mod.types, mod.ctx.limits);
    return func.instResults(iid).?[0];
}

fn appendJump(allocator: std.mem.Allocator, mod: *module_mod.Module, func: *module_mod.Function, from: ids.BlockId, to: ids.BlockId, args: []const Operand, span: diag_mod.SourceSpan) module_mod.ModuleError!void {
    if (func.edge_arg_pool.items.len + args.len > std.math.maxInt(u32)) return error.IdOverflow;
    const start: u32 = @intCast(func.edge_arg_pool.items.len);
    try func.edge_arg_pool.appendSlice(allocator, args);
    const edge: module_mod.Edge = .{ .target = to, .args = if (args.len == 0) .empty else .{ .start = start, .len = @intCast(args.len) } };
    _ = try func.appendRichInst(allocator, from, opcodes.info(.jump).id, types.TypePool.void_id, &.{}, &.{}, &.{}, .{ .jump = edge }, span, false, &mod.types, mod.ctx.limits);
}

const test_src =
    \\hir 0.1
    \\module @t
    \\func @gcd(%a: i64, %b: i64) -> i64 {
    \\entry:
    \\    %z = icmp.eq %b, 0
    \\    branch %z, out, rec
    \\out:
    \\    ret %a
    \\rec:
    \\    %m = urem %a, %b
    \\    %r = call @gcd(%b, %m)
    \\    ret %r
    \\}
    \\func @swap(%a: i64, %b: i64, %n: i64) -> i64 {
    \\entry:
    \\    %z = icmp.sle %n, 0
    \\    branch %z, out(%a), rec
    \\out(%v: i64):
    \\    ret %v
    \\rec:
    \\    %m = sub %n, 1
    \\    %r = call @swap(%b, %a, %m)
    \\    jump out(%r)
    \\}
    \\func @sum(%n: i64, %k: i64) -> i64 {
    \\entry:
    \\    %z = icmp.sle %n, 0
    \\    branch %z, out, rec
    \\out:
    \\    ret %k
    \\rec:
    \\    %m = sub %n, 1
    \\    %r = call @sum(%m, %k)
    \\    %s = add %n, %r
    \\    ret %s
    \\}
    \\func @prod(%n: i64, %k: i64) -> i64 {
    \\entry:
    \\    %z = icmp.sle %n, 0
    \\    branch %z, out, rec
    \\out:
    \\    ret %k
    \\rec:
    \\    %m = sub %n, 1
    \\    %r = call @prod(%m, %k)
    \\    %s = mul %r, %n
    \\    ret %s
    \\}
    \\func @conj(%n: i64, %k: i64) -> i64 {
    \\entry:
    \\    %z = icmp.sle %n, 0
    \\    branch %z, out, rec
    \\out:
    \\    ret %k
    \\rec:
    \\    %m = sub %n, 1
    \\    %x = sub -1, %n
    \\    %r = call @conj(%m, %k)
    \\    %s = and %r, %x
    \\    ret %s
    \\}
    \\func @even(%n: i64) -> i64 [export] {
    \\entry:
    \\    %z = icmp.sle %n, 0
    \\    branch %z, out, rec
    \\out:
    \\    ret 1
    \\rec:
    \\    %m = sub %n, 1
    \\    %r = call @odd(%m)
    \\    ret %r
    \\}
    \\func @odd(%n: i64) -> i64 [export] {
    \\entry:
    \\    %z = icmp.sle %n, 0
    \\    branch %z, out, rec
    \\out:
    \\    ret 0
    \\rec:
    \\    %m = sub %n, 1
    \\    %r = call @even(%m)
    \\    ret %r
    \\}
    \\func @mixed(%n: i64, %k: i64) -> i64 {
    \\entry:
    \\    %z = icmp.sle %n, 0
    \\    branch %z, out, rec
    \\out:
    \\    ret %k
    \\rec:
    \\    %m = sub %n, 1
    \\    %o = and %n, 1
    \\    %c = icmp.eq %o, 0
    \\    branch %c, plus, times
    \\plus:
    \\    %r1 = call @mixed(%m, %k)
    \\    %s1 = add %r1, %n
    \\    ret %s1
    \\times:
    \\    %r2 = call @mixed(%m, %k)
    \\    %s2 = mul %r2, 3
    \\    ret %s2
    \\}
    \\func @partly(%n: i64, %k: i64) -> i64 {
    \\entry:
    \\    %z = icmp.sle %n, 0
    \\    branch %z, out, rec
    \\out:
    \\    ret %k
    \\rec:
    \\    %m = sub %n, 1
    \\    %o = and %n, 1
    \\    %c = icmp.eq %o, 0
    \\    branch %c, plus, plain
    \\plus:
    \\    %r1 = call @partly(%m, %k)
    \\    %s1 = add %r1, %n
    \\    ret %s1
    \\plain:
    \\    %r2 = call @partly(%m, %k)
    \\    ret %r2
    \\}
    \\func @minus(%n: i64, %k: i64) -> i64 {
    \\entry:
    \\    %z = icmp.sle %n, 0
    \\    branch %z, out, rec
    \\out:
    \\    ret %k
    \\rec:
    \\    %m = sub %n, 1
    \\    %r = call @minus(%m, %k)
    \\    %s = sub %n, %r
    \\    ret %s
    \\}
    \\func @twice(%n: i64, %k: i64) -> i64 {
    \\entry:
    \\    %z = icmp.sle %n, 0
    \\    branch %z, out, rec
    \\out:
    \\    ret %k
    \\rec:
    \\    %m = sub %n, 1
    \\    %r = call @twice(%m, %k)
    \\    %s = add %r, %r
    \\    ret %s
    \\}
    \\func @frame(%n: i64, %k: i64) -> i64 {
    \\entry:
    \\    %p = stackalloc.i64 1 [align(8)]
    \\    store %p, %n [align(8)]
    \\    %z = icmp.sle %n, 0
    \\    branch %z, out, rec
    \\out:
    \\    ret %k
    \\rec:
    \\    %m = sub %n, 1
    \\    %r = call @frame(%m, %k)
    \\    ret %r
    \\}
    \\func @after(%n: i64, %p: ptr) -> i64 {
    \\entry:
    \\    %z = icmp.sle %n, 0
    \\    branch %z, out, rec
    \\out:
    \\    ret 0
    \\rec:
    \\    %m = sub %n, 1
    \\    %r = call @after(%m, %p)
    \\    store %p, %n [align(8)]
    \\    ret %r
    \\}
    \\func @fsum(%n: i64, %x: f64) -> f64 {
    \\entry:
    \\    %z = icmp.sle %n, 0
    \\    branch %z, out, rec
    \\out:
    \\    ret %x
    \\rec:
    \\    %m = sub %n, 1
    \\    %r = call @fsum(%m, %x)
    \\    %s = fadd %r, %x
    \\    ret %s
    \\}
    \\func @ping(%n: i64) -> i64 {
    \\entry:
    \\    %z = icmp.sle %n, 0
    \\    branch %z, out, rec
    \\out:
    \\    ret 1
    \\rec:
    \\    %m = sub %n, 1
    \\    %r = call @pong(%m)
    \\    ret %r
    \\}
    \\func @pong(%n: i64) -> i64 {
    \\entry:
    \\    %z = icmp.sle %n, 0
    \\    branch %z, out, rec
    \\out:
    \\    ret 1
    \\rec:
    \\    %m = sub %n, 1
    \\    %p = stackalloc.i64 1 [align(8)]
    \\    store %p, %n [align(8)]
    \\    %r = call @ping(%m)
    \\    ret %r
    \\}
    \\func @unused(%n: i64) -> i64 {
    \\entry:
    \\    %z = icmp.sle %n, 0
    \\    branch %z, out(0), rec
    \\out(%v: i64):
    \\    ret %v
    \\rec:
    \\    %m = sub %n, 1
    \\    %r = call @unused(%m)
    \\    jump out(%n)
    \\}
    \\func @other(%n: i64) -> i64 {
    \\entry:
    \\    %z = icmp.sle %n, 0
    \\    branch %z, out, rec
    \\out:
    \\    ret 0
    \\rec:
    \\    %m = sub %n, 1
    \\    %r = call @other(%m)
    \\    ret %n
    \\}
    \\func @spin(%n: i64) -> void {
    \\entry:
    \\    %m = add %n, 1
    \\    call @spin(%m)
    \\    ret
    \\}
;

fn callsIn(mod: *const module_mod.Module, name: []const u8) !struct { self: u32, all: u32 } {
    for (mod.functions.items) |*f| {
        if (!std.mem.eql(u8, mod.symbols.resolve(f.name).?, name)) continue;
        var self: u32 = 0;
        var all: u32 = 0;
        for (f.blocks.items) |blk| if (blk.alive) for (blk.insts.items) |iid| {
            if (!isAlive(f, iid)) continue;
            const sym = calledSymbol(mod, f, iid) orelse continue;
            all += 1;
            if (sym.raw() == f.name.raw()) self += 1;
        };
        return .{ .self = self, .all = all };
    }
    return error.TestUnexpectedResult;
}

test "P6.R3 tail recursion becomes a loop only where the frame is not needed; results match the interpreter" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    const alloc = std.testing.allocator;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag_mod.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var base = try parser.parse(&ctx, test_src, &diags);
    defer base.deinit();
    try verifier.verify(&base, &diags, .{});

    for ([_]bool{ false, true }) |mutual| {
        var mod = try parser.parse(&ctx, test_src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var budget = budget_mod.WorkBudget.forOptLevel(2);
        try std.testing.expect(try run(alloc, &mod, .{ .mutual = mutual }, &budget, null));
        try verifier.verify(&mod, &diags, .{});

        // Loops: no self call is left. `mixed` keeps the calls of the operation it did not choose.
        for ([_][]const u8{ "gcd", "swap", "sum", "prod", "conj", "partly", "spin" }) |n| try std.testing.expectEqual(@as(u32, 0), (try callsIn(&mod, n)).all);
        try std.testing.expectEqual(@as(u32, 1), (try callsIn(&mod, "mixed")).self);
        // Another operation, two uses, a live allocation, a store after the call, floating point, another result.
        for ([_][]const u8{ "minus", "twice", "frame", "after", "fsum", "unused", "other" }) |n| try std.testing.expectEqual(@as(u32, 1), (try callsIn(&mod, n)).self);
        try std.testing.expectEqual(@as(u32, if (mutual) 0 else 1), (try callsIn(&mod, "even")).all);
        try std.testing.expectEqual(@as(u32, 1), (try callsIn(&mod, "ping")).all); // its partner owns a slot
        try std.testing.expectEqual(@as(u32, 0), (try callsIn(&mod, "ping")).self);
        // Passed on unchanged: `%k` of @sum needs no loop parameter (only %n and the accumulator do).
        for (mod.functions.items) |*f| if (std.mem.eql(u8, mod.symbols.resolve(f.name).?, "sum")) {
            try std.testing.expectEqual(@as(usize, 2), f.blocks.items[f.block_order.items[1].toIndex().?].params.items.len);
        };

        for ([_][]const u8{ "gcd", "sum", "prod", "conj", "partly", "mixed", "minus", "twice", "frame" }) |n| for ([_][2]u64{ .{ 0, 7 }, .{ 1, 5 }, .{ 9, 6 }, .{ 48, 36 }, .{ 77, @bitCast(@as(i64, -3)) } }) |a| {
            const args = [_]interp.RuntimeValue{ .{ .i64_val = a[0] }, .{ .i64_val = a[1] } };
            var x = try interp.runFunction(alloc, &base, n, &args, .{});
            defer x.deinit();
            var y = try interp.runFunction(alloc, &mod, n, &args, .{});
            defer y.deinit();
            try std.testing.expectEqual(x.status.returned[0].i64_val, y.status.returned[0].i64_val);
        };
        for (0..6) |k| {
            var x = try interp.runFunction(alloc, &mod, "swap", &.{ .{ .i64_val = 11 }, .{ .i64_val = 22 }, .{ .i64_val = k } }, .{});
            defer x.deinit();
            try std.testing.expectEqual(@as(u64, if (k % 2 == 0) 11 else 22), x.status.returned[0].i64_val);
            for ([_][]const u8{ "even", "odd" }, 0..) |n, odd| {
                var y = try interp.runFunction(alloc, &mod, n, &.{.{ .i64_val = k }}, .{});
                defer y.deinit();
                try std.testing.expectEqual(@as(u64, @intFromBool(k % 2 == odd)), y.status.returned[0].i64_val);
            }
        }
        // Deeper than the interpreter's call limit: only a loop gets there.
        var deep = try interp.runFunction(alloc, &mod, "sum", &.{ .{ .i64_val = 5000 }, .{ .i64_val = 1 } }, .{});
        defer deep.deinit();
        try std.testing.expectEqual(@as(u64, 12502501), deep.status.returned[0].i64_val);
    }
}

test "P6.R3 pipeline: O1/Os/Oz keep mutual recursion, O2/O3 turn it into a loop" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("pipeline.zig");
    const target_mod = @import("../target/target.zig");
    const alloc = std.testing.allocator;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag_mod.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    for ([_]pipeline.OptLevel{ .o1, .o2, .o3, .os, .oz }) |level| {
        var mod = try parser.parse(&ctx, test_src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        _ = try pipeline.run(alloc, &mod, target_mod.Target.x86_64_linux, level, null);
        try std.testing.expectEqual(@as(u32, 0), (try callsIn(&mod, "gcd")).all);
        const speed = level == .o2 or level == .o3;
        try std.testing.expectEqual(@as(u32, if (speed) 0 else 1), (try callsIn(&mod, "even")).all);
    }
}

test "M06/R02 a tail call with roots stays a call: its frame holds them" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    for ([_][2][]const u8{ .{ "%r, %q", "[roots(%p)]" }, .{ "%r", "" } }, [_]bool{ false, true }) |call, becomes_loop| {
        const src = try std.fmt.allocPrint(std.testing.allocator, "hir 0.1\nmodule @t\nfunc @f(%n: i64, %p: ptr) -> i64 [export] {{\nentry:\n    %z = icmp.sle %n, 0\n    branch %z, out, rec\nout:\n    ret 0\nrec:\n    %m = sub %n, 1\n    {s} = call @f(%m, %p) {s}\n    ret %r\n}}\n", .{ call[0], call[1] });
        defer std.testing.allocator.free(src);
        var ctx = context.Context.init(std.testing.allocator, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(std.testing.allocator, 8);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var budget = budget_mod.WorkBudget.forOptLevel(2);
        try std.testing.expectEqual(becomes_loop, try run(std.testing.allocator, &mod, .{}, &budget, null));
        try verifier.verify(&mod, &diags, .{});
    }
}
