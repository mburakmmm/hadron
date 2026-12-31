//! M06/N01: stack slots whose address stays in the function become SSA values.
//!
//! Front ends may keep every local variable in a `stackalloc` and leave SSA to Hadron. A slot is a
//! byte range of one allocation that is only read and written, always with the same type; an
//! allocation can hold many (the fields of a struct, elements at constant indices). An address that
//! goes anywhere else (a call, memory, a block parameter, an index that is not constant) keeps the
//! whole allocation in memory.
//!
//! Block parameters are placed where definitions meet and the value is still read (iterated dominance
//! frontiers, cut by liveness). Reading a slot before a write is outside defined behavior: it gives
//! zero. Alignment is a precondition of an access, so it needs no check.
const std = @import("std");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const types = @import("../hir/types.zig");
const target_mod = @import("../target/target.zig");
const layout_mod = @import("../target/layout.zig");
const cfg_mod = @import("cfg.zig");
const effects_mod = @import("effects.zig");
const budget_mod = @import("budget.zig");
const alias_mod = @import("alias.zig");
const rotate_mod = @import("loop_rotate.zig");
const Builder = @import("vec_analysis.zig").Builder;

const TP = types.TypePool;
const none = std.math.maxInt(u32);

/// Block parameters one round may add to a function: slots beyond stay in memory.
const max_params = 1 << 18;
/// Entries of all dominance frontiers per block, on average; deeper nests stay as they are.
const max_frontier = 64;

const Alloc = struct { inst: ids.InstId, bytes: u64, kept: bool = false };
const Access = struct { inst: ids.InstId, block: u32, slot: u32, store: bool };
const Slot = struct { alloc: u32, offset: u64, size: u64, ty: ids.TypeId, first: u32 = 0, count: u32 = 0, kept: bool = false };
const Param = struct { block: u32, slot: u32 };

fn hasAllocation(func: *const module_mod.Function) bool {
    const id = opcodes.info(.stackalloc).id;
    for (func.insts.items) |inst| if (inst.opcode == id and inst.alive) return true;
    return false;
}

/// Promotes what it can in `func`. A pointer that was kept in a slot is known afterwards, so what it
/// points to gets another chance. Returns the number of slots.
pub fn runFunc(
    gpa: std.mem.Allocator,
    mod: *module_mod.Module,
    func: *module_mod.Function,
    target: target_mod.Target,
    budget: *budget_mod.WorkBudget,
) module_mod.ModuleError!u32 {
    if (func.is_declaration or !hasAllocation(func)) return 0;
    var total: u32 = 0;
    for (0..3) |_| {
        var arena = std.heap.ArenaAllocator.init(gpa);
        defer arena.deinit();
        var p: Promoter = .{ .gpa = arena.allocator(), .mod = mod, .func = func, .target = target, .cfg = try cfg_mod.CfgAnalysis.compute(arena.allocator(), func) };
        const n = try p.round(budget);
        if (n == 0) break;
        total += n;
        _ = mod.bumpRevision();
        if (!hasAllocation(func)) break;
    }
    return total;
}

pub fn run(
    gpa: std.mem.Allocator,
    mod: *module_mod.Module,
    target: target_mod.Target,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) module_mod.ModuleError!bool {
    var changed = false;
    for (mod.functions.items, 0..) |*func, fi| {
        var own = budget.renewed();
        defer budget.record(own);
        if (try runFunc(gpa, mod, func, target, &own) == 0) continue;
        changed = true;
        if (remarks) |rl| try rl.record(.{ .pass_id = "O1-PROMOTE", .func = @fromBackingInt(@intCast(fi)), .kind = .applied, .reason = "stack slots became SSA values" });
    }
    return changed;
}

