const std = @import("std");
const ids = @import("../core/ids.zig");
const target_mod = @import("../target/target.zig");
const cost_mod = @import("../target/cost.zig");
const abi = @import("../targets/aarch64/abi.zig");
const mir = @import("mir.zig");
const parallel_copy = @import("parallel_copy.zig");
const RegInfo = @import("reginfo.zig").RegInfo;
const split = @import("split.zig");
const remat = @import("remat.zig");

pub const AllocLocation = union(enum) {
    reg: abi.PReg,
    stack: u32,
    remat: void,
};

pub const AllocStrategy = enum {
    linear_scan,
    priority_backtracking,
};

pub const RegAllocResult = struct {
    used_callee_saved_gpr_mask: u32 = 0,
    used_callee_saved_fp_mask: u32 = 0,
    spill_slot_count: u32 = 0,
    reload_count: u32 = 0,
    store_count: u32 = 0,
    remat_count: u32 = 0,
    evictions: u32 = 0,
    /// M05P/P2.3: vreg copies and two-address ties (`MInst.tie_src`) whose def landed in the same
    /// register as its source (the move disappears), and those that still need a move.
    moves_coalesced: u32 = 0,
    moves_left: u32 = 0,
    strategy_used: AllocStrategy = .linear_scan,
    /// The register set of the result: scratch registers may have been lent (P6.R8).
    regs: RegInfo = undefined,
};

/// Counts copies/ties whose def and (some) partner share a register after allocation.
fn countMoves(mfunc: *const mir.MFunction, locs: []const ?AllocLocation, res: *RegAllocResult) void {
    for (mfunc.blocks.items) |blk| {
        for (blk.insts.items) |iid| {
            const inst = mfunc.insts.items[iid.toIndex().?];
            const ops = mfunc.instOperands(iid);
            const first: usize, const last: usize = if (inst.tie_src != 0)
                .{ inst.tie_src, inst.tie_src + @intFromBool(inst.tie_commutes) }
            else if (inst.op == .copy and ops.len == 2)
                .{ 1, 1 }
            else
                continue;
            if (ops.len == 0 or ops[0].kind != .reg or ops[0].kind.reg != .vreg) continue;
            const d = locs[ops[0].kind.reg.vreg.toIndex().?];
            var partners: u32 = 0;
            var hit = false;
            var k = first;
            while (k <= last and k < ops.len) : (k += 1) {
                if (ops[k].kind != .reg or ops[k].kind.reg != .vreg) continue;
                partners += 1;
                const s = locs[ops[k].kind.reg.vreg.toIndex().?];
                if (d != null and s != null and d.? == .reg and s.? == .reg and d.?.reg.bank == s.?.reg.bank and d.?.reg.index == s.?.reg.index) hit = true;
            }
            if (partners == 0) continue;
            if (hit) res.moves_coalesced += 1 else res.moves_left += 1;
        }
    }
}

pub const RegAllocError = error{
    UnsupportedTarget,
    MirVerifyFailed,
    ScratchExhausted,
    ImpossibleConstraint,
    IdOverflow,
    OutOfMemory,
};

pub const Bank = enum { gpr, fp };

pub fn bankOf(class: mir.RegClass) Bank {
    return switch (class) {
        .gpr32, .gpr64 => .gpr,
        .fp32, .fp64, .vec128, .vec256 => .fp,
        .flags => unreachable,
    };
}

fn canonicalMoveClass(class: mir.RegClass) mir.RegClass {
    return switch (class) {
        .gpr32 => .gpr32,
        .gpr64, .flags => .gpr64,
        .fp32 => .fp32,
        .fp64 => .fp64,
        .vec128 => .vec128,
        .vec256 => .vec256,
    };
}

fn spillSizeAndAlign(class: mir.RegClass) struct { size: u32, @"align": u32 } {
    return switch (class) {
        .gpr32, .fp32 => .{ .size = 4, .@"align" = 4 },
        .gpr64, .fp64, .flags => .{ .size = 8, .@"align" = 8 },
        .vec128 => .{ .size = 16, .@"align" = 16 },
        // Accessed with unaligned VMOVDQU; frame slots never need more than 16-byte alignment.
        .vec256 => .{ .size = 32, .@"align" = 16 },
    };
}

pub const CallSite = struct {
    pos: u32,
    clobber_gpr_mask: u32,
    clobber_fp_mask: u32,
    /// False for non-call instructions that clobber fixed registers (e.g. x86-64 div/shift):
    /// they constrain live ranges but do not make a value "cross a call".
    is_call: bool = true,
};

/// The registers destroyed by calls inside the hull of a value, but in holes of its
/// live range.
const HoleClobber = struct {
    vreg_idx: u32,
    mask: u32 = 0,
    keep: bool = false,
};

pub const EntryFixedUse = struct {
    pos: u32,
    bank: Bank,
    reg_idx: u5,
};

pub const LiveInterval = struct {
    vreg_idx: u32,
    class: mir.RegClass,
    start: u32 = std.math.maxInt(u32),
    end: u32 = 0,
    has_range: bool = false,
    crosses_call: bool = false,
    clobber_mask: u32 = 0,
    fixed_hint: ?abi.PReg = null,
    use_count: u32 = 0,
    loop_weight: u32 = 1,
    spill_cost: u64 = 0,
    /// M05P/P2.3 exact live segments `[start, end]` (inclusive program points), sorted and
    /// disjoint; their union lies inside `start..end`. Empty = the hull is exact (a value that
    /// never crosses a block boundary) or segments were not computed (linear scan). The backtracking
    /// allocator tests interference on these, so a value and the copy that kills it (a loop counter
    /// and its increment) can share a register even though their hulls overlap.
    segs: []const [2]u32 = &.{},

    fn addRange(self: *LiveInterval, s: u32, e: u32) void {
        if (!self.has_range) {
            self.start = s;
            self.end = e;
            self.has_range = true;
        } else {
            self.start = @min(self.start, s);
            self.end = @max(self.end, e);
        }
    }
};

pub const BitMatrix = struct {
    words_per_row: usize,
    data: []u64,

    pub fn empty() BitMatrix {
        return .{ .words_per_row = 0, .data = &.{} };
    }

    pub fn isSet(self: BitMatrix, r: usize, bit: usize) bool {
        if (self.words_per_row == 0) return false;
        return (self.data[r * self.words_per_row + (bit >> 6)] & (@as(u64, 1) << @intCast(bit & 63))) != 0;
    }

    pub fn set(self: BitMatrix, r: usize, bit: usize) void {
        self.data[r * self.words_per_row + (bit >> 6)] |= (@as(u64, 1) << @intCast(bit & 63));
    }

    pub fn row(self: BitMatrix, r: usize) []u64 {
        const base = r * self.words_per_row;
        return self.data[base .. base + self.words_per_row];
    }

    pub fn rowConst(self: BitMatrix, r: usize) []const u64 {
        const base = r * self.words_per_row;
        return self.data[base .. base + self.words_per_row];
    }
};

/// The blocks each value is live into, or out of, as runs of blocks that lie one behind the other. What
/// stays alive over thousands of blocks, such as the address of a stack slot, takes one run, where lists
/// or bits per block would take memory for every pair.
pub const BlockRuns = struct {
    /// The position of each block in the layout.
    layout: []const u32 = &.{},
    /// By value, `[from, to)` in `runs`; empty when nothing is live between blocks.
    offsets: []u32 = &.{},
    /// First and last position.
    runs: [][2]u32 = &.{},

    fn deinit(self: *BlockRuns, allocator: std.mem.Allocator) void {
        allocator.free(self.offsets);
        allocator.free(self.runs);
        self.* = .{};
    }

    pub fn isSet(self: BlockRuns, b: usize, v: usize) bool {
        if (self.offsets.len == 0) return false;
        const at = self.layout[b];
        const rs = self.runs[self.offsets[v]..self.offsets[v + 1]];
        const k = firstSegEndingAtOrAfter(rs, at);
        return k < rs.len and rs[k][0] <= at;
    }
};

/// The values each block defines.
pub const BlockDefs = struct {
    /// `[from, to)` in `items`, by block.
    ranges: [][2]u32 = &.{},
    /// In definition order until `sort`.
    items: []u32 = &.{},

    fn deinit(self: *BlockDefs, allocator: std.mem.Allocator) void {
        allocator.free(self.ranges);
        allocator.free(self.items);
        self.* = .{};
    }

    fn row(self: BlockDefs, b: usize) []u32 {
        return self.items[self.ranges[b][0]..self.ranges[b][1]];
    }

    fn sort(self: *BlockDefs) void {
        for (0..self.ranges.len) |b| std.mem.sort(u32, self.row(b), {}, std.sort.asc(u32));
    }

    pub fn isSet(self: BlockDefs, b: usize, v: usize) bool {
        if (self.ranges.len == 0) return false;
        return std.sort.binarySearch(u32, self.row(b), @as(u32, @intCast(v)), struct {
            fn f(key: u32, item: u32) std.math.Order {
                return std.math.order(key, item);
            }
        }.f) != null;
    }
};

/// Which values are live into, live out of, and defined in each block.
const Liveness = struct {
    live_in: BlockRuns = .{},
    live_out: BlockRuns = .{},
    defs: BlockDefs = .{},
    /// The live range of a value in blocks without a mention of it: `{ value, start, end }`.
    through: std.ArrayList([3]u32) = .empty,

    fn deinit(self: *Liveness, allocator: std.mem.Allocator) void {
        self.live_in.deinit(allocator);
        self.live_out.deinit(allocator);
        self.defs.deinit(allocator);
        self.through.deinit(allocator);
    }

    /// Only values live into some block can have gaps inside their hull; the hull of the others is exact.
    fn crossesBlock(self: *const Liveness, v: u32) bool {
        return self.live_in.offsets.len > 0 and self.live_in.offsets[v] != self.live_in.offsets[v + 1];
    }

    /// Where blocks lie, and how much their uses weigh.
    const Places = struct { layout: []const u32, start: []const u32, end: []const u32, weight: []const u32 };

    /// Walks from each use without a definition in front of it in its block back to the definitions, one
    /// value after the other. Stretches `intervals` over the blocks found; the sets themselves are kept
    /// only when `sets` asks for them.
    fn compute(allocator: std.mem.Allocator, mfunc: *const mir.MFunction, preds: PredCsr, places: Places, intervals: []LiveInterval, sets: bool) !Liveness {
        const n_blocks = mfunc.blocks.items.len;
        const n_vregs = mfunc.vregs.items.len;
        const none = std.math.maxInt(u32);
        var self: Liveness = .{};
        errdefer self.deinit(allocator);

        // The last block that defines, and the last one that reads from outside, by value.
        const last = try allocator.alloc([2]u32, n_vregs);
        defer allocator.free(last);
        @memset(last, .{ none, none });
        var defs: std.ArrayList(u32) = .empty;
        defer defs.deinit(allocator);
        var exposed: std.ArrayList([2]u32) = .empty; // (block, value)
        defer exposed.deinit(allocator);
        self.defs.ranges = try allocator.alloc([2]u32, n_blocks);
        @memset(self.defs.ranges, .{ 0, 0 });
        for (mfunc.block_order.items) |bid| {
            const b: u32 = @intCast(bid.toIndex().?);
            const first: u32 = @intCast(defs.items.len);
            for (mfunc.blocks.items[b].insts.items) |inst_id| {
                const ops = mfunc.instOperands(inst_id);
                for (ops) |op| {
                    if (op.kind != .reg or op.kind.reg != .vreg or (op.role != .use and op.role != .tied_def_use)) continue;
                    const v: u32 = @intCast(op.kind.reg.vreg.toIndex().?);
                    if (last[v][0] == b or last[v][1] == b) continue;
                    last[v][1] = b;
                    try exposed.append(allocator, .{ b, v });
                }
                for (ops) |op| {
                    if (op.kind != .reg or op.kind.reg != .vreg or op.role == .use) continue;
                    const v: u32 = @intCast(op.kind.reg.vreg.toIndex().?);
                    if (last[v][0] == b) continue;
                    last[v][0] = b;
                    try defs.append(allocator, v);
                }
            }
            self.defs.ranges[b] = .{ first, @intCast(defs.items.len) };
        }
        self.defs.items = try defs.toOwnedSlice(allocator);
        if (exposed.items.len == 0) return self;

        // Blocks by value: the uses, and the definitions of the values that have such uses.
        const uses = try blocksByValue(allocator, n_vregs, exposed.items);
        defer uses.deinit(allocator);
        var def_pairs: std.ArrayList([2]u32) = .empty;
        defer def_pairs.deinit(allocator);
        for (mfunc.block_order.items) |bid| {
            const b: u32 = @intCast(bid.toIndex().?);
            for (self.defs.row(b)) |v| if (uses.of(v).len > 0) try def_pairs.append(allocator, .{ b, v });
        }
        const def_blocks = try blocksByValue(allocator, n_vregs, def_pairs.items);
        defer def_blocks.deinit(allocator);

        // Blocks of the value at hand, as bits by layout position, 64 to a group.
        const Marks = struct { def: u64 = 0, use: u64 = 0, in: u64 = 0, out: u64 = 0 };
        const marks = try allocator.alloc(Marks, n_blocks / 64 + 1);
        defer allocator.free(marks);
        @memset(marks, .{});
        var work: std.ArrayList(u32) = .empty;
        defer work.deinit(allocator);
        var ins: std.ArrayList([2]u32) = .empty;
        defer ins.deinit(allocator);
        var outs: std.ArrayList([2]u32) = .empty;
        defer outs.deinit(allocator);
        if (sets) {
            for ([_]*BlockRuns{ &self.live_in, &self.live_out }) |r| {
                r.layout = places.layout;
                r.offsets = try allocator.alloc(u32, n_vregs + 1);
                r.offsets[0] = 0;
            }
        }
        for (0..n_vregs) |v| {
            const from = uses.of(v);
            if (from.len > 0) {
                const iv = &intervals[v];
                var lo: u32 = none;
                var hi: u32 = 0;
                for (def_blocks.of(v)) |b| {
                    const at = places.layout[b];
                    marks[at / 64].def |= @as(u64, 1) << @intCast(at % 64);
                    lo = @min(lo, at / 64);
                    hi = @max(hi, at / 64);
                }
                work.clearRetainingCapacity();
                for (from) |b| {
                    const at = places.layout[b];
                    const bit = @as(u64, 1) << @intCast(at % 64);
                    marks[at / 64].use |= bit;
                    marks[at / 64].in |= bit;
                    try work.append(allocator, b);
                }
                while (work.pop()) |b| {
                    const b_at = places.layout[b];
                    lo = @min(lo, b_at / 64);
                    hi = @max(hi, b_at / 64);
                    iv.loop_weight = @max(iv.loop_weight, places.weight[b]);
                    iv.addRange(places.start[b], places.start[b]);
                    for (preds.of(b)) |p| {
                        const at = places.layout[p];
                        const bit = @as(u64, 1) << @intCast(at % 64);
                        const m = &marks[at / 64];
                        if (m.out & bit != 0) continue;
                        m.out |= bit;
                        iv.addRange(places.end[p], places.end[p]);
                        if ((m.def | m.in) & bit != 0) {
                            lo = @min(lo, at / 64);
                            hi = @max(hi, at / 64);
                            continue;
                        }
                        m.in |= bit;
                        try work.append(allocator, p);
                    }
                }
                if (sets) {
                    const ins_from = ins.items.len;
                    const outs_from = outs.items.len;
                    const through_from = self.through.items.len;
                    for (lo..hi + 1) |g| {
                        const m = marks[g];
                        try addRuns([2]u32, allocator, &ins, ins_from, g, m.in, {});
                        try addRuns([2]u32, allocator, &outs, outs_from, g, m.out, {});
                        try addRuns([3]u32, allocator, &self.through, through_from, g, m.in & ~(m.use | m.def), @as(u32, @intCast(v)));
                    }
                    for (self.through.items[through_from..]) |*t| {
                        t[1] = places.start[mfunc.block_order.items[t[1]].toIndex().?];
                        t[2] = places.end[mfunc.block_order.items[t[2]].toIndex().?];
                    }
                }
                @memset(marks[lo .. hi + 1], .{});
            }
            if (sets) {
                self.live_in.offsets[v + 1] = @intCast(ins.items.len);
                self.live_out.offsets[v + 1] = @intCast(outs.items.len);
            }
        }
        if (sets) {
            self.live_in.runs = try ins.toOwnedSlice(allocator);
            self.live_out.runs = try outs.toOwnedSlice(allocator);
        }
        return self;
    }

    /// Appends the runs of ones in `bits`, the positions of group `g`; one that goes on where the last run
    /// of the same value (they start at `from`) ends makes it longer. First and last position are the last
    /// two fields of an entry, behind `head`.
    fn addRuns(comptime T: type, allocator: std.mem.Allocator, list: *std.ArrayList(T), from: usize, g: usize, bits: u64, head: anytype) !void {
        const at = @typeInfo(T).array.len - 2;
        var rest = bits;
        while (rest != 0) {
            const first: u32 = @ctz(rest);
            const ones: u32 = @ctz(~(rest >> @intCast(first)));
            const run: [2]u32 = .{ @as(u32, @intCast(g * 64)) + first, @as(u32, @intCast(g * 64)) + first + ones - 1 };
            if (list.items.len > from and list.items[list.items.len - 1][at + 1] + 1 == run[0]) {
                list.items[list.items.len - 1][at + 1] = run[1];
            } else try list.append(allocator, if (at == 0) run else .{ head, run[0], run[1] });
            if (first + ones >= 64) break;
            rest &= ~@as(u64, 0) << @intCast(first + ones);
        }
    }

    fn blocksByValue(allocator: std.mem.Allocator, n_vregs: usize, pairs: []const [2]u32) !PredCsr {
        const offsets = try allocator.alloc(u32, n_vregs + 1);
        errdefer allocator.free(offsets);
        const items = try allocator.alloc(u32, pairs.len);
        @memset(offsets, 0);
        for (pairs) |p| offsets[p[1]] += 1;
        var sum: u32 = 0;
        for (offsets) |*o| {
            sum += o.*;
            o.* = sum;
        }
        var i = pairs.len;
        while (i > 0) {
            i -= 1;
            offsets[pairs[i][1]] -= 1;
            items[offsets[pairs[i][1]]] = pairs[i][0];
        }
        return .{ .offsets = offsets, .items = items };
    }
};

pub const PredCsr = struct {
    offsets: []u32,
    items: []u32,

    pub fn empty() PredCsr {
        return .{ .offsets = &.{}, .items = &.{} };
    }

    pub fn deinit(self: *const PredCsr, allocator: std.mem.Allocator) void {
        if (self.offsets.len > 0) allocator.free(self.offsets);
        if (self.items.len > 0) allocator.free(self.items);
    }

    pub fn of(self: PredCsr, b: usize) []const u32 {
        if (self.offsets.len == 0) return &.{};
        return self.items[self.offsets[b]..self.offsets[b + 1]];
    }
};

const ActiveEntry = struct {
    vreg_idx: u32,
    end: u32,
    reg_idx: u8,
    total_cost: u64,
};

fn intervalLessThan(_: void, a: *const LiveInterval, b: *const LiveInterval) bool {
    if (a.start != b.start) return a.start < b.start;
    if (a.end != b.end) return a.end < b.end;
    return a.vreg_idx < b.vreg_idx;
}

fn isLegalRegForInterval(ri: *const RegInfo, bank: Bank, idx: u8, iv: *const LiveInterval) bool {
    const bit: u32 = @as(u32, 1) << @intCast(idx);
    if ((iv.clobber_mask & bit) != 0) return false;
    return ri.isAllocatable(if (bank == .gpr) .gpr else .fp, idx);
}

fn pickFreeReg(
    ri: *const RegInfo,
    bank: Bank,
    iv: *const LiveInterval,
    in_use: u32,
    aff: *const Affinity,
    locs: []const ?AllocLocation,
) ?u8 {
    const alloc_mask: u32 = if (bank == .gpr) ri.alloc_gpr else ri.alloc_fp;
    const callee_mask: u32 = if (bank == .gpr) ri.callee_gpr else ri.callee_fp;
    const free_mask = alloc_mask & ~iv.clobber_mask & ~in_use;
    if (free_mask == 0) return null;

    const expected_bank: abi.RegBank = if (bank == .gpr) .gpr else .fp;
    if (iv.fixed_hint) |hint| {
        if (hint.bank == expected_bank and hint.index < 32) {
            const bit: u32 = @as(u32, 1) << @intCast(hint.index);
            if ((free_mask & bit) != 0) return hint.index;
        }
    }

    // M05P/P2.3: a free register already holding a move- or two-address-related value turns that
    // copy (or the emitter's `mov dst, src`) into a no-op.
    for (aff.of(iv.vreg_idx)) |other| {
        const loc = locs[other] orelse continue;
        if (loc != .reg or loc.reg.bank != expected_bank or loc.reg.index >= 32) continue;
        const bit: u32 = @as(u32, 1) << @intCast(loc.reg.index);
        if ((free_mask & bit) != 0) return loc.reg.index;
    }

    // Prefer caller-saved registers when interval does not cross a call; prefer callee-saved otherwise.
    const pref = if (!iv.crosses_call) (free_mask & ~callee_mask) else (free_mask & callee_mask);
    const chosen = if (pref != 0) pref else free_mask;
    return @intCast(@ctz(chosen));
}

