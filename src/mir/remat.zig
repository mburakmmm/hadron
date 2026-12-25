//! O(N) rematerialization analysis and emission for `.priority_backtracking` (M05P/P2.2).
//!
//! Identifies single-def, non-tied, side-effect-free constants, frame/symbol addresses, and
//! zero-initialized `vec128` splats (x86-64). When the backtracking allocator cannot assign a
//! register to one of these intervals, it marks the location `.remat` instead of allocating a
//! spill slot: the defining instruction is skipped and the value is re-materialized at each use.
const std = @import("std");
const ids = @import("../core/ids.zig");
const target_mod = @import("../target/target.zig");
const abi = @import("../targets/aarch64/abi.zig");
const mir = @import("mir.zig");
const RegInfo = @import("reginfo.zig").RegInfo;
const regalloc = @import("regalloc.zig");
const a64_sel = @import("../targets/aarch64/selector.zig");
const x86_isel = @import("../targets/x86_64/isel.zig");

pub const RematKind = union(enum) {
    const_int: i64,
    const_fp: u64,
    x64_fconst: struct { bits: u64, is64: bool },
    addr_frame: u32,
    addr_sym: ids.SymbolId,
};

pub const RematEntry = struct {
    def_inst: mir.MInstId,
    class: mir.RegClass,
    kind: RematKind,
};

pub const RematTable = struct {
    allocator: std.mem.Allocator,
    entries: []?RematEntry,
    def_to_vreg: std.AutoHashMapUnmanaged(u32, u32) = .empty,
    count: u32 = 0,

    pub fn deinit(self: *RematTable) void {
        if (self.entries.len > 0) self.allocator.free(self.entries);
        self.def_to_vreg.deinit(self.allocator);
    }

    pub fn get(self: *const RematTable, v_idx: u32) ?RematEntry {
        if (v_idx >= self.entries.len) return null;
        return self.entries[v_idx];
    }

    /// Lazily populated only when at least one vreg is actually marked `.remat`.
    pub fn buildDefSkipMap(self: *RematTable) !void {
        if (self.def_to_vreg.count() > 0 or self.count == 0) return;
        for (self.entries, 0..) |ent_opt, v_idx| {
            const ent = ent_opt orelse continue;
            try self.def_to_vreg.put(self.allocator, @intCast(ent.def_inst.toIndex().?), @intCast(v_idx));
        }
    }

    /// Returns the rematerializable vreg defined by `inst_id`, if any.
    pub fn vregDefinedBy(self: *const RematTable, inst_id: mir.MInstId) ?u32 {
        if (self.def_to_vreg.count() == 0) return null;
        return self.def_to_vreg.get(@intCast(inst_id.toIndex().?));
    }

    /// True if `entry` clobbers `gpr_scratch[0]` (`ip0` on AArch64, `r11` on x86-64) when emitted.
    pub fn clobbersGprScratch0(entry: RematEntry) bool {
        return switch (entry.kind) {
            .const_fp, .x64_fconst => true,
            .const_int, .addr_frame, .addr_sym => false,
        };
    }
};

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

