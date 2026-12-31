//! Post-allocation, pre-rewrite live-range splitting for `.priority_backtracking` (M05P/P2.1).
//!
//! Two conservative, zero-cost-when-unspilled passes reduce spills and reloads without modifying
//! the CFG or allocating new frame slots:
//!   1. Loop-boundary spill promotion: promotes spilled vregs used/defined inside a natural loop
//!      into a free register across the whole loop (outermost first), hoisting reloads into
//!      preheaders and sinking stores to exits whenever boundaries are non-critical.
//!   2. Call-site / call-free segment splitting:
//!      - (2a) Entry/def-block call-sinking: keeps a value defined in a call-free tail of a block
//!        in a register through the branch, storing to its stack slot only at live-in successors
//!        with a single predecessor (eliminating spills on fast/early-return paths such as `tak`).
//!      - (2b) Intra-block call-free reload/store deduplication: keeps a spilled vreg in a free
//!        register across consecutive accesses that are not separated by a call.
const std = @import("std");
const target_mod = @import("../target/target.zig");
const abi = @import("../targets/aarch64/abi.zig");
const mir = @import("mir.zig");
const RegInfo = @import("reginfo.zig").RegInfo;
const regalloc = @import("regalloc.zig");

pub const MoveReq = struct {
    reg: abi.PReg,
    slot: u32,
    class: mir.RegClass,
    is_store: bool,
};

pub const BlockPromo = struct {
    vreg_idx: u32,
    reg: abi.PReg,
};

pub const SegPromo = struct {
    vreg_idx: u32,
    reg: abi.PReg,
    start: u32,
    end: u32,
};

pub const PosKey = struct {
    block: u32,
    pos: u32,
};

pub const SplitPlan = struct {
    allocator: std.mem.Allocator,
    loop_promos: []std.ArrayList(BlockPromo),
    seg_promos: []std.ArrayList(SegPromo),
    entry_moves: []std.ArrayList(MoveReq),
    pre_term_moves: []std.ArrayList(MoveReq),
    seg_reloads: std.AutoHashMapUnmanaged(PosKey, std.ArrayList(MoveReq)) = .empty,
    seg_stores: std.AutoHashMapUnmanaged(PosKey, std.ArrayList(MoveReq)) = .empty,
    used_callee_saved_gpr_mask: u32 = 0,
    used_callee_saved_fp_mask: u32 = 0,
    promoted_loop_vregs: u32 = 0,
    sunk_entry_vregs: u32 = 0,
    split_segments: u32 = 0,

    pub fn deinit(self: *SplitPlan) void {
        const a = self.allocator;
        for (self.loop_promos) |*l| l.deinit(a);
        for (self.seg_promos) |*l| l.deinit(a);
        for (self.entry_moves) |*l| l.deinit(a);
        for (self.pre_term_moves) |*l| l.deinit(a);
        a.free(self.loop_promos);
        a.free(self.seg_promos);
        a.free(self.entry_moves);
        a.free(self.pre_term_moves);
        var ri = self.seg_reloads.valueIterator();
        while (ri.next()) |l| l.deinit(a);
        self.seg_reloads.deinit(a);
        var si = self.seg_stores.valueIterator();
        while (si.next()) |l| l.deinit(a);
        self.seg_stores.deinit(a);
    }

    /// Returns the promoted physical register for `(block_idx, pos, vreg_idx)`, or null.
    pub fn lookup(self: *const SplitPlan, b_idx: usize, pos: u32, v_idx: u32) ?abi.PReg {
        if (b_idx >= self.loop_promos.len) return null;
        for (self.seg_promos[b_idx].items) |sp| {
            if (sp.vreg_idx == v_idx and pos >= sp.start and pos <= sp.end) return sp.reg;
        }
        for (self.loop_promos[b_idx].items) |lp| {
            if (lp.vreg_idx == v_idx) return lp.reg;
        }
        return null;
    }

    pub fn reloadsAt(self: *const SplitPlan, b_idx: usize, pos: u32) []const MoveReq {
        if (self.seg_reloads.count() == 0) return &.{};
        const l = self.seg_reloads.get(.{ .block = @intCast(b_idx), .pos = pos }) orelse return &.{};
        return l.items;
    }

    pub fn storesAt(self: *const SplitPlan, b_idx: usize, pos: u32) []const MoveReq {
        if (self.seg_stores.count() == 0) return &.{};
        const l = self.seg_stores.get(.{ .block = @intCast(b_idx), .pos = pos }) orelse return &.{};
        return l.items;
    }

    fn isLoopPromoted(self: *const SplitPlan, b_idx: usize, v_idx: u32) bool {
        for (self.loop_promos[b_idx].items) |lp| {
            if (lp.vreg_idx == v_idx) return true;
        }
        return false;
    }

    fn addSegReload(self: *SplitPlan, b_idx: u32, pos: u32, req: MoveReq) !void {
        const gop = try self.seg_reloads.getOrPut(self.allocator, .{ .block = b_idx, .pos = pos });
        if (!gop.found_existing) gop.value_ptr.* = .empty;
        try gop.value_ptr.append(self.allocator, req);
    }

    fn addSegStore(self: *SplitPlan, b_idx: u32, pos: u32, req: MoveReq) !void {
        const gop = try self.seg_stores.getOrPut(self.allocator, .{ .block = b_idx, .pos = pos });
        if (!gop.found_existing) gop.value_ptr.* = .empty;
        try gop.value_ptr.append(self.allocator, req);
    }

    fn markCalleeSaved(self: *SplitPlan, ri: *const RegInfo, bank: regalloc.Bank, r: u8) void {
        const b: abi.RegBank = if (bank == .gpr) .gpr else .fp;
        if (!ri.isCalleeSaved(b, r)) return;
        const bit = @as(u32, 1) << @intCast(r);
        if (bank == .gpr) self.used_callee_saved_gpr_mask |= bit else self.used_callee_saved_fp_mask |= bit;
    }
};

const NaturalLoop = struct {
    header: u32,
    header_ord: u32,
    blocks: std.ArrayList(u32),
    in_loop: std.DynamicBitSet,
    has_call: bool,

    fn deinit(self: *NaturalLoop, allocator: std.mem.Allocator) void {
        self.blocks.deinit(allocator);
        self.in_loop.deinit();
    }
};

fn loopOuterFirst(_: void, a: NaturalLoop, b: NaturalLoop) bool {
    if (a.blocks.items.len != b.blocks.items.len) return a.blocks.items.len > b.blocks.items.len;
    return a.header_ord < b.header_ord;
}

fn segStartLess(_: void, a: [2]u32, b: [2]u32) bool {
    if (a[0] != b[0]) return a[0] < b[0];
    return a[1] < b[1];
}

fn segsOverlapRange(segs: []const [2]u32, s: u32, e: u32) bool {
    if (segs.len == 0) return false;
    var lo: usize = 0;
    var hi: usize = segs.len;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (segs[mid][1] < s) lo = mid + 1 else hi = mid;
    }
    return lo < segs.len and segs[lo][0] <= e;
}

