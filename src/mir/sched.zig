//! M05P/P3.4 shared post-allocation per-block list scheduler (O2/O3).
//!
//! Zero heap allocations, bounded scheduling window (`max_window = 64`), driven by `CpuModel`
//! latencies and issue width. Respects RAW/WAR/WAW physical register dependencies (including
//! clobber masks and flags), general memory ordering (`store`/`load`/`store`), independent
//! per-slot spill ordering, and hard barriers for calls, terminators, side-effect ops without a
//! memory class, and any instruction explicitly naming a reserved scratch register.
const std = @import("std");
const abi = @import("../targets/aarch64/abi.zig");
const cost_mod = @import("../target/cost.zig");
const mir = @import("mir.zig");
const RegInfo = @import("reginfo.zig").RegInfo;

pub const max_window: usize = 64;

pub const MemKind = enum(u8) {
    none,
    load,
    store,
    spill_load,
    spill_store,
};

pub const InstInfo = struct {
    latency: u8 = 1,
    mem: MemKind = .none,
    barrier: bool = false,
    reads_flags: bool = false,
    writes_flags: bool = false,
};

pub const SchedStats = struct {
    regions_scheduled: u32 = 0,
    insts_reordered: u32 = 0,
};

pub const DefaultPolicy = struct {
    pub fn classifyTargetOp(_: DefaultPolicy, _: mir.MInst, _: []const mir.MOperand, cpu: cost_mod.CpuModel) InstInfo {
        return .{ .latency = cpu.int_alu_lat };
    }
};

fn buildScratchMask(regs: []const abi.PReg, bank: abi.RegBank) u32 {
    var m: u32 = 0;
    for (regs) |r| {
        if (r.bank == bank and r.index < 32) m |= @as(u32, 1) << @intCast(r.index);
    }
    return m;
}

const SchedScratch = struct {
    last_writer: [65]?u8 = @splat(null),
    last_readers: [65]u64 = @splat(0),
    spill_last_writer: [17]?u8 = @splat(null),
    spill_last_readers: [17]u64 = @splat(0),
};

const NodeMeta = struct {
    read_gpr: u32,
    read_fp: u32,
    write_gpr: u32,
    write_fp: u32,
    spill_slot: u32,
    info: InstInfo,
};

fn decodeNode(
    inst: mir.MInst,
    ops: []const mir.MOperand,
    scratch_gpr_mask: u32,
    scratch_fp_mask: u32,
    cpu: cost_mod.CpuModel,
    policy: anytype,
) ?NodeMeta {
    if (inst.is_terminator or inst.is_call) return null;
    var info: InstInfo = switch (inst.op) {
        .jump, .branch_cond, .jump_table, .cmp_branch, .call, .ret, .trap => return null,
        .nop, .copy, .const_int => .{ .latency = cpu.int_alu_lat },
        .const_fp => .{ .latency = cpu.fp_alu_lat },
        .spill_reload => .{ .latency = cpu.load_lat, .mem = .spill_load },
        .spill_store => .{ .latency = cpu.store_lat, .mem = .spill_store },
        .target_op => policy.classifyTargetOp(inst, ops, cpu),
    };

    if (info.barrier) return null;
    if (inst.has_side_effects and info.mem == .none) return null;
    if (inst.clobbers_flags) info.writes_flags = true;

    var read_gpr: u32 = 0;
    var read_fp: u32 = 0;
    var write_gpr: u32 = inst.clobber_gpr_mask;
    var write_fp: u32 = inst.clobber_fp_mask;
    var spill_slot: u32 = std.math.maxInt(u32);

    for (ops) |op| {
        const is_use = op.role == .use or op.role == .tied_def_use;
        const is_def = op.role == .def or op.role == .early_clobber_def or op.role == .tied_def_use;
        if (op.constraint == .any_in_class and op.constraint.any_in_class == .flags) {
            if (is_use) info.reads_flags = true;
            if (is_def) info.writes_flags = true;
        }
        switch (op.kind) {
            .reg => |rg| if (rg == .preg) {
                const r = rg.preg;
                if (r.bank == .flags) {
                    if (is_use) info.reads_flags = true;
                    if (is_def) info.writes_flags = true;
                } else if (r.index < 32) {
                    const bit = @as(u32, 1) << @intCast(r.index);
                    switch (r.bank) {
                        .gpr => {
                            if ((scratch_gpr_mask & bit) != 0) return null;
                            if (is_use) read_gpr |= bit;
                            if (is_def) write_gpr |= bit;
                        },
                        .fp => {
                            if ((scratch_fp_mask & bit) != 0) return null;
                            if (is_use) read_fp |= bit;
                            if (is_def) write_fp |= bit;
                        },
                        .flags => unreachable,
                    }
                }
            },
            .frame_slot => |slot| {
                if (spill_slot == std.math.maxInt(u32)) spill_slot = slot;
            },
            else => {},
        }
    }

    if (info.latency == 0) info.latency = 1;
    return .{
        .read_gpr = read_gpr,
        .read_fp = read_fp,
        .write_gpr = write_gpr,
        .write_fp = write_fp,
        .spill_slot = spill_slot,
        .info = info,
    };
}