fn assignSpill(
    mfunc: *mir.MFunction,
    locs: []?AllocLocation,
    vreg_idx: u32,
    class: mir.RegClass,
    res: *RegAllocResult,
) !void {
    const sa = spillSizeAndAlign(class);
    const slot = try mfunc.addSpillSlot(sa.size, sa.@"align");
    locs[vreg_idx] = .{ .stack = slot };
    res.spill_slot_count += 1;
}

fn scanBank(
    allocator: std.mem.Allocator,
    ri: *const RegInfo,
    mfunc: *mir.MFunction,
    intervals: []const LiveInterval,
    bank: Bank,
    locs: []?AllocLocation,
    res: *RegAllocResult,
    aff: *const Affinity,
) !void {
    var work: std.ArrayList(*const LiveInterval) = .empty;
    defer work.deinit(allocator);

    for (intervals) |*iv| {
        if (!iv.has_range) continue;
        if (iv.class == .flags) return error.ImpossibleConstraint;
        if (bankOf(iv.class) == bank) {
            try work.append(allocator, iv);
        }
    }
    std.mem.sort(*const LiveInterval, work.items, {}, intervalLessThan);

    var active: std.ArrayList(ActiveEntry) = .empty;
    defer active.deinit(allocator);
    var active_mask: u32 = 0;

    for (work.items) |iv| {
        // Expire finished intervals (strict `<` lets normal def at pos+1 reuse a last-use reg at pos,
        // while keeping early_clobber_def at pos interfering with uses at pos).
        var w: usize = 0;
        active_mask = 0;
        for (active.items) |entry| {
            if (entry.end >= iv.start) {
                active.items[w] = entry;
                active_mask |= (@as(u32, 1) << @intCast(entry.reg_idx));
                w += 1;
            }
        }
        active.items.len = w;

        const iv_total_cost: u64 = @as(u64, iv.use_count) * @as(u64, iv.loop_weight);

        if (pickFreeReg(ri, bank, iv, active_mask, aff, locs)) |reg_idx| {
            const preg = if (bank == .gpr) abi.PReg.gpr(reg_idx) else abi.PReg.fp(reg_idx);
            locs[iv.vreg_idx] = .{ .reg = preg };
            active_mask |= (@as(u32, 1) << @intCast(reg_idx));
            try active.append(allocator, .{ .vreg_idx = iv.vreg_idx, .end = iv.end, .reg_idx = reg_idx, .total_cost = iv_total_cost });
        } else {
            // M05P/P2.4 cost-aware spill heuristic with Poletto-Sarkar short-operand safety:
            // only active intervals ending strictly after `iv.end` are eviction candidates,
            // preferring lowest `total_cost` (use_count * loop_weight, NOT length-divided so
            // loop-invariant pointers/bounds are never penalized), then furthest `end`, then `vreg_idx`.
            var best_pos: ?usize = null;
            for (active.items, 0..) |entry, pos| {
                if (entry.end <= iv.end) continue;
                if (!isLegalRegForInterval(ri, bank, entry.reg_idx, iv)) continue;
                if (best_pos == null) {
                    best_pos = pos;
                    continue;
                }
                const best = active.items[best_pos.?];
                if (entry.total_cost < best.total_cost or
                    (entry.total_cost == best.total_cost and entry.end > best.end) or
                    (entry.total_cost == best.total_cost and entry.end == best.end and entry.vreg_idx > best.vreg_idx))
                {
                    best_pos = pos;
                }
            }

            if (best_pos) |bp| {
                const cand = active.items[bp];
                if (cand.total_cost <= iv_total_cost or iv.end - iv.start <= 2) {
                    const reg_idx = cand.reg_idx;
                    const preg = if (bank == .gpr) abi.PReg.gpr(reg_idx) else abi.PReg.fp(reg_idx);
                    try assignSpill(mfunc, locs, cand.vreg_idx, mfunc.vregs.items[cand.vreg_idx], res);
                    locs[iv.vreg_idx] = .{ .reg = preg };
                    active.items[bp] = .{ .vreg_idx = iv.vreg_idx, .end = iv.end, .reg_idx = reg_idx, .total_cost = iv_total_cost };
                    continue;
                }
            }

            try assignSpill(mfunc, locs, iv.vreg_idx, iv.class, res);
        }
    }
}

fn firstSegEndingAtOrAfter(segs: []const [2]u32, p: u32) usize {
    var lo: usize = 0;
    var hi: usize = segs.len;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (segs[mid][1] < p) lo = mid + 1 else hi = mid;
    }
    return lo;
}

pub fn intervalsOverlap(a: *const LiveInterval, b: *const LiveInterval) bool {
    if (a.end < b.start or b.end < a.start) return false;
    // An interval without segments (block-local: its hull is exact) acts as one segment.
    const ha = [1][2]u32{.{ a.start, a.end }};
    const hb = [1][2]u32{.{ b.start, b.end }};
    const as: []const [2]u32 = if (a.segs.len > 0) a.segs else &ha;
    const bs: []const [2]u32 = if (b.segs.len > 0) b.segs else &hb;
    if (as.len == 1 and bs.len == 1) return true;
    // Start both walks at the first segment that can reach the other interval.
    var i: usize = firstSegEndingAtOrAfter(as, b.start);
    var j: usize = firstSegEndingAtOrAfter(bs, a.start);
    while (i < as.len and j < bs.len) {
        const x = as[i];
        const y = bs[j];
        if (x[1] < y[0]) {
            i += 1;
        } else if (y[1] < x[0]) {
            j += 1;
        } else return true;
    }
    return false;
}

pub fn segsOverlapInterval(iv: *const LiveInterval, s: u32, e: u32) bool {
    const tmp: LiveInterval = .{ .vreg_idx = 0, .class = iv.class, .start = s, .end = e, .has_range = true };
    return intervalsOverlap(iv, &tmp);
}

fn priorityAscLessThan(_: void, a: *const LiveInterval, b: *const LiveInterval) bool {
    // Lowest priority first so `.pop()` extracts the highest priority interval. Longer intervals
    // first (greedy-allocator order): long-lived values such as parameters and induction
    // variables claim their registers before short temporaries fragment the free set; spill
    // cost breaks ties.
    const len_a = a.end - a.start;
    const len_b = b.end - b.start;
    if (len_a != len_b) return len_a < len_b;
    if (a.spill_cost != b.spill_cost) return a.spill_cost < b.spill_cost;
    return a.vreg_idx > b.vreg_idx;
}

fn priorityOrder(a: *const LiveInterval, b: *const LiveInterval) std.math.Order {
    if (priorityAscLessThan({}, a, b)) return .lt;
    return if (a.vreg_idx == b.vreg_idx) .eq else .gt;
}

/// Move-related vreg pairs (edge argument <-> target block parameter, vreg -> vreg copy) in CSR
/// form, both directions, in deterministic MIR order.
const Affinity = struct {
    offsets: []u32,
    items: []u32,

    fn build(allocator: std.mem.Allocator, mfunc: *const mir.MFunction, n: usize) !Affinity {
        var pairs: std.ArrayList([2]u32) = .empty;
        defer pairs.deinit(allocator);
        // P6.R4: copies on a loop's back edge come first. When all of them go away, so does the jump
        // of the block that holds them; a two-address operand saves one move at most.
        const layout = try allocator.alloc(u32, mfunc.blocks.items.len);
        defer allocator.free(layout);
        @memset(layout, 0);
        for (mfunc.block_order.items, 0..) |bid, i| layout[bid.toIndex().?] = @intCast(i);
        for (mfunc.blocks.items, 0..) |blk, b| {
            if (blk.forward_split or blk.succ_edges.items.len != 1 or layout[blk.succ_edges.items[0].target.toIndex().?] > layout[b]) continue;
            for (blk.insts.items) |iid| {
                if (mfunc.insts.items[iid.toIndex().?].op != .copy) continue;
                const ops = mfunc.instOperands(iid);
                if (ops.len != 2 or ops[0].kind != .reg or ops[1].kind != .reg) continue;
                if (ops[0].kind.reg != .vreg or ops[1].kind.reg != .vreg) continue;
                try pairs.append(allocator, .{ @intCast(ops[0].kind.reg.vreg.toIndex().?), @intCast(ops[1].kind.reg.vreg.toIndex().?) });
            }
        }
        for (mfunc.blocks.items) |blk| {
            for (blk.succ_edges.items) |edge| {
                const args = mfunc.edgeArgs(edge);
                const params = mfunc.blocks.items[edge.target.toIndex().?].params.items;
                for (args, 0..) |a, k| {
                    if (k >= params.len) break;
                    try pairs.append(allocator, .{ @intCast(a.toIndex().?), @intCast(params[k].toIndex().?) });
                }
            }
            for (blk.insts.items) |iid| {
                const inst = mfunc.insts.items[iid.toIndex().?];
                if (inst.tie_src != 0) {
                    const ops = mfunc.instOperands(iid);
                    if (ops.len > 0 and ops[0].kind == .reg and ops[0].kind.reg == .vreg and ops[0].role == .def) {
                        const d: u32 = @intCast(ops[0].kind.reg.vreg.toIndex().?);
                        const last: usize = inst.tie_src + @intFromBool(inst.tie_commutes);
                        var k: usize = inst.tie_src;
                        while (k <= last and k < ops.len) : (k += 1) {
                            const o = ops[k];
                            if (o.role != .use or o.kind != .reg or o.kind.reg != .vreg) continue;
                            try pairs.append(allocator, .{ d, @intCast(o.kind.reg.vreg.toIndex().?) });
                        }
                    }
                    continue;
                }
                if (inst.op != .copy) continue;
                const ops = mfunc.instOperands(iid);
                if (ops.len != 2 or ops[0].kind != .reg or ops[1].kind != .reg) continue;
                if (ops[0].kind.reg != .vreg or ops[1].kind.reg != .vreg) continue;
                try pairs.append(allocator, .{ @intCast(ops[0].kind.reg.vreg.toIndex().?), @intCast(ops[1].kind.reg.vreg.toIndex().?) });
            }
        }
        if (pairs.items.len == 0) {
            return .{ .offsets = &.{}, .items = &.{} };
        }
        const offsets = try allocator.alloc(u32, n + 1);
        errdefer allocator.free(offsets);
        @memset(offsets, 0);
        for (pairs.items) |pr| {
            if (pr[0] >= n or pr[1] >= n or pr[0] == pr[1]) continue;
            offsets[pr[0] + 1] += 1;
            offsets[pr[1] + 1] += 1;
        }
        for (1..n + 1) |i| offsets[i] += offsets[i - 1];
        const items = try allocator.alloc(u32, offsets[n]);
        errdefer allocator.free(items);
        const fill = try allocator.alloc(u32, n);
        defer allocator.free(fill);
        @memcpy(fill, offsets[0..n]);
        for (pairs.items) |pr| {
            if (pr[0] >= n or pr[1] >= n or pr[0] == pr[1]) continue;
            items[fill[pr[0]]] = pr[1];
            fill[pr[0]] += 1;
            items[fill[pr[1]]] = pr[0];
            fill[pr[1]] += 1;
        }
        return .{ .offsets = offsets, .items = items };
    }

    fn deinit(self: *Affinity, allocator: std.mem.Allocator) void {
        if (self.offsets.len > 0) allocator.free(self.offsets);
        if (self.items.len > 0) allocator.free(self.items);
    }

    fn of(self: *const Affinity, v: u32) []const u32 {
        if (self.offsets.len == 0) return &.{};
        return self.items[self.offsets[v]..self.offsets[v + 1]];
    }
};

/// Where live ranges lie, by row: a row per register for the values that sit in it, and one for the values
/// that care which register others take. Program points are grouped, so a question about a short range
/// reads its neighbourhood instead of every value of the row.
const RangeIndex = struct {
    const waiting = 32;
    const none = std.math.maxInt(u32);
    const Node = struct { vreg: u32, seg: [2]u32, next: u32 };

    allocator: std.mem.Allocator,
    shift: u5,
    groups: usize,
    heads: []u32,
    nodes: std.ArrayList(Node) = .empty,
    /// The last query that met a value.
    met: []u32,
    query: u32 = 0,

    fn init(allocator: std.mem.Allocator, intervals: []const LiveInterval) !RangeIndex {
        var end: u32 = 0;
        for (intervals) |*iv| end = @max(end, iv.end);
        var shift: u5 = 6;
        while (end >> shift >= 8192) shift += 1;
        const groups: usize = (end >> shift) + 1;
        const heads = try allocator.alloc(u32, (waiting + 1) * groups);
        errdefer allocator.free(heads);
        @memset(heads, none);
        const met = try allocator.alloc(u32, intervals.len);
        @memset(met, 0);
        return .{ .allocator = allocator, .shift = shift, .groups = groups, .heads = heads, .met = met };
    }

    fn deinit(self: *RangeIndex) void {
        self.allocator.free(self.heads);
        self.allocator.free(self.met);
        self.nodes.deinit(self.allocator);
    }

    fn segsOf(iv: *const LiveInterval, hull: *const [1][2]u32) []const [2]u32 {
        return if (iv.segs.len > 0) iv.segs else hull;
    }

    fn add(self: *RangeIndex, row: usize, iv: *const LiveInterval) !void {
        const hull = [1][2]u32{.{ iv.start, iv.end }};
        for (segsOf(iv, &hull)) |seg| {
            for (self.heads[row * self.groups ..][seg[0] >> self.shift .. (seg[1] >> self.shift) + 1]) |*head| {
                try self.nodes.append(self.allocator, .{ .vreg = iv.vreg_idx, .seg = seg, .next = head.* });
                head.* = @intCast(self.nodes.items.len - 1);
            }
        }
    }

    fn remove(self: *RangeIndex, row: usize, iv: *const LiveInterval) void {
        const hull = [1][2]u32{.{ iv.start, iv.end }};
        for (segsOf(iv, &hull)) |seg| {
            for (self.heads[row * self.groups ..][seg[0] >> self.shift .. (seg[1] >> self.shift) + 1]) |*head| {
                var at = head;
                while (at.* != none) {
                    const node = &self.nodes.items[at.*];
                    if (node.vreg == iv.vreg_idx) at.* = node.next else at = &node.next;
                }
            }
        }
    }

    /// The values of a row that are live somewhere in `iv`, each of them once.
    fn overlapping(self: *RangeIndex, row: usize, iv: *const LiveInterval) Overlaps {
        self.query += 1;
        return .{ .index = self, .heads = self.heads[row * self.groups ..][0..self.groups], .iv = iv, .hull = .{.{ iv.start, iv.end }} };
    }

    const Overlaps = struct {
        index: *RangeIndex,
        heads: []const u32,
        iv: *const LiveInterval,
        hull: [1][2]u32,
        seg: usize = 0,
        group: u32 = 0,
        node: u32 = none,
        entered: bool = false,

        fn next(self: *Overlaps) ?u32 {
            const segs = segsOf(self.iv, &self.hull);
            while (self.seg < segs.len) {
                const seg = segs[self.seg];
                if (!self.entered) {
                    self.group = seg[0] >> self.index.shift;
                    self.node = self.heads[self.group];
                    self.entered = true;
                }
                while (true) {
                    while (self.node != none) {
                        const n = &self.index.nodes.items[self.node];
                        self.node = n.next;
                        if (n.seg[0] > seg[1] or n.seg[1] < seg[0] or self.index.met[n.vreg] == self.index.query) continue;
                        self.index.met[n.vreg] = self.index.query;
                        return n.vreg;
                    }
                    if (self.group == seg[1] >> self.index.shift) break;
                    self.group += 1;
                    self.node = self.heads[self.group];
                }
                self.seg += 1;
                self.entered = false;
            }
            return null;
        }
    };
};

/// Per-register "is `iv` free of interference here" answers for one allocation step.
const RegMemo = struct {
    known: u32 = 0,
    busy: u32 = 0,

    fn free(self: *RegMemo, index: *RangeIndex, r: u5, iv: *const LiveInterval) bool {
        const bit = @as(u32, 1) << r;
        if (self.known & bit == 0) {
            self.known |= bit;
            var it = index.overlapping(r, iv);
            if (it.next() != null) self.busy |= bit;
        }
        return self.busy & bit == 0;
    }
};

/// Registers that values without one, alive together with `iv`, have a use for.
const Claims = struct {
    /// An interval of this bank is hinted to the register.
    hinted: u32 = 0,
    /// P6.V2: the value is copied to or from one that sits in the register. There the copy costs nothing;
    /// `iv` can live anywhere.
    moved: u32 = 0,

    fn of(index: *RangeIndex, iv: *const LiveInterval, intervals: []const LiveInterval, locs: []const ?AllocLocation, aff: *const Affinity, bank: Bank, moves: bool) Claims {
        const expected: abi.RegBank = if (bank == .gpr) .gpr else .fp;
        var self: Claims = .{};
        var it = index.overlapping(RangeIndex.waiting, iv);
        while (it.next()) |v| {
            if (v == iv.vreg_idx or locs[v] != null) continue;
            const o = &intervals[v];
            if (bankOf(o.class) == bank) if (o.fixed_hint) |h| if (h.bank == expected and h.index < 32) {
                self.hinted |= @as(u32, 1) << @intCast(h.index);
            };
            if (moves) for (aff.of(v)) |other| {
                const loc = locs[other] orelse continue;
                if (loc != .reg or loc.reg.bank != expected or loc.reg.index >= 32) continue;
                const bit = @as(u32, 1) << @intCast(loc.reg.index);
                if (self.moved & bit == 0 and !intervalsOverlap(o, &intervals[other])) self.moved |= bit;
            };
        }
        return self;
    }
};