/// Scans `mfunc` once and records every single-def, non-tied rematerializable vreg.
pub fn analyze(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    mfunc: *const mir.MFunction,
    intervals: []const regalloc.LiveInterval,
) !RematTable {
    _ = intervals;
    const n_vregs = mfunc.vregs.items.len;
    var table: RematTable = .{
        .allocator = allocator,
        .entries = &.{},
    };
    errdefer table.deinit();
    if (n_vregs == 0) return table;

    const VregScan = struct {
        defs: u16 = 0,
        uses: u16 = 0,
        inst: u32 = std.math.maxInt(u32),
    };
    const scan = try allocator.alloc(VregScan, n_vregs);
    defer allocator.free(scan);
    @memset(scan, .{});

    for (mfunc.block_order.items) |bid| {
        const blk = &mfunc.blocks.items[bid.toIndex().?];
        for (blk.insts.items) |iid| {
            const raw_iid: u32 = @intCast(iid.toIndex().?);
            for (mfunc.instOperands(iid)) |op| {
                if (op.kind != .reg or op.kind.reg != .vreg) continue;
                const v_idx = op.kind.reg.vreg.toIndex().?;
                if (op.role == .tied_def_use) {
                    scan[v_idx].defs = 2; // never rematerialize tied def-use vregs
                    scan[v_idx].uses +|= 1;
                } else if (op.role == .use) {
                    scan[v_idx].uses +|= 1;
                } else if (op.role == .def or op.role == .early_clobber_def) {
                    scan[v_idx].defs +|= 1;
                    if (scan[v_idx].defs == 1) scan[v_idx].inst = raw_iid;
                }
            }
        }
    }

    for (0..n_vregs) |v_idx| {
        if (scan[v_idx].defs != 1) continue;
        if (scan[v_idx].inst == std.math.maxInt(u32)) continue;
        const iid: mir.MInstId = @fromBackingInt(scan[v_idx].inst);
        const inst = mfunc.insts.items[iid.toIndex().?];
        if (inst.has_side_effects or inst.is_call or inst.is_terminator) continue;
        const ops = mfunc.instOperands(iid);
        if (ops.len < 2) continue;
        if (ops[0].role != .def or ops[0].constraint != .any_in_class) continue;
        if (ops[0].kind != .reg or ops[0].kind.reg != .vreg or ops[0].kind.reg.vreg.toIndex().? != v_idx) continue;

        const raw_cls = mfunc.vregs.items[v_idx];
        if (raw_cls == .flags) continue;
        const cls = canonicalClass(raw_cls);

        const kind_opt: ?RematKind = switch (inst.op) {
            .const_int => if (ops.len == 2 and ops[1].kind == .imm_i64 and (cls == .gpr32 or cls == .gpr64))
                .{ .const_int = ops[1].kind.imm_i64 }
            else
                null,
            .const_fp => if (target.arch == .aarch64 and ops.len == 2 and ops[1].kind == .imm_u64 and (cls == .fp32 or cls == .fp64))
                .{ .const_fp = ops[1].kind.imm_u64 }
            else
                null,
            .target_op => switch (target.arch) {
                .x86_64 => blk: {
                    const xop: x86_isel.X86Op = @fromBackingInt(@intCast(inst.target_opcode));
                    switch (xop) {
                        .fconst => {
                            if (ops.len != 4 or (cls != .fp32 and cls != .fp64)) break :blk null;
                            if (ops[1].role != .early_clobber_def or ops[1].kind != .reg or ops[1].kind.reg != .vreg) break :blk null;
                            const scratch_idx = ops[1].kind.reg.vreg.toIndex().?;
                            if (scratch_idx >= scan.len or scan[scratch_idx].uses != 0) break :blk null;
                            if (ops[2].kind != .imm_i64 or ops[3].kind != .imm_i64) break :blk null;
                            break :blk .{ .x64_fconst = .{
                                .bits = @bitCast(ops[2].kind.imm_i64),
                                .is64 = ops[3].kind.imm_i64 != 0,
                            } };
                        },
                        .lea_frame => {
                            if (ops.len == 2 and ops[1].kind == .frame_slot and cls == .gpr64) {
                                break :blk .{ .addr_frame = ops[1].kind.frame_slot };
                            }
                            break :blk null;
                        },
                        .lea_sym => {
                            if (ops.len == 2 and ops[1].kind == .symbol and cls == .gpr64) {
                                break :blk .{ .addr_sym = ops[1].kind.symbol };
                            }
                            break :blk null;
                        },
                        .vzero => break :blk if (cls == .vec128 or cls == .vec256) .{ .x64_fconst = .{ .bits = 0, .is64 = true } } else null,
                        .vsplat => {
                            // Zero-initialized vec128 splat rematerializes as a single `pxor`/`vpxor`.
                            if (ops.len != 4 or cls != .vec128) break :blk null;
                            if (ops[3].kind != .imm_i64 or ops[3].kind.imm_i64 != 0) break :blk null;
                            if (ops[1].kind != .reg or ops[1].kind.reg != .vreg) break :blk null;
                            const src_idx = ops[1].kind.reg.vreg.toIndex().?;
                            if (scan[src_idx].defs != 1) break :blk null;
                            if (scan[src_idx].inst == std.math.maxInt(u32)) break :blk null;
                            const src_iid: mir.MInstId = @fromBackingInt(scan[src_idx].inst);
                            const src_inst = mfunc.insts.items[src_iid.toIndex().?];
                            const src_ops = mfunc.instOperands(src_iid);
                            if (src_inst.op == .const_int and src_ops.len == 2 and
                                src_ops[1].kind == .imm_i64 and src_ops[1].kind.imm_i64 == 0)
                            {
                                break :blk .{ .x64_fconst = .{ .bits = 0, .is64 = true } };
                            }
                            break :blk null;
                        },
                        else => break :blk null,
                    }
                },
                .aarch64 => blk: {
                    const aop: a64_sel.AArch64Op = @fromBackingInt(@intCast(inst.target_opcode));
                    switch (aop) {
                        .frame_addr => {
                            if (ops.len == 2 and ops[1].kind == .frame_slot and cls == .gpr64) {
                                break :blk .{ .addr_frame = ops[1].kind.frame_slot };
                            }
                            break :blk null;
                        },
                        .addr_sym => {
                            if (ops.len == 2 and ops[1].kind == .symbol and cls == .gpr64) {
                                break :blk .{ .addr_sym = ops[1].kind.symbol };
                            }
                            break :blk null;
                        },
                        else => break :blk null,
                    }
                },
            },
            else => null,
        };

        if (kind_opt) |kind| {
            if (table.entries.len == 0) {
                table.entries = try allocator.alloc(?RematEntry, n_vregs);
                @memset(table.entries, null);
            }
            table.entries[v_idx] = .{ .def_inst = iid, .class = cls, .kind = kind };
            table.count += 1;
        }
    }

    return table;
}