fn addEdge(
    data_succ: *[max_window]u64,
    order_succ: *[max_window]u64,
    pred_count: *[max_window]u8,
    u: usize,
    v: usize,
    is_data: bool,
) void {
    if (u == v) return;
    const bit_v = @as(u64, 1) << @intCast(v);
    const prev = data_succ[u] | order_succ[u];
    if (is_data) {
        data_succ[u] |= bit_v;
    } else {
        order_succ[u] |= bit_v;
    }
    if ((prev & bit_v) == 0) pred_count[v] += 1;
}

fn spillBucket(slot: u32, spill_ids: *[16]u32, spill_count: *u8) usize {
    if (slot == std.math.maxInt(u32)) return 16;
    for (0..spill_count.*) |idx| {
        if (spill_ids[idx] == slot) return idx;
    }
    if (spill_count.* < 16) {
        const idx = spill_count.*;
        spill_ids[idx] = slot;
        spill_count.* += 1;
        return idx;
    }
    return 16;
}

fn scheduleRegion(
    win: []mir.MInstId,
    meta: []const NodeMeta,
    cpu: cost_mod.CpuModel,
    scratch: *SchedScratch,
) bool {
    const len = win.len;
    std.debug.assert(len >= 3 and len <= max_window);

    var data_succ: [max_window]u64 = undefined;
    var order_succ: [max_window]u64 = undefined;
    var pred_count: [max_window]u8 = undefined;
    @memset(data_succ[0..len], 0);
    @memset(order_succ[0..len], 0);
    @memset(pred_count[0..len], 0);

    var touched_gpr: u32 = 0;
    var touched_fp: u32 = 0;
    var touched_flags = false;

    var last_mem_store: ?u8 = null;
    var last_mem_loads: u64 = 0;

    var spill_ids: [16]u32 = undefined;
    var spill_count: u8 = 0;
    var used_spill_overflow = false;

    for (meta, 0..) |nm, i| {
        const info = nm.info;
        const bit_i = @as(u64, 1) << @intCast(i);
        const read_gpr = nm.read_gpr;
        const read_fp = nm.read_fp;
        const write_gpr = nm.write_gpr;
        const write_fp = nm.write_fp;

        touched_gpr |= read_gpr | write_gpr;
        touched_fp |= read_fp | write_fp;
        if (info.reads_flags or info.writes_flags) touched_flags = true;

        // Reads first (RAW).
        var rm = read_gpr;
        while (rm != 0) {
            const r: usize = @ctz(rm);
            rm &= rm - 1;
            if (scratch.last_writer[r]) |w| addEdge(&data_succ, &order_succ, &pred_count, w, i, true);
            scratch.last_readers[r] |= bit_i;
        }
        rm = read_fp;
        while (rm != 0) {
            const r: usize = 32 + @as(usize, @ctz(rm));
            rm &= rm - 1;
            if (scratch.last_writer[r]) |w| addEdge(&data_succ, &order_succ, &pred_count, w, i, true);
            scratch.last_readers[r] |= bit_i;
        }
        if (info.reads_flags) {
            if (scratch.last_writer[64]) |w| addEdge(&data_succ, &order_succ, &pred_count, w, i, true);
            scratch.last_readers[64] |= bit_i;
        }

        // Writes second (WAR + WAW).
        var wm = write_gpr;
        while (wm != 0) {
            const r: usize = @ctz(wm);
            wm &= wm - 1;
            var rds = scratch.last_readers[r];
            while (rds != 0) {
                const rd: usize = @ctz(rds);
                rds &= rds - 1;
                if (rd != i) addEdge(&data_succ, &order_succ, &pred_count, rd, i, false);
            }
            if (scratch.last_writer[r]) |w| {
                if (w != i) addEdge(&data_succ, &order_succ, &pred_count, w, i, false);
            }
            scratch.last_writer[r] = @intCast(i);
            scratch.last_readers[r] = 0;
        }
        wm = write_fp;
        while (wm != 0) {
            const r: usize = 32 + @as(usize, @ctz(wm));
            wm &= wm - 1;
            var rds = scratch.last_readers[r];
            while (rds != 0) {
                const rd: usize = @ctz(rds);
                rds &= rds - 1;
                if (rd != i) addEdge(&data_succ, &order_succ, &pred_count, rd, i, false);
            }
            if (scratch.last_writer[r]) |w| {
                if (w != i) addEdge(&data_succ, &order_succ, &pred_count, w, i, false);
            }
            scratch.last_writer[r] = @intCast(i);
            scratch.last_readers[r] = 0;
        }
        if (info.writes_flags) {
            var rds = scratch.last_readers[64];
            while (rds != 0) {
                const rd: usize = @ctz(rds);
                rds &= rds - 1;
                if (rd != i) addEdge(&data_succ, &order_succ, &pred_count, rd, i, false);
            }
            if (scratch.last_writer[64]) |w| {
                if (w != i) addEdge(&data_succ, &order_succ, &pred_count, w, i, false);
            }
            scratch.last_writer[64] = @intCast(i);
            scratch.last_readers[64] = 0;
        }

        // General memory ordering.
        switch (info.mem) {
            .load => {
                if (last_mem_store) |s| addEdge(&data_succ, &order_succ, &pred_count, s, i, false);
                last_mem_loads |= bit_i;
            },
            .store => {
                var lds = last_mem_loads;
                while (lds != 0) {
                    const ld: usize = @ctz(lds);
                    lds &= lds - 1;
                    addEdge(&data_succ, &order_succ, &pred_count, ld, i, false);
                }
                if (last_mem_store) |s| addEdge(&data_succ, &order_succ, &pred_count, s, i, false);
                last_mem_store = @intCast(i);
                last_mem_loads = 0;
            },
            .spill_load => {
                const b = spillBucket(nm.spill_slot, &spill_ids, &spill_count);
                if (b == 16) used_spill_overflow = true;
                if (scratch.spill_last_writer[b]) |s| addEdge(&data_succ, &order_succ, &pred_count, s, i, false);
                scratch.spill_last_readers[b] |= bit_i;
            },
            .spill_store => {
                const b = spillBucket(nm.spill_slot, &spill_ids, &spill_count);
                if (b == 16) used_spill_overflow = true;
                var rds = scratch.spill_last_readers[b];
                while (rds != 0) {
                    const rd: usize = @ctz(rds);
                    rds &= rds - 1;
                    addEdge(&data_succ, &order_succ, &pred_count, rd, i, false);
                }
                if (scratch.spill_last_writer[b]) |s| addEdge(&data_succ, &order_succ, &pred_count, s, i, false);
                scratch.spill_last_writer[b] = @intCast(i);
                scratch.spill_last_readers[b] = 0;
            },
            .none => {},
        }
    }

    // Reset only touched slots in shared scratch.
    var tg = touched_gpr;
    while (tg != 0) {
        const r: usize = @ctz(tg);
        tg &= tg - 1;
        scratch.last_writer[r] = null;
        scratch.last_readers[r] = 0;
    }
    var tf = touched_fp;
    while (tf != 0) {
        const r: usize = 32 + @as(usize, @ctz(tf));
        tf &= tf - 1;
        scratch.last_writer[r] = null;
        scratch.last_readers[r] = 0;
    }
    if (touched_flags) {
        scratch.last_writer[64] = null;
        scratch.last_readers[64] = 0;
    }
    for (0..spill_count) |si| {
        scratch.spill_last_writer[si] = null;
        scratch.spill_last_readers[si] = 0;
    }
    if (used_spill_overflow) {
        scratch.spill_last_writer[16] = null;
        scratch.spill_last_readers[16] = 0;
    }

    // Critical-path heights (backwards).
    var height: [max_window]u16 = undefined;
    var bi: usize = len;
    while (bi > 0) {
        bi -= 1;
        const ds = data_succ[bi];
        const os = order_succ[bi] & ~ds;
        const lat: u16 = meta[bi].info.latency;
        var max_child: u16 = 0;
        var m = ds;
        while (m != 0) {
            const s: usize = @ctz(m);
            m &= m - 1;
            max_child = @max(max_child, height[s] + lat);
        }
        m = os;
        while (m != 0) {
            const s: usize = @ctz(m);
            m &= m - 1;
            max_child = @max(max_child, height[s]);
        }
        height[bi] = if ((ds | os) == 0) lat else @max(lat, max_child);
    }

    // Forward list scheduling.
    var ready_mask: u64 = 0;
    for (0..len) |i| {
        if (pred_count[i] == 0) ready_mask |= @as(u64, 1) << @intCast(i);
    }

    var earliest: [max_window]u16 = undefined;
    @memset(earliest[0..len], 0);
    var cur_cycle: u16 = 0;
    var issued: u8 = 0;
    const issue_width: u8 = @max(@as(u8, 1), cpu.issue_width);
    var order: [max_window]u8 = undefined;
    var changed = false;

    for (0..len) |step| {
        var best: usize = 0;
        var best_height: u16 = 0;
        var found_now = false;
        var min_cycle: u16 = std.math.maxInt(u16);

        var rm = ready_mask;
        while (rm != 0) {
            const i: usize = @ctz(rm);
            rm &= rm - 1;
            const e = earliest[i];
            if (e < min_cycle) min_cycle = e;
            if (e <= cur_cycle) {
                const h = height[i];
                if (!found_now or h > best_height or (h == best_height and i < best)) {
                    found_now = true;
                    best = i;
                    best_height = h;
                }
            }
        }

        if (!found_now) {
            cur_cycle = min_cycle;
            issued = 0;
            rm = ready_mask;
            while (rm != 0) {
                const i: usize = @ctz(rm);
                rm &= rm - 1;
                if (earliest[i] == min_cycle) {
                    const h = height[i];
                    if (!found_now or h > best_height or (h == best_height and i < best)) {
                        found_now = true;
                        best = i;
                        best_height = h;
                    }
                }
            }
        }

        ready_mask &= ~(@as(u64, 1) << @intCast(best));
        order[step] = @intCast(best);
        if (best != step) changed = true;

        const best_lat: u16 = meta[best].info.latency;
        var dm = data_succ[best];
        while (dm != 0) {
            const s: usize = @ctz(dm);
            dm &= dm - 1;
            const ready_at = cur_cycle + best_lat;
            if (ready_at > earliest[s]) earliest[s] = ready_at;
        }
        var am = data_succ[best] | order_succ[best];
        while (am != 0) {
            const s: usize = @ctz(am);
            am &= am - 1;
            pred_count[s] -= 1;
            if (pred_count[s] == 0) ready_mask |= @as(u64, 1) << @intCast(s);
        }

        issued += 1;
        if (issued >= issue_width) {
            cur_cycle += 1;
            issued = 0;
        }
    }

    if (!changed) return false;
    var tmp: [max_window]mir.MInstId = undefined;
    @memcpy(tmp[0..len], win);
    for (0..len) |step| {
        win[step] = tmp[order[step]];
    }
    return true;
}