fn scanBankBacktracking(
    allocator: std.mem.Allocator,
    ri: *const RegInfo,
    mfunc: *mir.MFunction,
    intervals: []const LiveInterval,
    bank: Bank,
    locs: []?AllocLocation,
    res: *RegAllocResult,
    aff: *const Affinity,
    remat_table: ?*const remat.RematTable,
    /// Gives up, with nothing assigned, as soon as a value finds no free register.
    all_in_regs: bool,
) !bool {
    const saved_spill_slots = mfunc.frame_slots.items.len;
    const saved_spill_count = res.spill_slot_count;
    const saved_remat_count = res.remat_count;

    var pending: std.ArrayList(*const LiveInterval) = .empty;
    defer pending.deinit(allocator);

    for (intervals) |*iv| {
        if (!iv.has_range) continue;
        if (iv.class == .flags) return error.ImpossibleConstraint;
        if (bankOf(iv.class) == bank) {
            try pending.append(allocator, iv);
        }
    }
    std.mem.sort(*const LiveInterval, pending.items, {}, priorityAscLessThan);

    var index = try RangeIndex.init(allocator, intervals);
    defer index.deinit();
    for (intervals) |*iv| {
        if (!iv.has_range) continue;
        const hinted = bankOf(iv.class) == bank and iv.fixed_hint != null;
        if (hinted or (ri.leave_wanted and aff.of(iv.vreg_idx).len > 0)) try index.add(RangeIndex.waiting, iv);
    }

    const max_evictions: u32 = 32;
    var bank_evictions: u32 = 0;
    var evicted: std.ArrayList(u32) = .empty;
    defer evicted.deinit(allocator);

    while (pending.pop()) |iv| {
        const expected_bank: abi.RegBank = if (bank == .gpr) .gpr else .fp;

        // Interference of `iv` with each register, computed at most once per interval: steps 1,
        // 1b and the passes of step 2 may ask about the same register (M05P/P2.3).
        var memo: RegMemo = .{};
        var claims: ?Claims = null;

        // 1. Check fixed_hint register if free and legal.
        var chosen_reg: ?u8 = null;
        if (iv.fixed_hint) |hint| {
            if (hint.bank == expected_bank and hint.index < 32 and isLegalRegForInterval(ri, bank, hint.index, iv)) {
                if (memo.free(&index, @intCast(hint.index), iv)) chosen_reg = hint.index;
            }
        }

        // 1b. Follow a move-related vreg (edge argument <-> block parameter, vreg copy) that already
        // has a register, so the edge move or copy becomes a no-op.
        if (chosen_reg == null) {
            for (aff.of(iv.vreg_idx)) |other| {
                const loc = locs[other] orelse continue;
                if (loc != .reg or loc.reg.bank != expected_bank or loc.reg.index >= 32) continue;
                const r = loc.reg.index;
                if (!isLegalRegForInterval(ri, bank, r, iv)) continue;
                if (memo.free(&index, @intCast(r), iv)) {
                    chosen_reg = r;
                    break;
                }
            }
        }

        // 1c. The register a move-related vreg without one is hinted to: a parameter reaches its value
        // through two copies, and only the first one reads the argument register.
        if (chosen_reg == null) {
            for (aff.of(iv.vreg_idx)) |other| {
                if (locs[other] != null) continue;
                const hint = intervals[other].fixed_hint orelse continue;
                if (hint.bank != expected_bank or hint.index >= 32 or !isLegalRegForInterval(ri, bank, hint.index, iv)) continue;
                if (claims == null) claims = .of(&index, iv, intervals, locs, aff, bank, ri.leave_wanted);
                if (claims.?.hinted & (@as(u32, 1) << @intCast(hint.index)) != 0) continue;
                if (memo.free(&index, @intCast(hint.index), iv)) {
                    chosen_reg = hint.index;
                    break;
                }
            }
        }

        // 2. Try any free legal register (caller-saved first if not crossing call, else callee-saved first).
        // Pass order: preferred save-class without, then with, registers that are the fixed hint
        // of another still-unassigned overlapping interval (an ABI parameter/result register:
        // taking it forces that interval elsewhere and adds a move); then the other save-class in
        // the same two steps. With `leave_wanted` the registers that would save another value a copy
        // are left for the second step as well. Never reach for a callee-saved register (save/restore) before a
        // caller-saved one merely because of a hint.
        if (chosen_reg == null) {
            const limit: u8 = 29;
            const prefer_saved = iv.crosses_call;
            var pass: u8 = 0;
            while (pass < 4 and chosen_reg == null) : (pass += 1) {
                var i: u8 = 0;
                while (i < limit) : (i += 1) {
                    const is_saved = ri.isCalleeSaved(if (bank == .gpr) .gpr else .fp, i);
                    if ((pass < 2) != (is_saved == prefer_saved)) continue;
                    if (!isLegalRegForInterval(ri, bank, i, iv)) continue;
                    if (pass % 2 == 0) {
                        if (claims == null) claims = .of(&index, iv, intervals, locs, aff, bank, ri.leave_wanted);
                        if ((claims.?.hinted | claims.?.moved) & (@as(u32, 1) << @intCast(i)) != 0) continue;
                    }
                    if (memo.free(&index, @intCast(i), iv)) {
                        chosen_reg = i;
                        break;
                    }
                }
            }
        }

        if (chosen_reg) |r_idx| {
            const preg = if (bank == .gpr) abi.PReg.gpr(r_idx) else abi.PReg.fp(r_idx);
            locs[iv.vreg_idx] = .{ .reg = preg };
            try index.add(r_idx, iv);
            continue;
        }

        if (all_in_regs) {
            for (intervals) |*o| {
                if (o.has_range and bankOf(o.class) == bank) locs[o.vreg_idx] = null;
            }
            return false;
        }

        // 3. No free register: try bounded eviction of strictly lower spill_cost intervals.
        var best_evict_reg: ?u8 = null;
        var best_evict_cost: u64 = std.math.maxInt(u64);
        var r_idx: u8 = 0;
        while (r_idx < 29) : (r_idx += 1) {
            if (!isLegalRegForInterval(ri, bank, r_idx, iv)) continue;
            var total_ov_cost: u64 = 0;
            var all_cheaper = true;
            var any_ov = false;
            var it = index.overlapping(r_idx, iv);
            while (it.next()) |v| {
                any_ov = true;
                if (intervals[v].spill_cost >= iv.spill_cost) {
                    all_cheaper = false;
                    break;
                }
                total_ov_cost +|= intervals[v].spill_cost;
            }
            if (any_ov and all_cheaper and total_ov_cost < best_evict_cost) {
                best_evict_cost = total_ov_cost;
                best_evict_reg = r_idx;
            }
        }

        if (best_evict_reg) |er| {
            if (bank_evictions >= max_evictions) {
                // Budget exhausted: restore pre-bank snapshot and fall back to linear scan cleanly.
                for (intervals) |*rest_iv| {
                    if (rest_iv.has_range and bankOf(rest_iv.class) == bank) {
                        locs[rest_iv.vreg_idx] = null;
                    }
                }
                mfunc.frame_slots.shrinkRetainingCapacity(saved_spill_slots);
                res.spill_slot_count = saved_spill_count;
                res.remat_count = saved_remat_count;
                try scanBank(allocator, ri, mfunc, intervals, bank, locs, res, aff);
                return false;
            }
            bank_evictions += 1;
            res.evictions += 1;

            evicted.clearRetainingCapacity();
            var it = index.overlapping(er, iv);
            while (it.next()) |v| try evicted.append(allocator, v);
            for (evicted.items) |v| {
                const prev = &intervals[v];
                index.remove(er, prev);
                locs[v] = null;
                // `pending` stays sorted: its order is total, so this is what sorting it again gives.
                try pending.insert(allocator, std.sort.lowerBound(*const LiveInterval, pending.items, prev, priorityOrder), prev);
            }

            const preg = if (bank == .gpr) abi.PReg.gpr(er) else abi.PReg.fp(er);
            locs[iv.vreg_idx] = .{ .reg = preg };
            try index.add(er, iv);
            continue;
        }

        if (remat_table) |rt| {
            if (rt.get(iv.vreg_idx) != null) {
                locs[iv.vreg_idx] = .remat;
                res.remat_count += 1;
                continue;
            }
        }
        try assignSpill(mfunc, locs, iv.vreg_idx, iv.class, res);
    }

    return true;
}

fn locToMoveLoc(loc: AllocLocation) parallel_copy.MoveLoc {
    return switch (loc) {
        .reg => |p| .{ .reg = .{ .preg = p } },
        .stack => |s| .{ .stack = s },
        .remat => unreachable,
    };
}

fn regOperandToMoveLocAt(
    split_plan: ?*const split.SplitPlan,
    b_idx: usize,
    pos: u32,
    r: mir.Reg,
    locs: []const ?AllocLocation,
    mfunc: *const mir.MFunction,
) !struct { ml: parallel_copy.MoveLoc, class: mir.RegClass } {
    return switch (r) {
        .preg => |p| .{
            .ml = .{ .reg = .{ .preg = p } },
            .class = if (p.bank == .fp) .fp64 else .gpr64,
        },
        .vreg => |vr| blk: {
            const v_idx: u32 = @intCast(vr.toIndex().?);
            const loc = (if (split_plan) |sp| if (sp.lookup(b_idx, pos, v_idx)) |pr| AllocLocation{ .reg = pr } else null else null) orelse locs[v_idx] orelse return error.ImpossibleConstraint;
            break :blk .{
                .ml = locToMoveLoc(loc),
                .class = canonicalMoveClass(mfunc.vregs.items[v_idx]),
            };
        },
    };
}

fn effectiveLoc(split_plan: ?*const split.SplitPlan, b_idx: usize, pos: u32, v_idx: u32, locs: []const ?AllocLocation) ?AllocLocation {
    if (split_plan) |sp| {
        if (sp.lookup(b_idx, pos, v_idx)) |pr| return .{ .reg = pr };
    }
    return locs[v_idx];
}

/// The register that breaks cycles among the moves in front of a call or return: the reserved one,
/// else one that the call may change and no move names (nothing can live in it there).
fn moveTemp(ri: *const RegInfo, bank: abi.RegBank, moves: []const parallel_copy.ParallelMove) !abi.PReg {
    if (bank == .gpr and ri.n_gpr_scratch > 0) return ri.gpr_scratch[0];
    if (bank == .fp and ri.n_fp_scratch > 0) return ri.fp_scratch[0];
    var free = if (bank == .gpr) ri.caller_saved_gpr & ri.alloc_gpr else ri.caller_saved_fp & ri.alloc_fp;
    for (moves) |m| {
        for ([_]parallel_copy.MoveLoc{ m.dst, m.src }) |l| {
            if (l == .reg and l.reg == .preg) free &= ~(@as(u32, 1) << @intCast(l.reg.preg.index));
        }
    }
    if (free == 0) return if (moves.len < 2) (if (bank == .gpr) ri.gpr_scratch[0] else ri.fp_scratch[0]) else error.ScratchExhausted;
    return .{ .bank = bank, .index = @intCast(31 - @clz(free)) };
}

fn isSpillSlot(mfunc: *const mir.MFunction, slot: u32) bool {
    return mfunc.frame_slots.items[slot].kind == .spill;
}

fn emitSeqMoves(
    ri: *const RegInfo,
    mfunc: *mir.MFunction,
    out_insts: *std.ArrayList(mir.MInstId),
    seq: []const parallel_copy.SeqMove,
    res: *RegAllocResult,
) !void {
    for (seq) |mv| {
        if (parallel_copy.MoveLoc.eql(mv.dst, mv.src)) continue;
        const rc = canonicalMoveClass(mv.class);
        const bank = bankOf(rc);
        const scratch0 = if (bank == .gpr) ri.gpr_scratch[0] else ri.fp_scratch[0];
        // A spill slot is written whole and never read beyond its end; anything else is wrong code.
        const bytes = spillSizeAndAlign(rc).size;
        if (mv.dst == .stack and isSpillSlot(mfunc, mv.dst.stack) and mfunc.frame_slots.items[mv.dst.stack].size != bytes) return error.ImpossibleConstraint;
        if (mv.src == .stack and isSpillSlot(mfunc, mv.src.stack) and mfunc.frame_slots.items[mv.src.stack].size < bytes) return error.ImpossibleConstraint;

        switch (mv.dst) {
            .reg => |dr| switch (mv.src) {
                .reg => |sr| {
                    if (mir.Reg.eql(dr, sr)) continue;
                    const id = try mfunc.createInst(.{ .op = .copy }, &.{
                        .{ .kind = .{ .reg = dr }, .role = .def, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .reg = sr }, .role = .use, .constraint = .{ .any_in_class = rc } },
                    });
                    try out_insts.append(mfunc.allocator, id);
                },
                .stack => |slot| {
                    res.reload_count += 1;
                    const id = try mfunc.createInst(.{ .op = .spill_reload }, &.{
                        .{ .kind = .{ .reg = dr }, .role = .def, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .frame_slot = slot }, .role = .use, .constraint = .{ .any_in_class = rc } },
                    });
                    try out_insts.append(mfunc.allocator, id);
                },
                .imm => return error.ImpossibleConstraint,
            },
            .stack => |dst_slot| switch (mv.src) {
                .reg => |sr| {
                    res.store_count += 1;
                    const id = try mfunc.createInst(.{ .op = .spill_store, .has_side_effects = true }, &.{
                        .{ .kind = .{ .reg = sr }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .frame_slot = dst_slot }, .role = .use, .constraint = .{ .any_in_class = rc } },
                    });
                    try out_insts.append(mfunc.allocator, id);
                },
                .stack => |src_slot| {
                    if (dst_slot == src_slot) continue;
                    res.reload_count += 1;
                    const reload_id = try mfunc.createInst(.{ .op = .spill_reload }, &.{
                        .{ .kind = .{ .reg = .{ .preg = scratch0 } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .frame_slot = src_slot }, .role = .use, .constraint = .{ .any_in_class = rc } },
                    });
                    try out_insts.append(mfunc.allocator, reload_id);

                    res.store_count += 1;
                    const store_id = try mfunc.createInst(.{ .op = .spill_store, .has_side_effects = true }, &.{
                        .{ .kind = .{ .reg = .{ .preg = scratch0 } }, .role = .use, .constraint = .{ .any_in_class = rc } },
                        .{ .kind = .{ .frame_slot = dst_slot }, .role = .use, .constraint = .{ .any_in_class = rc } },
                    });
                    try out_insts.append(mfunc.allocator, store_id);
                },
                .imm => return error.ImpossibleConstraint,
            },
            .imm => return error.ImpossibleConstraint,
        }
    }
}

fn emitSingleMove(
    ri: *const RegInfo,
    mfunc: *mir.MFunction,
    out_insts: *std.ArrayList(mir.MInstId),
    dst: parallel_copy.MoveLoc,
    src: parallel_copy.MoveLoc,
    class: mir.RegClass,
    res: *RegAllocResult,
) !void {
    const one = [_]parallel_copy.SeqMove{.{ .dst = dst, .src = src, .class = class }};
    try emitSeqMoves(ri, mfunc, out_insts, &one, res);
}

/// The results of an instruction go from the registers it leaves them in to where they live. One may
/// live where another one is left.
fn emitPostDefs(
    allocator: std.mem.Allocator,
    ri: *const RegInfo,
    mfunc: *mir.MFunction,
    out_insts: *std.ArrayList(mir.MInstId),
    moves: []const parallel_copy.ParallelMove,
    res: *RegAllocResult,
) !void {
    const clash = for (moves, 0..) |a, i| {
        if (for (moves[i + 1 ..]) |b| {
            if (parallel_copy.MoveLoc.eql(a.dst, b.src)) break true;
        } else false) break true;
    } else false;
    if (!clash) {
        for (moves) |m| try emitSingleMove(ri, mfunc, out_insts, m.dst, m.src, m.class, res);
        return;
    }
    for ([_]abi.RegBank{ .gpr, .fp }) |bank| {
        var own: std.ArrayList(parallel_copy.ParallelMove) = .empty;
        defer own.deinit(allocator);
        for (moves) |m| if ((bankOf(canonicalMoveClass(m.class)) == .gpr) == (bank == .gpr)) try own.append(allocator, m);
        // A result that is spilled may have been left in a scratch register.
        const scratches = if (bank == .gpr) ri.gpr_scratch[0..ri.n_gpr_scratch] else ri.fp_scratch[0..ri.n_fp_scratch];
        const temp = for (scratches) |t| {
            const loc: parallel_copy.MoveLoc = .{ .reg = .{ .preg = t } };
            if (for (own.items) |m| {
                if (parallel_copy.MoveLoc.eql(m.src, loc)) break false;
            } else true) break t;
        } else try moveTemp(ri, bank, own.items);
        const seq = try parallel_copy.resolveParallelMoves(allocator, own.items, .{ .reg = .{ .preg = temp } });
        defer allocator.free(seq);
        try emitSeqMoves(ri, mfunc, out_insts, seq, res);
    }
}

/// Performs fast linear-scan register allocation over `mfunc`, inserting spills, reloads,
/// and cycle-safe ABI/call/return parallel-copy moves, then verifies allocated MIR invariants.
pub fn allocateLinearScan(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    mfunc: *mir.MFunction,
) RegAllocError!RegAllocResult {
    return allocateWithStrategy(allocator, target, mfunc, .linear_scan);
}

/// Allocates virtual registers using either fast linear scan (O0/O1) or bounded priority/backtracking
/// with safe linear-scan fallback (O2 scalar subset), then inserts reloads/spills and verifies MIR.
pub fn allocateWithStrategy(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    mfunc: *mir.MFunction,
    strategy: AllocStrategy,
) RegAllocError!RegAllocResult {
    return allocateWithRegs(allocator, target, RegInfo.forTarget(target), mfunc, strategy);
}