/// Emits the rematerialized instruction defining `dst_preg`.
/// Note: `.const_fp` (AArch64) and `.x64_fconst` (x86-64) clobber `ri.gpr_scratch[0]`.
pub fn emitRemat(
    ri: *const RegInfo,
    mfunc: *mir.MFunction,
    target: target_mod.Target,
    out_insts: *std.ArrayList(mir.MInstId),
    entry: RematEntry,
    dst_preg: abi.PReg,
) !void {
    const cls = entry.class;
    const id = switch (entry.kind) {
        .const_int => |imm_v| try mfunc.createInst(.{ .op = .const_int }, &.{
            .{ .kind = .{ .reg = .{ .preg = dst_preg } }, .role = .def, .constraint = .{ .any_in_class = cls } },
            .{ .kind = .{ .imm_i64 = imm_v }, .role = .use, .constraint = .{ .any_in_class = cls } },
        }),
        .const_fp => |bits| try mfunc.createInst(.{ .op = .const_fp }, &.{
            .{ .kind = .{ .reg = .{ .preg = dst_preg } }, .role = .def, .constraint = .{ .any_in_class = cls } },
            .{ .kind = .{ .imm_u64 = bits }, .role = .use, .constraint = .{ .any_in_class = cls } },
        }),
        .x64_fconst => |fc| try mfunc.createInst(.{ .op = .target_op, .target_opcode = @backingInt(x86_isel.X86Op.fconst) }, &.{
            .{ .kind = .{ .reg = .{ .preg = dst_preg } }, .role = .def, .constraint = .{ .any_in_class = cls } },
            .{ .kind = .{ .reg = .{ .preg = ri.gpr_scratch[0] } }, .role = .early_clobber_def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_i64 = @bitCast(fc.bits) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_i64 = @intFromBool(fc.is64) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        }),
        .addr_frame => |slot| blk: {
            const top: u16 = switch (target.arch) {
                .x86_64 => @backingInt(x86_isel.X86Op.lea_frame),
                .aarch64 => @backingInt(a64_sel.AArch64Op.frame_addr),
            };
            break :blk try mfunc.createInst(.{ .op = .target_op, .target_opcode = top }, &.{
                .{ .kind = .{ .reg = .{ .preg = dst_preg } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                .{ .kind = .{ .frame_slot = slot }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            });
        },
        .addr_sym => |sym| blk: {
            const top: u16 = switch (target.arch) {
                .x86_64 => @backingInt(x86_isel.X86Op.lea_sym),
                .aarch64 => @backingInt(a64_sel.AArch64Op.addr_sym),
            };
            break :blk try mfunc.createInst(.{ .op = .target_op, .target_opcode = top }, &.{
                .{ .kind = .{ .reg = .{ .preg = dst_preg } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
                .{ .kind = .{ .symbol = sym }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            });
        },
    };
    try out_insts.append(mfunc.allocator, id);
}

// ── Unit tests (M05P/P2.2) ─────────────────────────────────────────────────────────────────────

test "M05P/P2.2 rematerializes x86-64 const_int, lea_frame, lea_sym, fconst, and zero vec128 without spills" {
    const testing = std.testing;
    const target = target_mod.Target.x86_64_linux;
    var mf = mir.MFunction.init(testing.allocator, @fromBackingInt(@intCast(0)));
    defer mf.deinit();

    const b0 = try mf.createBlock();
    const slot = try mf.addFrameSlot(8, 8);
    const sym: ids.SymbolId = @fromBackingInt(@intCast(42));

    // Create 12 live GPR constants + 1 frame addr + 1 sym addr + 14 live XMM fconst + 1 zero vec128
    // to force register pressure beyond x86-64's allocatable set (11 GPR, 13 XMM).
    var gprs: [14]mir.VReg = undefined;
    for (0..12) |i| {
        gprs[i] = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
            .{ .kind = .{ .reg = .{ .vreg = gprs[i] } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_i64 = @intCast(i + 10) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
    }
    gprs[12] = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(x86_isel.X86Op.lea_frame) }, &.{
        .{ .kind = .{ .reg = .{ .vreg = gprs[12] } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .frame_slot = slot }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    gprs[13] = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(x86_isel.X86Op.lea_sym) }, &.{
        .{ .kind = .{ .reg = .{ .vreg = gprs[13] } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .symbol = sym }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });

    var fps: [14]mir.VReg = undefined;
    for (0..14) |i| {
        fps[i] = try mf.newVReg(.fp64);
        const scratch_ec = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(x86_isel.X86Op.fconst) }, &.{
            .{ .kind = .{ .reg = .{ .vreg = fps[i] } }, .role = .def, .constraint = .{ .any_in_class = .fp64 } },
            .{ .kind = .{ .reg = .{ .vreg = scratch_ec } }, .role = .early_clobber_def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_i64 = @intCast(i + 1) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_i64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
    }
    const zero_i = try mf.newVReg(.gpr32);
    _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = zero_i } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
        .{ .kind = .{ .imm_i64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
    });
    const zero_v = try mf.newVReg(.vec128);
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(x86_isel.X86Op.vsplat) }, &.{
        .{ .kind = .{ .reg = .{ .vreg = zero_v } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
        .{ .kind = .{ .reg = .{ .vreg = zero_i } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        .{ .kind = .{ .imm_i64 = 4 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });

    // Keep every value live until the end via pairwise sinks.
    var gacc = gprs[0];
    for (gprs[1..]) |v| {
        const nxt = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 0 }, &.{
            .{ .kind = .{ .reg = .{ .vreg = nxt } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .vreg = gacc } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
        gacc = nxt;
    }
    var facc = fps[0];
    for (fps[1..]) |v| {
        const nxt = try mf.newVReg(.fp64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 0 }, &.{
            .{ .kind = .{ .reg = .{ .vreg = nxt } }, .role = .def, .constraint = .{ .any_in_class = .fp64 } },
            .{ .kind = .{ .reg = .{ .vreg = facc } }, .role = .use, .constraint = .{ .any_in_class = .fp64 } },
            .{ .kind = .{ .reg = .{ .vreg = v } }, .role = .use, .constraint = .{ .any_in_class = .fp64 } },
        });
        facc = nxt;
    }
    const v_sink = try mf.newVReg(.vec128);
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 0 }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v_sink } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
        .{ .kind = .{ .reg = .{ .vreg = zero_v } }, .role = .use, .constraint = .{ .any_in_class = .vec128 } },
    });
    _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = gacc } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
    });

    const res = try regalloc.allocateWithStrategy(testing.allocator, target, &mf, .priority_backtracking);
    try testing.expect(res.remat_count > 0);
    try testing.expectEqual(@as(u32, 0), res.spill_slot_count);
    try testing.expectEqual(@as(u32, 0), res.store_count);
    try testing.expectEqual(@as(u32, 0), res.reload_count);
}

test "M05P/P2.2 rejects multi-def, tied_def_use, used fconst scratch, and non-zero vsplat" {
    const testing = std.testing;
    const target = target_mod.Target.x86_64_linux;
    var mf = mir.MFunction.init(testing.allocator, @fromBackingInt(@intCast(0)));
    defer mf.deinit();

    const b0 = try mf.createBlock();
    // 1. Multi-def const_int
    const v_multi = try mf.newVReg(.gpr64);
    for (0..2) |i| {
        _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
            .{ .kind = .{ .reg = .{ .vreg = v_multi } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_i64 = @intCast(i) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
    }
    // 2. Tied_def_use vreg
    const v_tied = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v_tied } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 5 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 0 }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v_tied } }, .role = .tied_def_use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    // 3. fconst whose early_clobber_def scratch has use_count > 0
    const v_fc = try mf.newVReg(.fp64);
    const v_sc = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(x86_isel.X86Op.fconst) }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v_fc } }, .role = .def, .constraint = .{ .any_in_class = .fp64 } },
        .{ .kind = .{ .reg = .{ .vreg = v_sc } }, .role = .early_clobber_def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 7 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    // 4. Non-zero vsplat
    const v_nz = try mf.newVReg(.gpr32);
    _ = try mf.appendInst(b0, .{ .op = .const_int }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v_nz } }, .role = .def, .constraint = .{ .any_in_class = .gpr32 } },
        .{ .kind = .{ .imm_i64 = 3 }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
    });
    const v_nzv = try mf.newVReg(.vec128);
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(x86_isel.X86Op.vsplat) }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v_nzv } }, .role = .def, .constraint = .{ .any_in_class = .vec128 } },
        .{ .kind = .{ .reg = .{ .vreg = v_nz } }, .role = .use, .constraint = .{ .any_in_class = .gpr32 } },
        .{ .kind = .{ .imm_i64 = 4 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .imm_i64 = 0 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });

    const n = mf.vregs.items.len;
    const ivs = try testing.allocator.alloc(regalloc.LiveInterval, n);
    defer testing.allocator.free(ivs);
    for (0..n) |i| ivs[i] = .{ .vreg_idx = @intCast(i), .class = mf.vregs.items[i] };
    // Add a real `.use` of `v_sc` so `fconst` scratch is live and must NOT be rematerialized.
    _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v_sc } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
    });

    var rt = try analyze(testing.allocator, target, &mf, ivs);
    defer rt.deinit();

    try testing.expect(rt.get(@intCast(v_multi.toIndex().?)) == null);
    try testing.expect(rt.get(@intCast(v_tied.toIndex().?)) == null);
    try testing.expect(rt.get(@intCast(v_fc.toIndex().?)) == null);
    try testing.expect(rt.get(@intCast(v_nzv.toIndex().?)) == null);
    // The scalar const_int v_nz itself IS still rematerializable.
    try testing.expect(rt.get(@intCast(v_nz.toIndex().?)) != null);
}