fn computeNaturalLoops(
    allocator: std.mem.Allocator,
    mfunc: *const mir.MFunction,
    preds: regalloc.PredCsr,
    blk_has_call: []const bool,
) !std.ArrayList(NaturalLoop) {
    const n_blocks = mfunc.blocks.items.len;
    var loops: std.ArrayList(NaturalLoop) = .empty;
    errdefer {
        for (loops.items) |*l| l.deinit(allocator);
        loops.deinit(allocator);
    }
    if (n_blocks == 0 or mfunc.block_order.items.len == 0) return loops;

    // 1. Order indices & fast acyclic check before allocating dominator bitsets.
    const order_pos = try allocator.alloc(u32, n_blocks);
    defer allocator.free(order_pos);
    @memset(order_pos, std.math.maxInt(u32));
    for (mfunc.block_order.items, 0..) |bid, oi| {
        order_pos[bid.toIndex().?] = @intCast(oi);
    }
    var has_backedge = false;
    outer: for (mfunc.block_order.items, 0..) |bid, oi| {
        const b: u32 = @intCast(bid.toIndex().?);
        for (mfunc.blocks.items[b].succ_edges.items) |edge| {
            const h: u32 = @intCast(edge.target.toIndex().?);
            if (order_pos[h] <= oi) {
                has_backedge = true;
                break :outer;
            }
        }
    }
    if (!has_backedge) return loops;

    const entry_b: u32 = @intCast(mfunc.block_order.items[0].toIndex().?);

    // 2. Iterative bitset dominators over block_order.
    const dom = try allocator.alloc(std.DynamicBitSet, n_blocks);
    var dom_init: usize = 0;
    defer {
        for (0..dom_init) |i| dom[i].deinit();
        allocator.free(dom);
    }
    while (dom_init < n_blocks) : (dom_init += 1) {
        dom[dom_init] = try std.DynamicBitSet.initFull(allocator, n_blocks);
    }
    dom[entry_b].setRangeValue(.{ .start = 0, .end = n_blocks }, false);
    dom[entry_b].set(entry_b);

    var tmp = try std.DynamicBitSet.initEmpty(allocator, n_blocks);
    defer tmp.deinit();

    var changed = true;
    var iters: usize = 0;
    const max_iters = n_blocks * 4 + 8;
    while (changed and iters < max_iters) : (iters += 1) {
        changed = false;
        for (mfunc.block_order.items) |bid| {
            const b: u32 = @intCast(bid.toIndex().?);
            if (b == entry_b) continue;
            if (preds.of(b).len == 0) continue;
            tmp.setRangeValue(.{ .start = 0, .end = n_blocks }, true);
            for (preds.of(b)) |p| {
                if (order_pos[p] == std.math.maxInt(u32)) continue;
                tmp.setIntersection(dom[p]);
            }
            tmp.set(b);
            if (!tmp.eql(dom[b])) {
                dom[b].setRangeValue(.{ .start = 0, .end = n_blocks }, false);
                dom[b].setUnion(tmp);
                changed = true;
            }
        }
    }

    // 3. Collect natural loops merged by header.
    var by_header: std.AutoHashMapUnmanaged(u32, usize) = .empty;
    defer by_header.deinit(allocator);
    var stack: std.ArrayList(u32) = .empty;
    defer stack.deinit(allocator);

    for (mfunc.block_order.items) |bid| {
        const b: u32 = @intCast(bid.toIndex().?);
        for (mfunc.blocks.items[b].succ_edges.items) |edge| {
            const h: u32 = @intCast(edge.target.toIndex().?);
            if (order_pos[h] == std.math.maxInt(u32)) continue;
            if (!dom[b].isSet(h)) continue; // Not a true backedge.

            const l_idx = blk: {
                if (by_header.get(h)) |idx| break :blk idx;
                var in_loop = try std.DynamicBitSet.initEmpty(allocator, n_blocks);
                in_loop.set(h);
                var blocks: std.ArrayList(u32) = .empty;
                errdefer blocks.deinit(allocator);
                try blocks.append(allocator, h);
                const idx = loops.items.len;
                try loops.append(allocator, .{
                    .header = h,
                    .header_ord = order_pos[h],
                    .blocks = blocks,
                    .in_loop = in_loop,
                    .has_call = blk_has_call[h],
                });
                try by_header.put(allocator, h, idx);
                break :blk idx;
            };

            const lp = &loops.items[l_idx];
            if (!lp.in_loop.isSet(b)) {
                lp.in_loop.set(b);
                try lp.blocks.append(allocator, b);
                if (blk_has_call[b]) lp.has_call = true;
                try stack.append(allocator, b);
            }
            while (stack.pop()) |cur| {
                for (preds.of(cur)) |p| {
                    if (order_pos[p] == std.math.maxInt(u32)) continue;
                    if (!lp.in_loop.isSet(p)) {
                        lp.in_loop.set(p);
                        try lp.blocks.append(allocator, p);
                        if (blk_has_call[p]) lp.has_call = true;
                        try stack.append(allocator, p);
                    }
                }
            }
        }
    }

    std.mem.sort(NaturalLoop, loops.items, {}, loopOuterFirst);
    return loops;
}

fn pregBit(bank: regalloc.Bank, p: abi.PReg) u32 {
    const want: abi.RegBank = if (bank == .gpr) .gpr else .fp;
    if (p.bank != want or p.index >= 32) return 0;
    return @as(u32, 1) << @intCast(p.index);
}

fn instFixedMask(mfunc: *const mir.MFunction, inst_id: mir.MInstId, bank: regalloc.Bank) u32 {
    const inst = mfunc.insts.items[inst_id.toIndex().?];
    var m: u32 = if (bank == .gpr) inst.clobber_gpr_mask else inst.clobber_fp_mask;
    for (mfunc.instOperands(inst_id)) |op| {
        if (op.kind == .reg and op.kind.reg == .preg) m |= pregBit(bank, op.kind.reg.preg);
        if (op.constraint == .fixed) m |= pregBit(bank, op.constraint.fixed);
    }
    return m;
}

fn isCopyFromPreg(mfunc: *const mir.MFunction, inst_id: mir.MInstId, v_idx: u32, bank: regalloc.Bank, r: u8) bool {
    const inst = mfunc.insts.items[inst_id.toIndex().?];
    if (inst.op != .copy) return false;
    const ops = mfunc.instOperands(inst_id);
    if (ops.len != 2) return false;
    if (ops[0].kind != .reg or ops[0].kind.reg != .vreg or ops[0].kind.reg.vreg.toIndex().? != v_idx) return false;
    if (ops[1].kind != .reg or ops[1].kind.reg != .preg) return false;
    const p = ops[1].kind.reg.preg;
    const want: abi.RegBank = if (bank == .gpr) .gpr else .fp;
    return p.bank == want and p.index == r;
}

fn segPromosConflict(list: []const SegPromo, bank: regalloc.Bank, r: u8, s: u32, e: u32) bool {
    const want: abi.RegBank = if (bank == .gpr) .gpr else .fp;
    for (list) |sp| {
        if (sp.reg.bank == want and sp.reg.index == r and sp.start <= e and s <= sp.end) return true;
    }
    return false;
}

fn canonicalClass(c: mir.RegClass) mir.RegClass {
    return switch (c) {
        .gpr32 => .gpr32,
        .gpr64, .flags => .gpr64,
        .fp32 => .fp32,
        .fp64 => .fp64,
        .vec128 => .vec128,
        .vec256 => .vec256,
    };
}

fn makePReg(bank: regalloc.Bank, r: u8) abi.PReg {
    return if (bank == .gpr) abi.PReg.gpr(r) else abi.PReg.fp(r);
}

fn isLegalSpillReg(ri: *const RegInfo, bank: regalloc.Bank, r: u8) bool {
    const b: abi.RegBank = if (bank == .gpr) .gpr else .fp;
    return ri.isAllocatable(b, r);
}

fn regCanCrossCall(target: target_mod.Target, ri: *const RegInfo, bank: regalloc.Bank, class: mir.RegClass, r: u8) bool {
    _ = target;
    if (bank == .fp and (class == .vec128 or class == .vec256)) return false;
    const b: abi.RegBank = if (bank == .gpr) .gpr else .fp;
    return ri.isCalleeSaved(b, r);
}

const AccessInfo = struct {
    ii: u32,
    pos: u32,
    is_def: bool,
    is_use: bool,
    is_call: bool,
    /// Still in its register while the results are written: a result, or a source read late.
    late: bool,
};