/// `allocateWithStrategy` over an explicit register file. With fewer than three reserved GPRs it may
/// fail with `ScratchExhausted`; `mfunc` is then partly rewritten and must be selected again.
pub fn allocateWithRegs(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    regs: RegInfo,
    mfunc: *mir.MFunction,
    strategy: AllocStrategy,
) RegAllocError!RegAllocResult {
    var ri = regs;
    const cost_model = cost_mod.TargetCostModel.forTarget(target);

    mir.verifyMir(mfunc, .{}) catch return error.MirVerifyFailed;

    var has_block_params = false;
    for (mfunc.blocks.items) |*blk| {
        if (blk.params.items.len > 0) {
            has_block_params = true;
            break;
        }
    }
    if (has_block_params) {
        try parallel_copy.lowerBlockParams(mfunc);
    }

    const n_blocks = mfunc.blocks.items.len;
    const n_vregs = mfunc.vregs.items.len;

    // 1. Assign linear program points per block in `block_order` and record call clobbers.
    const blk_start = try allocator.alloc(u32, n_blocks);
    defer allocator.free(blk_start);
    const blk_end = try allocator.alloc(u32, n_blocks);
    defer allocator.free(blk_end);
    @memset(blk_start, 0);
    @memset(blk_end, 0);

    var calls: std.ArrayList(CallSite) = .empty;
    defer calls.deinit(allocator);
    var entry_fixed_uses: std.ArrayList(EntryFixedUse) = .empty;
    defer entry_fixed_uses.deinit(allocator);

    var cur_pos: u32 = 0;
    for (mfunc.block_order.items, 0..) |bid, order_idx| {
        const b_idx = bid.toIndex().?;
        const blk = &mfunc.blocks.items[b_idx];
        blk_start[b_idx] = cur_pos;
        for (blk.insts.items) |inst_id| {
            const inst = mfunc.insts.items[inst_id.toIndex().?];
            if (order_idx == 0) {
                for (mfunc.instOperands(inst_id)) |op| {
                    if (op.role == .use and op.kind == .reg and op.kind.reg == .preg) {
                        const preg = op.kind.reg.preg;
                        if (preg.bank == .gpr and preg.index < 31) {
                            try entry_fixed_uses.append(allocator, .{
                                .pos = cur_pos,
                                .bank = .gpr,
                                .reg_idx = @intCast(preg.index),
                            });
                        } else if (preg.bank == .fp and preg.index < 32) {
                            try entry_fixed_uses.append(allocator, .{
                                .pos = cur_pos,
                                .bank = .fp,
                                .reg_idx = @intCast(preg.index),
                            });
                        }
                    }
                }
            }
            if (inst.is_call or inst.clobber_gpr_mask != 0 or inst.clobber_fp_mask != 0) {
                try calls.append(allocator, .{
                    .pos = cur_pos,
                    .clobber_gpr_mask = inst.clobber_gpr_mask,
                    .clobber_fp_mask = inst.clobber_fp_mask,
                    .is_call = inst.is_call,
                });
            }
            cur_pos += 2;
        }
        blk_end[b_idx] = if (cur_pos > blk_start[b_idx]) cur_pos - 1 else blk_start[b_idx];
    }

    // 2. Build flat CSR CFG predecessors and sparse liveness (skipping single-block acyclic functions).
    const single_block_acyclic = (n_blocks == 1 and mfunc.blocks.items[0].succ_edges.items.len == 0);
    var preds: PredCsr = .empty();
    defer preds.deinit(allocator);

    const many_blocks = !single_block_acyclic and n_vregs > 0;
    if (!single_block_acyclic) {
        const p_off = try allocator.alloc(u32, n_blocks + 1);
        errdefer allocator.free(p_off);
        @memset(p_off, 0);
        for (mfunc.block_order.items) |bid| {
            const b_idx = bid.toIndex().?;
            for (mfunc.blocks.items[b_idx].succ_edges.items) |edge| {
                p_off[edge.target.toIndex().? + 1] += 1;
            }
        }
        for (1..n_blocks + 1) |i| p_off[i] += p_off[i - 1];
        const p_items = try allocator.alloc(u32, p_off[n_blocks]);
        errdefer allocator.free(p_items);
        const fill = try allocator.alloc(u32, n_blocks);
        defer allocator.free(fill);
        @memcpy(fill, p_off[0..n_blocks]);
        for (mfunc.block_order.items) |bid| {
            const b_idx: u32 = @intCast(bid.toIndex().?);
            for (mfunc.blocks.items[b_idx].succ_edges.items) |edge| {
                const t = edge.target.toIndex().?;
                p_items[fill[t]] = b_idx;
                fill[t] += 1;
            }
        }
        preds = .{ .offsets = p_off, .items = p_items };
    }

    // 3. Build conservative linear live intervals + fixed hints + call interference.
    const intervals = try allocator.alloc(LiveInterval, n_vregs);
    defer allocator.free(intervals);
    for (0..n_vregs) |v_idx| {
        intervals[v_idx] = .{
            .vreg_idx = @intCast(v_idx),
            .class = mfunc.vregs.items[v_idx],
        };
    }

    // Estimate loop weights per block from MIR backward control edges.
    const blk_order_pos = try allocator.alloc(u32, n_blocks);
    defer allocator.free(blk_order_pos);
    @memset(blk_order_pos, 0);
    for (mfunc.block_order.items, 0..) |bid, ord_idx| {
        blk_order_pos[bid.toIndex().?] = @intCast(ord_idx);
    }
    const blk_loop_weight = try allocator.alloc(u32, n_blocks);
    defer allocator.free(blk_loop_weight);
    @memset(blk_loop_weight, 1);
    // How far back edges into each position reach; a sweep joins them.
    const loop_end = try allocator.alloc(u32, n_blocks);
    defer allocator.free(loop_end);
    @memset(loop_end, 0);
    for (mfunc.block_order.items, 0..) |bid, ord_idx| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        if (blk.forward_split) continue;
        for (blk.succ_edges.items) |edge| {
            const s_ord = blk_order_pos[edge.target.toIndex().?];
            if (s_ord <= ord_idx) loop_end[s_ord] = @max(loop_end[s_ord], @as(u32, @intCast(ord_idx)) + 1);
        }
    }
    var in_loop_to: u32 = 0;
    for (mfunc.block_order.items, 0..) |bid, ord_idx| {
        in_loop_to = @max(in_loop_to, loop_end[ord_idx]);
        if (ord_idx < in_loop_to) blk_loop_weight[bid.toIndex().?] = cost_model.loop_weight_factor;
    }

    var liveness: Liveness = if (many_blocks) try Liveness.compute(allocator, mfunc, preds, .{ .layout = blk_order_pos, .start = blk_start, .end = blk_end, .weight = blk_loop_weight }, intervals, strategy == .priority_backtracking) else .{};
    defer liveness.deinit(allocator);

    for (mfunc.block_order.items) |bid| {
        const b_idx = bid.toIndex().?;
        const b_s = blk_start[b_idx];
        const bw = blk_loop_weight[b_idx];

        const insts = mfunc.blocks.items[b_idx].insts.items;
        var pos = b_s;
        for (insts) |inst_id| {
            const m_inst = mfunc.insts.items[inst_id.toIndex().?];
            const ops = mfunc.instOperands(inst_id);
            if (m_inst.op == .copy and ops.len == 2 and
                ops[0].role == .def and ops[0].kind == .reg and ops[0].kind.reg == .vreg and
                ops[1].role == .use and ops[1].kind == .reg and ops[1].kind.reg == .preg)
            {
                const dst_idx = ops[0].kind.reg.vreg.toIndex().?;
                if (intervals[dst_idx].fixed_hint == null) {
                    intervals[dst_idx].fixed_hint = ops[1].kind.reg.preg;
                }
            }
            for (ops, 0..) |op, op_idx| {
                if (op.kind != .reg or op.kind.reg != .vreg) continue;
                const v_idx = op.kind.reg.vreg.toIndex().?;
                intervals[v_idx].use_count +|= 1;
                intervals[v_idx].loop_weight = @max(intervals[v_idx].loop_weight, bw);
                if (op.constraint == .fixed and intervals[v_idx].fixed_hint == null) {
                    intervals[v_idx].fixed_hint = op.constraint.fixed;
                }
                const pt: u32 = switch (op.role) {
                    .use, .early_clobber_def, .tied_def_use => pos,
                    .def => pos + 1,
                };
                intervals[v_idx].addRange(pt, pt);
                if (op.role == .tied_def_use or (op_idx != 0 and op_idx == m_inst.late_src)) {
                    intervals[v_idx].addRange(pos + 1, pos + 1);
                }
                // An early-clobber result is written during the instruction and still holds the
                // value after it, even when unused: it occupies both points.
                if (op.role == .early_clobber_def) {
                    intervals[v_idx].addRange(pos, pos + 1);
                }
            }
            pos += 2;
        }
    }

    // 3b. Exact live segments (M05P/P2.3), one backward walk per block: a value is live from each
    // definition point to its last use (or the block end when live-out); a dead definition still
    // occupies its own point. Only the backtracking allocator uses them; linear scan keeps hulls.
    var seg_buf: std.ArrayList([3]u32) = .empty;
    defer seg_buf.deinit(allocator);
    var segs_flat: []const [2]u32 = &.{};
    defer if (segs_flat.len > 0) allocator.free(segs_flat);
    if (strategy == .priority_backtracking and many_blocks) {
        const pend = try allocator.alloc(u32, n_vregs);
        defer allocator.free(pend);
        const none = std.math.maxInt(u32);
        @memset(pend, none);
        var open: std.ArrayList(u32) = .empty;
        defer open.deinit(allocator);
        // Only values live into some block can have gaps inside their hull; block-local values
        // keep the hull, which is exact for them.
        const visited = try allocator.alloc(u32, n_vregs);
        defer allocator.free(visited);
        @memset(visited, none);
        try seg_buf.appendSlice(allocator, liveness.through.items);
        for (mfunc.block_order.items) |bid| {
            const b_idx = bid.toIndex().?;
            const b_s = blk_start[b_idx];
            const b_e = blk_end[b_idx];
            open.clearRetainingCapacity();
            const insts = mfunc.blocks.items[b_idx].insts.items;
            var k = insts.len;
            while (k > 0) {
                k -= 1;
                const pos = b_s + 2 * @as(u32, @intCast(k));
                const ops = mfunc.instOperands(insts[k]);
                for (ops) |op| {
                    if (op.kind != .reg or op.kind.reg != .vreg) continue;
                    const v: u32 = @intCast(op.kind.reg.vreg.toIndex().?);
                    if (!liveness.crossesBlock(v) or visited[v] == b_idx) continue;
                    visited[v] = @intCast(b_idx);
                    if (!liveness.live_out.isSet(b_idx, v)) continue;
                    pend[v] = b_e;
                    try open.append(allocator, v);
                }
                for (ops) |op| {
                    if (op.kind != .reg or op.kind.reg != .vreg) continue;
                    const v: u32 = @intCast(op.kind.reg.vreg.toIndex().?);
                    if (!liveness.crossesBlock(v)) continue;
                    const d: u32 = switch (op.role) {
                        .def => pos + 1,
                        .early_clobber_def => pos,
                        else => continue,
                    };
                    const e = if (pend[v] != none) pend[v] else pos + 1;
                    try seg_buf.append(allocator, .{ v, d, @max(d, e) });
                    pend[v] = none;
                }
                const late = mfunc.insts.items[insts[k].toIndex().?].late_src;
                for (ops, 0..) |op, op_idx| {
                    if (op.kind != .reg or op.kind.reg != .vreg) continue;
                    const v: u32 = @intCast(op.kind.reg.vreg.toIndex().?);
                    if (!liveness.crossesBlock(v)) continue;
                    const is_late = op_idx != 0 and op_idx == late;
                    const pt: u32 = switch (op.role) {
                        .use => if (is_late) pos + 1 else pos,
                        .tied_def_use => pos + 1,
                        else => continue,
                    };
                    if (pend[v] == none) {
                        pend[v] = pt;
                        try open.append(allocator, v);
                    } else if (op.role == .tied_def_use or is_late) {
                        pend[v] = @max(pend[v], pt);
                    }
                }
            }
            for (open.items) |v| {
                if (pend[v] == none) continue;
                try seg_buf.append(allocator, .{ v, b_s, pend[v] });
                pend[v] = none;
            }
        }
        // Bucket by vreg (counting sort).
        const off = try allocator.alloc(u32, n_vregs + 1);
        defer allocator.free(off);
        @memset(off, 0);
        for (seg_buf.items) |sg| off[sg[0] + 1] += 1;
        for (1..n_vregs + 1) |v| off[v] += off[v - 1];
        const flat = try allocator.alloc([2]u32, seg_buf.items.len);
        errdefer allocator.free(flat);
        {
            const fill = try allocator.alloc(u32, n_vregs);
            defer allocator.free(fill);
            @memcpy(fill, off[0..n_vregs]);
            for (seg_buf.items) |sg| {
                flat[fill[sg[0]]] = .{ sg[1], sg[2] };
                fill[sg[0]] += 1;
            }
        }
        var n: usize = 0;
        for (0..n_vregs) |v| {
            const bucket = flat[off[v]..off[v + 1]];
            if (bucket.len == 0) continue;
            std.mem.sort([2]u32, bucket, {}, struct {
                fn f(_: void, x: [2]u32, y: [2]u32) bool {
                    return x[0] < y[0];
                }
            }.f);
            // Merge into the compacted prefix; `n <= off[v]` so the write never passes the read.
            const first = n;
            for (bucket) |sg| {
                if (n > first and sg[0] <= flat[n - 1][1] + 1) {
                    flat[n - 1][1] = @max(flat[n - 1][1], sg[1]);
                } else {
                    flat[n] = sg;
                    n += 1;
                }
            }
            const iv = &intervals[v];
            // The segments must stay inside the hull the rest of the allocator reasons about.
            if (!iv.has_range or flat[first][0] < iv.start or flat[n - 1][1] > iv.end) return error.MirVerifyFailed;
            iv.segs = flat[first..n];
        }
        segs_flat = flat;
    }

    var holes: std.ArrayList(HoleClobber) = .empty;
    defer holes.deinit(allocator);
    for (intervals) |*iv| {
        if (!iv.has_range) continue;
        const len: u64 = @max(@as(u64, 1), iv.end - iv.start + 1);
        const raw_w: u64 = @as(u64, iv.use_count) * @as(u64, iv.loop_weight) * @as(u64, cost_model.spill_cost);
        iv.spill_cost = @max(@as(u64, 1), (raw_w * 64) / len);
        const bank = bankOf(iv.class);
        // Both conditions below need `start <= c.pos < end`; `calls` is in increasing `pos` order
        // (built in block order), so start at the first site at or after `start` (M05P/P2.3).
        var c_lo: usize = 0;
        var c_hi: usize = calls.items.len;
        while (c_lo < c_hi) {
            const mid = c_lo + (c_hi - c_lo) / 2;
            if (calls.items[mid].pos < iv.start) c_lo = mid + 1 else c_hi = mid;
        }
        var seg: usize = 0;
        var hole: HoleClobber = .{ .vreg_idx = iv.vreg_idx };
        for (calls.items[c_lo..]) |c| {
            if (c.pos >= iv.end) break;
            // P6.R3: a call in a hole of the live range (it ends another path, such as a call in tail
            // position) finds nothing of this value to destroy. A segment that starts at the call
            // counts: the value may enter the block there.
            if (c.is_call and iv.segs.len > 0) {
                while (iv.segs[seg][1] <= c.pos) seg += 1; // the last segment ends at `iv.end` > c.pos
                if (iv.segs[seg][0] > c.pos) {
                    hole.mask |= if (bank == .gpr) c.clobber_gpr_mask else if (iv.class == .vec128 or iv.class == .vec256) 0xffff_ffff else c.clobber_fp_mask;
                    continue;
                }
            }
            // Non-call clobbers (fixed-register instructions) also exclude the instruction's own
            // early-clobber results; inputs whose last use is the instruction may still sit there.
            if (!c.is_call and iv.start <= c.pos and iv.end > c.pos) {
                iv.clobber_mask |= if (bank == .gpr) c.clobber_gpr_mask else c.clobber_fp_mask;
                continue;
            }
            // A range that starts at the call holds a value the block enters with (a result starts one
            // point later): the call is the first instruction of a block placed before its predecessors.
            if (iv.start <= c.pos and iv.end > c.pos) {
                iv.crosses_call = true;
                // Only lower 64 bits (d8..d15) are callee-saved in AAPCS64; 128-bit vec128 is fully
                // call-clobbered there, and Win64 preserves only the low 128 bits of xmm6-15 (vec256).
                iv.clobber_mask |= if (bank == .gpr)
                    c.clobber_gpr_mask
                else if (iv.class == .vec128 or iv.class == .vec256)
                    0xffff_ffff
                else
                    c.clobber_fp_mask;
            }
        }
        if (hole.mask != 0) try holes.append(allocator, hole);
        // Prevent any interval allocated before a pending entry-ABI physical register read from clobbering it.
        for (entry_fixed_uses.items) |efu| {
            if (efu.bank == bank and iv.start < efu.pos) {
                iv.clobber_mask |= (@as(u32, 1) << efu.reg_idx);
            }
        }
    }

    // Move/tie affinity is bank-independent: built once per function, shared by both banks.
    var aff = try Affinity.build(allocator, mfunc, intervals.len);
    defer aff.deinit(allocator);
    // A value whose copies do live across such a call stays out of its registers as well: in
    // different registers the copy would remain, often on the back edge of a loop.
    for (holes.items) |*h| {
        const bank = bankOf(intervals[h.vreg_idx].class);
        h.keep = for (aff.of(h.vreg_idx)) |other| {
            const o = &intervals[other];
            if (o.has_range and bankOf(o.class) == bank and (o.clobber_mask & h.mask) != 0) break true;
        } else false;
    }
    for (holes.items) |h| if (h.keep) {
        intervals[h.vreg_idx].clobber_mask |= h.mask;
        intervals[h.vreg_idx].crosses_call = true;
    };

    // P6.R3: values in front of a delayed prologue stay out of the registers it saves.
    for (mfunc.early_vregs.items) |v| {
        const iv = &intervals[v.toIndex().?];
        iv.clobber_mask |= if (bankOf(iv.class) == .gpr) ri.callee_gpr else ri.callee_fp;
    }

    // 4. Register allocation per register bank (GPR & FP).
    const locs = try allocator.alloc(?AllocLocation, n_vregs);
    defer allocator.free(locs);
    @memset(locs, null);

    var res: RegAllocResult = .{ .strategy_used = strategy };
    // M05P/P2.2: Identify rematerializable constants, addresses, and zero vec128 splats for O2+.
    var remat_table: ?remat.RematTable = null;
    defer if (remat_table) |*rt| rt.deinit();
    if (strategy == .priority_backtracking and (n_vregs > 8 or calls.items.len > 0)) {
        const rt = try remat.analyze(allocator, target, mfunc, intervals);
        if (rt.count > 0) {
            for (intervals) |*iv| {
                if (!iv.has_range) continue;
                if (rt.get(iv.vreg_idx) != null) {
                    iv.spill_cost = @max(@as(u64, 1), iv.spill_cost / 2);
                }
            }
        }
        remat_table = rt;
    }
    const rt_ptr: ?*const remat.RematTable = if (remat_table) |*rt| rt else null;

    switch (strategy) {
        .linear_scan => {
            try scanBank(allocator, &ri, mfunc, intervals, .gpr, locs, &res, &aff);
            try scanBank(allocator, &ri, mfunc, intervals, .fp, locs, &res, &aff);
        },
        .priority_backtracking => {
            const reserved = ri;
            const lend = ri.lendsScratch();
            var gpr_ok = true;
            var fp_ok = true;
            // P6.R8: registers are kept for spills only in functions that spill.
            const gpr_lent = lend and try scanBankBacktracking(allocator, &reserved.withoutScratch(.gpr), mfunc, intervals, .gpr, locs, &res, &aff, rt_ptr, true);
            if (!gpr_lent) gpr_ok = try scanBankBacktracking(allocator, &reserved, mfunc, intervals, .gpr, locs, &res, &aff, rt_ptr, false);
            const fp_lent = lend and try scanBankBacktracking(allocator, &reserved.withoutScratch(.fp), mfunc, intervals, .fp, locs, &res, &aff, rt_ptr, true);
            if (!fp_lent) {
                const remats = res.remat_count;
                fp_ok = try scanBankBacktracking(allocator, &reserved, mfunc, intervals, .fp, locs, &res, &aff, rt_ptr, false);
                if (gpr_lent) {
                    if (res.remat_count > remats) {
                        // Making an FP constant again goes through a general-purpose scratch.
                        for (intervals) |*iv| {
                            if (iv.has_range and bankOf(iv.class) == .gpr) locs[iv.vreg_idx] = null;
                        }
                        gpr_ok = try scanBankBacktracking(allocator, &reserved, mfunc, intervals, .gpr, locs, &res, &aff, rt_ptr, false);
                    } else ri = reserved.withoutScratch(.gpr);
                }
            } else {
                if (gpr_lent) ri = ri.withoutScratch(.gpr);
                ri = ri.withoutScratch(.fp);
            }
            if (!gpr_ok or !fp_ok) res.strategy_used = .linear_scan;
        },
    }
    countMoves(mfunc, locs, &res);

    // M05P/P2.1: Loop-boundary spill promotion and call-free live-range splitting for O2+.
    var split_plan: ?split.SplitPlan = null;
    defer if (split_plan) |*p| p.deinit();
    if (strategy == .priority_backtracking and res.spill_slot_count > 0) {
        liveness.defs.sort();
        const p = try split.plan(
            allocator,
            target,
            &ri,
            mfunc,
            blk_start,
            blk_end,
            preds,
            liveness.defs,
            liveness.live_in,
            liveness.live_out,
            intervals,
            calls.items,
            entry_fixed_uses.items,
            locs,
        );
        res.used_callee_saved_gpr_mask |= p.used_callee_saved_gpr_mask;
        res.used_callee_saved_fp_mask |= p.used_callee_saved_fp_mask;
        split_plan = p;
    }
    if (remat_table) |*rt| {
        if (res.remat_count > 0) try rt.buildDefSkipMap();
    }
    const sp_ptr: ?*const split.SplitPlan = if (split_plan) |*p| p else null;

    for (locs) |loc_opt| {
        const loc = loc_opt orelse continue;
        if (loc == .reg) {
            const p = loc.reg;
            switch (p.bank) {
                .gpr => if (ri.isCalleeSaved(.gpr, p.index)) {
                    res.used_callee_saved_gpr_mask |= (@as(u32, 1) << @intCast(p.index));
                },
                .fp => if (ri.isCalleeSaved(.fp, p.index)) {
                    res.used_callee_saved_fp_mask |= (@as(u32, 1) << @intCast(p.index));
                },
                .flags => {},
            }
        }
    }

    // 5. Rewrite all blocks, inserting reloads, spill stores, and cycle-safe ABI parallel copies.
    var new_insts: std.ArrayList(mir.MInstId) = .empty;
    defer new_insts.deinit(allocator);
    var saved_ops: std.ArrayList(mir.MOperand) = .empty;
    defer saved_ops.deinit(allocator);
    var gpr_moves: std.ArrayList(parallel_copy.ParallelMove) = .empty;
    defer gpr_moves.deinit(allocator);
    var fp_moves: std.ArrayList(parallel_copy.ParallelMove) = .empty;
    defer fp_moves.deinit(allocator);
    var post_inst_ops: std.ArrayList(mir.MOperand) = .empty;
    defer post_inst_ops.deinit(allocator);
    var pre_fixed_moves: std.ArrayList(struct { dst: abi.PReg, src: parallel_copy.MoveLoc, class: mir.RegClass }) = .empty;
    defer pre_fixed_moves.deinit(allocator);
    var post_def_moves: std.ArrayList(parallel_copy.ParallelMove) = .empty;
    defer post_def_moves.deinit(allocator);
    const PostSeqRemat = struct { dst: abi.PReg, entry: remat.RematEntry };
    var post_seq_remats: std.ArrayList(PostSeqRemat) = .empty;
    defer post_seq_remats.deinit(allocator);

    for (mfunc.block_order.items) |bid| {
        const b_idx = bid.toIndex().?;
        const orig_len = mfunc.blocks.items[b_idx].insts.items.len;
        const orig_ids = try allocator.dupe(mir.MInstId, mfunc.blocks.items[b_idx].insts.items[0..orig_len]);
        defer allocator.free(orig_ids);

        new_insts.clearRetainingCapacity();
        if (orig_ids.len > 0) mfunc.madeFor(orig_ids[0]);

        if (sp_ptr) |sp| {
            for (sp.entry_moves[b_idx].items) |mv| {
                const dst: parallel_copy.MoveLoc = if (mv.is_store) .{ .stack = mv.slot } else .{ .reg = .{ .preg = mv.reg } };
                const src: parallel_copy.MoveLoc = if (mv.is_store) .{ .reg = .{ .preg = mv.reg } } else .{ .stack = mv.slot };
                try emitSingleMove(&ri, mfunc, &new_insts, dst, src, mv.class, &res);
            }
        }

        for (orig_ids, 0..) |inst_id, inst_i| {
            mfunc.madeFor(inst_id);
            const pos = blk_start[b_idx] + 2 * @as(u32, @intCast(inst_i));
            if (sp_ptr) |sp| {
                if (inst_i + 1 == orig_ids.len) {
                    // Emit stores before reloads so back-to-back loops on the same slot stay coherent.
                    for (sp.pre_term_moves[b_idx].items) |mv| {
                        if (!mv.is_store) continue;
                        try emitSingleMove(&ri, mfunc, &new_insts, .{ .stack = mv.slot }, .{ .reg = .{ .preg = mv.reg } }, mv.class, &res);
                    }
                    for (sp.pre_term_moves[b_idx].items) |mv| {
                        if (mv.is_store) continue;
                        try emitSingleMove(&ri, mfunc, &new_insts, .{ .reg = .{ .preg = mv.reg } }, .{ .stack = mv.slot }, mv.class, &res);
                    }
                }
                for (sp.reloadsAt(b_idx, pos)) |mv| {
                    try emitSingleMove(&ri, mfunc, &new_insts, .{ .reg = .{ .preg = mv.reg } }, .{ .stack = mv.slot }, mv.class, &res);
                }
            }
            // M05P/P2.2: Skip defining instructions of rematerialized vregs (re-emitted at uses).
            if (rt_ptr) |rt| {
                if (rt.vregDefinedBy(inst_id)) |rv| {
                    if (locs[rv] != null and locs[rv].? == .remat) continue;
                }
            }

            const inst = mfunc.insts.items[inst_id.toIndex().?];
            const orig_ops = mfunc.instOperands(inst_id);
            saved_ops.clearRetainingCapacity();
            try saved_ops.appendSlice(allocator, orig_ops);
            const ops = saved_ops.items;

            switch (inst.op) {
                .copy => copy: {
                    if (ops[1].kind == .reg and ops[1].kind.reg == .vreg) {
                        const sv_idx: u32 = @intCast(ops[1].kind.reg.vreg.toIndex().?);
                        if (locs[sv_idx] != null and locs[sv_idx].? == .remat) {
                            const entry = rt_ptr.?.get(sv_idx).?;
                            const dst_info = try regOperandToMoveLocAt(sp_ptr, b_idx, pos, ops[0].kind.reg, locs, mfunc);
                            switch (dst_info.ml) {
                                .reg => |dr| try remat.emitRemat(&ri, mfunc, target, &new_insts, entry, dr.preg),
                                .stack => |slot| {
                                    const s0 = if (bankOf(entry.class) == .gpr) ri.gpr_scratch[0] else ri.fp_scratch[0];
                                    try remat.emitRemat(&ri, mfunc, target, &new_insts, entry, s0);
                                    // As wide as the slot: `entry` may be the 32-bit value that a `zext` copies.
                                    try emitSingleMove(&ri, mfunc, &new_insts, .{ .stack = slot }, .{ .reg = .{ .preg = s0 } }, dst_info.class, &res);
                                },
                                .imm => return error.ImpossibleConstraint,
                            }
                            break :copy; // the stores of a split segment follow below
                        }
                    }
                    const dst_info = try regOperandToMoveLocAt(sp_ptr, b_idx, pos, ops[0].kind.reg, locs, mfunc);
                    const src_info = try regOperandToMoveLocAt(sp_ptr, b_idx, pos, ops[1].kind.reg, locs, mfunc);
                    // A widening copy is the `zext` of a value whose upper half is known to be zero in its
                    // register: a spilled result needs all 8 bytes, a spilled source has only 4.
                    if (ops[0].kind.reg == .vreg and ops[1].kind.reg == .vreg and
                        dst_info.class == .gpr64 and src_info.class == .gpr32 and dst_info.ml == .stack)
                    {
                        var from = src_info.ml;
                        if (from == .stack) {
                            from = .{ .reg = .{ .preg = ri.gpr_scratch[0] } };
                            try emitSingleMove(&ri, mfunc, &new_insts, from, src_info.ml, .gpr32, &res);
                        }
                        try emitSingleMove(&ri, mfunc, &new_insts, dst_info.ml, from, .gpr64, &res);
                        break :copy;
                    }
                    // A fixed physical register has no class of its own: size the move by the vreg side
                    // (an entry `i32` parameter copied into a spilled gpr32 slot must store 4 bytes,
                    // a vector parameter all 16). Between two vregs the narrower class wins: a
                    // truncating gpr64 -> gpr32 copy into a spilled 4-byte slot must not store 8 bytes
                    // over the neighbouring slot, and a 4-byte slot must not be read as 8.
                    const cls = if (ops[1].kind.reg != .vreg)
                        dst_info.class
                    else if (ops[0].kind.reg != .vreg)
                        src_info.class
                    else if (spillSizeAndAlign(dst_info.class).size < spillSizeAndAlign(src_info.class).size)
                        dst_info.class
                    else
                        src_info.class;
                    try emitSingleMove(&ri, mfunc, &new_insts, dst_info.ml, src_info.ml, cls, &res);
                },

                .call => {
                    gpr_moves.clearRetainingCapacity();
                    fp_moves.clearRetainingCapacity();
                    post_def_moves.clearRetainingCapacity();
                    post_seq_remats.clearRetainingCapacity();

                    if (ops.len > 0 and ops[0].kind == .reg) {
                        const remat_fn: ?remat.RematEntry = if (ops[0].kind.reg == .vreg) blk: {
                            const fv: u32 = @intCast(ops[0].kind.reg.vreg.toIndex().?);
                            break :blk if (locs[fv] != null and locs[fv].? == .remat) rt_ptr.?.get(fv).? else null;
                        } else null;
                        if (remat_fn) |entry| {
                            try post_seq_remats.append(allocator, .{ .dst = ri.gpr_scratch[1], .entry = entry });
                        } else {
                            const fn_info = try regOperandToMoveLocAt(sp_ptr, b_idx, pos, ops[0].kind.reg, locs, mfunc);
                            try gpr_moves.append(allocator, .{
                                .dst = .{ .reg = .{ .preg = ri.gpr_scratch[1] } },
                                .src = fn_info.ml,
                                .class = .gpr64,
                            });
                        }
                        ops[0] = .{
                            .kind = .{ .reg = .{ .preg = ri.gpr_scratch[1] } },
                            .role = .use,
                            .constraint = .{ .fixed = ri.gpr_scratch[1] },
                        };
                    }

                    for (ops) |*op| {
                        if (op.kind != .reg) continue;
                        if (op.constraint != .fixed) continue;
                        const fp_reg = op.constraint.fixed;
                        if (op.role == .use) {
                            const remat_arg: ?remat.RematEntry = if (op.kind.reg == .vreg) blk: {
                                const av: u32 = @intCast(op.kind.reg.vreg.toIndex().?);
                                break :blk if (locs[av] != null and locs[av].? == .remat) rt_ptr.?.get(av).? else null;
                            } else null;
                            if (remat_arg) |entry| {
                                try post_seq_remats.append(allocator, .{ .dst = fp_reg, .entry = entry });
                            } else {
                                const arg_info = try regOperandToMoveLocAt(sp_ptr, b_idx, pos, op.kind.reg, locs, mfunc);
                                const mv: parallel_copy.ParallelMove = .{
                                    .dst = .{ .reg = .{ .preg = fp_reg } },
                                    .src = arg_info.ml,
                                    .class = arg_info.class,
                                };
                                if (fp_reg.bank == .fp) {
                                    try fp_moves.append(allocator, mv);
                                } else {
                                    try gpr_moves.append(allocator, mv);
                                }
                            }
                            op.kind = .{ .reg = .{ .preg = fp_reg } };
                        } else if (op.role == .def) {
                            const res_info = try regOperandToMoveLocAt(sp_ptr, b_idx, pos, op.kind.reg, locs, mfunc);
                            try post_def_moves.append(allocator, .{
                                .dst = res_info.ml,
                                .src = .{ .reg = .{ .preg = fp_reg } },
                                .class = res_info.class,
                            });
                            op.kind = .{ .reg = .{ .preg = fp_reg } };
                        }
                    }

                    const gpr_seq = try parallel_copy.resolveParallelMoves(allocator, gpr_moves.items, .{ .reg = .{ .preg = try moveTemp(&ri, .gpr, gpr_moves.items) } });
                    defer allocator.free(gpr_seq);
                    try emitSeqMoves(&ri, mfunc, &new_insts, gpr_seq, &res);

                    const fp_seq = try parallel_copy.resolveParallelMoves(allocator, fp_moves.items, .{ .reg = .{ .preg = try moveTemp(&ri, .fp, fp_moves.items) } });
                    defer allocator.free(fp_seq);
                    try emitSeqMoves(&ri, mfunc, &new_insts, fp_seq, &res);

                    // Emit FP remats before GPR remats so gpr_scratch[0] is free for const_fp/fconst.
                    for (post_seq_remats.items) |pr| {
                        if (remat.RematTable.clobbersGprScratch0(pr.entry)) try remat.emitRemat(&ri, mfunc, target, &new_insts, pr.entry, pr.dst);
                    }
                    for (post_seq_remats.items) |pr| {
                        if (!remat.RematTable.clobbersGprScratch0(pr.entry)) try remat.emitRemat(&ri, mfunc, target, &new_insts, pr.entry, pr.dst);
                    }

                    const new_call_id = try mfunc.createInst(inst, ops);
                    try new_insts.append(allocator, new_call_id);

                    try emitPostDefs(allocator, &ri, mfunc, &new_insts, post_def_moves.items, &res);
                },

                .ret => {
                    gpr_moves.clearRetainingCapacity();
                    fp_moves.clearRetainingCapacity();
                    post_seq_remats.clearRetainingCapacity();

                    for (ops) |*op| {
                        if (op.kind != .reg or op.constraint != .fixed) continue;
                        const fp_reg = op.constraint.fixed;
                        const remat_ret: ?remat.RematEntry = if (op.kind.reg == .vreg) blk: {
                            const rv: u32 = @intCast(op.kind.reg.vreg.toIndex().?);
                            break :blk if (locs[rv] != null and locs[rv].? == .remat) rt_ptr.?.get(rv).? else null;
                        } else null;
                        if (remat_ret) |entry| {
                            try post_seq_remats.append(allocator, .{ .dst = fp_reg, .entry = entry });
                        } else {
                            const info = try regOperandToMoveLocAt(sp_ptr, b_idx, pos, op.kind.reg, locs, mfunc);
                            const mv: parallel_copy.ParallelMove = .{
                                .dst = .{ .reg = .{ .preg = fp_reg } },
                                .src = info.ml,
                                .class = info.class,
                            };
                            if (fp_reg.bank == .fp) {
                                try fp_moves.append(allocator, mv);
                            } else {
                                try gpr_moves.append(allocator, mv);
                            }
                        }
                        op.kind = .{ .reg = .{ .preg = fp_reg } };
                    }

                    const gpr_seq = try parallel_copy.resolveParallelMoves(allocator, gpr_moves.items, .{ .reg = .{ .preg = try moveTemp(&ri, .gpr, gpr_moves.items) } });
                    defer allocator.free(gpr_seq);
                    try emitSeqMoves(&ri, mfunc, &new_insts, gpr_seq, &res);

                    const fp_seq = try parallel_copy.resolveParallelMoves(allocator, fp_moves.items, .{ .reg = .{ .preg = try moveTemp(&ri, .fp, fp_moves.items) } });
                    defer allocator.free(fp_seq);
                    try emitSeqMoves(&ri, mfunc, &new_insts, fp_seq, &res);

                    for (post_seq_remats.items) |pr| {
                        if (remat.RematTable.clobbersGprScratch0(pr.entry)) try remat.emitRemat(&ri, mfunc, target, &new_insts, pr.entry, pr.dst);
                    }
                    for (post_seq_remats.items) |pr| {
                        if (!remat.RematTable.clobbersGprScratch0(pr.entry)) try remat.emitRemat(&ri, mfunc, target, &new_insts, pr.entry, pr.dst);
                    }

                    const new_ret_id = try mfunc.createInst(inst, ops);
                    try new_insts.append(mfunc.allocator, new_ret_id);
                },

                else => {
                    var next_gpr_scratch: usize = 0;
                    var next_fp_scratch: usize = 0;
                    var reloaded_vregs: [8]mir.VReg = @splat(mir.VReg.invalid);
                    var reloaded_pregs: [8]abi.PReg = undefined;
                    var reloaded_count: usize = 0;

                    pre_fixed_moves.clearRetainingCapacity();
                    post_def_moves.clearRetainingCapacity();

                    // Pass 1a: resolve FP/vec remats FIRST so gpr_scratch[0] is free for const_fp/fconst.
                    if (rt_ptr) |rt| {
                        for (ops) |*op| {
                            if (op.role != .use) continue;
                            if (op.kind != .reg or op.kind.reg != .vreg) continue;
                            const vr = op.kind.reg.vreg;
                            const v_idx: u32 = @intCast(vr.toIndex().?);
                            if (locs[v_idx] == null or locs[v_idx].? != .remat) continue;
                            const entry = rt.get(v_idx).?;
                            if (!remat.RematTable.clobbersGprScratch0(entry)) continue;
                            if (op.constraint == .fixed) {
                                try remat.emitRemat(&ri, mfunc, target, &new_insts, entry, op.constraint.fixed);
                                op.kind = .{ .reg = .{ .preg = op.constraint.fixed } };
                                continue;
                            }
                            var existing: ?abi.PReg = null;
                            for (0..reloaded_count) |rli| {
                                if (mir.VReg.eql(reloaded_vregs[rli], vr)) {
                                    existing = reloaded_pregs[rli];
                                    break;
                                }
                            }
                            const scratch = existing orelse blk: {
                                if (next_fp_scratch >= ri.n_fp_scratch) return error.ScratchExhausted;
                                const r = ri.fp_scratch[next_fp_scratch];
                                next_fp_scratch += 1;
                                try remat.emitRemat(&ri, mfunc, target, &new_insts, entry, r);
                                if (reloaded_count < reloaded_vregs.len) {
                                    reloaded_vregs[reloaded_count] = vr;
                                    reloaded_pregs[reloaded_count] = r;
                                    reloaded_count += 1;
                                }
                                break :blk r;
                            };
                            op.kind = .{ .reg = .{ .preg = scratch } };
                        }
                    }

                    // Pass 1b: resolve remaining uses (GPR remats, regs, stacks) and tied_def_use inputs.
                    for (ops) |*op| {
                        if (op.role != .use and op.role != .tied_def_use) continue;
                        if (op.kind != .reg or op.kind.reg != .vreg) continue;
                        const vr = op.kind.reg.vreg;
                        const v_idx: u32 = @intCast(vr.toIndex().?);
                        const loc = effectiveLoc(sp_ptr, b_idx, pos, v_idx, locs) orelse return error.ImpossibleConstraint;
                        const rc = canonicalMoveClass(mfunc.vregs.items[v_idx]);

                        if (op.constraint == .fixed) {
                            const fp_reg = op.constraint.fixed;
                            if (loc == .remat) {
                                try remat.emitRemat(&ri, mfunc, target, &new_insts, rt_ptr.?.get(v_idx).?, fp_reg);
                            } else {
                                try emitSingleMove(&ri, mfunc, &new_insts, .{ .reg = .{ .preg = fp_reg } }, locToMoveLoc(loc), rc, &res);
                            }
                            op.kind = .{ .reg = .{ .preg = fp_reg } };
                            if (op.role == .tied_def_use and (loc != .reg or !abi.PReg.eql(loc.reg, fp_reg))) {
                                try post_def_moves.append(allocator, .{ .dst = locToMoveLoc(loc), .src = .{ .reg = .{ .preg = fp_reg } }, .class = rc });
                            }
                            continue;
                        }

                        switch (loc) {
                            .reg => |pr| {
                                op.kind = .{ .reg = .{ .preg = pr } };
                            },
                            .remat => {
                                const entry = rt_ptr.?.get(v_idx).?;
                                var existing: ?abi.PReg = null;
                                for (0..reloaded_count) |rli| {
                                    if (mir.VReg.eql(reloaded_vregs[rli], vr)) {
                                        existing = reloaded_pregs[rli];
                                        break;
                                    }
                                }
                                const scratch = existing orelse blk: {
                                    const s = if (bankOf(entry.class) == .gpr) blk2: {
                                        if (next_gpr_scratch >= ri.gprScratch().len) return error.ScratchExhausted;
                                        const r = ri.gpr_scratch[next_gpr_scratch];
                                        next_gpr_scratch += 1;
                                        break :blk2 r;
                                    } else blk2: {
                                        if (next_fp_scratch >= ri.n_fp_scratch) return error.ScratchExhausted;
                                        const r = ri.fp_scratch[next_fp_scratch];
                                        next_fp_scratch += 1;
                                        break :blk2 r;
                                    };
                                    try remat.emitRemat(&ri, mfunc, target, &new_insts, entry, s);
                                    if (reloaded_count < reloaded_vregs.len) {
                                        reloaded_vregs[reloaded_count] = vr;
                                        reloaded_pregs[reloaded_count] = s;
                                        reloaded_count += 1;
                                    }
                                    break :blk s;
                                };
                                op.kind = .{ .reg = .{ .preg = scratch } };
                            },
                            .stack => |slot| {
                                var existing: ?abi.PReg = null;
                                for (0..reloaded_count) |rli| {
                                    if (mir.VReg.eql(reloaded_vregs[rli], vr)) {
                                        existing = reloaded_pregs[rli];
                                        break;
                                    }
                                }
                                const scratch = existing orelse blk: {
                                    const s = if (bankOf(rc) == .gpr) blk2: {
                                        if (next_gpr_scratch >= ri.gprScratch().len) return error.ScratchExhausted;
                                        const r = ri.gpr_scratch[next_gpr_scratch];
                                        next_gpr_scratch += 1;
                                        break :blk2 r;
                                    } else blk2: {
                                        if (next_fp_scratch >= ri.n_fp_scratch) return error.ScratchExhausted;
                                        const r = ri.fp_scratch[next_fp_scratch];
                                        next_fp_scratch += 1;
                                        break :blk2 r;
                                    };
                                    res.reload_count += 1;
                                    const reload_id = try mfunc.createInst(.{ .op = .spill_reload }, &.{
                                        .{ .kind = .{ .reg = .{ .preg = s } }, .role = .def, .constraint = .{ .any_in_class = rc } },
                                        .{ .kind = .{ .frame_slot = slot }, .role = .use, .constraint = .{ .any_in_class = rc } },
                                    });
                                    try new_insts.append(allocator, reload_id);
                                    if (reloaded_count < reloaded_vregs.len) {
                                        reloaded_vregs[reloaded_count] = vr;
                                        reloaded_pregs[reloaded_count] = s;
                                        reloaded_count += 1;
                                    }
                                    break :blk s;
                                };
                                op.kind = .{ .reg = .{ .preg = scratch } };
                                if (op.role == .tied_def_use) {
                                    try post_def_moves.append(allocator, .{ .dst = locToMoveLoc(loc), .src = .{ .reg = .{ .preg = scratch } }, .class = rc });
                                }
                            },
                        }
                    }

                    // Second pass: resolve defs and early_clobber_defs.
                    // A plain def may reuse the scratch of an input. An early-clobber def may use neither that nor
                    // the scratch of a plain def: both results can be live (P6.R14, sum and carry).
                    var plain_gpr: usize = 0;
                    var plain_fp: usize = 0;
                    for (ops) |op| {
                        if (op.role != .def or op.constraint != .any_in_class or op.kind != .reg or op.kind.reg != .vreg) continue;
                        const v_idx: u32 = @intCast(op.kind.reg.vreg.toIndex().?);
                        const loc = effectiveLoc(sp_ptr, b_idx, pos, v_idx, locs) orelse return error.ImpossibleConstraint;
                        if (loc != .stack) continue;
                        if (bankOf(canonicalMoveClass(mfunc.vregs.items[v_idx])) == .gpr) plain_gpr += 1 else plain_fp += 1;
                    }
                    var def_gpr_scratch: usize = @max(next_gpr_scratch, plain_gpr);
                    var def_fp_scratch: usize = @max(next_fp_scratch, plain_fp);
                    var normal_def_gpr_idx: usize = 0;
                    var normal_def_fp_idx: usize = 0;
                    for (ops) |*op| {
                        if (op.role != .def and op.role != .early_clobber_def) continue;
                        if (op.kind != .reg or op.kind.reg != .vreg) continue;
                        const vr = op.kind.reg.vreg;
                        const v_idx: u32 = @intCast(vr.toIndex().?);
                        const loc = effectiveLoc(sp_ptr, b_idx, pos, v_idx, locs) orelse return error.ImpossibleConstraint;
                        const rc = canonicalMoveClass(mfunc.vregs.items[v_idx]);

                        switch (op.constraint) {
                            .fixed => |fp_reg| {
                                op.kind = .{ .reg = .{ .preg = fp_reg } };
                                try post_def_moves.append(allocator, .{
                                    .dst = locToMoveLoc(loc),
                                    .src = .{ .reg = .{ .preg = fp_reg } },
                                    .class = rc,
                                });
                            },
                            .tied_to => |tied_idx| {
                                if (tied_idx >= ops.len or ops[tied_idx].kind != .reg or ops[tied_idx].kind.reg != .preg) {
                                    return error.ImpossibleConstraint;
                                }
                                const tp = ops[tied_idx].kind.reg.preg;
                                op.kind = .{ .reg = .{ .preg = tp } };
                                try post_def_moves.append(allocator, .{
                                    .dst = locToMoveLoc(loc),
                                    .src = .{ .reg = .{ .preg = tp } },
                                    .class = rc,
                                });
                            },
                            .any_in_class => switch (loc) {
                                .reg => |pr| {
                                    op.kind = .{ .reg = .{ .preg = pr } };
                                },
                                .remat => unreachable,
                                .stack => |slot| {
                                    const scratch = if (op.role == .def and inst.late_src == 0) blk: {
                                        if (bankOf(rc) == .gpr) {
                                            if (normal_def_gpr_idx >= ri.gprScratch().len) return error.ScratchExhausted;
                                            const r = ri.gpr_scratch[normal_def_gpr_idx];
                                            normal_def_gpr_idx += 1;
                                            break :blk r;
                                        } else {
                                            if (normal_def_fp_idx >= ri.n_fp_scratch) return error.ScratchExhausted;
                                            const r = ri.fp_scratch[normal_def_fp_idx];
                                            normal_def_fp_idx += 1;
                                            break :blk r;
                                        }
                                    } else blk: {
                                        // early_clobber_def must not overlap any input reload scratch!
                                        if (bankOf(rc) == .gpr) {
                                            if (def_gpr_scratch >= ri.gprScratch().len) return error.ScratchExhausted;
                                            const r = ri.gpr_scratch[def_gpr_scratch];
                                            def_gpr_scratch += 1;
                                            break :blk r;
                                        } else {
                                            if (def_fp_scratch >= ri.n_fp_scratch) return error.ScratchExhausted;
                                            const r = ri.fp_scratch[def_fp_scratch];
                                            def_fp_scratch += 1;
                                            break :blk r;
                                        }
                                    };
                                    op.kind = .{ .reg = .{ .preg = scratch } };
                                    try post_def_moves.append(allocator, .{
                                        .dst = .{ .stack = slot },
                                        .src = .{ .reg = .{ .preg = scratch } },
                                        .class = rc,
                                    });
                                },
                            },
                        }
                    }

                    const new_id = try mfunc.createInst(inst, ops);
                    try new_insts.append(allocator, new_id);

                    try emitPostDefs(allocator, &ri, mfunc, &new_insts, post_def_moves.items, &res);
                },
            }

            if (sp_ptr) |sp| {
                for (sp.storesAt(b_idx, pos)) |mv| {
                    try emitSingleMove(&ri, mfunc, &new_insts, .{ .stack = mv.slot }, .{ .reg = .{ .preg = mv.reg } }, mv.class, &res);
                }
            }
        }

        mfunc.blocks.items[b_idx].insts.clearRetainingCapacity();
        try mfunc.blocks.items[b_idx].insts.appendSlice(allocator, new_insts.items);
    }

    res.regs = ri;
    if (std.debug.runtime_safety and !try reloadsAreStored(allocator, mfunc)) return error.MirVerifyFailed;
    mir.verifyMir(mfunc, .{
        .require_no_block_params = true,
        .require_allocated = true,
        .target_abi = target.abi,
    }) catch return error.MirVerifyFailed;

    return res;
}