pub fn run(
    mfunc: *mir.MFunction,
    reg_info: *const RegInfo,
    cpu: cost_mod.CpuModel,
    policy: anytype,
) SchedStats {
    var stats: SchedStats = .{};
    const scratch_gpr_mask = buildScratchMask(reg_info.gprScratch(), .gpr);
    const scratch_fp_mask = buildScratchMask(&reg_info.fp_scratch, .fp);

    var meta_buf: [max_window]NodeMeta = undefined;
    var scratch: SchedScratch = .{};

    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        const insts = blk.insts.items;
        if (insts.len <= 2) continue;

        var start: usize = 0;
        var count: usize = 0;
        var has_high_lat = false;
        for (insts, 0..) |iid, idx| {
            const inst = mfunc.insts.items[iid.toIndex().?];
            const ops = mfunc.instOperands(iid);
            const node = decodeNode(inst, ops, scratch_gpr_mask, scratch_fp_mask, cpu, policy) orelse {
                if (count >= 3 and has_high_lat) {
                    if (scheduleRegion(insts[start .. start + count], meta_buf[0..count], cpu, &scratch)) {
                        stats.regions_scheduled += 1;
                        stats.insts_reordered += @intCast(count);
                    }
                }
                start = idx + 1;
                count = 0;
                has_high_lat = false;
                continue;
            };
            meta_buf[count] = node;
            if (node.info.latency > cpu.int_alu_lat) has_high_lat = true;
            count += 1;
            if (count == max_window) {
                if (has_high_lat) {
                    if (scheduleRegion(insts[start .. start + count], meta_buf[0..count], cpu, &scratch)) {
                        stats.regions_scheduled += 1;
                        stats.insts_reordered += @intCast(count);
                    }
                }
                start = idx + 1;
                count = 0;
                has_high_lat = false;
            }
        }
        if (count >= 3 and has_high_lat) {
            if (scheduleRegion(insts[start .. start + count], meta_buf[0..count], cpu, &scratch)) {
                stats.regions_scheduled += 1;
                stats.insts_reordered += @intCast(count);
            }
        }
    }

    return stats;
}