test "M05P/P2.2 FP remat runs before GPR reload so gpr_scratch[0] is never clobbered" {
    const testing = std.testing;
    const target = target_mod.Target.x86_64_linux;
    const ri = RegInfo.forTarget(target);
    var mf = mir.MFunction.init(testing.allocator, @fromBackingInt(@intCast(0)));
    defer mf.deinit();

    const b0 = try mf.createBlock();
    // 14 computed GPRs so at least 3 spill (computed values are NOT rematerializable).
    var gprs: [14]mir.VReg = undefined;
    for (0..14) |i| {
        gprs[i] = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 0 }, &.{
            .{ .kind = .{ .reg = .{ .vreg = gprs[i] } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_i64 = @intCast(i) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
    }
    // 15 FP fconsts so at least 2 rematerialize.
    var fps: [15]mir.VReg = undefined;
    for (0..15) |i| {
        fps[i] = try mf.newVReg(.fp64);
        const sc = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(x86_isel.X86Op.fconst) }, &.{
            .{ .kind = .{ .reg = .{ .vreg = fps[i] } }, .role = .def, .constraint = .{ .any_in_class = .fp64 } },
            .{ .kind = .{ .reg = .{ .vreg = sc } }, .role = .early_clobber_def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_i64 = @intCast(i + 1) }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .imm_i64 = 1 }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
        });
    }
    // Sink pairs of (gpr, fp) in the same instruction so a rematted fp and spilled gpr coexist.
    for (0..14) |i| {
        const d = try mf.newVReg(.gpr64);
        _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 0 }, &.{
            .{ .kind = .{ .reg = .{ .vreg = d } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .vreg = gprs[i] } }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
            .{ .kind = .{ .reg = .{ .vreg = fps[i] } }, .role = .use, .constraint = .{ .any_in_class = .fp64 } },
        });
    }
    const fd = try mf.newVReg(.fp64);
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = 0 }, &.{
        .{ .kind = .{ .reg = .{ .vreg = fd } }, .role = .def, .constraint = .{ .any_in_class = .fp64 } },
        .{ .kind = .{ .reg = .{ .vreg = fps[14] } }, .role = .use, .constraint = .{ .any_in_class = .fp64 } },
    });
    _ = try mf.appendInst(b0, .{ .op = .ret, .is_terminator = true }, &.{
        .{ .kind = .{ .reg = .{ .vreg = gprs[0] } }, .role = .use, .constraint = .{ .fixed = abi.PReg.gpr(0) } },
    });

    const res = try regalloc.allocateWithStrategy(testing.allocator, target, &mf, .priority_backtracking);
    try testing.expect(res.remat_count > 0);
    try testing.expect(res.spill_slot_count > 0);

    // Check that whenever an emitted `fconst` precedes a `target_op` using `gpr_scratch[0]`,
    // no `spill_reload` into `gpr_scratch[0]` appeared before that `fconst` in the same group.
    const scratch0 = ri.gpr_scratch[0];
    var saw_gpr_reload_s0 = false;
    for (mf.blocks.items[b0.toIndex().?].insts.items) |iid| {
        const inst = mf.insts.items[iid.toIndex().?];
        const ops = mf.instOperands(iid);
        if (inst.op == .spill_reload and ops[0].kind == .reg and ops[0].kind.reg == .preg and abi.PReg.eql(ops[0].kind.reg.preg, scratch0)) {
            saw_gpr_reload_s0 = true;
        } else if (inst.op == .target_op and inst.target_opcode == @backingInt(x86_isel.X86Op.fconst)) {
            try testing.expect(!saw_gpr_reload_s0);
        } else if (inst.op == .target_op) {
            saw_gpr_reload_s0 = false;
        }
    }
}

