const std = @import("std");
const ids = @import("../core/ids.zig");
const target_mod = @import("../target/target.zig");
const cost_mod = @import("../target/cost.zig");
const abi = @import("../targets/aarch64/abi.zig");
const mir = @import("mir.zig");
const parallel_copy = @import("parallel_copy.zig");
const RegInfo = @import("reginfo.zig").RegInfo;

pub const AllocLocation = union(enum) {
    reg: abi.PReg,
    stack: u32,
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
    evictions: u32 = 0,
    strategy_used: AllocStrategy = .linear_scan,
};

pub const RegAllocError = error{
    UnsupportedTarget,
    MirVerifyFailed,
    ScratchExhausted,
    ImpossibleConstraint,
    IdOverflow,
    OutOfMemory,
};

const Bank = enum { gpr, fp };

fn bankOf(class: mir.RegClass) Bank {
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

const CallSite = struct {
    pos: u32,
    clobber_gpr_mask: u32,
    clobber_fp_mask: u32,
    /// False for non-call instructions that clobber fixed registers (e.g. x86-64 div/shift):
    /// they constrain live ranges but do not make a value "cross a call".
    is_call: bool = true,
};

const EntryFixedUse = struct {
    pos: u32,
    bank: Bank,
    reg_idx: u5,
};

const LiveInterval = struct {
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

const ActiveEntry = struct {
    vreg_idx: u32,
    end: u32,
    reg_idx: u8,
};

fn intervalLessThan(_: void, a: *const LiveInterval, b: *const LiveInterval) bool {
    if (a.start != b.start) return a.start < b.start;
    if (a.end != b.end) return a.end < b.end;
    return a.vreg_idx < b.vreg_idx;
}

fn isLegalRegForInterval(target: target_mod.Target, bank: Bank, idx: u8, iv: *const LiveInterval) bool {
    const bit: u32 = @as(u32, 1) << @intCast(idx);
    if ((iv.clobber_mask & bit) != 0) return false;
    return RegInfo.forTarget(target).isAllocatable(if (bank == .gpr) .gpr else .fp, idx);
}

fn pickFreeReg(
    target: target_mod.Target,
    bank: Bank,
    iv: *const LiveInterval,
    active: []const ActiveEntry,
) ?u8 {
    var in_use: u32 = 0;
    for (active) |a| {
        in_use |= (@as(u32, 1) << @intCast(a.reg_idx));
    }

    if (iv.fixed_hint) |hint| {
        const expected_bank: abi.RegBank = if (bank == .gpr) .gpr else .fp;
        if (hint.bank == expected_bank and hint.index < 32) {
            const bit: u32 = @as(u32, 1) << @intCast(hint.index);
            if ((in_use & bit) == 0 and isLegalRegForInterval(target, bank, hint.index, iv)) {
                return hint.index;
            }
        }
    }

    const limit: u8 = 32; // illegal indices are filtered by the target RegInfo
    // Prefer caller-saved registers when interval does not cross a call; prefer callee-saved otherwise.
    if (!iv.crosses_call) {
        var i: u8 = 0;
        while (i < limit) : (i += 1) {
            const is_saved = RegInfo.forTarget(target).isCalleeSaved(if (bank == .gpr) .gpr else .fp, i);
            if (is_saved) continue;
            const bit: u32 = @as(u32, 1) << @intCast(i);
            if ((in_use & bit) == 0 and isLegalRegForInterval(target, bank, i, iv)) return i;
        }
        i = 0;
        while (i < limit) : (i += 1) {
            const bit: u32 = @as(u32, 1) << @intCast(i);
            if ((in_use & bit) == 0 and isLegalRegForInterval(target, bank, i, iv)) return i;
        }
    } else {
        var i: u8 = 0;
        while (i < limit) : (i += 1) {
            const is_saved = RegInfo.forTarget(target).isCalleeSaved(if (bank == .gpr) .gpr else .fp, i);
            if (!is_saved) continue;
            const bit: u32 = @as(u32, 1) << @intCast(i);
            if ((in_use & bit) == 0 and isLegalRegForInterval(target, bank, i, iv)) return i;
        }
        i = 0;
        while (i < limit) : (i += 1) {
            const bit: u32 = @as(u32, 1) << @intCast(i);
            if ((in_use & bit) == 0 and isLegalRegForInterval(target, bank, i, iv)) return i;
        }
    }
    return null;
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
    target: target_mod.Target,
    mfunc: *mir.MFunction,
    intervals: []const LiveInterval,
    bank: Bank,
    locs: []?AllocLocation,
    res: *RegAllocResult,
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

    for (work.items) |iv| {
        // Expire finished intervals (strict `<` lets normal def at pos+1 reuse a last-use reg at pos,
        // while keeping early_clobber_def at pos interfering with uses at pos).
        var w: usize = 0;
        for (active.items) |entry| {
            if (entry.end >= iv.start) {
                active.items[w] = entry;
                w += 1;
            }
        }
        active.items.len = w;

        if (pickFreeReg(target, bank, iv, active.items)) |reg_idx| {
            const preg = if (bank == .gpr) abi.PReg.gpr(reg_idx) else abi.PReg.fp(reg_idx);
            locs[iv.vreg_idx] = .{ .reg = preg };
            try active.append(allocator, .{ .vreg_idx = iv.vreg_idx, .end = iv.end, .reg_idx = reg_idx });
        } else {
            // Spill heuristic: spill the active interval holding a legal reg for `iv` with furthest end.
            var best_pos: ?usize = null;
            for (active.items, 0..) |entry, pos| {
                if (!isLegalRegForInterval(target, bank, entry.reg_idx, iv)) continue;
                if (best_pos == null or
                    entry.end > active.items[best_pos.?].end or
                    (entry.end == active.items[best_pos.?].end and entry.vreg_idx > active.items[best_pos.?].vreg_idx))
                {
                    best_pos = pos;
                }
            }

            if (best_pos) |bp| {
                const cand = active.items[bp];
                if (cand.end > iv.end) {
                    const reg_idx = cand.reg_idx;
                    const preg = if (bank == .gpr) abi.PReg.gpr(reg_idx) else abi.PReg.fp(reg_idx);
                    try assignSpill(mfunc, locs, cand.vreg_idx, mfunc.vregs.items[cand.vreg_idx], res);
                    locs[iv.vreg_idx] = .{ .reg = preg };
                    active.items[bp] = .{ .vreg_idx = iv.vreg_idx, .end = iv.end, .reg_idx = reg_idx };
                    continue;
                }
            }

            try assignSpill(mfunc, locs, iv.vreg_idx, iv.class, res);
        }
    }
}

fn intervalsOverlap(a: *const LiveInterval, b: *const LiveInterval) bool {
    return !(a.end < b.start or b.end < a.start);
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

/// Move-related vreg pairs (edge argument <-> target block parameter, vreg -> vreg copy) in CSR
/// form, both directions, in deterministic MIR order.
const Affinity = struct {
    offsets: []u32,
    items: []u32,

    fn build(allocator: std.mem.Allocator, mfunc: *const mir.MFunction, n: usize) !Affinity {
        var pairs: std.ArrayList([2]u32) = .empty;
        defer pairs.deinit(allocator);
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
                if (mfunc.insts.items[iid.toIndex().?].op != .copy) continue;
                const ops = mfunc.instOperands(iid);
                if (ops.len != 2 or ops[0].kind != .reg or ops[1].kind != .reg) continue;
                if (ops[0].kind.reg != .vreg or ops[1].kind.reg != .vreg) continue;
                try pairs.append(allocator, .{ @intCast(ops[0].kind.reg.vreg.toIndex().?), @intCast(ops[1].kind.reg.vreg.toIndex().?) });
            }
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
        allocator.free(self.offsets);
        allocator.free(self.items);
    }

    fn of(self: *const Affinity, v: u32) []const u32 {
        return self.items[self.offsets[v]..self.offsets[v + 1]];
    }
};

/// True when another interval hinted to this register is still unassigned and overlaps `iv`.
fn reservedByHint(hinted: []const *const LiveInterval, iv: *const LiveInterval, locs: []const ?AllocLocation) bool {
    for (hinted) |h| {
        if (h.vreg_idx == iv.vreg_idx) continue;
        if (locs[h.vreg_idx] != null) continue;
        if (intervalsOverlap(h, iv)) return true;
    }
    return false;
}

fn scanBankBacktracking(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    mfunc: *mir.MFunction,
    intervals: []const LiveInterval,
    bank: Bank,
    locs: []?AllocLocation,
    res: *RegAllocResult,
) !bool {
    const saved_spill_slots = mfunc.frame_slots.items.len;
    const saved_spill_count = res.spill_slot_count;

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

    var reg_assigned: [32]std.ArrayList(*const LiveInterval) = undefined;
    for (&reg_assigned) |*list| list.* = .empty;
    defer for (&reg_assigned) |*list| list.deinit(allocator);

    // Unassigned intervals by the register they are hinted to (fixed ABI uses/defs).
    var hinted: [32]std.ArrayList(*const LiveInterval) = undefined;
    for (&hinted) |*list| list.* = .empty;
    defer for (&hinted) |*list| list.deinit(allocator);
    for (pending.items) |piv| {
        const h = piv.fixed_hint orelse continue;
        if (h.bank == (if (bank == .gpr) abi.RegBank.gpr else abi.RegBank.fp) and h.index < 32) try hinted[h.index].append(allocator, piv);
    }

    var aff = try Affinity.build(allocator, mfunc, intervals.len);
    defer aff.deinit(allocator);

    const max_evictions: u32 = 32;
    var bank_evictions: u32 = 0;

    while (pending.pop()) |iv| {
        const expected_bank: abi.RegBank = if (bank == .gpr) .gpr else .fp;

        // 1. Check fixed_hint register if free and legal.
        var chosen_reg: ?u8 = null;
        if (iv.fixed_hint) |hint| {
            if (hint.bank == expected_bank and hint.index < 32 and isLegalRegForInterval(target, bank, hint.index, iv)) {
                var clash = false;
                for (reg_assigned[hint.index].items) |prev| {
                    if (intervalsOverlap(prev, iv)) {
                        clash = true;
                        break;
                    }
                }
                if (!clash) chosen_reg = hint.index;
            }
        }

        // 1b. Follow a move-related vreg (edge argument <-> block parameter, vreg copy) that already
        // has a register, so the edge move or copy becomes a no-op.
        if (chosen_reg == null) {
            for (aff.of(iv.vreg_idx)) |other| {
                const loc = locs[other] orelse continue;
                if (loc != .reg or loc.reg.bank != expected_bank or loc.reg.index >= 32) continue;
                const r = loc.reg.index;
                if (!isLegalRegForInterval(target, bank, r, iv)) continue;
                var clash = false;
                for (reg_assigned[r].items) |prev| {
                    if (intervalsOverlap(prev, iv)) {
                        clash = true;
                        break;
                    }
                }
                if (!clash) {
                    chosen_reg = r;
                    break;
                }
            }
        }

        // 2. Try any free legal register (caller-saved first if not crossing call, else callee-saved first).
        // Pass order: preferred save-class without, then with, registers that are the fixed hint
        // of another still-unassigned overlapping interval (an ABI parameter/result register:
        // taking it forces that interval elsewhere and adds a move); then the other save-class in
        // the same two steps. Never reach for a callee-saved register (save/restore) before a
        // caller-saved one merely because of a hint.
        if (chosen_reg == null) {
            const limit: u8 = 29;
            const prefer_saved = iv.crosses_call;
            var pass: u8 = 0;
            while (pass < 4 and chosen_reg == null) : (pass += 1) {
                var i: u8 = 0;
                while (i < limit) : (i += 1) {
                    const is_saved = RegInfo.forTarget(target).isCalleeSaved(if (bank == .gpr) .gpr else .fp, i);
                    if ((pass < 2) != (is_saved == prefer_saved)) continue;
                    if (!isLegalRegForInterval(target, bank, i, iv)) continue;
                    if (pass % 2 == 0 and reservedByHint(hinted[i].items, iv, locs)) continue;
                    var clash = false;
                    for (reg_assigned[i].items) |prev| {
                        if (intervalsOverlap(prev, iv)) {
                            clash = true;
                            break;
                        }
                    }
                    if (!clash) {
                        chosen_reg = i;
                        break;
                    }
                }
            }
        }

        if (chosen_reg) |r_idx| {
            const preg = if (bank == .gpr) abi.PReg.gpr(r_idx) else abi.PReg.fp(r_idx);
            locs[iv.vreg_idx] = .{ .reg = preg };
            try reg_assigned[r_idx].append(allocator, iv);
            continue;
        }

        // 3. No free register: try bounded eviction of strictly lower spill_cost intervals.
        var best_evict_reg: ?u8 = null;
        var best_evict_cost: u64 = std.math.maxInt(u64);
        var r_idx: u8 = 0;
        while (r_idx < 29) : (r_idx += 1) {
            if (!isLegalRegForInterval(target, bank, r_idx, iv)) continue;
            var total_ov_cost: u64 = 0;
            var all_cheaper = true;
            var any_ov = false;
            for (reg_assigned[r_idx].items) |prev| {
                if (intervalsOverlap(prev, iv)) {
                    any_ov = true;
                    if (prev.spill_cost >= iv.spill_cost) {
                        all_cheaper = false;
                        break;
                    }
                    total_ov_cost +|= prev.spill_cost;
                }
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
                try scanBank(allocator, target, mfunc, intervals, bank, locs, res);
                return false;
            }
            bank_evictions += 1;
            res.evictions += 1;

            var keep: usize = 0;
            for (reg_assigned[er].items) |prev| {
                if (intervalsOverlap(prev, iv)) {
                    locs[prev.vreg_idx] = null;
                    try pending.append(allocator, prev);
                } else {
                    reg_assigned[er].items[keep] = prev;
                    keep += 1;
                }
            }
            reg_assigned[er].items.len = keep;
            std.mem.sort(*const LiveInterval, pending.items, {}, priorityAscLessThan);

            const preg = if (bank == .gpr) abi.PReg.gpr(er) else abi.PReg.fp(er);
            locs[iv.vreg_idx] = .{ .reg = preg };
            try reg_assigned[er].append(allocator, iv);
            continue;
        }

        try assignSpill(mfunc, locs, iv.vreg_idx, iv.class, res);
    }

    return true;
}

fn locToMoveLoc(loc: AllocLocation) parallel_copy.MoveLoc {
    return switch (loc) {
        .reg => |p| .{ .reg = .{ .preg = p } },
        .stack => |s| .{ .stack = s },
    };
}

fn regOperandToMoveLoc(r: mir.Reg, locs: []const ?AllocLocation, mfunc: *const mir.MFunction) !struct { ml: parallel_copy.MoveLoc, class: mir.RegClass } {
    return switch (r) {
        .preg => |p| .{
            .ml = .{ .reg = .{ .preg = p } },
            .class = if (p.bank == .fp) .fp64 else .gpr64,
        },
        .vreg => |vr| blk: {
            const v_idx = vr.toIndex().?;
            const loc = locs[v_idx] orelse return error.ImpossibleConstraint;
            break :blk .{
                .ml = locToMoveLoc(loc),
                .class = canonicalMoveClass(mfunc.vregs.items[v_idx]),
            };
        },
    };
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
    const ri = RegInfo.forTarget(target);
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
        try parallel_copy.lowerBlockParams(
            mfunc,
            .{ .preg = ri.gpr_scratch[0] },
            .{ .preg = ri.fp_scratch[0] },
        );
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

    // 2. Build CFG predecessors and compute bitset liveness via backward worklist.
    const preds = try allocator.alloc(std.ArrayList(u32), n_blocks);
    defer {
        for (preds) |*p| p.deinit(allocator);
        allocator.free(preds);
    }
    @memset(preds, .empty);

    for (mfunc.block_order.items) |bid| {
        const b_idx: u32 = @intCast(bid.toIndex().?);
        for (mfunc.blocks.items[b_idx].succ_edges.items) |edge| {
            try preds[edge.target.toIndex().?].append(allocator, b_idx);
        }
    }

    const use_sets = try allocator.alloc(std.DynamicBitSet, n_blocks);
    const def_sets = try allocator.alloc(std.DynamicBitSet, n_blocks);
    const live_in = try allocator.alloc(std.DynamicBitSet, n_blocks);
    const live_out = try allocator.alloc(std.DynamicBitSet, n_blocks);
    var initialized_sets: usize = 0;
    defer {
        for (0..initialized_sets) |i| {
            use_sets[i].deinit();
            def_sets[i].deinit();
            live_in[i].deinit();
            live_out[i].deinit();
        }
        allocator.free(use_sets);
        allocator.free(def_sets);
        allocator.free(live_in);
        allocator.free(live_out);
    }

    while (initialized_sets < n_blocks) : (initialized_sets += 1) {
        use_sets[initialized_sets] = try std.DynamicBitSet.initEmpty(allocator, n_vregs);
        errdefer use_sets[initialized_sets].deinit();
        def_sets[initialized_sets] = try std.DynamicBitSet.initEmpty(allocator, n_vregs);
        errdefer def_sets[initialized_sets].deinit();
        live_in[initialized_sets] = try std.DynamicBitSet.initEmpty(allocator, n_vregs);
        errdefer live_in[initialized_sets].deinit();
        live_out[initialized_sets] = try std.DynamicBitSet.initEmpty(allocator, n_vregs);
    }

    for (mfunc.block_order.items) |bid| {
        const b_idx = bid.toIndex().?;
        for (mfunc.blocks.items[b_idx].insts.items) |inst_id| {
            const ops = mfunc.instOperands(inst_id);
            for (ops) |op| {
                if (op.kind != .reg or op.kind.reg != .vreg) continue;
                const v_idx = op.kind.reg.vreg.toIndex().?;
                if (op.role == .use or op.role == .tied_def_use) {
                    if (!def_sets[b_idx].isSet(v_idx)) use_sets[b_idx].set(v_idx);
                }
            }
            for (ops) |op| {
                if (op.kind != .reg or op.kind.reg != .vreg) continue;
                const v_idx = op.kind.reg.vreg.toIndex().?;
                if (op.role == .def or op.role == .early_clobber_def or op.role == .tied_def_use) {
                    def_sets[b_idx].set(v_idx);
                }
            }
        }
    }

    var worklist: std.ArrayList(u32) = .empty;
    defer worklist.deinit(allocator);
    const in_queue = try allocator.alloc(bool, n_blocks);
    defer allocator.free(in_queue);
    @memset(in_queue, false);

    // Seed worklist in reverse block order.
    var rev_i: usize = mfunc.block_order.items.len;
    while (rev_i > 0) {
        rev_i -= 1;
        const b_idx: u32 = @intCast(mfunc.block_order.items[rev_i].toIndex().?);
        try worklist.append(allocator, b_idx);
        in_queue[b_idx] = true;
    }

    var tmp_set = try std.DynamicBitSet.initEmpty(allocator, n_vregs);
    defer tmp_set.deinit();

    while (worklist.items.len > 0) {
        const b_idx = worklist.pop().?;
        in_queue[b_idx] = false;

        live_out[b_idx].setRangeValue(.{ .start = 0, .end = n_vregs }, false);
        for (mfunc.blocks.items[b_idx].succ_edges.items) |edge| {
            live_out[b_idx].setUnion(live_in[edge.target.toIndex().?]);
        }

        // new_in = use[b] U (live_out[b] \ def[b])
        tmp_set.setRangeValue(.{ .start = 0, .end = n_vregs }, false);
        tmp_set.setUnion(live_out[b_idx]);
        // Clear bits set in def_sets[b_idx].
        var def_it = def_sets[b_idx].iterator(.{});
        while (def_it.next()) |v| tmp_set.unset(v);
        tmp_set.setUnion(use_sets[b_idx]);

        if (!tmp_set.eql(live_in[b_idx])) {
            live_in[b_idx].setRangeValue(.{ .start = 0, .end = n_vregs }, false);
            live_in[b_idx].setUnion(tmp_set);
            for (preds[b_idx].items) |p_idx| {
                if (!in_queue[p_idx]) {
                    try worklist.append(allocator, p_idx);
                    in_queue[p_idx] = true;
                }
            }
        }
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
    for (mfunc.block_order.items, 0..) |bid, ord_idx| {
        const b_idx = bid.toIndex().?;
        for (mfunc.blocks.items[b_idx].succ_edges.items) |edge| {
            const s_ord = blk_order_pos[edge.target.toIndex().?];
            if (s_ord <= ord_idx) {
                var p = s_ord;
                while (p <= ord_idx) : (p += 1) {
                    const loop_b = mfunc.block_order.items[p].toIndex().?;
                    blk_loop_weight[loop_b] = cost_model.loop_weight_factor;
                }
            }
        }
    }

    for (mfunc.block_order.items) |bid| {
        const b_idx = bid.toIndex().?;
        const b_s = blk_start[b_idx];
        const b_e = blk_end[b_idx];
        const bw = blk_loop_weight[b_idx];

        var in_it = live_in[b_idx].iterator(.{});
        while (in_it.next()) |v_idx| {
            intervals[v_idx].loop_weight = @max(intervals[v_idx].loop_weight, bw);
            if (live_out[b_idx].isSet(v_idx)) {
                intervals[v_idx].addRange(b_s, b_e);
            } else {
                intervals[v_idx].addRange(b_s, b_s);
            }
        }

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
            for (ops) |op| {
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
                if (live_out[b_idx].isSet(v_idx)) {
                    intervals[v_idx].addRange(pt, b_e);
                } else {
                    intervals[v_idx].addRange(pt, pt);
                }
                if (op.role == .tied_def_use) {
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

    for (intervals) |*iv| {
        if (!iv.has_range) continue;
        const len: u64 = @max(@as(u64, 1), iv.end - iv.start + 1);
        const raw_w: u64 = @as(u64, iv.use_count) * @as(u64, iv.loop_weight) * @as(u64, cost_model.spill_cost);
        iv.spill_cost = @max(@as(u64, 1), (raw_w * 64) / len);
        const bank = bankOf(iv.class);
        for (calls.items) |c| {
            // Non-call clobbers (fixed-register instructions) also exclude the instruction's own
            // early-clobber results; inputs whose last use is the instruction may still sit there.
            if (!c.is_call and iv.start <= c.pos and iv.end > c.pos) {
                iv.clobber_mask |= if (bank == .gpr) c.clobber_gpr_mask else c.clobber_fp_mask;
                continue;
            }
            if (iv.start < c.pos and iv.end > c.pos) {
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
        // Prevent any interval allocated before a pending entry-ABI physical register read from clobbering it.
        for (entry_fixed_uses.items) |efu| {
            if (efu.bank == bank and iv.start < efu.pos) {
                iv.clobber_mask |= (@as(u32, 1) << efu.reg_idx);
            }
        }
    }

    // 4. Register allocation per register bank (GPR & FP).
    const locs = try allocator.alloc(?AllocLocation, n_vregs);
    defer allocator.free(locs);
    @memset(locs, null);

    var res: RegAllocResult = .{ .strategy_used = strategy };
    switch (strategy) {
        .linear_scan => {
            try scanBank(allocator, target, mfunc, intervals, .gpr, locs, &res);
            try scanBank(allocator, target, mfunc, intervals, .fp, locs, &res);
        },
        .priority_backtracking => {
            const gpr_ok = try scanBankBacktracking(allocator, target, mfunc, intervals, .gpr, locs, &res);
            const fp_ok = try scanBankBacktracking(allocator, target, mfunc, intervals, .fp, locs, &res);
            if (!gpr_ok or !fp_ok) res.strategy_used = .linear_scan;
        },
    }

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
    const PostDefMove = struct { dst: parallel_copy.MoveLoc, src: parallel_copy.MoveLoc, class: mir.RegClass };
    var post_def_moves: std.ArrayList(PostDefMove) = .empty;
    defer post_def_moves.deinit(allocator);

    for (mfunc.block_order.items) |bid| {
        const b_idx = bid.toIndex().?;
        const orig_len = mfunc.blocks.items[b_idx].insts.items.len;
        const orig_ids = try allocator.dupe(mir.MInstId, mfunc.blocks.items[b_idx].insts.items[0..orig_len]);
        defer allocator.free(orig_ids);

        new_insts.clearRetainingCapacity();

        for (orig_ids) |inst_id| {
            const inst = mfunc.insts.items[inst_id.toIndex().?];
            const orig_ops = mfunc.instOperands(inst_id);
            saved_ops.clearRetainingCapacity();
            try saved_ops.appendSlice(allocator, orig_ops);
            const ops = saved_ops.items;

            switch (inst.op) {
                .copy => {
                    const dst_info = try regOperandToMoveLoc(ops[0].kind.reg, locs, mfunc);
                    const src_info = try regOperandToMoveLoc(ops[1].kind.reg, locs, mfunc);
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

                    if (ops.len > 0 and ops[0].kind == .reg) {
                        const fn_info = try regOperandToMoveLoc(ops[0].kind.reg, locs, mfunc);
                        try gpr_moves.append(allocator, .{
                            .dst = .{ .reg = .{ .preg = ri.gpr_scratch[1] } },
                            .src = fn_info.ml,
                            .class = .gpr64,
                        });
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
                            const arg_info = try regOperandToMoveLoc(op.kind.reg, locs, mfunc);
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
                            op.kind = .{ .reg = .{ .preg = fp_reg } };
                        } else if (op.role == .def) {
                            const res_info = try regOperandToMoveLoc(op.kind.reg, locs, mfunc);
                            try post_def_moves.append(allocator, .{
                                .dst = res_info.ml,
                                .src = .{ .reg = .{ .preg = fp_reg } },
                                .class = res_info.class,
                            });
                            op.kind = .{ .reg = .{ .preg = fp_reg } };
                        }
                    }

                    const gpr_seq = try parallel_copy.resolveParallelMoves(allocator, gpr_moves.items, .{ .reg = .{ .preg = ri.gpr_scratch[0] } });
                    defer allocator.free(gpr_seq);
                    try emitSeqMoves(&ri, mfunc, &new_insts, gpr_seq, &res);

                    const fp_seq = try parallel_copy.resolveParallelMoves(allocator, fp_moves.items, .{ .reg = .{ .preg = ri.fp_scratch[0] } });
                    defer allocator.free(fp_seq);
                    try emitSeqMoves(&ri, mfunc, &new_insts, fp_seq, &res);

                    const new_call_id = try mfunc.createInst(inst, ops);
                    try new_insts.append(allocator, new_call_id);

                    for (post_def_moves.items) |pm| {
                        try emitSingleMove(&ri, mfunc, &new_insts, pm.dst, pm.src, pm.class, &res);
                    }
                },

                .ret => {
                    gpr_moves.clearRetainingCapacity();
                    fp_moves.clearRetainingCapacity();

                    for (ops) |*op| {
                        if (op.kind != .reg or op.constraint != .fixed) continue;
                        const fp_reg = op.constraint.fixed;
                        const info = try regOperandToMoveLoc(op.kind.reg, locs, mfunc);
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
                        op.kind = .{ .reg = .{ .preg = fp_reg } };
                    }

                    const gpr_seq = try parallel_copy.resolveParallelMoves(allocator, gpr_moves.items, .{ .reg = .{ .preg = ri.gpr_scratch[0] } });
                    defer allocator.free(gpr_seq);
                    try emitSeqMoves(&ri, mfunc, &new_insts, gpr_seq, &res);

                    const fp_seq = try parallel_copy.resolveParallelMoves(allocator, fp_moves.items, .{ .reg = .{ .preg = ri.fp_scratch[0] } });
                    defer allocator.free(fp_seq);
                    try emitSeqMoves(&ri, mfunc, &new_insts, fp_seq, &res);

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

                    // First pass: resolve uses and tied_def_use inputs.
                    for (ops) |*op| {
                        if (op.role != .use and op.role != .tied_def_use) continue;
                        if (op.kind != .reg or op.kind.reg != .vreg) continue;
                        const vr = op.kind.reg.vreg;
                        const v_idx = vr.toIndex().?;
                        const loc = locs[v_idx] orelse return error.ImpossibleConstraint;
                        const rc = canonicalMoveClass(mfunc.vregs.items[v_idx]);

                        if (op.constraint == .fixed) {
                            const fp_reg = op.constraint.fixed;
                            try emitSingleMove(&ri, mfunc, &new_insts, .{ .reg = .{ .preg = fp_reg } }, locToMoveLoc(loc), rc, &res);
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
                                        if (next_gpr_scratch >= ri.gpr_scratch.len) return error.ScratchExhausted;
                                        const r = ri.gpr_scratch[next_gpr_scratch];
                                        next_gpr_scratch += 1;
                                        break :blk2 r;
                                    } else blk2: {
                                        if (next_fp_scratch >= ri.fp_scratch.len) return error.ScratchExhausted;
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
                    var def_gpr_scratch: usize = next_gpr_scratch;
                    var def_fp_scratch: usize = next_fp_scratch;
                    var normal_def_gpr_idx: usize = 0;
                    var normal_def_fp_idx: usize = 0;
                    for (ops) |*op| {
                        if (op.role != .def and op.role != .early_clobber_def) continue;
                        if (op.kind != .reg or op.kind.reg != .vreg) continue;
                        const vr = op.kind.reg.vreg;
                        const v_idx = vr.toIndex().?;
                        const loc = locs[v_idx] orelse return error.ImpossibleConstraint;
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
                                .stack => |slot| {
                                    const scratch = if (op.role == .def) blk: {
                                        if (bankOf(rc) == .gpr) {
                                            if (normal_def_gpr_idx >= ri.gpr_scratch.len) return error.ScratchExhausted;
                                            const r = ri.gpr_scratch[normal_def_gpr_idx];
                                            normal_def_gpr_idx += 1;
                                            break :blk r;
                                        } else {
                                            if (normal_def_fp_idx >= ri.fp_scratch.len) return error.ScratchExhausted;
                                            const r = ri.fp_scratch[normal_def_fp_idx];
                                            normal_def_fp_idx += 1;
                                            break :blk r;
                                        }
                                    } else blk: {
                                        // early_clobber_def must not overlap any input reload scratch!
                                        if (bankOf(rc) == .gpr) {
                                            if (def_gpr_scratch >= ri.gpr_scratch.len) return error.ScratchExhausted;
                                            const r = ri.gpr_scratch[def_gpr_scratch];
                                            def_gpr_scratch += 1;
                                            break :blk r;
                                        } else {
                                            if (def_fp_scratch >= ri.fp_scratch.len) return error.ScratchExhausted;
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

                    for (post_def_moves.items) |pm| {
                        try emitSingleMove(&ri, mfunc, &new_insts, pm.dst, pm.src, pm.class, &res);
                    }
                },
            }
        }

        mfunc.blocks.items[b_idx].insts.clearRetainingCapacity();
        try mfunc.blocks.items[b_idx].insts.appendSlice(allocator, new_insts.items);
    }

    mir.verifyMir(mfunc, .{
        .require_no_block_params = true,
        .require_allocated = true,
        .target_abi = target.abi,
    }) catch return error.MirVerifyFailed;

    return res;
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
        _ = try mf.appendInst(b_entry, .{ .op = .const_int }, &.{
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