test "M05P/P3.4 latency hiding hoists high-latency load ahead of independent ALU" {
    const testing = std.testing;
    const target_mod = @import("../target/target.zig");
    const Policy = struct {
        pub fn classifyTargetOp(_: @This(), inst: mir.MInst, _: []const mir.MOperand, cpu: cost_mod.CpuModel) InstInfo {
            return switch (inst.target_opcode) {
                1 => .{ .latency = cpu.load_lat, .mem = .load },
                2 => .{ .latency = cpu.store_lat, .mem = .store },
                else => .{ .latency = cpu.int_alu_lat },
            };
        }
    };

    var mf = mir.MFunction.init(testing.allocator, .invalid);
    defer mf.deinit();
    const bb = try mf.createBlock();

    // Two independent ALU ops followed by a long-latency load and its consumer.
    const a1 = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 0 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    const a2 = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 0 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(2) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(3) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    const ld = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 1 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(4) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(5) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    const use_ld = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 0 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(6) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(4) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });

    const ri = RegInfo.forTarget(target_mod.Target.aarch64_macos);
    const cpu = cost_mod.CpuModel.forTune(.aarch64, .apple_m);
    const st = run(&mf, &ri, cpu, Policy{});
    try testing.expectEqual(@as(u32, 1), st.regions_scheduled);

    const out = mf.blocks.items[0].insts.items;
    try testing.expect(mir.MInstId.eql(ld, out[0]));
    // Both independent ALU ops should fill the load shadow before its consumer.
    try testing.expect(mir.MInstId.eql(a1, out[1]) and mir.MInstId.eql(a2, out[2]));
    try testing.expect(mir.MInstId.eql(use_ld, out[3]));
}