test "M05P/P2.2 AArch64 rematerializes const_fp, frame_addr, and addr_sym" {
    const testing = std.testing;
    const target = target_mod.Target.aarch64_linux;
    var mf = mir.MFunction.init(testing.allocator, @fromBackingInt(@intCast(0)));
    defer mf.deinit();

    const b0 = try mf.createBlock();
    const slot = try mf.addFrameSlot(16, 16);
    const sym: ids.SymbolId = @fromBackingInt(@intCast(7));

    const v_fp = try mf.newVReg(.fp64);
    _ = try mf.appendInst(b0, .{ .op = .const_fp }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v_fp } }, .role = .def, .constraint = .{ .any_in_class = .fp64 } },
        .{ .kind = .{ .imm_u64 = 0x3ff0_0000_0000_0000 }, .role = .use, .constraint = .{ .any_in_class = .fp64 } },
    });
    const v_fr = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(a64_sel.AArch64Op.frame_addr) }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v_fr } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .frame_slot = slot }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });
    const v_sy = try mf.newVReg(.gpr64);
    _ = try mf.appendInst(b0, .{ .op = .target_op, .target_opcode = @backingInt(a64_sel.AArch64Op.addr_sym) }, &.{
        .{ .kind = .{ .reg = .{ .vreg = v_sy } }, .role = .def, .constraint = .{ .any_in_class = .gpr64 } },
        .{ .kind = .{ .symbol = sym }, .role = .use, .constraint = .{ .any_in_class = .gpr64 } },
    });

    const ivs = [_]regalloc.LiveInterval{
        .{ .vreg_idx = 0, .class = .fp64 },
        .{ .vreg_idx = 1, .class = .gpr64 },
        .{ .vreg_idx = 2, .class = .gpr64 },
    };
    var rt = try analyze(testing.allocator, target, &mf, &ivs);
    defer rt.deinit();

    try testing.expectEqual(@as(u32, 3), rt.count);
    try testing.expect(rt.get(0).?.kind == .const_fp);
    try testing.expect(rt.get(1).?.kind == .addr_frame);
    try testing.expect(rt.get(2).?.kind == .addr_sym);
}