const Promoter = struct {
    /// An arena: nothing is freed one by one.
    gpa: std.mem.Allocator,
    mod: *module_mod.Module,
    func: *module_mod.Function,
    target: target_mod.Target,
    cfg: cfg_mod.CfgAnalysis,
    allocs: std.ArrayList(Alloc) = .empty,
    slots: std.ArrayList(Slot) = .empty,
    accesses: std.ArrayList(Access) = .empty,
    /// Per value: the allocation it points into, and where.
    base: []u32 = &.{},
    offset: []i64 = &.{},
    derived: std.ArrayList(ids.InstId) = .empty,
    zeros: std.ArrayList(struct { ty: ids.TypeId, value: ids.ValueId }) = .empty,

    fn round(p: *Promoter, budget: *budget_mod.WorkBudget) module_mod.ModuleError!u32 {
        try p.collect();
        const kept = try p.keepOverlaps();
        if (kept == p.slots.items.len) return 0;
        const params = try p.placeParams() orelse return 0;
        var n: u32 = 0;
        for (p.slots.items) |s| {
            if (!s.kept) n += 1;
        }
        if (n == 0 or !budget.consumeRewrite(n)) return 0;
        try p.rewrite(params);
        return n;
    }

    fn collect(p: *Promoter) module_mod.ModuleError!void {
        const func = p.func;
        p.base = try p.gpa.alloc(u32, func.values.items.len);
        @memset(p.base, none);
        p.offset = try p.gpa.alloc(i64, func.values.items.len);
        var index: std.AutoHashMapUnmanaged(struct { u32, u64 }, u32) = .empty;
        // A definition comes before its uses in this order; blocks nobody reaches come last.
        for (p.cfg.rpo) |b| try p.collectBlock(b, &index);
        for (func.block_order.items) |bid| if (!p.cfg.isReachable(bid)) try p.collectBlock(@intCast(bid.toIndex().?), &index);
    }

    fn collectBlock(p: *Promoter, b: u32, index: *std.AutoHashMapUnmanaged(struct { u32, u64 }, u32)) module_mod.ModuleError!void {
        const func = p.func;
        const blk = &func.blocks.items[b];
        if (!blk.alive) return;
        for (blk.insts.items) |iid| {
            const inst = func.insts.items[iid.toIndex().?];
            if (!inst.alive) continue;
            const op = opcodes.fromId(inst.opcode) orelse continue;
            if (op == .stackalloc) {
                try p.addAlloc(iid);
                continue;
            }
            var lists: rotate_mod.OperandIter = .init(func, iid);
            var first = true;
            while (lists.next()) |list| : (first = false) {
                const n = switch (list) {
                    .values => |v| v.len,
                    .operands => |o| o.len,
                };
                for (0..n) |k| {
                    const v = switch (list) {
                        .values => |vs| vs[k],
                        .operands => |os| if (os[k] == .value) os[k].value else continue,
                    };
                    const vi = v.toIndex() orelse continue;
                    if (p.base[vi] == none) continue;
                    if (!first or k != 0 or !try p.use(b, iid, op, @intCast(vi), index)) p.allocs.items[p.base[vi]].kept = true;
                }
            }
        }
    }

    fn operand(p: *const Promoter, iid: ids.InstId, k: usize) ?module_mod.Operand {
        if (p.func.instRichOperands(iid)) |r| return if (k < r.len) r[k] else null;
        if (p.func.instOperands(iid)) |v| return if (k < v.len) .{ .value = v[k] } else null;
        return null;
    }

    fn addAlloc(p: *Promoter, iid: ids.InstId) module_mod.ModuleError!void {
        const n = alias_mod.resolveStaticIntOperand(p.mod, p.func, p.operand(iid, 0) orelse return, TP.isize_id, p.target.pointer_bits) orelse return;
        const stride = p.strideOf(p.func.insts.items[iid.toIndex().?].ty) orelse return;
        const bytes = std.math.mul(u64, stride, std.math.cast(u64, n) orelse return) catch return;
        const vi = p.func.instResults(iid).?[0].toIndex().?;
        p.base[vi] = @intCast(p.allocs.items.len);
        p.offset[vi] = 0;
        try p.allocs.append(p.gpa, .{ .inst = iid, .bytes = bytes });
    }

    fn strideOf(p: *const Promoter, ty: ids.TypeId) ?u64 {
        const l = layout_mod.layoutOf(p.target, &p.mod.types, ty) catch return null;
        const sum = std.math.add(u64, l.size, l.@"align" - 1) catch return null;
        return sum / l.@"align" * l.@"align";
    }

    /// The instruction uses the address `vi` as its first operand; false when it does something that
    /// needs the memory.
    fn use(p: *Promoter, b: u32, iid: ids.InstId, op: opcodes.Opcode, vi: u32, index: *std.AutoHashMapUnmanaged(struct { u32, u64 }, u32)) module_mod.ModuleError!bool {
        const inst = p.func.insts.items[iid.toIndex().?];
        const delta: i64 = switch (op) {
            .bitcast => 0,
            .ptradd => alias_mod.resolveStaticIntOperand(p.mod, p.func, p.operand(iid, 1) orelse return false, TP.isize_id, p.target.pointer_bits) orelse return false,
            .ptrindex => d: {
                const i = alias_mod.resolveStaticIntOperand(p.mod, p.func, p.operand(iid, 1) orelse return false, TP.isize_id, p.target.pointer_bits) orelse return false;
                const stride = std.math.cast(i64, p.strideOf(inst.ty) orelse return false) orelse return false;
                break :d std.math.mul(i64, i, stride) catch return false;
            },
            .fieldaddr => d: {
                const extra = p.func.instExtra(iid) orelse return false;
                if (extra != .field_index) return false;
                const o = layout_mod.fieldOffset(p.target, &p.mod.types, inst.ty, extra.field_index) catch return false;
                break :d std.math.cast(i64, o) orelse return false;
            },
            .load, .store => {
                if (effects_mod.classifyInst(p.func, iid).is_volatile) return false;
                const value = if (op == .load) p.func.instResults(iid).?[0] else (p.operand(iid, 1) orelse return false).value;
                const ty = p.func.values.items[value.toIndex().?].ty;
                if (!p.canBeParam(ty)) return false;
                const size = (layout_mod.layoutOf(p.target, &p.mod.types, ty) catch return false).size;
                const at = std.math.cast(u64, p.offset[vi]) orelse return false;
                const a = p.base[vi];
                if (size == 0 or at > p.allocs.items[a].bytes or size > p.allocs.items[a].bytes - at) return false;
                const entry = try index.getOrPut(p.gpa, .{ a, at });
                if (!entry.found_existing) {
                    entry.value_ptr.* = @intCast(p.slots.items.len);
                    try p.slots.append(p.gpa, .{ .alloc = a, .offset = at, .size = size, .ty = ty });
                }
                const s = &p.slots.items[entry.value_ptr.*];
                s.count += 1;
                if (!ids.TypeId.eql(s.ty, ty)) {
                    s.kept = true;
                    s.size = @max(s.size, size);
                }
                try p.accesses.append(p.gpa, .{ .inst = iid, .block = b, .slot = entry.value_ptr.*, .store = op == .store });
                return true;
            },
            else => return false,
        };
        const at = std.math.add(i64, p.offset[vi], delta) catch return false;
        const r = p.func.instResults(iid).?[0].toIndex().?;
        if (p.mod.types.get(p.func.values.items[r].ty).? != .ptr) return false;
        p.base[r] = p.base[vi];
        p.offset[r] = at;
        try p.derived.append(p.gpa, iid);
        return true;
    }

    fn canBeParam(p: *const Promoter, ty: ids.TypeId) bool {
        return switch (p.mod.types.get(ty) orelse return false) {
            .bool, .i8, .i16, .i32, .i64, .i128, .isize, .f16, .bf16, .f32, .f64, .ptr, .fnptr => true,
            .vec => |v| p.mod.types.get(v.elem).? != .bool,
            else => false,
        };
    }

    /// Slots of an allocation that stays, and slots that overlap others, stay too. Returns how many.
    fn keepOverlaps(p: *Promoter) error{OutOfMemory}!usize {
        const order = try p.gpa.alloc(u32, p.slots.items.len);
        for (order, 0..) |*o, i| o.* = @intCast(i);
        std.mem.sort(u32, order, p.slots.items, struct {
            fn less(s: []const Slot, a: u32, b: u32) bool {
                return if (s[a].alloc != s[b].alloc) s[a].alloc < s[b].alloc else s[a].offset < s[b].offset;
            }
        }.less);
        // A run of slots, each beginning before the end of those in front of it, stays as a whole.
        var end: u64 = 0;
        for (order, 0..) |o, i| {
            const s = &p.slots.items[o];
            if (i > 0 and p.slots.items[order[i - 1]].alloc == s.alloc and s.offset < end) {
                s.kept = true;
                p.slots.items[order[i - 1]].kept = true;
                end = @max(end, s.offset + s.size);
            } else end = s.offset + s.size;
        }
        var n: usize = 0;
        for (p.slots.items) |*s| {
            if (p.allocs.items[s.alloc].kept) s.kept = true;
            if (s.kept) n += 1;
        }
        return n;
    }

    /// The block parameters the slots need, by block. Null when the function is too deeply nested.
    fn placeParams(p: *Promoter) module_mod.ModuleError!?[]const Param {
        const n_blocks = p.cfg.num_blocks;
        const cfg = &p.cfg;
        // Dominance frontiers (Cooper, Harvey, Kennedy), as one array.
        const at = try p.gpa.alloc(u32, n_blocks + 1);
        @memset(at, 0);
        var frontier: []u32 = &.{};
        const last = try p.gpa.alloc(u32, n_blocks);
        for ([_]bool{ false, true }) |fill| {
            @memset(last, none);
            for (cfg.rpo) |b| {
                const preds = cfg.pred_sources[cfg.pred_offsets[b]..cfg.pred_offsets[b + 1]];
                for (preds) |pred| {
                    if (!cfg.reachable[pred]) continue;
                    var r = pred;
                    // The entry has no predecessors, so the walk ends there at the latest.
                    while (r != cfg.idom[b] and last[r] != b) : (r = cfg.idom[r]) {
                        last[r] = b;
                        if (fill) frontier[at[r]] = b;
                        at[r] += 1;
                    }
                }
            }
            if (fill) {
                std.mem.copyBackwards(u32, at[1..], at[0..n_blocks]);
                at[0] = 0;
            } else {
                var sum: u32 = 0;
                for (at) |*a| {
                    const c = a.*;
                    a.* = sum;
                    sum += c;
                }
                if (sum > max_frontier * (n_blocks + 16)) return null;
                frontier = try p.gpa.alloc(u32, sum);
            }
        }

        // The accesses of each slot, in the order of the blocks.
        var sum: u32 = 0;
        for (p.slots.items) |*s| {
            s.first = sum;
            sum += s.count;
            s.count = 0;
        }
        const by_slot = try p.gpa.alloc(u32, p.accesses.items.len);
        for (p.accesses.items, 0..) |a, i| {
            const s = &p.slots.items[a.slot];
            by_slot[s.first + s.count] = @intCast(i);
            s.count += 1;
        }

        const defines = try p.gpa.alloc(u32, n_blocks);
        const live = try p.gpa.alloc(u32, n_blocks);
        const placed = try p.gpa.alloc(u32, n_blocks);
        for ([_][]u32{ defines, live, placed }) |m| @memset(m, none);
        var work: std.ArrayList(u32) = .empty;
        var params: std.ArrayList(Param) = .empty;
        for (p.slots.items, 0..) |*s, si| {
            if (s.kept) continue;
            const stamp: u32 = @intCast(si);
            // The allocation starts the slot anew: nothing is live in front of it.
            const home: u32 = @intCast(p.func.insts.items[p.allocs.items[s.alloc].inst.toIndex().?].block.toIndex().?);
            defines[home] = stamp;
            work.clearRetainingCapacity();
            const own = by_slot[s.first..][0..s.count];
            for (own, 0..) |ai, k| {
                const a = p.accesses.items[ai];
                if (!cfg.reachable[a.block]) continue;
                const opens = k == 0 or p.accesses.items[own[k - 1]].block != a.block;
                if (opens and !a.store and a.block != home) {
                    live[a.block] = stamp;
                    try work.append(p.gpa, a.block);
                }
                if (a.store) defines[a.block] = stamp;
            }
            while (work.pop()) |b| for (cfg.pred_sources[cfg.pred_offsets[b]..cfg.pred_offsets[b + 1]]) |pred| {
                if (!cfg.reachable[pred] or defines[pred] == stamp or live[pred] == stamp) continue;
                live[pred] = stamp;
                try work.append(p.gpa, pred);
            };
            const before = params.items.len;
            if (cfg.reachable[home]) try work.append(p.gpa, home);
            for (own) |ai| {
                const a = p.accesses.items[ai];
                if (a.store and cfg.reachable[a.block]) try work.append(p.gpa, a.block);
            }
            while (work.pop()) |b| for (frontier[at[b]..at[b + 1]]) |d| {
                if (live[d] != stamp or placed[d] == stamp) continue;
                placed[d] = stamp;
                try params.append(p.gpa, .{ .block = d, .slot = stamp });
                try work.append(p.gpa, d);
            };
            if (params.items.len > max_params) {
                params.shrinkRetainingCapacity(before);
                s.kept = true;
            }
        }
        std.mem.sort(Param, params.items, {}, struct {
            fn less(_: void, a: Param, b: Param) bool {
                return if (a.block != b.block) a.block < b.block else a.slot < b.slot;
            }
        }.less);
        return params.items;
    }

    fn rewrite(p: *Promoter, params: []const Param) module_mod.ModuleError!void {
        const func = p.func;
        const cfg = &p.cfg;
        const heap = p.mod.ctx.allocator;
        const n_blocks = cfg.num_blocks;
        const n_entry = func.blocks.items[cfg.entry_block].insts.items.len;

        const slot_of = try p.gpa.alloc(u32, func.insts.items.len);
        @memset(slot_of, none);
        for (p.accesses.items) |a| {
            if (!p.slots.items[a.slot].kept) slot_of[a.inst.toIndex().?] = a.slot;
        }
        // Where the parameters of each block start.
        const first = try p.gpa.alloc(u32, n_blocks + 1);
        var k: u32 = 0;
        for (first, 0..) |*f, b| {
            while (k < params.len and params[k].block < b) k += 1;
            f.* = k;
        }
        const values = try p.gpa.alloc(ids.ValueId, params.len);
        for (params, values) |q, *v| v.* = try func.addBlockParam(heap, @fromBackingInt(q.block), p.slots.items[q.slot].ty, &p.mod.types, p.mod.ctx.limits);

        const became = try p.gpa.alloc(ids.ValueId, func.values.items.len);
        @memset(became, .invalid);
        const now = try p.gpa.alloc(ids.ValueId, p.slots.items.len);
        @memset(now, .invalid);
        var undo: std.ArrayList(struct { slot: u32, value: ids.ValueId }) = .empty;

        // The dominator tree from the top, each block with the values at the end of its parent.
        const child = try p.gpa.alloc(u32, n_blocks);
        const sibling = try p.gpa.alloc(u32, n_blocks);
        @memset(child, none);
        @memset(sibling, none);
        var i = cfg.rpo.len;
        while (i > 0) {
            i -= 1;
            const b = cfg.rpo[i];
            if (b == cfg.entry_block) continue;
            sibling[b] = child[cfg.idom[b]];
            child[cfg.idom[b]] = b;
        }
        const Frame = struct { block: u32, undo: usize, entered: bool = false };
        var stack: std.ArrayList(Frame) = .empty;
        try stack.append(p.gpa, .{ .block = cfg.entry_block, .undo = 0 });
        while (stack.items.len > 0) {
            const f = &stack.items[stack.items.len - 1];
            const b = f.block;
            if (f.entered) {
                while (undo.items.len > f.undo) {
                    const u = undo.pop().?;
                    now[u.slot] = u.value;
                }
                _ = stack.pop();
                continue;
            }
            f.entered = true;
            f.undo = undo.items.len;
            for (params[first[b]..first[b + 1]], values[first[b]..first[b + 1]]) |q, v| {
                try undo.append(p.gpa, .{ .slot = q.slot, .value = now[q.slot] });
                now[q.slot] = v;
            }
            try p.rewriteBlock(b, if (b == cfg.entry_block) n_entry else func.blocks.items[b].insts.items.len, slot_of, became, now, &undo, params, first);
            var c = child[b];
            while (c != none) : (c = sibling[c]) try stack.append(p.gpa, .{ .block = c, .undo = 0 });
        }
        for (func.block_order.items) |bid| {
            const b: u32 = @intCast(bid.toIndex().?);
            if (!func.blocks.items[b].alive or cfg.reachable[b]) continue;
            @memset(now, .invalid);
            try p.rewriteBlock(b, func.blocks.items[b].insts.items.len, slot_of, became, now, &undo, params, first);
        }

        // The zeros were appended to the entry: they go to its front.
        std.mem.rotate(ids.InstId, func.blocks.items[cfg.entry_block].insts.items, n_entry);

        for (p.accesses.items) |a| if (slot_of[a.inst.toIndex().?] != none) {
            func.insts.items[a.inst.toIndex().?].alive = false;
        };
        // An allocation without a slot that stayed is gone, and so are the addresses made from it.
        for (p.slots.items) |s| if (s.kept) {
            p.allocs.items[s.alloc].kept = true;
        };
        for (p.derived.items) |iid| {
            const r = func.instResults(iid).?[0].toIndex().?;
            if (!p.allocs.items[p.base[r]].kept) func.insts.items[iid.toIndex().?].alive = false;
        }
        for (p.allocs.items) |a| if (!a.kept) {
            func.insts.items[a.inst.toIndex().?].alive = false;
        };
        @import("dce.zig").dropDead(func);
    }

    fn rewriteBlock(
        p: *Promoter,
        b: u32,
        n: usize,
        slot_of: []const u32,
        became: []ids.ValueId,
        now: []ids.ValueId,
        undo: anytype,
        params: []const Param,
        first: []const u32,
    ) module_mod.ModuleError!void {
        const func = p.func;
        for (0..n) |k| {
            const iid = func.blocks.items[b].insts.items[k];
            const ii = iid.toIndex().?;
            if (!func.insts.items[ii].alive) continue;
            var lists: rotate_mod.OperandIter = .init(func, iid);
            while (lists.next()) |list| switch (list) {
                .values => |vs| for (vs) |*v| {
                    if (became[v.toIndex().?].isValid()) v.* = became[v.toIndex().?];
                },
                .operands => |os| for (os) |*o| if (o.* == .value and became[o.value.toIndex().?].isValid()) {
                    o.value = became[o.value.toIndex().?];
                },
            };
            const op = opcodes.fromId(func.insts.items[ii].opcode) orelse continue;
            switch (op) {
                .load => if (slot_of[ii] != none) {
                    const s = slot_of[ii];
                    if (!now[s].isValid()) {
                        try undo.append(p.gpa, .{ .slot = s, .value = now[s] });
                        now[s] = try p.zero(p.slots.items[s].ty);
                    }
                    became[func.instResults(iid).?[0].toIndex().?] = now[s];
                },
                .store => if (slot_of[ii] != none) {
                    const s = slot_of[ii];
                    try undo.append(p.gpa, .{ .slot = s, .value = now[s] });
                    now[s] = p.operand(iid, 1).?.value;
                },
                // `edge` may add a zero, which moves `inst_extras`: its result is stored afterwards.
                .jump => {
                    const e = try p.edge(func.inst_extras.items[ii].jump, now, params, first);
                    func.inst_extras.items[ii].jump = e;
                },
                .branch => {
                    const br = func.inst_extras.items[ii].branch;
                    const t = try p.edge(br.then_edge, now, params, first);
                    const e = try p.edge(br.else_edge, now, params, first);
                    func.inst_extras.items[ii].branch.then_edge = t;
                    func.inst_extras.items[ii].branch.else_edge = e;
                },
                .switch_term => {
                    const sw = func.inst_extras.items[ii].switch_data;
                    const d = try p.edge(sw.default_edge, now, params, first);
                    func.inst_extras.items[ii].switch_data.default_edge = d;
                    for (0..sw.cases.len) |c| {
                        const e = try p.edge(func.switch_cases.items[sw.cases.start + c].edge, now, params, first);
                        func.switch_cases.items[sw.cases.start + c].edge = e;
                    }
                },
                else => {},
            }
        }
    }

    /// `e` with the values of the slots that its target takes as parameters.
    fn edge(p: *Promoter, e: module_mod.Edge, now: []const ids.ValueId, params: []const Param, first: []const u32) module_mod.ModuleError!module_mod.Edge {
        const t = e.target.toIndex().?;
        const extra = params[first[t]..first[t + 1]];
        if (extra.len == 0) return e;
        const args = try p.gpa.alloc(module_mod.Operand, e.args.len + extra.len);
        @memcpy(args[0..e.args.len], p.func.edge_arg_pool.items[e.args.start..][0..e.args.len]);
        for (extra, args[e.args.len..]) |q, *a| a.* = p.constant(now[q.slot]) orelse .{ .value = if (now[q.slot].isValid()) now[q.slot] else try p.zero(p.slots.items[q.slot].ty) };
        return .{ .target = e.target, .args = try p.func.appendEdgeArgs(p.mod.ctx.allocator, args) };
    }

    /// `store` takes no literals, but a block parameter does: a constant that enters a loop need not
    /// live in a register outside.
    fn constant(p: *const Promoter, v: ids.ValueId) ?module_mod.Operand {
        const def = p.func.values.items[v.toIndex() orelse return null].def;
        if (def != .inst_result or p.func.insts.items[def.inst_result.inst.toIndex().?].opcode != opcodes.info(.const_op).id) return null;
        return p.operand(def.inst_result.inst, 0);
    }

    /// What a slot that nobody wrote holds.
    fn zero(p: *Promoter, ty: ids.TypeId) module_mod.ModuleError!ids.ValueId {
        for (p.zeros.items) |z| if (ids.TypeId.eql(z.ty, ty)) return z.value;
        var b: Builder = .{ .allocator = p.mod.ctx.allocator, .mod = p.mod, .func = p.func, .block = @fromBackingInt(p.cfg.entry_block) };
        const literal: module_mod.Literal = switch (p.mod.types.get(ty).?) {
            .vec => |v| {
                const lane = try p.zero(v.elem);
                const all = try b.value(.splat, ty, &.{.{ .value = lane }}, ty, .none);
                try p.zeros.append(p.gpa, .{ .ty = ty, .value = all });
                return all;
            },
            .bool => .{ .boolean = false },
            .f16, .bf16, .f32, .f64 => .{ .float_bits = .{ .ty = ty, .bits = 0 } },
            .ptr, .fnptr => .null_ptr,
            else => .{ .int = 0 },
        };
        const v = try b.value(.const_op, ty, &.{.{ .literal = literal }}, ty, .none);
        try p.zeros.append(p.gpa, .{ .ty = ty, .value = v });
        return v;
    }
};