test "M05P/P3.4 RAW, WAR, WAW, clobber, and flag ordering are preserved" {
    const testing = std.testing;
    const target_mod = @import("../target/target.zig");
    const Policy = struct {
        pub fn classifyTargetOp(_: @This(), inst: mir.MInst, _: []const mir.MOperand, cpu: cost_mod.CpuModel) InstInfo {
            return switch (inst.target_opcode) {
                1 => .{ .latency = cpu.load_lat, .mem = .load },
                10 => .{ .latency = cpu.int_alu_lat, .writes_flags = true },
                11 => .{ .latency = cpu.int_alu_lat, .reads_flags = true },
                else => .{ .latency = cpu.int_alu_lat },
            };
        }
    };

    const posOf = struct {
        fn find(list: []const mir.MInstId, id: mir.MInstId) usize {
            for (list, 0..) |x, i| {
                if (mir.MInstId.eql(x, id)) return i;
            }
            unreachable;
        }
    }.find;

    var mf = mir.MFunction.init(testing.allocator, .invalid);
    defer mf.deinit();
    const bb = try mf.createBlock();

    // m0 reads x0 (WAR before m1 writes x0)
    const m0 = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 0 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    // m1 writes x0 (long latency load; MUST stay after m0 due to WAR, before m2 due to WAW, before m3 due to RAW)
    const m1 = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 1 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(5) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    // m2 reads x0 (RAW from m1) and writes flags
    const m2 = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 10 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(2) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    // m3 reads flags (must stay after m2) and writes x0 (WAW after m1, WAR after m2)
    const m3 = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 11 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(3) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    // m4 clobbers x0 (must stay after m3)
    const m4 = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 0, .clobber_gpr_mask = 1 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(4) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
    });
    // m5 independent long load (can move up to hide latency, does not touch x0 or flags)
    const m5 = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 1 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(9) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(10) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });

    const ri = RegInfo.forTarget(target_mod.Target.aarch64_macos);
    const cpu = cost_mod.CpuModel.forTune(.aarch64, .apple_m);
    _ = run(&mf, &ri, cpu, Policy{});

    const out = mf.blocks.items[0].insts.items;
    try testing.expect(posOf(out, m0) < posOf(out, m1));
    try testing.expect(posOf(out, m1) < posOf(out, m2));
    try testing.expect(posOf(out, m2) < posOf(out, m3));
    try testing.expect(posOf(out, m3) < posOf(out, m4));
    try testing.expect(posOf(out, m5) < posOf(out, m4));
}