/// Checked builds only: whether every spill slot is written on all paths before it is reloaded.
fn reloadsAreStored(allocator: std.mem.Allocator, mfunc: *const mir.MFunction) error{OutOfMemory}!bool {
    const n = mfunc.blocks.items.len;
    const words = mfunc.frame_slots.items.len / 64 + 1;
    // One row of slots per block: written on every path to its end. Starts as "all", shrinks.
    const out = try allocator.alloc(u64, n * words);
    defer allocator.free(out);
    const in = try allocator.alloc(u64, n * words);
    defer allocator.free(in);
    @memset(out, std.math.maxInt(u64));
    const cur = try allocator.alloc(u64, words);
    defer allocator.free(cur);
    var last = false;
    while (true) {
        @memset(in, std.math.maxInt(u64));
        for (mfunc.block_order.items) |bid| {
            const b = bid.toIndex().?;
            for (mfunc.blocks.items[b].succ_edges.items) |e| {
                for (in[e.target.toIndex().? * words ..][0..words], out[b * words ..][0..words]) |*i, o| i.* &= o;
            }
        }
        var changed = false;
        for (mfunc.block_order.items, 0..) |bid, k| {
            const b = bid.toIndex().?;
            if (k == 0) @memset(cur, 0) else @memcpy(cur, in[b * words ..][0..words]);
            for (mfunc.blocks.items[b].insts.items) |iid| {
                const op = mfunc.insts.items[iid.toIndex().?].op;
                if (op != .spill_store and op != .spill_reload) continue;
                for (mfunc.instOperands(iid)) |o| {
                    if (o.kind != .frame_slot) continue;
                    const bit = @as(u64, 1) << @intCast(o.kind.frame_slot % 64);
                    const w = &cur[o.kind.frame_slot / 64];
                    if (op == .spill_store) w.* |= bit else if (last and w.* & bit == 0) return false;
                }
            }
            if (std.mem.eql(u64, cur, out[b * words ..][0..words])) continue;
            @memcpy(out[b * words ..][0..words], cur);
            changed = true;
        }
        if (last) return true;
        last = !changed;
    }
}