const testing = std.testing;

/// Optimizes a copy of `src` with this pass alone; checks that the function `f` returns the same for
/// `args` and returns how many loads, stores and allocations are left in it.
fn check(src: []const u8, args: []const u64) ![3]u32 {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(testing.allocator, 8);
    defer diags.deinit();
    errdefer for (diags.items.items) |d| std.debug.print("{s}\n", .{d.message});
    var before = try parser.parse(&ctx, src, &diags);
    defer before.deinit();
    try verifier.verify(&before, &diags, .{});
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    var budget = budget_mod.WorkBudget.forOptLevel(2);
    _ = try run(testing.allocator, &mod, .aarch64_macos, &budget, null);
    try verifier.verify(&mod, &diags, .{});
    for (args) |a| {
        var x = try interp.runFunction(testing.allocator, &before, "f", &.{.{ .i64_val = a }}, .{});
        defer x.deinit();
        var y = try interp.runFunction(testing.allocator, &mod, "f", &.{.{ .i64_val = a }}, .{});
        defer y.deinit();
        try testing.expectEqual(x.status.returned[0].i64_val, y.status.returned[0].i64_val);
    }
    var n: [3]u32 = @splat(0);
    for (mod.functions.items) |*f| for (f.insts.items) |inst| {
        if (!inst.alive or !std.mem.eql(u8, mod.symbols.resolve(f.name).?, "f")) continue;
        switch (opcodes.fromId(inst.opcode).?) {
            .load => n[0] += 1,
            .store => n[1] += 1,
            .stackalloc => n[2] += 1,
            else => {},
        }
    };
    return n;
}