test "M05P/P3.4 general memory ordering and independent spill slots" {
    const testing = std.testing;
    const target_mod = @import("../target/target.zig");
    const Policy = struct {
        pub fn classifyTargetOp(_: @This(), inst: mir.MInst, _: []const mir.MOperand, cpu: cost_mod.CpuModel) InstInfo {
            return switch (inst.target_opcode) {
                1 => .{ .latency = cpu.load_lat, .mem = .load },
                2 => .{ .latency = cpu.store_lat, .mem = .store },
                else => .{ .latency = cpu.int_alu_lat },
            };
        }
    };

    const posOf = struct {
        fn find(list: []const mir.MInstId, id: mir.MInstId) usize {
            for (list, 0..) |x, i| {
                if (mir.MInstId.eql(x, id)) return i;
            }
            unreachable;
        }
    }.find;

    var mf = mir.MFunction.init(testing.allocator, .invalid);
    defer mf.deinit();
    const bb = try mf.createBlock();

    const s0 = try mf.appendInst(bb, .{ .op = .spill_store }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .frame_slot = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    const st = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 2 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(2) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(3) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    // General load MUST stay after general store.
    const ld = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 1 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(4) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(5) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    // Spill reload from slot 0 MUST stay after s0 (same slot).
    const r0 = try mf.appendInst(bb, .{ .op = .spill_reload }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(6) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .frame_slot = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    // Spill reload from slot 1 can hoist ahead of general store st!
    const r1 = try mf.appendInst(bb, .{ .op = .spill_reload }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(7) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .frame_slot = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    // Consumer of r1 gives r1 highest critical-path height.
    const use_r1 = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 0 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(8) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(7) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });

    const ri = RegInfo.forTarget(target_mod.Target.aarch64_macos);
    const cpu = cost_mod.CpuModel.forTune(.aarch64, .apple_m);
    _ = run(&mf, &ri, cpu, Policy{});

    const out = mf.blocks.items[0].insts.items;
    try testing.expect(posOf(out, st) < posOf(out, ld));
    try testing.expect(posOf(out, s0) < posOf(out, r0));
    try testing.expect(posOf(out, r1) < posOf(out, st));
    try testing.expect(posOf(out, r1) < posOf(out, use_r1));
}

test "M05P/P3.4 barriers and scratch registers prevent reordering across them" {
    const testing = std.testing;
    const target_mod = @import("../target/target.zig");
    const Policy = struct {
        pub fn classifyTargetOp(_: @This(), inst: mir.MInst, _: []const mir.MOperand, cpu: cost_mod.CpuModel) InstInfo {
            return switch (inst.target_opcode) {
                1 => .{ .latency = cpu.load_lat, .mem = .load },
                else => .{ .latency = cpu.int_alu_lat },
            };
        }
    };

    const posOf = struct {
        fn find(list: []const mir.MInstId, id: mir.MInstId) usize {
            for (list, 0..) |x, i| {
                if (mir.MInstId.eql(x, id)) return i;
            }
            unreachable;
        }
    }.find;

    var mf = mir.MFunction.init(testing.allocator, .invalid);
    defer mf.deinit();
    const bb = try mf.createBlock();
    const ri = RegInfo.forTarget(target_mod.Target.aarch64_macos);

    // Region before scratch barrier.
    const pre1 = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 0 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(0) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
    });
    const pre2 = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 0 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(1) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
    });
    const scr = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 0 }, &.{
        .{ .kind = .{ .reg = .{ .preg = ri.gpr_scratch[0] } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
    });
    // Long load after scratch barrier MUST NOT cross scr.
    const ld_after_scr = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 1 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(2) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(3) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    const call_bar = try mf.appendInst(bb, .{ .op = .nop, .is_call = true }, &.{});
    // Long load after call barrier MUST NOT cross call_bar.
    const ld_after_call = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 1 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(4) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(5) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    const term_bar = try mf.appendInst(bb, .{ .op = .nop, .is_terminator = true }, &.{});
    const ld_after_term = try mf.appendInst(bb, .{ .op = .target_op, .target_opcode = 1 }, &.{
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(6) } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .reg = .{ .preg = abi.PReg.gpr(7) } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });

    const cpu = cost_mod.CpuModel.forTune(.aarch64, .apple_m);
    _ = run(&mf, &ri, cpu, Policy{});

    const out = mf.blocks.items[0].insts.items;
    try testing.expect(posOf(out, pre1) < posOf(out, scr));
    try testing.expect(posOf(out, pre2) < posOf(out, scr));
    try testing.expect(posOf(out, scr) < posOf(out, ld_after_scr));
    try testing.expect(posOf(out, ld_after_scr) < posOf(out, call_bar));
    try testing.expect(posOf(out, call_bar) < posOf(out, ld_after_call));
    try testing.expect(posOf(out, ld_after_call) < posOf(out, term_bar));
    try testing.expect(posOf(out, term_bar) < posOf(out, ld_after_term));
}