pub fn plan(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    ri: *const RegInfo,
    mfunc: *const mir.MFunction,
    blk_start: []const u32,
    blk_end: []const u32,
    preds: regalloc.PredCsr,
    def_sets: anytype,
    live_in: anytype,
    live_out: anytype,
    intervals: []const regalloc.LiveInterval,
    calls: []const regalloc.CallSite,
    entry_fixed_uses: []const regalloc.EntryFixedUse,
    locs: []const ?regalloc.AllocLocation,
) !SplitPlan {
    _ = calls;
    const n_blocks = mfunc.blocks.items.len;
    const n_vregs = mfunc.vregs.items.len;

    var sp: SplitPlan = .{
        .allocator = allocator,
        .loop_promos = try allocator.alloc(std.ArrayList(BlockPromo), n_blocks),
        .seg_promos = try allocator.alloc(std.ArrayList(SegPromo), n_blocks),
        .entry_moves = try allocator.alloc(std.ArrayList(MoveReq), n_blocks),
        .pre_term_moves = try allocator.alloc(std.ArrayList(MoveReq), n_blocks),
    };
    @memset(sp.loop_promos, .empty);
    @memset(sp.seg_promos, .empty);
    @memset(sp.entry_moves, .empty);
    @memset(sp.pre_term_moves, .empty);
    errdefer sp.deinit();

    if (n_blocks == 0 or n_vregs == 0 or mfunc.block_order.items.len == 0) return sp;
    const entry_b: u32 = @intCast(mfunc.block_order.items[0].toIndex().?);

    // 1. Build sorted, merged live segments only for banks that actually have spilled vregs.
    var has_bank_spill = [2]bool{ false, false };
    for (0..n_vregs) |vi| {
        const loc = locs[vi] orelse continue;
        if (loc != .stack) continue;
        const raw_cls = mfunc.vregs.items[vi];
        if (raw_cls == .flags) continue;
        has_bank_spill[@backingInt(regalloc.bankOf(raw_cls))] = true;
    }
    var reg_segs: [2][32]std.ArrayList([2]u32) = undefined;
    for (0..2) |bi| for (0..32) |r| {
        reg_segs[bi][r] = .empty;
    };
    defer for (0..2) |bi| for (0..32) |r| reg_segs[bi][r].deinit(allocator);

    if (has_bank_spill[0] or has_bank_spill[1]) {
        for (intervals) |*iv| {
            if (!iv.has_range or iv.class == .flags) continue;
            const loc = locs[iv.vreg_idx] orelse continue;
            if (loc != .reg) continue;
            const bk = regalloc.bankOf(iv.class);
            const bi = @backingInt(bk);
            if (!has_bank_spill[bi]) continue;
            const want: abi.RegBank = if (bk == .gpr) .gpr else .fp;
            if (loc.reg.bank != want or loc.reg.index >= 32) continue;
            const list = &reg_segs[bi][loc.reg.index];
            if (iv.segs.len > 0) {
                try list.appendSlice(allocator, iv.segs);
            } else {
                try list.append(allocator, .{ iv.start, iv.end });
            }
        }
        for (0..2) |bi| {
            if (!has_bank_spill[bi]) continue;
            for (0..32) |r| {
                const list = &reg_segs[bi][r];
                if (list.items.len <= 1) continue;
                std.mem.sort([2]u32, list.items, {}, segStartLess);
                var out: usize = 0;
                for (list.items) |sg| {
                    if (out > 0 and sg[0] <= list.items[out - 1][1] + 1) {
                        list.items[out - 1][1] = @max(list.items[out - 1][1], sg[1]);
                    } else {
                        list.items[out] = sg;
                        out += 1;
                    }
                }
                list.items.len = out;
            }
        }
    }

    // 2. Per-block fixed/clobber masks and call flags (and detect which blocks touch any spill).
    const blk_clobber_gpr = try allocator.alloc(u32, n_blocks);
    defer allocator.free(blk_clobber_gpr);
    const blk_clobber_fp = try allocator.alloc(u32, n_blocks);
    defer allocator.free(blk_clobber_fp);
    const blk_has_call = try allocator.alloc(bool, n_blocks);
    defer allocator.free(blk_has_call);
    @memset(blk_clobber_gpr, 0);
    @memset(blk_clobber_fp, 0);
    @memset(blk_has_call, false);

    // 3. Part 1: Loop-boundary spill promotion (outermost first).
    var loops = try computeNaturalLoops(allocator, mfunc, preds, blk_has_call);
    defer {
        for (loops.items) |*l| l.deinit(allocator);
        loops.deinit(allocator);
    }

    // Populate per-block masks/call flags only when loops exist (Part 2 computes them per block).
    if (loops.items.len > 0) {
        for (mfunc.block_order.items) |bid| {
            const b = bid.toIndex().?;
            for (mfunc.blocks.items[b].insts.items) |iid| {
                const inst = mfunc.insts.items[iid.toIndex().?];
                if (inst.is_call) blk_has_call[b] = true;
                blk_clobber_gpr[b] |= instFixedMask(mfunc, iid, .gpr);
                blk_clobber_fp[b] |= instFixedMask(mfunc, iid, .fp);
            }
        }
        for (loops.items) |*lp| {
            lp.has_call = false;
            for (lp.blocks.items) |b| {
                if (blk_has_call[b]) {
                    lp.has_call = true;
                    break;
                }
            }
        }
    }

    // Track promoted / boundary registers per block.
    const promo_used = try allocator.alloc([2]u32, n_blocks);
    defer allocator.free(promo_used);
    @memset(promo_used, .{ 0, 0 });
    const entry_store_used = try allocator.alloc([2]u32, n_blocks);
    defer allocator.free(entry_store_used);
    @memset(entry_store_used, .{ 0, 0 });
    const pre_term_used = try allocator.alloc([2]u32, n_blocks);
    defer allocator.free(pre_term_used);
    @memset(pre_term_used, .{ 0, 0 });

    var seen_vreg = try std.DynamicBitSet.initEmpty(allocator, n_vregs);
    defer seen_vreg.deinit();
    var loop_vregs: std.ArrayList(u32) = .empty;
    defer loop_vregs.deinit(allocator);
    var out_preds: std.ArrayList(u32) = .empty;
    defer out_preds.deinit(allocator);
    const ExitPlacement = struct { block: u32, at_entry: bool };
    var exits: std.ArrayList(ExitPlacement) = .empty;
    defer exits.deinit(allocator);

    for (loops.items) |*lp| {
        if (lp.in_loop.isSet(entry_b)) continue;

        out_preds.clearRetainingCapacity();
        for (preds.of(lp.header)) |p| {
            if (!lp.in_loop.isSet(p)) try out_preds.append(allocator, p);
        }
        if (out_preds.items.len == 0) continue;

        loop_vregs.clearRetainingCapacity();
        seen_vreg.setRangeValue(.{ .start = 0, .end = n_vregs }, false);
        for (lp.blocks.items) |b| {
            for (mfunc.blocks.items[b].insts.items) |iid| {
                for (mfunc.instOperands(iid)) |op| {
                    if (op.kind != .reg or op.kind.reg != .vreg) continue;
                    const v_idx: u32 = @intCast(op.kind.reg.vreg.toIndex().?);
                    if (seen_vreg.isSet(v_idx)) continue;
                    const loc = locs[v_idx] orelse continue;
                    if (loc != .stack) continue;
                    seen_vreg.set(v_idx);
                    try loop_vregs.append(allocator, v_idx);
                }
            }
        }
        std.mem.sort(u32, loop_vregs.items, {}, std.sort.asc(u32));

        for (loop_vregs.items) |v_idx| {
            const slot = locs[v_idx].?.stack;
            const raw_cls = mfunc.vregs.items[v_idx];
            if (raw_cls == .flags) continue;
            const cls = canonicalClass(raw_cls);
            const bank = regalloc.bankOf(cls);
            const bi = @backingInt(bank);

            var already = false;
            for (lp.blocks.items) |b| {
                if (sp.isLoopPromoted(b, v_idx)) {
                    already = true;
                    break;
                }
            }
            if (already) continue;

            const need_entry_reload = live_in.isSet(lp.header, v_idx);
            if (need_entry_reload) {
                var ok = true;
                for (out_preds.items) |p| {
                    if (mfunc.blocks.items[p].succ_edges.items.len != 1 or mfunc.blocks.items[p].insts.items.len == 0) {
                        ok = false;
                        break;
                    }
                }
                if (!ok) continue;
            }

            var written_in_loop = false;
            for (lp.blocks.items) |b| {
                if (def_sets.isSet(b, v_idx)) {
                    written_in_loop = true;
                    break;
                }
            }

            exits.clearRetainingCapacity();
            var exits_ok = true;
            if (written_in_loop) {
                for (lp.blocks.items) |b| {
                    const blk = &mfunc.blocks.items[b];
                    for (blk.succ_edges.items) |edge| {
                        const s: u32 = @intCast(edge.target.toIndex().?);
                        if (lp.in_loop.isSet(s)) continue;
                        if (!live_in.isSet(s, v_idx)) continue;
                        if (blk.succ_edges.items.len == 1 and blk.insts.items.len > 0) {
                            try exits.append(allocator, .{ .block = b, .at_entry = false });
                        } else {
                            var all_in = true;
                            for (preds.of(s)) |spred| {
                                if (!lp.in_loop.isSet(spred)) {
                                    all_in = false;
                                    break;
                                }
                            }
                            if (all_in) {
                                try exits.append(allocator, .{ .block = s, .at_entry = true });
                            } else {
                                exits_ok = false;
                                break;
                            }
                        }
                    }
                    if (!exits_ok) break;
                }
            }
            if (!exits_ok) continue;

            const prefer_saved = lp.has_call;
            var chosen: ?u8 = null;
            var pass: u8 = 0;
            while (pass < 2 and chosen == null) : (pass += 1) {
                var r: u8 = 0;
                while (r < 32) : (r += 1) {
                    if (!isLegalSpillReg(ri, bank, r)) continue;
                    const rb: abi.RegBank = if (bank == .gpr) .gpr else .fp;
                    const is_saved = ri.isCalleeSaved(rb, r);
                    if ((pass == 0) != (is_saved == prefer_saved)) continue;
                    if (lp.has_call and !regCanCrossCall(target, ri, bank, cls, r)) continue;
                    const bit = @as(u32, 1) << @intCast(r);
                    const segs = reg_segs[bi][r].items;

                    var ok = true;
                    for (lp.blocks.items) |b| {
                        const cl = if (bank == .gpr) blk_clobber_gpr[b] else blk_clobber_fp[b];
                        if ((cl & bit) != 0 or (promo_used[b][bi] & bit) != 0) {
                            ok = false;
                            break;
                        }
                        if (segsOverlapRange(segs, blk_start[b], blk_end[b])) {
                            ok = false;
                            break;
                        }
                    }
                    if (!ok) continue;

                    if (need_entry_reload) {
                        for (out_preds.items) |p| {
                            if ((promo_used[p][bi] & bit) != 0 or (pre_term_used[p][bi] & bit) != 0) {
                                ok = false;
                                break;
                            }
                            const p_insts = mfunc.blocks.items[p].insts.items;
                            const term_id = p_insts[p_insts.len - 1];
                            if ((instFixedMask(mfunc, term_id, bank) & bit) != 0) {
                                ok = false;
                                break;
                            }
                            const term_pos = blk_start[p] + 2 * @as(u32, @intCast(p_insts.len - 1));
                            if (segsOverlapRange(segs, term_pos, blk_end[p])) {
                                ok = false;
                                break;
                            }
                        }
                        if (!ok) continue;
                    }

                    for (exits.items) |ex| {
                        if (ex.at_entry) {
                            if ((promo_used[ex.block][bi] & bit) != 0 or (entry_store_used[ex.block][bi] & bit) != 0) {
                                ok = false;
                                break;
                            }
                            if (segsOverlapRange(segs, blk_start[ex.block], blk_start[ex.block])) {
                                ok = false;
                                break;
                            }
                        } else {
                            if ((pre_term_used[ex.block][bi] & bit) != 0) {
                                ok = false;
                                break;
                            }
                        }
                    }
                    if (!ok) continue;

                    chosen = r;
                    break;
                }
            }
            const r = chosen orelse continue;
            const preg = makePReg(bank, r);
            const bit = @as(u32, 1) << @intCast(r);

            for (lp.blocks.items) |b| {
                try sp.loop_promos[b].append(allocator, .{ .vreg_idx = v_idx, .reg = preg });
                promo_used[b][bi] |= bit;
            }
            if (need_entry_reload) {
                for (out_preds.items) |p| {
                    try sp.pre_term_moves[p].append(allocator, .{ .reg = preg, .slot = slot, .class = cls, .is_store = false });
                    pre_term_used[p][bi] |= bit;
                }
            }
            for (exits.items) |ex| {
                if (ex.at_entry) {
                    var dup = false;
                    for (sp.entry_moves[ex.block].items) |em| {
                        if (em.slot == slot and abi.PReg.eql(em.reg, preg) and em.is_store) {
                            dup = true;
                            break;
                        }
                    }
                    if (!dup) {
                        try sp.entry_moves[ex.block].append(allocator, .{ .reg = preg, .slot = slot, .class = cls, .is_store = true });
                        entry_store_used[ex.block][bi] |= bit;
                    }
                } else {
                    var dup = false;
                    for (sp.pre_term_moves[ex.block].items) |pm| {
                        if (pm.slot == slot and abi.PReg.eql(pm.reg, preg) and pm.is_store) {
                            dup = true;
                            break;
                        }
                    }
                    if (!dup) {
                        try sp.pre_term_moves[ex.block].append(allocator, .{ .reg = preg, .slot = slot, .class = cls, .is_store = true });
                        pre_term_used[ex.block][bi] |= bit;
                    }
                }
            }
            sp.markCalleeSaved(ri, bank, r);
            sp.promoted_loop_vregs += 1;
        }
    }

    // 4. Part 2: Entry/def-block call-sinking (2a) & intra-block call-free segment splitting (2b).
    //    Single pass per block with flat reusable arrays (no per-block hash map / list churn).
    const no_idx: u32 = std.math.maxInt(u32);
    const vreg_slot = try allocator.alloc(u32, n_vregs);
    defer allocator.free(vreg_slot);
    @memset(vreg_slot, no_idx);

    var call_prefix: std.ArrayList(u32) = .empty;
    defer call_prefix.deinit(allocator);
    var inst_masks: [2]std.ArrayList(u32) = .{ .empty, .empty };
    defer {
        inst_masks[0].deinit(allocator);
        inst_masks[1].deinit(allocator);
    }
    var acc_pool: std.ArrayList(AccessInfo) = .empty;
    defer acc_pool.deinit(allocator);
    var acc_next: std.ArrayList(u32) = .empty;
    defer acc_next.deinit(allocator);
    var bucket_head: std.ArrayList(u32) = .empty;
    defer bucket_head.deinit(allocator);
    var bucket_tail: std.ArrayList(u32) = .empty;
    defer bucket_tail.deinit(allocator);
    var bucket_len: std.ArrayList(u32) = .empty;
    defer bucket_len.deinit(allocator);
    var bucket_vreg: std.ArrayList(u32) = .empty;
    defer bucket_vreg.deinit(allocator);
    var bucket_order: std.ArrayList(u32) = .empty;
    defer bucket_order.deinit(allocator);
    var tmp_accesses: std.ArrayList(AccessInfo) = .empty;
    defer tmp_accesses.deinit(allocator);

    for (mfunc.block_order.items) |bid| {
        const b: u32 = @intCast(bid.toIndex().?);
        const insts = mfunc.blocks.items[b].insts.items;
        if (insts.len == 0) continue;
        const succs = mfunc.blocks.items[b].succ_edges.items;

        for (bucket_vreg.items) |v_idx| vreg_slot[v_idx] = no_idx;
        bucket_vreg.clearRetainingCapacity();
        bucket_head.clearRetainingCapacity();
        bucket_tail.clearRetainingCapacity();
        bucket_len.clearRetainingCapacity();
        bucket_order.clearRetainingCapacity();
        acc_pool.clearRetainingCapacity();
        acc_next.clearRetainingCapacity();
        call_prefix.clearRetainingCapacity();
        inst_masks[0].clearRetainingCapacity();
        inst_masks[1].clearRetainingCapacity();

        try call_prefix.ensureTotalCapacity(allocator, insts.len + 1);
        try inst_masks[0].ensureTotalCapacity(allocator, insts.len);
        try inst_masks[1].ensureTotalCapacity(allocator, insts.len);
        call_prefix.appendAssumeCapacity(0);

        for (insts, 0..) |iid, ii| {
            const inst = mfunc.insts.items[iid.toIndex().?];
            const pos = blk_start[b] + 2 * @as(u32, @intCast(ii));
            call_prefix.appendAssumeCapacity(call_prefix.items[ii] + @intFromBool(inst.is_call));
            var mg: u32 = inst.clobber_gpr_mask;
            var mf: u32 = inst.clobber_fp_mask;

            for (mfunc.instOperands(iid), 0..) |op, op_idx| {
                if (op.constraint == .fixed) {
                    mg |= pregBit(.gpr, op.constraint.fixed);
                    mf |= pregBit(.fp, op.constraint.fixed);
                }
                if (op.kind != .reg) continue;
                if (op.kind.reg == .preg) {
                    mg |= pregBit(.gpr, op.kind.reg.preg);
                    mf |= pregBit(.fp, op.kind.reg.preg);
                    continue;
                }
                const v_idx: u32 = @intCast(op.kind.reg.vreg.toIndex().?);
                const loc = locs[v_idx] orelse continue;
                if (loc != .stack) continue;
                if (sp.isLoopPromoted(b, v_idx)) continue;
                if (mfunc.vregs.items[v_idx] == .flags) continue;

                const is_def = op.role == .def or op.role == .early_clobber_def or op.role == .tied_def_use;
                const is_use = op.role == .use or op.role == .tied_def_use;
                if (!is_def and !is_use) continue;
                const late = is_def or (op_idx != 0 and op_idx == inst.late_src);

                const bi_idx: usize = if (vreg_slot[v_idx] != no_idx) vreg_slot[v_idx] else blk: {
                    const idx: u32 = @intCast(bucket_vreg.items.len);
                    vreg_slot[v_idx] = idx;
                    try bucket_vreg.append(allocator, v_idx);
                    try bucket_head.append(allocator, no_idx);
                    try bucket_tail.append(allocator, no_idx);
                    try bucket_len.append(allocator, 0);
                    try bucket_order.append(allocator, idx);
                    break :blk idx;
                };
                const tail_idx = bucket_tail.items[bi_idx];
                if (tail_idx != no_idx and acc_pool.items[tail_idx].ii == ii) {
                    acc_pool.items[tail_idx].is_def = acc_pool.items[tail_idx].is_def or is_def;
                    acc_pool.items[tail_idx].is_use = acc_pool.items[tail_idx].is_use or is_use;
                    acc_pool.items[tail_idx].late = acc_pool.items[tail_idx].late or late;
                } else {
                    const node_idx: u32 = @intCast(acc_pool.items.len);
                    try acc_pool.append(allocator, .{
                        .ii = @intCast(ii),
                        .pos = pos,
                        .is_def = is_def,
                        .is_use = is_use,
                        .is_call = inst.is_call,
                        .late = late,
                    });
                    try acc_next.append(allocator, no_idx);
                    if (tail_idx == no_idx) {
                        bucket_head.items[bi_idx] = node_idx;
                    } else {
                        acc_next.items[tail_idx] = node_idx;
                    }
                    bucket_tail.items[bi_idx] = node_idx;
                    bucket_len.items[bi_idx] += 1;
                }
            }
            inst_masks[0].appendAssumeCapacity(mg);
            inst_masks[1].appendAssumeCapacity(mf);
        }

        if (bucket_order.items.len == 0) continue;

        // Sort bucket indices by v_idx for deterministic register assignment.
        std.mem.sort(u32, bucket_order.items, bucket_vreg.items, struct {
            fn lt(vregs: []const u32, a: u32, c: u32) bool {
                return vregs[a] < vregs[c];
            }
        }.lt);

        const total_calls = call_prefix.items[insts.len];
        for (bucket_order.items) |bi_idx| {
            const v_idx = bucket_vreg.items[bi_idx];
            const acc_count = bucket_len.items[bi_idx];
            const can_sink = succs.len >= 2 and live_out.isSet(b, v_idx);
            if (acc_count < 2 and !can_sink) continue;

            tmp_accesses.clearRetainingCapacity();
            try tmp_accesses.ensureTotalCapacity(allocator, acc_count);
            var cur = bucket_head.items[bi_idx];
            while (cur != no_idx) : (cur = acc_next.items[cur]) {
                tmp_accesses.appendAssumeCapacity(acc_pool.items[cur]);
            }
            const accesses = tmp_accesses.items;

            const slot = locs[v_idx].?.stack;
            const cls = canonicalClass(mfunc.vregs.items[v_idx]);
            const bank = regalloc.bankOf(cls);
            const bi = @backingInt(bank);
            const hint = intervals[v_idx].fixed_hint;

            // Subcase 2a: Entry / def-block call-sinking (fixes `tak`, `fib`, etc.).
            if (can_sink) {
                const a0 = accesses[0];
                const has_call_after = total_calls > call_prefix.items[a0.ii + 1];
                if (a0.is_def and !a0.is_use and !has_call_after) {
                    const fdp = a0.pos;
                    var live_succs: usize = 0;
                    var dead_succs: usize = 0;
                    var sink_ok = true;
                    for (succs) |edge| {
                        const s: u32 = @intCast(edge.target.toIndex().?);
                        if (live_in.isSet(s, v_idx)) {
                            live_succs += 1;
                            if (s == b or preds.of(s).len != 1) {
                                sink_ok = false;
                                break;
                            }
                        } else {
                            dead_succs += 1;
                        }
                    }
                    if (sink_ok and live_succs > 0 and dead_succs > 0) {
                        const range_end = blk_end[b];
                        if (findFreeSegReg(
                            ri,
                            mfunc,
                            b,
                            entry_b,
                            insts,
                            blk_start[b],
                            inst_masks[bi].items,
                            v_idx,
                            bank,
                            fdp,
                            range_end,
                            hint,
                            false,
                            false,
                            &reg_segs[bi],
                            promo_used[b][bi],
                            sp.seg_promos[b].items,
                            entry_fixed_uses,
                            succs,
                            live_in,
                            entry_store_used,
                            promo_used,
                            blk_start,
                        )) |r| {
                            const preg = makePReg(bank, r);
                            const bit = @as(u32, 1) << @intCast(r);
                            try sp.seg_promos[b].append(allocator, .{ .vreg_idx = v_idx, .reg = preg, .start = fdp, .end = range_end });
                            for (succs) |edge| {
                                const s: u32 = @intCast(edge.target.toIndex().?);
                                if (!live_in.isSet(s, v_idx)) continue;
                                try sp.entry_moves[s].append(allocator, .{ .reg = preg, .slot = slot, .class = cls, .is_store = true });
                                entry_store_used[s][bi] |= bit;
                            }
                            sp.markCalleeSaved(ri, bank, r);
                            sp.sunk_entry_vregs += 1;
                            continue;
                        }
                    }
                }
            }

            if (accesses.len < 2) continue;

            // Subcase 2b: Intra-block call-free segment reload/store deduplication.
            var seg_start_idx: usize = 0;
            while (seg_start_idx < accesses.len) {
                var seg_end_idx = seg_start_idx;
                var seg_has_def = accesses[seg_start_idx].is_def;
                var last_def_pos: ?u32 = if (accesses[seg_start_idx].is_def) accesses[seg_start_idx].pos else null;

                if (accesses[seg_start_idx].is_call) {
                    seg_start_idx += 1;
                    continue;
                }

                while (seg_end_idx + 1 < accesses.len) {
                    const prev_acc = accesses[seg_end_idx];
                    const next_acc = accesses[seg_end_idx + 1];
                    if (call_prefix.items[next_acc.ii] != call_prefix.items[prev_acc.ii + 1]) break;
                    if (next_acc.is_call) {
                        if (next_acc.is_use and !next_acc.is_def) {
                            seg_end_idx += 1;
                        }
                        break;
                    }
                    seg_end_idx += 1;
                    if (next_acc.is_def) {
                        seg_has_def = true;
                        last_def_pos = next_acc.pos;
                    }
                }

                if (seg_end_idx > seg_start_idx) {
                    const first_acc = accesses[seg_start_idx];
                    const last_acc = accesses[seg_end_idx];
                    const end = last_acc.pos + @intFromBool(last_acc.late);
                    if (findFreeSegReg(
                        ri,
                        mfunc,
                        b,
                        entry_b,
                        insts,
                        blk_start[b],
                        inst_masks[bi].items,
                        v_idx,
                        bank,
                        first_acc.pos,
                        end,
                        hint,
                        true,
                        last_acc.is_call,
                        &reg_segs[bi],
                        promo_used[b][bi],
                        sp.seg_promos[b].items,
                        entry_fixed_uses,
                        &.{},
                        live_in,
                        entry_store_used,
                        promo_used,
                        blk_start,
                    )) |r| {
                        const preg = makePReg(bank, r);
                        try sp.seg_promos[b].append(allocator, .{ .vreg_idx = v_idx, .reg = preg, .start = first_acc.pos, .end = end });
                        if (first_acc.is_use) {
                            try sp.addSegReload(b, first_acc.pos, .{ .reg = preg, .slot = slot, .class = cls, .is_store = false });
                        }
                        const need_store = seg_has_def and (seg_end_idx + 1 < accesses.len or live_out.isSet(b, v_idx));
                        if (need_store) {
                            try sp.addSegStore(b, last_def_pos.?, .{ .reg = preg, .slot = slot, .class = cls, .is_store = true });
                        }
                        sp.markCalleeSaved(ri, bank, r);
                        sp.split_segments += 1;
                    }
                }
                seg_start_idx = seg_end_idx + 1;
            }
        }
    }

    return sp;
}