test "M06/N01 variables of a loop with branches, a slot in a slot, an allocation in a loop" {
    try testing.expectEqual([3]u32{ 0, 0, 0 }, try check(
        \\hir 0.1
        \\module @t
        \\func @f(%n: i64) -> i64 {
        \\entry:
        \\    %s = stackalloc.i64 1
        \\    %i = stackalloc.i64 1
        \\    %w = stackalloc.f64 1
        \\    %p = stackalloc.ptr 1
        \\    store %p, %s
        \\    %z = const.i64 0
        \\    store %s, %z
        \\    store %i, %z
        \\    jump head
        \\head:
        \\    %a = load.i64 %i
        \\    %c = icmp.slt %a, %n
        \\    branch %c, body, done
        \\body:
        \\    %t = stackalloc.i64 1
        \\    store %t, %a
        \\    %o = and %a, 1
        \\    %d = icmp.eq %o, 0
        \\    branch %d, even, next
        \\even:
        \\    %u = load.i64 %t
        \\    %v = mul %u, 3
        \\    store %t, %v
        \\    %x = sitofp.f64 %v
        \\    store %w, %x
        \\    jump next
        \\next:
        \\    %q = load.ptr %p
        \\    %b = load.i64 %q
        \\    %e = load.i64 %t
        \\    %g = add %b, %e
        \\    %h = load.f64 %w
        \\    %j = fptosi.i64 %h
        \\    %k = add %g, %j
        \\    store %s, %k
        \\    %l = add %a, 1
        \\    store %i, %l
        \\    jump head
        \\done:
        \\    %r = load.i64 %s
        \\    ret %r
        \\}
    , &.{ 0, 1, 2, 9 }));
}