test "a copy of a rematerialized constant into a split segment keeps the store of its slot" {
    // Found by a random test (seed 422): the third store read a slot nothing had written.
    const aot = @import("../codegen/aot.zig");
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const pipeline = @import("../opt/pipeline.zig");
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @lost_store
        \\func @wd_3(%a: ptr, %d: ptr, %n: isize) -> i64 [cc(c), export] {
        \\entry:
        \\    %o0 = add %n, 0
        \\    %p0 = ptrindex.i64 %a, %o0
        \\    %v1 = load.i64 %p0 [align(8)]
        \\    %o1 = add %n, 1
        \\    %p1 = ptrindex.i64 %a, %o1
        \\    %v2 = load.i64 %p1 [align(8)]
        \\    %o2 = add %n, 2
        \\    %p2 = ptrindex.i64 %a, %o2
        \\    %v3 = load.i64 %p2 [align(8)]
        \\    %o3 = add %n, 3
        \\    %p3 = ptrindex.i64 %a, %o3
        \\    %v4 = load.i64 %p3 [align(8)]
        \\    %v5 = zext.i128 %v1
        \\    %v6 = sext.i128 %v4
        \\    %v7 = shl %v6, 64
        \\    %v8 = sext.i128 %v4
        \\    %v9 = udiv %v7, 9223372036854775783
        \\    %v10 = xor %v5, %v5
        \\    %v11 = xor %v7, %v8
        \\    %v12 = zext.i128 %v4
        \\    %v13 = shl %v12, 64
        \\    %v14 = zext.i128 %v4
        \\    %v15 = or %v13, %v14
        \\    %v16 = icmp.ult %v11, %v10
        \\    %v17 = booltoint.i64 %v16
        \\    %v18 = mul %v14, %v14
        \\    %v19 = shl %v13, 64
        \\    %v20 = udiv %v18, 641
        \\    %v21 = lshr %v14, 64
        \\    %v22 = trunc.i64 %v21
        \\    %v23 = zext.i128 %v22
        \\    %v24 = lshr %v18, 64
        \\    %v25 = trunc.i64 %v24
        \\    %v26 = zext.i128 %v25
        \\    %v27 = mul %v26, %v9
        \\    %v28 = mul %v23, %v5
        \\    %v29 = mul %v28, %v24
        \\    %v30 = icmp.eq %v24, %v10
        \\    %v31 = select %v30, %v13, %v24
        \\    %q0 = ptrindex.i128 %d, 0
        \\    store %q0, %v28 [align(8)]
        \\    %q1 = ptrindex.i128 %d, 1
        \\    store %q1, %v29 [align(8)]
        \\    %q2 = ptrindex.i128 %d, 2
        \\    store %q2, %v31 [align(8)]
        \\    %v32 = xor %v1, %v2
        \\    %v33 = xor %v32, %v3
        \\    %v34 = xor %v33, %v4
        \\    %v35 = xor %v34, %v17
        \\    %v36 = xor %v35, %v22
        \\    %v37 = xor %v36, %v25
        \\    ret %v37
        \\}
    ;
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    const target = target_mod.Target.x86_64_linux;
    _ = try pipeline.run(alloc, &mod, target, .o3, null);
    // `reloadsAreStored` fails the compilation when the store is missing.
    var img = try aot.compileModuleToImageWithOptions(alloc, target, .baselineFor(target), &mod, .{ .opt_level = 3 });
    defer img.deinit();
}

test "linear scan high gpr pressure (>30 live), fp pressure (>32 live), and x18 protection" {
    // 1. High GPR pressure: 30 simultaneous live values summed together.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();

        const b0 = try mf.createBlock();
        var vals: [30]mir.VReg = undefined;
        for (&vals, 0..) |*v, i| {
            v.* = try mf.newVReg(.gpr64);
            _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
                .{ .kind = .{ .reg = .{ .vreg = v.* } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                .{ .kind = .{ .imm_i64 = @intCast(i + 1) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            });
        }
        var acc = vals[0];
        for (vals[1..]) |v| {
            const nxt = try mf.newVReg(.gpr64);
            _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 2 }, &.{
                .{ .kind = .{ .reg = .{ .vreg = nxt } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                .{ .kind = .{ .reg = .{ .vreg = acc } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            });
            acc = nxt;
        }
        _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = acc } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
        });

        const res = try allocateLinearScan(std.testing.allocator, target_mod.Target.aarch64_macos, &mf);
        try std.testing.expect(res.spill_slot_count > 0);
        try std.testing.expect(res.store_count > 0);
        try std.testing.expect(res.reload_count > 0);
        try mir.verifyMir(&mf, .{ .require_no_block_params = true, .require_allocated = true, .target_abi = .apple_arm64 });
    }

    // 2. High FP pressure: 32 simultaneous live f64 values.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(1)));
        defer mf.deinit();

        const b0 = try mf.createBlock();
        var fvals: [32]mir.VReg = undefined;
        for (&fvals, 0..) |*v, i| {
            v.* = try mf.newVReg(.fp64);
            _ = try mf.appendInst(b0, .{ .op = .const_fp }, &.{
                .{ .kind = .{ .reg = .{ .vreg = v.* } }, .role = .def, .constraint = .{ .any_in_class = .fp64 } },
                .{ .kind = .{ .imm_u64 = @bitCast(@as(f64, @floatFromInt(i + 1))) }, .role = .use, .constraint = .{ .any_in_class = .fp64 } },
            });
        }
        var acc = fvals[0];
        for (fvals[1..]) |v| {
            const nxt = try mf.newVReg(.fp64);
            _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 42 }, &.{
                .{ .kind = .{ .reg = .{ .vreg = nxt } }, .role = .def, .constraint = .{ .any_in_class = .fp64 } },
                .{ .kind = .{ .reg = .{ .vreg = acc } }, .role = .use, .constraint = .{ .any_in_class = .fp64 } },
                .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .use, .constraint = .{ .any_in_class = .fp64 } },
            });
            acc = nxt;
        }
        _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = acc } }, .role = .use, .constraint = .{ .fixed = abi.PReg.fp(0) } },
        });

        const res = try allocateLinearScan(std.testing.allocator, target_mod.Target.aarch64_macos, &mf);
        try std.testing.expect(res.spill_slot_count > 0);
        try std.testing.expect(res.reload_count > 0);
        try mir.verifyMir(&mf, .{ .require_no_block_params = true, .require_allocated = true, .target_abi = .apple_arm64 });
    }
}

test "linear scan call preservation, parallel-copy swap cycle, indirect call, and 3-input spilled inst" {
    var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
    defer mf.deinit();

    const b_entry = try mf.createBlock();
    const b_loop = try mf.createBlock();
    const b_exit = try mf.createBlock();

    const pa = try mf.addBlockParam(b_loop, .gpr64);
    const pb = try mf.addBlockParam(b_loop, .gpr64);

    const init_a = try mf.newVReg(.gpr64);
    const init_b = try mf.newVReg(.gpr64);
    const fn_ptr = try mf.newVReg(.gpr64);
    const cond = try mf.newVReg(.gpr32);

    _ = try mf.appendInst(b_entry, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = init_a } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 10 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b_entry, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = init_b } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 20 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b_entry, .{ .op = .copy }, &.{
        .{ .kind = .{ .reg = .{ .vreg = fn_ptr } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
    });
    _ = try mf.appendInst(b_entry, .{ .op = .jump, .is_terminator = true }, &.{
        .{ .kind = .{ .block = b_loop }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    try mf.addEdge(b_entry, b_loop, &.{ init_a, init_b });

    // Inside loop: indirect call swapping arguments + crossing call with pa/pb, then backedge swapping pa and pb.
    const call_res = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b_loop, .{
        .op = .call,
        .clobber_gpr_mask = abi.caller_saved_gpr_mask,
        .clobber_fp_mask = abi.caller_saved_fp_mask,
        .clobbers_flags = true,
        .is_call = true,
        .has_side_effects = true,
    }, &.{
        .{ .kind = .{ .reg = .{ .vreg = fn_ptr } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = pb } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
        .{ .kind = .{ .reg = .{ .vreg = pa } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(1) } },
        .{ .kind = .{ .reg = .{ .vreg = call_res } }, .role = .def, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
    });
    _ = try mf.appendInst(b_loop, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = cond } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
        .{ .kind = .{ .imm_i64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
    });
    _ = try mf.appendInst(b_loop, .{ .op = .branch_cond, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = cond } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        .{ .kind = .{ .block = b_loop }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .block = b_exit }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    try mf.addEdge(b_loop, b_loop, &.{ pb, pa });
    try mf.addEdge(b_loop, b_exit, &.{});

    const sum = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b_exit, .{ .op = .target_op, .target_opcode = 2 }, &.{
        .{ .kind = .{ .reg = .{ .vreg = sum } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = pa } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = pb } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b_exit, .{ .op = .ret, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = sum } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
    });

    const res = try allocateLinearScan(std.testing.allocator, target_mod.Target.aarch64_macos, &mf);
    try std.testing.expect(res.used_callee_saved_gpr_mask != 0);
    try mir.verifyMir(&mf, .{ .require_no_block_params = true, .require_allocated = true, .target_abi = .apple_arm64 });
}

test "linear scan handles 3-input instruction when all 3 inputs and dst are spilled" {
    var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(2)));
    defer mf.deinit();

    const b0 = try mf.createBlock();
    var vals: [29]mir.VReg = undefined;
    for (&vals, 0..) |*v, i| {
        v.* = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
            .{ .kind = .{ .reg = .{ .vreg = v.* } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_i64 = @intCast(i) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
    }

    // All three earliest values (vals[0], vals[1], vals[2]) will have longest/spilled ranges or under pressure;
    // combine everything at the end including a 3-input msub64 (target_opcode=14) over the earliest 3 vregs.
    const tri = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 14 }, &.{
        .{ .kind = .{ .reg = .{ .vreg = tri } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = vals[0] } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = vals[1] } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = vals[2] } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });

    var acc = tri;
    for (vals[3..]) |v| {
        const nxt = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 2 }, &.{
            .{ .kind = .{ .reg = .{ .vreg = nxt } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .vreg = acc } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        acc = nxt;
    }
    _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = acc } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
    });

    const res = try allocateLinearScan(std.testing.allocator, target_mod.Target.aarch64_macos, &mf);
    try std.testing.expect(res.spill_slot_count > 0);
    try mir.verifyMir(&mf, .{ .require_no_block_params = true, .require_allocated = true, .target_abi = .apple_arm64 });
}

test "priority backtracking keeps high-density loop vregs in registers while spilling cold outer values" {
    var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(3)));
    defer mf.deinit();

    const b_entry = try mf.createBlock();
    const b_loop = try mf.createBlock();
    const b_exit = try mf.createBlock();

    // 32 cold outer vregs spanning entry -> exit under high pressure (exceeding 29 GPRs).
    var cold: [32]mir.VReg = undefined;
    for (&cold, 0..) |*cv, i| {
        cv.* = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b_entry, .{ .op = .target_op, .target_opcode = 2 }, &.{
            .{ .kind = .{ .reg = .{ .vreg = cv.* } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_i64 = @intCast(i + 1) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
    }
    _ = try mf.appendInst(b_entry, .{ .op = .jump, .is_terminator = true }, &.{
        .{ .kind = .{ .block = b_loop }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    try mf.blocks.items[b_entry.toIndex().?].succ_edges.append(mf.allocator, .{ .target = b_loop });

    // Hot loop vreg defined and used repeatedly inside `b_loop` (backedge b_loop -> b_loop).
    const hot = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b_loop, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = hot } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 7 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b_loop, .{ .op = .target_op, .target_opcode = 2 }, &.{
        .{ .kind = .{ .reg = .{ .vreg = hot } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = hot } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .vreg = cold[0] } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b_loop, .{ .op = .branch_cond, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = hot } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .block = b_loop }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .block = b_exit }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    try mf.blocks.items[b_loop.toIndex().?].succ_edges.append(mf.allocator, .{ .target = b_loop });
    try mf.blocks.items[b_loop.toIndex().?].succ_edges.append(mf.allocator, .{ .target = b_exit });

    var acc = cold[0];
    for (cold[1..]) |cv| {
        const nxt = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b_exit, .{ .op = .target_op, .target_opcode = 2 }, &.{
            .{ .kind = .{ .reg = .{ .vreg = nxt } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .vreg = acc } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .vreg = cv } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        acc = nxt;
    }
    _ = try mf.appendInst(b_exit, .{ .op = .ret, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = acc } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
    });

    const res = try allocateWithStrategy(std.testing.allocator, target_mod.Target.aarch64_macos, &mf, .priority_backtracking);
    try std.testing.expectEqual(AllocStrategy.priority_backtracking, res.strategy_used);
    try std.testing.expect(res.spill_slot_count > 0);
    try mir.verifyMir(&mf, .{ .require_no_block_params = true, .require_allocated = true, .target_abi = .apple_arm64 });
}

test "regalloc preserves incoming entry ABI PRegs before subsequent entry copies under both strategies" {
    for ([_]AllocStrategy{ .linear_scan, .priority_backtracking }) |strat| {
        var mf = mir.MFunction.init(std.testing.allocator, .invalid);
        defer mf.deinit();

        const b0 = try mf.createBlock();
        const p0 = try mf.newVReg(.gpr64);
        const p1 = try mf.newVReg(.gpr64);
        const p2 = try mf.newVReg(.gpr64);
        const sum0 = try mf.newVReg(.gpr64);
        const sum1 = try mf.newVReg(.gpr64);

        // Sequentially copy incoming ABI arguments x0, x1, x2 into virtual registers.
        _ = try mf.appendInst(b0, .{ .op = .copy }, &.{
            .{ .kind = .{ .reg = .{ .vreg = p0 } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
        });
        _ = try mf.appendInst(b0, .{ .op = .copy }, &.{
            .{ .kind = .{ .reg = .{ .vreg = p1 } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(1) } },
        });
        _ = try mf.appendInst(b0, .{ .op = .copy }, &.{
            .{ .kind = .{ .reg = .{ .vreg = p2 } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(2) } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(2) } },
        });
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 2 }, &.{
            .{ .kind = .{ .reg = .{ .vreg = sum0 } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .vreg = p0 } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .vreg = p1 } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 2 }, &.{
            .{ .kind = .{ .reg = .{ .vreg = sum1 } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .vreg = sum0 } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .vreg = p2 } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = sum1 } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
        });

        _ = try allocateWithStrategy(std.testing.allocator, target_mod.Target.aarch64_macos, &mf, strat);
        try mir.verifyMir(&mf, .{ .require_no_block_params = true, .require_allocated = true, .target_abi = .apple_arm64 });
        const b0_insts = mf.blocks.items[b0.toIndex().?].insts.items;
        // All 3 entry copies coalesce cleanly without clobbering incoming ABI registers: only add0, add1, ret remain.
        try std.testing.expectEqual(@as(usize, 3), b0_insts.len);
        const r0 = mf.instOperands(b0_insts[0])[1].kind.reg.preg;
        const r1 = mf.instOperands(b0_insts[0])[2].kind.reg.preg;
        const r2 = mf.instOperands(b0_insts[1])[2].kind.reg.preg;
        // Entry parameters x0, x1, x2 must remain distinct and match incoming ABI slots cleanly.
        try std.testing.expectEqual(@as(u8, 0), r0.index);
        try std.testing.expectEqual(@as(u8, 1), r1.index);
        try std.testing.expectEqual(@as(u8, 2), r2.index);
    }
}

test "entry copies from fixed ABI registers spill with the vreg's class, not a 64-bit default" {
    for ([_]AllocStrategy{ .linear_scan, .priority_backtracking }) |strat| {
        var mf = mir.MFunction.init(std.testing.allocator, .invalid);
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const p = try mf.newVReg(.gpr32);
        const v = try mf.newVReg(.vec128);
        const r = try mf.newVReg(.gpr32);
        _ = try mf.appendInst(b0, .{ .op = .copy }, &.{
            .{ .kind = .{ .reg = .{ .vreg = p } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(1) } },
        });
        _ = try mf.appendInst(b0, .{ .op = .copy }, &.{
            .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
            .{ .kind = .{ .reg = .{ .preg = abi.PReg.fp(0) } }, .role = .use, .constraint = .{ .fixed = abi.PReg.fp(0) } },
        });
        // Clobbers every register while p and v stay live: both must live in frame slots.
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 1, .clobber_gpr_mask = 0xffff_ffff, .clobber_fp_mask = 0xffff_ffff, .has_side_effects = true }, &.{});
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 2 }, &.{
            .{ .kind = .{ .reg = .{ .vreg = r } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
            .{ .kind = .{ .reg = .{ .vreg = p } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
            .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
        });
        _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = r } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
        });

        _ = try allocateWithStrategy(std.testing.allocator, target_mod.Target.x86_64_linux, &mf, strat);
        var seen_gpr32 = false;
        var seen_vec128 = false;
        for (mf.blocks.items[b0.toIndex().?].insts.items) |iid| {
            if (mf.insts.items[iid.toIndex().?].op != .spill_store) continue;
            const ops = mf.instOperands(iid);
            const rc = ops[0].constraint.any_in_class;
            const slot = mf.frame_slots.items[ops[1].kind.frame_slot];
            // The store never writes past its slot.
            const width: u32 = switch (rc) {
                .gpr32, .fp32 => 4,
                .gpr64, .fp64 => 8,
                .vec128 => 16,
                else => 32,
            };
            try std.testing.expect(width <= slot.size);
            if (rc == .gpr32) seen_gpr32 = true;
            if (rc == .vec128) seen_vec128 = true;
        }
        try std.testing.expect(seen_gpr32 and seen_vec128);
    }
}