fn findFreeSegReg(
    ri: *const RegInfo,
    mfunc: *const mir.MFunction,
    b: u32,
    entry_b: u32,
    insts: []const mir.MInstId,
    b_start: u32,
    inst_masks: []const u32,
    v_idx: u32,
    bank: regalloc.Bank,
    s_pos: u32,
    e_pos: u32,
    hint: ?abi.PReg,
    prefer_caller: bool,
    end_is_call_use: bool,
    reg_segs: *const [32]std.ArrayList([2]u32),
    blk_promo_mask: u32,
    blk_seg_promos: []const SegPromo,
    entry_fixed_uses: []const regalloc.EntryFixedUse,
    sink_succs: []const mir.MEdge,
    live_in: anytype,
    entry_store_used: []const [2]u32,
    promo_used: []const [2]u32,
    blk_start: []const u32,
) ?u8 {
    const rb: abi.RegBank = if (bank == .gpr) .gpr else .fp;
    const bi = @backingInt(bank);

    // Precompute clobber / fixed-operand masks across [s_pos, e_pos] from precomputed array.
    var conflict_mask: u32 = blk_promo_mask;
    const s_ii = (s_pos - b_start) / 2;
    const e_ii = (e_pos - b_start) / 2;
    var ii = s_ii;
    while (ii <= e_ii and ii < insts.len) : (ii += 1) {
        if (end_is_call_use and ii == e_ii) continue;
        if (ii == s_ii) {
            const iid = insts[ii];
            const inst = mfunc.insts.items[iid.toIndex().?];
            if (inst.op == .copy) {
                const ops = mfunc.instOperands(iid);
                if (ops.len == 2 and ops[0].kind == .reg and ops[0].kind.reg == .vreg and
                    ops[0].kind.reg.vreg.toIndex().? == v_idx and
                    ops[1].kind == .reg and ops[1].kind.reg == .preg and
                    ops[1].kind.reg.preg.bank == rb)
                {
                    const allowed_bit = @as(u32, 1) << @intCast(ops[1].kind.reg.preg.index);
                    conflict_mask |= (inst_masks[ii] & ~allowed_bit);
                    continue;
                }
            }
        }
        conflict_mask |= inst_masks[ii];
    }

    var pass: u8 = 0;
    while (pass < 3) : (pass += 1) {
        var r: u8 = 0;
        while (r < 32) : (r += 1) {
            if (pass == 0) {
                const h = hint orelse break;
                if (h.bank != rb or h.index != r) continue;
            } else {
                const is_saved = ri.isCalleeSaved(rb, r);
                if ((pass == 1) != (is_saved != prefer_caller)) continue;
            }
            if (!isLegalSpillReg(ri, bank, r)) continue;
            const bit = @as(u32, 1) << @intCast(r);
            if ((conflict_mask & bit) != 0) continue;
            const segs = reg_segs[r].items;
            if (segsOverlapRange(segs, s_pos, e_pos)) continue;
            if (segPromosConflict(blk_seg_promos, bank, r, s_pos, e_pos)) continue;

            if (b == entry_b) {
                var efu_ok = true;
                for (entry_fixed_uses) |efu| {
                    if (efu.bank != bank or efu.reg_idx != r) continue;
                    if (efu.pos > s_pos) {
                        efu_ok = false;
                        break;
                    }
                    if (efu.pos == s_pos) {
                        if (!isCopyFromPreg(mfunc, insts[s_ii], v_idx, bank, r)) {
                            efu_ok = false;
                            break;
                        }
                    }
                }
                if (!efu_ok) continue;
            }

            if (sink_succs.len > 0) {
                var succ_ok = true;
                for (sink_succs) |edge| {
                    const s: u32 = @intCast(edge.target.toIndex().?);
                    if (!live_in.isSet(s, v_idx)) continue;
                    if ((entry_store_used[s][bi] & bit) != 0 or (promo_used[s][bi] & bit) != 0) {
                        succ_ok = false;
                        break;
                    }
                    if (segsOverlapRange(segs, blk_start[s], blk_start[s])) {
                        succ_ok = false;
                        break;
                    }
                }
                if (!succ_ok) continue;
            }

            return r;
        }
    }
    return null;
}