test "M06/N01 fields and elements on their own; what overlaps, escapes or is indexed stays" {
    const head =
        \\hir 0.1
        \\module @t
        \\type @S = struct<i64, i32, i32>
        \\func @g(%p: ptr) -> i64 {
        \\entry:
        \\    %v = load.i64 %p
        \\    ret %v
        \\}
        \\func @f(%n: i64) -> i64 {
        \\entry:
        \\
    ;
    const cases = [_]struct { [3]u32, []const u8 }{
        // Struct fields and array elements at constant places.
        .{ .{ 0, 0, 0 }, "%s = stackalloc.@S 2\n%q = ptrindex.@S %s, 1\n%a = fieldaddr.@S %q, 0\n%b = fieldaddr.@S %q, 2\nstore %a, %n\n%t = trunc.i32 %n\nstore %b, %t\n%x = load.i64 %a\n%y = load.i32 %b\n%z = sext.i64 %y\n%r = add %x, %z" },
        // One field read with another type and width: it stays, the other goes.
        .{ .{ 1, 1, 1 }, "%s = stackalloc.i64 2\nstore %s, %n\n%h = ptradd %s, 4\n%a = load.i32 %h\n%o = ptradd %s, 8\nstore %o, %n\n%b = load.i64 %o\n%c = zext.i64 %a\n%r = add %b, %c" },
        // The same place as another type.
        .{ .{ 1, 1, 1 }, "%s = stackalloc.i64 1\nstore %s, %n\n%a = load.f64 %s\n%r = bitcast.i64 %a" },
        // The address goes to a call.
        .{ .{ 1, 1, 1 }, "%s = stackalloc.i64 1\nstore %s, %n\n%a = call @g(%s)\n%b = load.i64 %s\n%r = add %a, %b" },
        // An index that is not constant.
        .{ .{ 1, 2, 1 }, "%s = stackalloc.i64 2\nstore %s, %n\n%o = ptradd %s, 8\nstore %o, %n\n%m = and %n, 1\n%i = trunc.isize %m\n%q = ptrindex.i64 %s, %i\n%r = load.i64 %q" },
        // Volatile accesses are observable.
        .{ .{ 1, 1, 1 }, "%s = stackalloc.i64 1\nstore %s, %n [volatile]\n%r = load.i64 %s" },
        // Written, never read; vectors and pointers.
        .{ .{ 0, 0, 0 }, "%s = stackalloc.i64 1\nstore %s, %n\n%v = stackalloc.vec<2, i64> 1\n%w = splat.vec<2, i64> %n\nstore %v, %w\n%x = load.vec<2, i64> %v\n%r = extractlane %x, 1" },
    };
    for (cases) |c| {
        const src = try std.mem.concat(testing.allocator, u8, &.{ head, c[1], "\nret %r\n}\n" });
        defer testing.allocator.free(src);
        testing.expectEqual(c[0], check(src, &.{ 0, 5, 0xffff_ffff_ffff_fff0 }) catch |e| {
            std.debug.print("{s}\n", .{c[1]});
            return e;
        }) catch |e| {
            std.debug.print("{s}\n", .{c[1]});
            return e;
        };
    }
}

test "M06/N01 parameters only where the value is still read; constants stay literals; nothing written gives zero" {
    const src =
        \\hir 0.1
        \\module @t
        \\func @f(%n: i64) -> i64 {
        \\entry:
        \\    %s = stackalloc.i64 1
        \\    %d = stackalloc.i64 1
        \\    %v = stackalloc.vec<2, i64> 1
        \\    %k = const.i64 7
        \\    store %s, %k
        \\    %c = icmp.slt %n, 5
        \\    branch %c, a, j
        \\a:
        \\    store %s, %n
        \\    store %d, %n
        \\    %w = splat.vec<2, i64> %n
        \\    store %v, %w
        \\    jump j
        \\j:
        \\    %x = load.i64 %s
        \\    branch %c, b, e
        \\b:
        \\    %y = load.vec<2, i64> %v
        \\    %z = extractlane %y, 0
        \\    %r = add %x, %z
        \\    ret %r
        \\e:
        \\    ret %x
        \\}
    ;
    try testing.expectEqual([3]u32{ 0, 0, 0 }, try check(src, &.{ 3, 9 }));
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    var ctx = context.Context.init(testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(testing.allocator, 8);
    defer diags.deinit();
    var mod = try @import("../hir/parser.zig").parse(&ctx, src, &diags);
    defer mod.deinit();
    try @import("../hir/verifier.zig").verify(&mod, &diags, .{});
    var budget = budget_mod.WorkBudget.forOptLevel(2);
    try testing.expectEqual(3, try runFunc(testing.allocator, &mod, &mod.functions.items[0], .aarch64_macos, &budget));
    const f = &mod.functions.items[0];
    // `j` takes the two values that are read behind it, not `%d`.
    var params: usize = 0;
    for (f.blocks.items) |b| params += b.params.items.len;
    try testing.expectEqual(2, params);
    const br = f.inst_extras.items[f.blocks.items[0].insts.items[f.blocks.items[0].insts.items.len - 1].toIndex().?].branch;
    try testing.expectEqual(7, f.edge_arg_pool.items[br.else_edge.args.start].literal.int);
}