test "H06 regression: a truncating gpr64 -> gpr32 copy into a spilled slot stores 4 bytes, never 8" {
    for ([_]target_mod.Target{ target_mod.Target.x86_64_linux, target_mod.Target.aarch64_macos }) |tgt| {
        for ([_]AllocStrategy{ .linear_scan, .priority_backtracking }) |strat| {
            var mf = mir.MFunction.init(std.testing.allocator, .invalid);
            defer mf.deinit();
            const b0 = try mf.createBlock();
            const wide = try mf.newVReg(.gpr64);
            const narrow = try mf.newVReg(.gpr32);
            const r = try mf.newVReg(.gpr32);
            _ = try mf.appendInst(b0, .{ .op = .copy }, &.{
                .{ .kind = .{ .reg = .{ .vreg = wide } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(1) } },
            });
            // vreg -> vreg truncation (HIR `trunc.i32` lowers to this copy).
            _ = try mf.appendInst(b0, .{ .op = .copy }, &.{
                .{ .kind = .{ .reg = .{ .vreg = narrow } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                .{ .kind = .{ .reg = .{ .vreg = wide } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            });
            _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 1, .clobber_gpr_mask = 0xffff_ffff, .clobber_fp_mask = 0xffff_ffff, .has_side_effects = true }, &.{});
            _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 2 }, &.{
                .{ .kind = .{ .reg = .{ .vreg = r } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
                .{ .kind = .{ .reg = .{ .vreg = narrow } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
                .{ .kind = .{ .reg = .{ .vreg = wide } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            });
            _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
                .{ .kind = .{ .reg = .{ .vreg = r } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
            });

            _ = try allocateWithStrategy(std.testing.allocator, tgt, &mf, strat);
            var narrow_stores: u32 = 0;
            for (mf.blocks.items[b0.toIndex().?].insts.items) |iid| {
                if (mf.insts.items[iid.toIndex().?].op != .spill_store) continue;
                const ops = mf.instOperands(iid);
                const rc = ops[0].constraint.any_in_class;
                const slot = mf.frame_slots.items[ops[1].kind.frame_slot];
                const width: u32 = switch (rc) {
                    .gpr32, .fp32 => 4,
                    .gpr64, .fp64 => 8,
                    .vec128 => 16,
                    else => 32,
                };
                try std.testing.expect(width <= slot.size);
                if (slot.size == 4) narrow_stores += 1;
            }
            try std.testing.expect(narrow_stores >= 1);
        }
    }
}

test "H07 backtracking allocation keeps ABI-hinted values in their registers and coalesces edge moves" {
    // p = x0, q = x1 live across a run of short, hot temporaries, then flow through a block
    // parameter into the return register: with long intervals first, hint reservation and edge
    // affinity, no move survives allocation.
    var mf = mir.MFunction.init(std.testing.allocator, .invalid);
    defer mf.deinit();
    const b0 = try mf.createBlock();
    const b1 = try mf.createBlock();
    const r = try mf.addBlockParam(b1, .gpr64);
    const p = try mf.newVReg(.gpr64);
    const q = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b0, .{ .op = .copy }, &.{
        .{ .kind = .{ .reg = .{ .vreg = p } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
    });
    _ = try mf.appendInst(b0, .{ .op = .copy }, &.{
        .{ .kind = .{ .reg = .{ .vreg = q } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(1) } },
    });
    var acc = p;
    for (0..6) |_| {
        const t = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 3 }, &.{
            .{ .kind = .{ .reg = .{ .vreg = t } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .vreg = acc } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .vreg = q } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 4, .has_side_effects = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = t } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        acc = p;
    }
    _ = try mf.appendInst(b0, .{ .op = .jump, .is_terminator = true }, &.{
        .{ .kind = .{ .block = b1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    try mf.addEdge(b0, b1, &.{p});
    _ = try mf.appendInst(b1, .{ .op = .ret, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = r } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
    });

    _ = try allocateWithStrategy(std.testing.allocator, target_mod.Target.aarch64_macos, &mf, .priority_backtracking);
    var copies: u32 = 0;
    for (mf.blocks.items) |blk| {
        for (blk.insts.items) |iid| {
            if (mf.insts.items[iid.toIndex().?].op == .copy) copies += 1;
        }
    }
    try std.testing.expectEqual(@as(u32, 0), copies);
}

test "P6.V2 a value leaves the register that another one could keep around the loop" {
    // b0: x = op; y = op x; jump b1(y)        b1(p): use p; c = op; d = op c; use c, d; branch b1(d), b2(c)
    // `p` and `c` never meet, so `c` may take the register of `p`; then `d` needs a copy to get there.
    const reg = struct {
        fn f(v: mir.VReg, role: mir.OperandRole) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = role, .constraint = .{ .any_in_class = .gpr64 } };
        }
    }.f;
    var copies: [2]u32 = .{ 0, 0 };
    for (&copies, [_]bool{ false, true }) |*n, leave| {
        var mf = mir.MFunction.init(std.testing.allocator, .invalid);
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const b1 = try mf.createBlock();
        const b2 = try mf.createBlock();
        const p = try mf.addBlockParam(b1, .gpr64);
        const q = try mf.addBlockParam(b2, .gpr64);
        var v: [4]mir.VReg = undefined;
        for (&v) |*x| x.* = try mf.newVReg(.gpr64);
        const op: mir.MInst = .{ .op = .target_op, .target_opcode = 3, .has_side_effects = true };
        for ([_]mir.MBlockId{ b0, b1 }, 0..) |b, k| {
            if (k == 1) _ = try mf.appendInst(b, op, &.{reg(p, .use)});
            _ = try mf.appendInst(b, op, &.{reg(v[2 * k], .def)});
            _ = try mf.appendInst(b, op, &.{ reg(v[2 * k + 1], .def), reg(v[2 * k], .use) });
            _ = try mf.appendInst(b, op, &.{ reg(v[2 * k], .use), reg(v[2 * k + 1], .use) });
        }
        const to = struct {
            fn f(b: mir.MBlockId) mir.MOperand {
                return .{ .kind = .{ .block = b }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
            }
        }.f;
        _ = try mf.appendInst(b0, .{ .op = .jump, .is_terminator = true }, &.{to(b1)});
        try mf.addEdge(b0, b1, &.{v[1]});
        _ = try mf.appendInst(b1, .{ .op = .branch_cond, .is_terminator = true }, &.{ reg(v[3], .use), to(b1), to(b2) });
        try mf.addEdge(b1, b1, &.{v[3]});
        try mf.addEdge(b1, b2, &.{v[2]});
        _ = try mf.appendInst(b2, op, &.{reg(q, .use)});
        _ = try mf.appendInst(b2, .{ .op = .ret, .is_terminator = true }, &.{});
        var ri = RegInfo.forTarget(target_mod.Target.aarch64_macos);
        ri.leave_wanted = leave;
        _ = try allocateWithRegs(std.testing.allocator, target_mod.Target.aarch64_macos, ri, &mf, .priority_backtracking);
        for (mf.blocks.items) |blk| for (blk.insts.items) |iid| {
            n.* += @intFromBool(mf.insts.items[iid.toIndex().?].op == .copy);
        };
    }
    try std.testing.expectEqual(0, copies[1]);
    try std.testing.expect(copies[0] > 0);
}

fn p23LoopFunc(mf: *mir.MFunction) !void {
    // b0: n = x0; z = 0; jump b1(z)
    // b1(i): t = op3 i (two-address tie to i); c = op5 t, n; branch c, b1(t), b2(t)
    // b2(r): ret r in x0
    // `i` is live into and out of b1 (the back edge redefines it), so its hull covers all of b1
    // and overlaps `t`; their exact segments do not.
    const b0 = try mf.createBlock();
    const b1 = try mf.createBlock();
    const b2 = try mf.createBlock();
    const i = try mf.addBlockParam(b1, .gpr64);
    const r = try mf.addBlockParam(b2, .gpr64);
    const n = try mf.newVReg(.gpr64);
    const z = try mf.newVReg(.gpr64);
    const t = try mf.newVReg(.gpr64);
    const c = try mf.newVReg(.gpr32);
    const any64: mir.OperandConstraint = .{ .any_in_class = .gpr64 };
    _ = try mf.appendInst(b0, .{ .op = .copy }, &.{
        .{ .kind = .{ .reg = .{ .vreg = n } }, .role = .def, .constraint = any64 },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
    });
    _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = z } }, .role = .def, .constraint = any64 },
        .{ .kind = .{ .imm_u64 = 0 }, .role = .use, .constraint = any64 },
    });
    _ = try mf.appendInst(b0, .{ .op = .jump, .is_terminator = true }, &.{
        .{ .kind = .{ .block = b1 }, .role = .use, .constraint = any64 },
    });
    try mf.addEdge(b0, b1, &.{z});
    _ = try mf.appendInst(b1, .{ .op = .target_op, .target_opcode = 3, .tie_src = 1 }, &.{
        .{ .kind = .{ .reg = .{ .vreg = t } }, .role = .def, .constraint = any64 },
        .{ .kind = .{ .reg = .{ .vreg = i } }, .role = .use, .constraint = any64 },
    });
    _ = try mf.appendInst(b1, .{ .op = .target_op, .target_opcode = 5 }, &.{
        .{ .kind = .{ .reg = .{ .vreg = c } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
        .{ .kind = .{ .reg = .{ .vreg = t } }, .role = .use, .constraint = any64 },
        .{ .kind = .{ .reg = .{ .vreg = n } }, .role = .use, .constraint = any64 },
    });
    _ = try mf.appendInst(b1, .{ .op = .branch_cond, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = c } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        .{ .kind = .{ .block = b1 }, .role = .use, .constraint = any64 },
        .{ .kind = .{ .block = b2 }, .role = .use, .constraint = any64 },
    });
    try mf.addEdge(b1, b1, &.{t});
    try mf.addEdge(b1, b2, &.{t});
    _ = try mf.appendInst(b2, .{ .op = .ret, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = r } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
    });
}

test "P2.3 exact live segments coalesce a loop counter with its increment; hull-based linear scan cannot" {
    var copies: [2]u32 = .{ 0, 0 };
    var results: [2]RegAllocResult = undefined;
    for ([_]AllocStrategy{ .priority_backtracking, .linear_scan }, 0..) |strategy, si| {
        var mf = mir.MFunction.init(std.testing.allocator, .invalid);
        defer mf.deinit();
        try p23LoopFunc(&mf);
        results[si] = try allocateWithStrategy(std.testing.allocator, target_mod.Target.x86_64_linux, &mf, strategy);
        for (mf.blocks.items) |blk| {
            for (blk.insts.items) |iid| {
                if (mf.insts.items[iid.toIndex().?].op == .copy) copies[si] += 1;
            }
        }
    }
    // Backtracking: the entry copy, the tie and the back-edge copy land in one register. The exit
    // copy `r <- t` stays: it sits before the branch, where `t` is still live into the back edge.
    try std.testing.expect(results[0].moves_left <= 1);
    try std.testing.expect(results[0].moves_coalesced >= 3);
    try std.testing.expectEqual(@as(u32, 0), results[0].spill_slot_count);
    // Linear scan keeps hulls, so `i` and `t` interfere and at least one move remains.
    try std.testing.expect(results[1].moves_left > results[0].moves_left);
    try std.testing.expect(copies[0] < copies[1]);
}

test "P2.3 segment interference: disjoint segments do not overlap, touching points do, block-local hulls fit in gaps" {
    const a: LiveInterval = .{ .vreg_idx = 0, .class = .gpr64, .start = 0, .end = 20, .has_range = true, .segs = &.{ .{ 0, 4 }, .{ 15, 20 } } };
    const b: LiveInterval = .{ .vreg_idx = 1, .class = .gpr64, .start = 5, .end = 14, .has_range = true, .segs = &.{.{ 5, 14 }} };
    const c: LiveInterval = .{ .vreg_idx = 2, .class = .gpr64, .start = 4, .end = 6, .has_range = true, .segs = &.{.{ 4, 6 }} };
    const h: LiveInterval = .{ .vreg_idx = 3, .class = .gpr64, .start = 6, .end = 7, .has_range = true };
    const g: LiveInterval = .{ .vreg_idx = 4, .class = .gpr64, .start = 3, .end = 16, .has_range = true };
    try std.testing.expect(!intervalsOverlap(&a, &b));
    try std.testing.expect(!intervalsOverlap(&b, &a));
    try std.testing.expect(intervalsOverlap(&a, &c));
    try std.testing.expect(intervalsOverlap(&b, &c));
    // A block-local interval (no segments) is one exact segment: it fits in a gap of `a`...
    try std.testing.expect(!intervalsOverlap(&a, &h));
    try std.testing.expect(!intervalsOverlap(&h, &a));
    try std.testing.expect(intervalsOverlap(&b, &h));
    // ...and one spanning the gap's edges, or two hull-only intervals that meet, interfere.
    try std.testing.expect(intervalsOverlap(&a, &g));
    try std.testing.expect(intervalsOverlap(&g, &h));
}

test "M05P/P2.4 cost-aware linear scan spill keeps hot interval and tie-breaks equal cost by furthest end" {
    const target = target_mod.Target.x86_64_linux;
    const ri = RegInfo.forTarget(target);

    // Case 1: Two active intervals (r12 cold total_cost=1*1 end=18, r13 hot total_cost=5*10 end=24);
    // incoming has total_cost=2*10 end=12. Evict the COLD one (r12), NOT the hot furthest-end one (r13)!
    {
        var two_ri = ri;
        two_ri.alloc_gpr = (@as(u32, 1) << 12) | (@as(u32, 1) << 13);
        two_ri.callee_gpr = two_ri.alloc_gpr;
        var mf = mir.MFunction.init(std.testing.allocator, .invalid);
        defer mf.deinit();
        _ = try mf.newVReg(.gpr64);
        _ = try mf.newVReg(.gpr64);
        _ = try mf.newVReg(.gpr64);
        const ivs = [_]LiveInterval{
            .{ .vreg_idx = 0, .class = .gpr64, .start = 0, .end = 18, .has_range = true, .use_count = 1, .loop_weight = 1 },
            .{ .vreg_idx = 1, .class = .gpr64, .start = 1, .end = 24, .has_range = true, .use_count = 5, .loop_weight = 10 },
            .{ .vreg_idx = 2, .class = .gpr64, .start = 2, .end = 12, .has_range = true, .use_count = 2, .loop_weight = 10 },
        };
        var locs = [_]?AllocLocation{ null, null, null };
        var res: RegAllocResult = .{};
        var aff: Affinity = .{ .offsets = &.{}, .items = &.{} };
        try scanBank(std.testing.allocator, &two_ri, &mf, &ivs, .gpr, &locs, &res, &aff);
        try std.testing.expect(locs[0].? == .stack);
        try std.testing.expect(locs[1].? == .reg);
        try std.testing.expect(locs[2].? == .reg);
    }

    // Restrict allocatable GPRs to 1 register (r12) for case 2.
    var one_ri = ri;
    one_ri.alloc_gpr = (@as(u32, 1) << 12);
    one_ri.callee_gpr = (@as(u32, 1) << 12);

    // Case 2: Active hot interval (total_cost=5*10, end=20) vs colder incoming (total_cost=1*5, start=2, end=12, len>2):
    // keep hot active interval and spill incoming.
    {
        var mf = mir.MFunction.init(std.testing.allocator, .invalid);
        defer mf.deinit();
        _ = try mf.newVReg(.gpr64);
        _ = try mf.newVReg(.gpr64);
        const ivs = [_]LiveInterval{
            .{ .vreg_idx = 0, .class = .gpr64, .start = 0, .end = 20, .has_range = true, .use_count = 5, .loop_weight = 10 },
            .{ .vreg_idx = 1, .class = .gpr64, .start = 2, .end = 12, .has_range = true, .use_count = 1, .loop_weight = 5 },
        };
        var locs = [_]?AllocLocation{ null, null };
        var res: RegAllocResult = .{};
        var aff: Affinity = .{ .offsets = &.{}, .items = &.{} };
        try scanBank(std.testing.allocator, &one_ri, &mf, &ivs, .gpr, &locs, &res, &aff);
        try std.testing.expect(locs[0].? == .reg);
        try std.testing.expect(locs[1].? == .stack);
    }

    // Case 3: Equal total_cost tie-breaks by furthest end (two active r12 end=16 vs r13 end=24; evict r13).
    {
        var two_ri = ri;
        two_ri.alloc_gpr = (@as(u32, 1) << 12) | (@as(u32, 1) << 13);
        two_ri.callee_gpr = two_ri.alloc_gpr;
        var mf = mir.MFunction.init(std.testing.allocator, .invalid);
        defer mf.deinit();
        _ = try mf.newVReg(.gpr64);
        _ = try mf.newVReg(.gpr64);
        _ = try mf.newVReg(.gpr64);
        const ivs = [_]LiveInterval{
            .{ .vreg_idx = 0, .class = .gpr64, .start = 0, .end = 16, .has_range = true, .use_count = 2, .loop_weight = 1 },
            .{ .vreg_idx = 1, .class = .gpr64, .start = 1, .end = 24, .has_range = true, .use_count = 2, .loop_weight = 1 },
            .{ .vreg_idx = 2, .class = .gpr64, .start = 2, .end = 10, .has_range = true, .use_count = 2, .loop_weight = 1 },
        };
        var locs = [_]?AllocLocation{ null, null, null };
        var res: RegAllocResult = .{};
        var aff: Affinity = .{ .offsets = &.{}, .items = &.{} };
        try scanBank(std.testing.allocator, &two_ri, &mf, &ivs, .gpr, &locs, &res, &aff);
        try std.testing.expect(locs[0].? == .reg);
        try std.testing.expect(locs[1].? == .stack);
        try std.testing.expect(locs[2].? == .reg);
    }
}

test "M05P/P2.4 BitMatrix multi-word (>64 vregs) liveness, def-kill, and single-block self-loop" {
    // 1. Single-block self-loop MUST NOT take the acyclic fast path: v0 is used before def on backedge.
    {
        var mf = mir.MFunction.init(std.testing.allocator, .invalid);
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const v_loop = try mf.newVReg(.gpr64);
        // Use v_loop across a call in the same block while looping back to b0.
        const v_use = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .copy }, &.{
            .{ .kind = .{ .reg = .{ .vreg = v_use } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .vreg = v_loop } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
            .{ .kind = .{ .reg = .{ .vreg = v_loop } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_i64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(b0, .{ .op = .branch_cond, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = v_use } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .block = b0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        try mf.addEdge(b0, b0, &.{});
        const res = try allocateWithStrategy(std.testing.allocator, target_mod.Target.x86_64_linux, &mf, .linear_scan);
        try std.testing.expectEqual(@as(u32, 0), res.spill_slot_count);
        // With correct liveness, v_loop is live across the loop edge AND defined before the branch;
        // if acyclic fast path mistakenly ran, v_loop would not interfere with v_use? Verify with 2 blocks + call!
    }

    // 2. Multi-word (>64 vregs): 70 vregs in block 0, v69 defined and NOT live-out, v68 live into block 1.
    // Mutating `out_w & ~def_row[w]` to `out_w` falsely propagates v68 into entry live_in even though b0 defines v68.
    {
        var mf = mir.MFunction.init(std.testing.allocator, .invalid);
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const b1 = try mf.createBlock();
        var vregs: [70]mir.VReg = undefined;
        for (&vregs) |*vr| vr.* = try mf.newVReg(.gpr64);

        // b0 defines all 70 vregs before a call; only v68 is used in b1 (so b0's def kills v68 before entry).
        _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
            .{ .kind = .{ .reg = .{ .vreg = vregs[0] } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_i64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(b0, .{ .op = .call, .is_call = true, .clobber_gpr_mask = 0x0cff }, &.{
            .{ .kind = .{ .reg = .{ .vreg = vregs[0] } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(7) } },
        });
        _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
            .{ .kind = .{ .reg = .{ .vreg = vregs[68] } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_i64 = 42 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(b0, .{ .op = .jump, .is_terminator = true }, &.{
            .{ .kind = .{ .block = b1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        try mf.addEdge(b0, b1, &.{});
        _ = try mf.appendInst(b1, .{ .op = .ret, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = vregs[68] } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
        });
        const res = try allocateWithStrategy(std.testing.allocator, target_mod.Target.x86_64_linux, &mf, .linear_scan);
        // If def-kill is broken, v68 appears live at b0 start (pos 0), crossing the call at pos 2,
        // forcing a callee-saved register instead of a caller-saved register!
        try std.testing.expectEqual(@as(u32, 0), res.used_callee_saved_gpr_mask);
        try std.testing.expectEqual(@as(u32, 0), res.spill_slot_count);
    }

    // 3. Single-block self-loop with a call between entry and def: v_loop crosses the call ONLY via the backedge!
    {
        var mf = mir.MFunction.init(std.testing.allocator, .invalid);
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const v_loop = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .nop }, &.{});
        _ = try mf.appendInst(b0, .{ .op = .call, .is_call = true, .clobber_gpr_mask = 0x0cff }, &.{
            .{ .kind = .{ .reg = .{ .vreg = v_loop } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(7) } },
        });
        _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
            .{ .kind = .{ .reg = .{ .vreg = v_loop } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_i64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        _ = try mf.appendInst(b0, .{ .op = .branch_cond, .is_terminator = true }, &.{
            .{ .kind = .{ .reg = .{ .vreg = v_loop } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .block = b0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        try mf.addEdge(b0, b0, &.{});
        const res = try allocateWithStrategy(std.testing.allocator, target_mod.Target.x86_64_linux, &mf, .linear_scan);
        // Backedge forces v_loop live-in at b0 start -> overlaps call -> must use a callee-saved GPR.
        try std.testing.expect(res.used_callee_saved_gpr_mask != 0);
    }
}

test "M05P/P2.4 bitmask pickFreeReg respects clobber_mask, fixed_hint, aff, and save-class preference" {
    const ri = RegInfo.forTarget(target_mod.Target.x86_64_linux);
    const aff: Affinity = .{ .offsets = &.{}, .items = &.{} };
    const locs = [_]?AllocLocation{null};

    // Caller-saved preferred when not crossing a call; callee-saved preferred when crossing a call.
    const iv_nocall: LiveInterval = .{ .vreg_idx = 0, .class = .gpr64, .start = 0, .end = 2, .has_range = true, .crosses_call = false };
    const r_caller = pickFreeReg(&ri, .gpr, &iv_nocall, 0, &aff, &locs).?;
    try std.testing.expect(!ri.isCalleeSaved(.gpr, r_caller));

    const iv_call: LiveInterval = .{ .vreg_idx = 0, .class = .gpr64, .start = 0, .end = 4, .has_range = true, .crosses_call = true };
    const r_callee = pickFreeReg(&ri, .gpr, &iv_call, 0, &aff, &locs).?;
    try std.testing.expect(ri.isCalleeSaved(.gpr, r_callee));

    // clobber_mask excludes the hinted register.
    const iv_clob: LiveInterval = .{
        .vreg_idx = 0,
        .class = .gpr64,
        .start = 0,
        .end = 4,
        .has_range = true,
        .clobber_mask = (@as(u32, 1) << 7),
        .fixed_hint = abi.PReg.gpr(7),
    };
    const r_unclob = pickFreeReg(&ri, .gpr, &iv_clob, 0, &aff, &locs).?;
    try std.testing.expect(r_unclob != 7);
}

test "P6.R13 regalloc: a call that starts a block placed before its predecessor keeps the values the block enters with" {
    const alloc = std.testing.allocator;
    const reg = struct {
        fn op(v: mir.VReg, role: mir.OperandRole) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = role, .constraint = .{ .any_in_class = .gpr64 } };
        }
    }.op;
    const to = struct {
        fn op(b: mir.MBlockId) mir.MOperand {
            return .{ .kind = .{ .block = b }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
        }
    }.op;
    // Order b0, b1, b2; b0 -> b2 -> b1. b2 defines v, b1 calls and then uses it.
    for ([_]AllocStrategy{ .linear_scan, .priority_backtracking }) |strategy| {
        var mf = mir.MFunction.init(alloc, .invalid);
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const b1 = try mf.createBlock();
        const b2 = try mf.createBlock();
        const v = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .jump, .is_terminator = true }, &.{to(b2)});
        try mf.addEdge(b0, b2, &.{});
        _ = try mf.appendInst(b1, .{ .op = .call, .is_call = true, .clobber_gpr_mask = 0x0fff }, &.{});
        _ = try mf.appendInst(b1, .{ .op = .target_op, .target_opcode = 1 }, &.{reg(v, .use)});
        _ = try mf.appendInst(b1, .{ .op = .ret, .is_terminator = true }, &.{});
        _ = try mf.appendInst(b2, .{ .op = .target_op, .target_opcode = 1 }, &.{reg(v, .def)});
        _ = try mf.appendInst(b2, .{ .op = .jump, .is_terminator = true }, &.{to(b1)});
        try mf.addEdge(b2, b1, &.{});
        const res = try allocateWithStrategy(alloc, target_mod.Target.x86_64_linux, &mf, strategy);
        try std.testing.expect(res.used_callee_saved_gpr_mask != 0 or res.spill_slot_count > 0);
    }
}

test "P6.R3 regalloc: a call in a hole of the live range does not count, one at the start of a segment does" {
    const alloc = std.testing.allocator;
    const reg = struct {
        fn op(v: mir.VReg, role: mir.OperandRole) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = role, .constraint = .{ .any_in_class = .gpr64 } };
        }
    }.op;
    const to = struct {
        fn op(b: mir.MBlockId) mir.MOperand {
            return .{ .kind = .{ .block = b }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } };
        }
    }.op;
    // b0 defines v; b1 ends with a call and does not know v; b2 uses v, behind a call of its own or not.
    for ([_]bool{ false, true }) |call_in_b2| {
        var mf = mir.MFunction.init(alloc, .invalid);
        defer mf.deinit();
        const b0 = try mf.createBlock();
        const b1 = try mf.createBlock();
        const b2 = try mf.createBlock();
        const v = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 1 }, &.{reg(v, .def)});
        _ = try mf.appendInst(b0, .{ .op = .branch_cond, .is_terminator = true }, &.{ reg(v, .use), to(b1), to(b2) });
        try mf.addEdge(b0, b1, &.{});
        try mf.addEdge(b0, b2, &.{});
        const call: mir.MInst = .{ .op = .call, .is_call = true, .clobber_gpr_mask = 0x0fff };
        _ = try mf.appendInst(b1, call, &.{});
        _ = try mf.appendInst(b1, .{ .op = .ret, .is_terminator = true }, &.{});
        if (call_in_b2) _ = try mf.appendInst(b2, call, &.{});
        _ = try mf.appendInst(b2, .{ .op = .target_op, .target_opcode = 1 }, &.{reg(v, .use)});
        _ = try mf.appendInst(b2, .{ .op = .ret, .is_terminator = true }, &.{});
        const res = try allocateWithStrategy(alloc, target_mod.Target.x86_64_linux, &mf, .priority_backtracking);
        try std.testing.expectEqual(call_in_b2, res.used_callee_saved_gpr_mask != 0 or res.spill_slot_count > 0);
    }
}

test "P6.R14 regalloc: two spilled results of one instruction get two scratch registers" {
    const alloc = std.testing.allocator;
    const reg = struct {
        fn op(v: mir.VReg, role: mir.OperandRole) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = role, .constraint = .{ .any_in_class = .gpr64 } };
        }
    }.op;
    for ([_]target_mod.Target{ .x86_64_linux, .aarch64_macos }) |t| {
        for ([_]AllocStrategy{ .linear_scan, .priority_backtracking }) |strategy| {
            var mf = mir.MFunction.init(alloc, .invalid);
            defer mf.deinit();
            const b = try mf.createBlock();
            // 40 pairs stay live to the end, so most of them are spilled.
            var sums: [40]mir.VReg = undefined;
            var carries: [40]mir.VReg = undefined;
            for (&sums, &carries) |*s, *c| {
                s.* = try mf.newVReg(.gpr64);
                c.* = try mf.newVReg(.gpr64);
                _ = try mf.appendInst(b, .{ .op = .target_op, .target_opcode = 1 }, &.{ reg(s.*, .def), reg(c.*, .early_clobber_def) });
            }
            for (sums, carries) |s, c| _ = try mf.appendInst(b, .{ .op = .target_op, .target_opcode = 2 }, &.{ reg(s, .use), reg(c, .use) });
            _ = try mf.appendInst(b, .{ .op = .ret, .is_terminator = true }, &.{});
            const res = try allocateWithStrategy(alloc, t, &mf, strategy);
            try std.testing.expect(res.spill_slot_count > 0);
            for (mf.blocks.items[0].insts.items) |iid| {
                if (mf.insts.items[iid.toIndex().?].op != .target_op) continue;
                const ops = mf.instOperands(iid);
                try std.testing.expect(!abi.PReg.eql(ops[0].kind.reg.preg, ops[1].kind.reg.preg));
            }
        }
    }
}

test "P5.3 regalloc: a late source keeps its register while the result is written, the other source gives its own up" {
    const alloc = std.testing.allocator;
    const reg = struct {
        fn op(v: mir.VReg, role: mir.OperandRole) mir.MOperand {
            return .{ .kind = .{ .reg = .{ .vreg = v } }, .role = role, .constraint = .{ .any_in_class = .gpr64 } };
        }
    }.op;
    // The values left over are few or so many that results and sources are spilled.
    for ([_]usize{ 2, 40 }) |n| for ([_]target_mod.Target{ .x86_64_linux, .aarch64_macos }) |t| {
        for ([_]AllocStrategy{ .linear_scan, .priority_backtracking }) |strategy| {
            var mf = mir.MFunction.init(alloc, .invalid);
            defer mf.deinit();
            const b = try mf.createBlock();
            var vals: [41]mir.VReg = undefined;
            for (vals[0 .. n + 1]) |*v| {
                v.* = try mf.newVReg(.gpr64);
                _ = try mf.appendInst(b, .{ .op = .target_op, .target_opcode = 1 }, &.{reg(v.*, .def)});
            }
            for (0..n) |i| {
                const d = try mf.newVReg(.gpr64);
                _ = try mf.appendInst(b, .{ .op = .target_op, .target_opcode = 2, .tie_src = 1, .late_src = 2 }, &.{ reg(d, .def), reg(vals[i], .use), reg(vals[i + 1], .use) });
                vals[i] = d;
            }
            for (vals[0..n]) |v| _ = try mf.appendInst(b, .{ .op = .target_op, .target_opcode = 3 }, &.{reg(v, .use)});
            _ = try mf.appendInst(b, .{ .op = .ret, .is_terminator = true }, &.{});
            _ = try allocateWithStrategy(alloc, t, &mf, strategy);
            for (mf.blocks.items[0].insts.items) |iid| {
                const inst = mf.insts.items[iid.toIndex().?];
                if (inst.op != .target_op or inst.target_opcode != 2) continue;
                const ops = mf.instOperands(iid);
                try std.testing.expect(!abi.PReg.eql(ops[0].kind.reg.preg, ops[2].kind.reg.preg));
            }
        }
    };
}

test "M06/R02 regalloc: results that live where other results are left" {
    const alloc = std.testing.allocator;
    const gpr = struct {
        fn f(i: u5) parallel_copy.MoveLoc {
            return .{ .reg = .{ .preg = .{ .bank = .gpr, .index = i } } };
        }
    }.f;
    for ([_]target_mod.Target{ .x86_64_linux, .aarch64_macos }) |t| {
        const ri = RegInfo.forTarget(t);
        var mf = mir.MFunction.init(alloc, .invalid);
        defer mf.deinit();
        var out: std.ArrayList(mir.MInstId) = .empty;
        defer out.deinit(alloc);
        var res: RegAllocResult = undefined;
        // 1 <- 0, 3 <- 1, 0 <- 2: a chain in the wrong order. 1 <- 0, 0 <- 1: a cycle.
        for ([_][]const [2]u5{ &.{ .{ 1, 0 }, .{ 3, 1 }, .{ 0, 2 } }, &.{ .{ 1, 0 }, .{ 0, 1 } } }) |case| {
            var moves: [3]parallel_copy.ParallelMove = undefined;
            for (case, moves[0..case.len]) |c, *m| m.* = .{ .dst = gpr(c[0]), .src = gpr(c[1]), .class = .gpr64 };
            out.clearRetainingCapacity();
            try emitPostDefs(alloc, &ri, &mf, &out, moves[0..case.len], &res);
            var regs: [32]u32 = undefined;
            for (&regs, 0..) |*r, i| r.* = @intCast(i);
            for (out.items) |id| {
                const ops = mf.instOperands(id);
                regs[ops[0].kind.reg.preg.index] = regs[ops[1].kind.reg.preg.index];
            }
            for (case) |c| try std.testing.expectEqual(@as(u32, c[1]), regs[c[0]]);
        }
    }
}

test "M06/N04 regalloc: block runs and the range index answer as bits per block and pairwise tests do" {
    const alloc = std.testing.allocator;
    var prng = std.Random.DefaultPrng.init(4);
    const rng = prng.random();
    for (0..12) |round| {
        const n_blocks: u32 = if (round < 6) 9 else 150;
        const n_vregs = 40;
        var mf = mir.MFunction.init(alloc, .invalid);
        defer mf.deinit();
        var vregs: [n_vregs]mir.VReg = undefined;
        for (&vregs) |*v| v.* = try mf.newVReg(.gpr64);
        var ids_: [150]mir.MBlockId = undefined;
        for (ids_[0..n_blocks]) |*b| b.* = try mf.createBlock();
        var pred_pairs: std.ArrayList([2]u32) = .empty;
        defer pred_pairs.deinit(alloc);
        const places = try alloc.alloc(u32, 4 * n_blocks);
        defer alloc.free(places);
        for (0..n_blocks) |b| {
            for (0..4) |_| {
                const d = vregs[rng.uintLessThan(u32, n_vregs)];
                const u = vregs[rng.uintLessThan(u32, n_vregs)];
                _ = try mf.appendInst(ids_[b], .{ .op = .copy }, &.{
                    .{ .kind = .{ .reg = .{ .vreg = d } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                    .{ .kind = .{ .reg = .{ .vreg = u } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
                });
            }
            for (0..2) |k| {
                const t: u32 = if (k == 0 and b + 1 < n_blocks) @intCast(b + 1) else rng.uintLessThan(u32, n_blocks);
                try mf.addEdge(ids_[b], ids_[t], &.{});
                try pred_pairs.append(alloc, .{ @intCast(b), t });
            }
            places[b] = @intCast(b);
            places[n_blocks + b] = @intCast(8 * b);
            places[2 * n_blocks + b] = @intCast(8 * b + 7);
            places[3 * n_blocks + b] = 1;
        }
        const preds = try Liveness.blocksByValue(alloc, n_blocks, pred_pairs.items);
        defer preds.deinit(alloc);
        var intervals: [n_vregs]LiveInterval = undefined;
        for (&intervals, 0..) |*iv, v| iv.* = .{ .vreg_idx = @intCast(v), .class = .gpr64 };
        var lv = try Liveness.compute(alloc, &mf, preds, .{ .layout = places[0..n_blocks], .start = places[n_blocks..][0..n_blocks], .end = places[2 * n_blocks ..][0..n_blocks], .weight = places[3 * n_blocks ..][0..n_blocks] }, &intervals, true);
        defer lv.deinit(alloc);
        lv.defs.sort();

        var use: [150]u64 = @splat(0);
        var def: [150]u64 = @splat(0);
        for (0..n_blocks) |b| for (mf.blocks.items[b].insts.items) |iid| {
            const ops = mf.instOperands(iid);
            const u = @as(u64, 1) << @intCast(ops[1].kind.reg.vreg.toIndex().?);
            if (def[b] & u == 0) use[b] |= u;
            def[b] |= @as(u64, 1) << @intCast(ops[0].kind.reg.vreg.toIndex().?);
        };
        var in: [150]u64 = @splat(0);
        var out: [150]u64 = @splat(0);
        var changed = true;
        while (changed) {
            changed = false;
            for (0..n_blocks) |b| {
                for (mf.blocks.items[b].succ_edges.items) |e| out[b] |= in[e.target.toIndex().?];
                const new = use[b] | (out[b] & ~def[b]);
                changed = changed or new != in[b];
                in[b] = new;
            }
        }
        for (0..n_blocks) |b| for (0..n_vregs) |v| {
            const bit = @as(u64, 1) << @intCast(v);
            try std.testing.expectEqual(in[b] & bit != 0, lv.live_in.isSet(b, v));
            try std.testing.expectEqual(out[b] & bit != 0, lv.live_out.isSet(b, v));
            try std.testing.expectEqual(def[b] & bit != 0, lv.defs.isSet(b, v));
        };

        // Ranges with holes: the live-in blocks of each value.
        const segs = try alloc.alloc([2]u32, lv.live_in.runs.len);
        defer alloc.free(segs);
        for (segs, lv.live_in.runs) |*s, r| s.* = .{ 8 * r[0], 8 * r[1] + 5 };
        for (&intervals, 0..) |*iv, v| {
            iv.segs = segs[lv.live_in.offsets[v]..lv.live_in.offsets[v + 1]];
            iv.has_range = iv.segs.len > 0;
            if (iv.has_range) {
                iv.start = iv.segs[0][0];
                iv.end = iv.segs[iv.segs.len - 1][1];
            }
        }
        var index = try RangeIndex.init(alloc, &intervals);
        defer index.deinit();
        for (&intervals) |*iv| if (iv.has_range) try index.add(3, iv);
        for (0..2) |pass| {
            for (&intervals) |*a| {
                if (!a.has_range) continue;
                var met: u64 = 0;
                var it = index.overlapping(3, a);
                while (it.next()) |v| {
                    try std.testing.expectEqual(@as(u64, 0), met >> @intCast(v) & 1);
                    met |= @as(u64, 1) << @intCast(v);
                }
                for (&intervals, 0..) |*b, v| {
                    const there = b.has_range and !(pass == 1 and v % 3 == 0);
                    try std.testing.expectEqual(there and intervalsOverlap(a, b), met >> @intCast(v) & 1 != 0);
                }
            }
            if (pass == 0) for (&intervals, 0..) |*iv, v| if (iv.has_range and v % 3 == 0) index.remove(3, iv);
        }
    }
}