// ── Unit tests (M05P/P2.1) ─────────────────────────────────────────────────────────────────────

test "M05P/P2.1 loop promotion hoists invariant reload and sinks exit store" {
    const testing = std.testing;
    const target = target_mod.Target.x86_64_linux;
    var mf = mir.MFunction.init(testing.allocator, @fromBackingInt(@intCast(0)));
    defer mf.deinit();

    const b_entry = try mf.createBlock();
    const b_pre = try mf.createBlock();
    const b_hdr = try mf.createBlock();
    const b_exit = try mf.createBlock();

    const v_inv = try mf.newVReg(.gpr64);
    const v_acc = try mf.newVReg(.gpr64);
    const v_n = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b_entry, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v_inv } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 7 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b_entry, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v_acc } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b_entry, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v_n } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 10 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b_entry, .{ .op = .jump }, &.{});
    try mf.blocks.items[b_entry.toIndex().?].succ_edges.append(testing.allocator, .{ .target = b_pre });

    _ = try mf.appendInst(b_pre, .{ .op = .jump }, &.{});
    try mf.blocks.items[b_pre.toIndex().?].succ_edges.append(testing.allocator, .{ .target = b_hdr });

    const v_tmp = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b_hdr, .{ .op = .target_op, .target_opcode = 2 }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v_tmp } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = v_acc } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = v_inv } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b_hdr, .{ .op = .copy }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v_acc } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = v_tmp } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b_hdr, .{ .op = .branch_cond }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v_n } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    try mf.blocks.items[b_hdr.toIndex().?].succ_edges.append(testing.allocator, .{ .target = b_hdr });
    try mf.blocks.items[b_hdr.toIndex().?].succ_edges.append(testing.allocator, .{ .target = b_exit });

    _ = try mf.appendInst(b_exit, .{ .op = .ret }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v_acc } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
    });

    const n_blocks = mf.blocks.items.len;
    const n_vregs = mf.vregs.items.len;
    const blk_start = [_]u32{ 0, 8, 10, 16 };
    const blk_end = [_]u32{ 7, 9, 15, 17 };
    var preds = try testing.allocator.alloc(std.ArrayList(u32), n_blocks);
    defer {
        for (preds) |*p| p.deinit(testing.allocator);
        testing.allocator.free(preds);
    }
    @memset(preds, .empty);
    try preds[1].append(testing.allocator, 0);
    try preds[2].append(testing.allocator, 1);
    try preds[2].append(testing.allocator, 2);
    try preds[3].append(testing.allocator, 2);

    const def_data = try testing.allocator.alloc(u64, n_blocks);
    const in_data = try testing.allocator.alloc(u64, n_blocks);
    const out_data = try testing.allocator.alloc(u64, n_blocks);
    defer {
        testing.allocator.free(def_data);
        testing.allocator.free(in_data);
        testing.allocator.free(out_data);
    }
    @memset(def_data, 0);
    @memset(in_data, 0);
    @memset(out_data, 0);
    const def_sets: regalloc.BitMatrix = .{ .words_per_row = 1, .data = def_data };
    const live_in: regalloc.BitMatrix = .{ .words_per_row = 1, .data = in_data };
    const live_out: regalloc.BitMatrix = .{ .words_per_row = 1, .data = out_data };
    def_sets.set(0, v_inv.toIndex().?);
    def_sets.set(0, v_acc.toIndex().?);
    def_sets.set(0, v_n.toIndex().?);
    def_sets.set(2, v_acc.toIndex().?);
    def_sets.set(2, v_tmp.toIndex().?);
    live_in.set(2, v_inv.toIndex().?);
    live_in.set(2, v_acc.toIndex().?);
    live_in.set(2, v_n.toIndex().?);
    live_out.set(2, v_inv.toIndex().?);
    live_out.set(2, v_acc.toIndex().?);
    live_out.set(2, v_n.toIndex().?);
    live_in.set(3, v_acc.toIndex().?);

    const p_off = [_]u32{ 0, 0, 1, 3, 4 };
    const p_items = [_]u32{ 0, 1, 2, 2 };
    const preds_csr: regalloc.PredCsr = .{ .offsets = @constCast(&p_off), .items = @constCast(&p_items) };

    var ivs = try testing.allocator.alloc(regalloc.LiveInterval, n_vregs);
    defer testing.allocator.free(ivs);
    for (0..n_vregs) |i| ivs[i] = .{ .vreg_idx = @intCast(i), .class = .gpr64, .start = 0, .end = 17, .has_range = true };

    const locs = [_]?regalloc.AllocLocation{
        .{ .stack = 0 },
        .{ .stack = 1 },
        .{ .reg = abi.PReg.gpr(12) },
        .{ .reg = abi.PReg.gpr(13) },
    };
    const ri = RegInfo.forTarget(target);
    var sp = try plan(testing.allocator, target, &ri, &mf, &blk_start, &blk_end, preds_csr, def_sets, live_in, live_out, ivs, &.{}, &.{}, &locs);
    defer sp.deinit();

    try testing.expectEqual(@as(u32, 2), sp.promoted_loop_vregs);
    try testing.expect(sp.lookup(2, 10, @intCast(v_inv.toIndex().?)) != null);
    try testing.expect(sp.lookup(2, 10, @intCast(v_acc.toIndex().?)) != null);
    try testing.expect(!abi.PReg.eql(sp.lookup(2, 10, @intCast(v_inv.toIndex().?)).?, sp.lookup(2, 10, @intCast(v_acc.toIndex().?)).?));
    try testing.expectEqual(@as(usize, 2), sp.pre_term_moves[1].items.len);
    try testing.expectEqual(@as(usize, 1), sp.entry_moves[3].items.len);
    try testing.expect(sp.entry_moves[3].items[0].is_store);
    try testing.expectEqual(@as(u32, 1), sp.entry_moves[3].items[0].slot);
}

test "M05P/P2.1 loop promotion rejects critical exit edge and call-clobbered loop" {
    const testing = std.testing;
    const target = target_mod.Target.x86_64_linux;
    const ri = RegInfo.forTarget(target);

    // Case A: critical exit edge (b_hdr has 2 succs, b_exit has 2 preds: b_hdr and b_entry).
    {
        var mf = mir.MFunction.init(testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b_entry = try mf.createBlock();
        const b_pre = try mf.createBlock();
        const b_hdr = try mf.createBlock();
        const b_exit = try mf.createBlock();
        const v_acc = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b_entry, .{ .op = .branch_cond }, &.{});
        try mf.blocks.items[0].succ_edges.append(testing.allocator, .{ .target = b_pre });
        try mf.blocks.items[0].succ_edges.append(testing.allocator, .{ .target = b_exit });
        _ = try mf.appendInst(b_pre, .{ .op = .jump }, &.{});
        try mf.blocks.items[1].succ_edges.append(testing.allocator, .{ .target = b_hdr });
        _ = try mf.appendInst(b_hdr, .{ .op = .branch_cond }, &.{
            .{ .kind = .{ .reg = .{ .vreg = v_acc } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        });
        try mf.blocks.items[2].succ_edges.append(testing.allocator, .{ .target = b_hdr });
        try mf.blocks.items[2].succ_edges.append(testing.allocator, .{ .target = b_exit });
        _ = try mf.appendInst(b_exit, .{ .op = .ret }, &.{
            .{ .kind = .{ .reg = .{ .vreg = v_acc } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
        });

        const blk_start = [_]u32{ 0, 2, 4, 6 };
        const blk_end = [_]u32{ 1, 3, 5, 7 };
        var preds: [4]std.ArrayList(u32) = @splat(.empty);
        defer for (&preds) |*p| p.deinit(testing.allocator);
        try preds[1].append(testing.allocator, 0);
        try preds[2].append(testing.allocator, 1);
        try preds[2].append(testing.allocator, 2);
        try preds[3].append(testing.allocator, 0);
        try preds[3].append(testing.allocator, 2);

        const p_off = [_]u32{ 0, 0, 1, 3, 5 };
        const p_items = [_]u32{ 0, 1, 2, 0, 2 };
        const preds_csr: regalloc.PredCsr = .{ .offsets = @constCast(&p_off), .items = @constCast(&p_items) };
        var def_data = [_]u64{ 0, 0, 1, 0 };
        var in_data = [_]u64{ 0, 0, 0, 1 };
        var out_data = [_]u64{ 0, 0, 0, 0 };
        const def_sets: regalloc.BitMatrix = .{ .words_per_row = 1, .data = &def_data };
        const live_in: regalloc.BitMatrix = .{ .words_per_row = 1, .data = &in_data };
        const live_out: regalloc.BitMatrix = .{ .words_per_row = 1, .data = &out_data };
        const ivs = [_]regalloc.LiveInterval{.{ .vreg_idx = 0, .class = .gpr64, .start = 4, .end = 7, .has_range = true }};
        const locs = [_]?regalloc.AllocLocation{.{ .stack = 0 }};
        var sp = try plan(testing.allocator, target, &ri, &mf, &blk_start, &blk_end, preds_csr, def_sets, live_in, live_out, &ivs, &.{}, &.{}, &locs);
        defer sp.deinit();
        try testing.expectEqual(@as(u32, 0), sp.promoted_loop_vregs);
    }

    // Case B: `vec128` inside a loop with a call (leaving xmm8..xmm12 unmasked in `clobber_fp_mask`)
    // must be rejected solely by `regCanCrossCall`.
    {
        var mf = mir.MFunction.init(testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b_entry = try mf.createBlock();
        const b_pre = try mf.createBlock();
        const b_hdr = try mf.createBlock();
        const b_exit = try mf.createBlock();
        const v_x = try mf.newVReg(.vec128);
        _ = try mf.appendInst(b_entry, .{ .op = .jump }, &.{});
        try mf.blocks.items[0].succ_edges.append(testing.allocator, .{ .target = b_pre });
        _ = try mf.appendInst(b_pre, .{ .op = .jump }, &.{});
        try mf.blocks.items[1].succ_edges.append(testing.allocator, .{ .target = b_hdr });
        _ = try mf.appendInst(b_hdr, .{ .op = .call, .is_call = true, .clobber_fp_mask = 0x00ff }, &.{
            .{ .kind = .{ .reg = .{ .vreg = v_x } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
        });
        _ = try mf.appendInst(b_hdr, .{ .op = .branch_cond }, &.{});
        try mf.blocks.items[2].succ_edges.append(testing.allocator, .{ .target = b_hdr });
        try mf.blocks.items[2].succ_edges.append(testing.allocator, .{ .target = b_exit });
        _ = try mf.appendInst(b_exit, .{ .op = .ret }, &.{});

        const blk_start = [_]u32{ 0, 2, 4, 8 };
        const blk_end = [_]u32{ 1, 3, 7, 9 };
        var preds: [4]std.ArrayList(u32) = @splat(.empty);
        defer for (&preds) |*p| p.deinit(testing.allocator);
        try preds[1].append(testing.allocator, 0);
        try preds[2].append(testing.allocator, 1);
        try preds[2].append(testing.allocator, 2);
        try preds[3].append(testing.allocator, 2);

        const p_off = [_]u32{ 0, 0, 1, 3, 4 };
        const p_items = [_]u32{ 0, 1, 2, 2 };
        const preds_csr: regalloc.PredCsr = .{ .offsets = @constCast(&p_off), .items = @constCast(&p_items) };
        var def_data = [_]u64{ 0, 0, 0, 0 };
        var in_data = [_]u64{ 0, 0, 1, 0 };
        var out_data = [_]u64{ 0, 0, 0, 0 };
        const def_sets: regalloc.BitMatrix = .{ .words_per_row = 1, .data = &def_data };
        const live_in: regalloc.BitMatrix = .{ .words_per_row = 1, .data = &in_data };
        const live_out: regalloc.BitMatrix = .{ .words_per_row = 1, .data = &out_data };
        const ivs = [_]regalloc.LiveInterval{.{ .vreg_idx = 0, .class = .vec128, .start = 0, .end = 7, .has_range = true }};
        const locs = [_]?regalloc.AllocLocation{.{ .stack = 0 }};
        var sp = try plan(testing.allocator, target, &ri, &mf, &blk_start, &blk_end, preds_csr, def_sets, live_in, live_out, &ivs, &.{}, &.{}, &locs);
        defer sp.deinit();
        try testing.expectEqual(@as(u32, 0), sp.promoted_loop_vregs);
    }
}

test "M05P/P2.1 entry call-sinking eliminates spill on dead fast path and respects shared succ & entry_fixed_uses" {
    const testing = std.testing;
    const target = target_mod.Target.x86_64_linux;
    const ri = RegInfo.forTarget(target);

    var mf = mir.MFunction.init(testing.allocator, @fromBackingInt(@intCast(0)));
    defer mf.deinit();
    const b0 = try mf.createBlock();
    const b_fast = try mf.createBlock();
    const b_slow = try mf.createBlock();
    const v0 = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b0, .{ .op = .copy }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v0 } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(7) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b0, .{ .op = .branch_cond }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v0 } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    try mf.blocks.items[0].succ_edges.append(testing.allocator, .{ .target = b_fast });
    try mf.blocks.items[0].succ_edges.append(testing.allocator, .{ .target = b_slow });
    _ = try mf.appendInst(b_fast, .{ .op = .ret }, &.{});
    _ = try mf.appendInst(b_slow, .{ .op = .ret }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v0 } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
    });

    const blk_start = [_]u32{ 0, 4, 6 };
    const blk_end = [_]u32{ 3, 5, 7 };
    var preds: [3]std.ArrayList(u32) = @splat(.empty);
    defer for (&preds) |*p| p.deinit(testing.allocator);
    try preds[1].append(testing.allocator, 0);
    try preds[2].append(testing.allocator, 0);

    const p_off_1 = [_]u32{ 0, 0, 1, 2 };
    const p_items_1 = [_]u32{ 0, 0 };
    const preds_1: regalloc.PredCsr = .{ .offsets = @constCast(&p_off_1), .items = @constCast(&p_items_1) };
    const p_off_2 = [_]u32{ 0, 0, 1, 3 };
    const p_items_2 = [_]u32{ 0, 0, 1 };
    const preds_2: regalloc.PredCsr = .{ .offsets = @constCast(&p_off_2), .items = @constCast(&p_items_2) };
    var def_data = [_]u64{ 1, 0, 0 };
    var in_data = [_]u64{ 0, 0, 1 };
    var out_data = [_]u64{ 1, 0, 0 };
    const def_sets: regalloc.BitMatrix = .{ .words_per_row = 1, .data = &def_data };
    const live_in: regalloc.BitMatrix = .{ .words_per_row = 1, .data = &in_data };
    const live_out: regalloc.BitMatrix = .{ .words_per_row = 1, .data = &out_data };
    const ivs = [_]regalloc.LiveInterval{.{ .vreg_idx = 0, .class = .gpr64, .start = 0, .end = 7, .has_range = true, .fixed_hint = abi.PReg.gpr(7) }};
    const locs = [_]?regalloc.AllocLocation{.{ .stack = 0 }};

    // 1. Legal sinking: coalesces onto rdi (7), stores only in b_slow.
    {
        const efu = [_]regalloc.EntryFixedUse{.{ .pos = 0, .bank = .gpr, .reg_idx = 7 }};
        var sp = try plan(testing.allocator, target, &ri, &mf, &blk_start, &blk_end, preds_1, def_sets, live_in, live_out, &ivs, &.{}, &efu, &locs);
        defer sp.deinit();
        try testing.expectEqual(@as(u32, 1), sp.sunk_entry_vregs);
        try testing.expectEqual(@as(u8, 7), sp.lookup(0, 0, 0).?.index);
        try testing.expectEqual(@as(usize, 0), sp.entry_moves[1].items.len);
        try testing.expectEqual(@as(usize, 1), sp.entry_moves[2].items.len);
    }

    // 2. Shared successor (preds[2].len == 2): must NOT sink.
    {
        var sp = try plan(testing.allocator, target, &ri, &mf, &blk_start, &blk_end, preds_2, def_sets, live_in, live_out, &ivs, &.{}, &.{}, &locs);
        defer sp.deinit();
        try testing.expectEqual(@as(u32, 0), sp.sunk_entry_vregs);
    }

    // 3. Pending entry_fixed_use after def on rdi (7): must NOT pick rdi (7).
    {
        const efu = [_]regalloc.EntryFixedUse{.{ .pos = 2, .bank = .gpr, .reg_idx = 7 }};
        var sp = try plan(testing.allocator, target, &ri, &mf, &blk_start, &blk_end, preds_1, def_sets, live_in, live_out, &ivs, &.{}, &efu, &locs);
        defer sp.deinit();
        try testing.expectEqual(@as(u32, 1), sp.sunk_entry_vregs);
        try testing.expect(sp.lookup(0, 0, 0).?.index != 7);
    }
}

test "M05P/P2.1 intra-block call-free segment deduplicates reloads and stores before call" {
    const testing = std.testing;
    const target = target_mod.Target.x86_64_linux;
    const ri = RegInfo.forTarget(target);

    var mf = mir.MFunction.init(testing.allocator, @fromBackingInt(@intCast(0)));
    defer mf.deinit();
    const b0 = try mf.createBlock();
    const v0 = try mf.newVReg(.gpr64);
    const v1 = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 2 }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v1 } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = v0 } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 2 }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v1 } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = v0 } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b0, .{ .op = .call, .is_call = true, .clobber_gpr_mask = 0xcf }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v0 } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(7) } },
    });
    _ = try mf.appendInst(b0, .{ .op = .ret }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v0 } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
    });

    const blk_start = [_]u32{0};
    const blk_end = [_]u32{7};
    const preds_csr: regalloc.PredCsr = .empty();
    var def_data = [_]u64{2};
    var in_data = [_]u64{1};
    var out_data = [_]u64{0};
    const def_sets: regalloc.BitMatrix = .{ .words_per_row = 1, .data = &def_data };
    const live_in: regalloc.BitMatrix = .{ .words_per_row = 1, .data = &in_data };
    const live_out: regalloc.BitMatrix = .{ .words_per_row = 1, .data = &out_data };
    const ivs = [_]regalloc.LiveInterval{
        .{ .vreg_idx = 0, .class = .gpr64, .start = 0, .end = 7, .has_range = true },
        .{ .vreg_idx = 1, .class = .gpr64, .start = 0, .end = 2, .has_range = true },
    };
    const locs = [_]?regalloc.AllocLocation{ .{ .stack = 0 }, .{ .reg = abi.PReg.gpr(12) } };
    var sp = try plan(testing.allocator, target, &ri, &mf, &blk_start, &blk_end, preds_csr, def_sets, live_in, live_out, &ivs, &.{}, &.{}, &locs);
    defer sp.deinit();

    try testing.expectEqual(@as(u32, 1), sp.split_segments);
    try testing.expectEqual(@as(usize, 1), sp.reloadsAt(0, 0).len);
    try testing.expectEqual(@as(usize, 0), sp.reloadsAt(0, 2).len);
    try testing.expect(sp.lookup(0, 0, 0) != null);
    try testing.expect(sp.lookup(0, 4, 0) != null);
    try testing.expect(sp.lookup(0, 6, 0) == null);
}

test "P5.5 a split piece that ends in a late source keeps its register from the result" {
    const testing = std.testing;
    const target = target_mod.Target.x86_64_linux;
    const ri = RegInfo.forTarget(target);
    const r12 = abi.PReg.gpr(12);
    const reg = struct {
        fn f(v: mir.VReg, role: mir.OperandRole) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = role, .constraint = .{ .any_in_class = .gpr64 } };
        }
    }.f;
    // `v0` is spilled, read twice and would like r12, where the second reader writes its result.
    for ([_]u8{ 0, 2 }) |late| {
        var mf = mir.MFunction.init(testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const v0 = try mf.newVReg(.gpr64);
        const v1 = try mf.newVReg(.gpr64);
        const v2 = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 2 }, &.{ reg(v1, .def), reg(v0, .use) });
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 3, .late_src = late }, &.{ reg(v2, .def), reg(v1, .use), reg(v0, .use) });
        _ = try mf.appendInst(b0, .{ .op = .ret }, &.{reg(v2, .use)});
        var def_data = [_]u64{6};
        var in_data = [_]u64{1};
        var out_data = [_]u64{0};
        const ivs = [_]regalloc.LiveInterval{
            .{ .vreg_idx = 0, .class = .gpr64, .start = 0, .end = 3, .has_range = true, .fixed_hint = r12 },
            .{ .vreg_idx = 1, .class = .gpr64, .start = 1, .end = 2, .has_range = true },
            .{ .vreg_idx = 2, .class = .gpr64, .start = 3, .end = 4, .has_range = true },
        };
        const locs = [_]?regalloc.AllocLocation{ .{ .stack = 0 }, .{ .reg = abi.PReg.gpr(13) }, .{ .reg = r12 } };
        var sp = try plan(testing.allocator, target, &ri, &mf, &.{0}, &.{5}, .empty(), regalloc.BitMatrix{ .words_per_row = 1, .data = &def_data }, regalloc.BitMatrix{ .words_per_row = 1, .data = &in_data }, regalloc.BitMatrix{ .words_per_row = 1, .data = &out_data }, &ivs, &.{}, &.{}, &locs);
        defer sp.deinit();
        try testing.expectEqual(1, sp.split_segments);
        try testing.expectEqual(late == 0, abi.PReg.eql(r12, sp.lookup(0, 2, 0).?));
    }
}
