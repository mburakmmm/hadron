const std = @import("std");
const ids = @import("../core/ids.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const target_mod = @import("../target/target.zig");
const layout_mod = @import("../target/layout.zig");
const analysis_mod = @import("analysis_manager.zig");
const cfg_mod = @import("cfg.zig");
const use_def_mod = @import("use_def.zig");
const effects_mod = @import("effects.zig");
const budget_mod = @import("budget.zig");
const alias_mod = @import("alias.zig");
const memory_ssa_mod = @import("memory_ssa.zig");

const ScopedLoad = struct {
    scope_depth: u32,
    inst: ids.InstId,
    val: ids.ValueId,
    ty: ids.TypeId,
    align_bytes: u32,
    clobber: memory_ssa_mod.MemNodeId,
    loc: alias_mod.MemoryLocation,
};

fn memAlignBytes(func: *const module_mod.Function, inst_id: ids.InstId) u32 {
    const extra = func.instExtra(inst_id) orelse .none;
    if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null) {
        return extra.mem_attrs.align_bytes.?;
    }
    return 1;
}

fn isProvenSafeStackAccess(
    aa: *const alias_mod.AliasAnalysis,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    loc: alias_mod.MemoryLocation,
    access_align: u32,
) bool {
    _ = mod;
    _ = func;
    if (loc.base != .stackalloc) return false;
    const info = aa.getStackAllocInfo(loc.base.stackalloc) orelse return false;
    const total = info.total_bytes orelse return false;
    const off = loc.offset orelse return false;
    const sz = loc.size orelse return false;
    if (off < 0 or sz == 0) return false;
    const off_u: u64 = @intCast(off);
    const end_u = std.math.add(u64, off_u, sz) catch return false;
    if (end_u > total) return false;
    if (access_align == 0) return false;
    if (access_align > info.align_bytes) return false;
    if ((off_u % access_align) != 0) return false;
    return true;
}

fn instProvenNonTrapping(
    aa: *const alias_mod.AliasAnalysis,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    inst_id: ids.InstId,
    target: target_mod.Target,
) bool {
    const eff = effects_mod.classifyInst(func, inst_id);
    if (!eff.may_trap) return true;
    if (eff.is_volatile) return false;

    const inst = func.insts.items[inst_id.toIndex() orelse return false];
    const hop = opcodes.fromId(inst.opcode) orelse return false;
    switch (hop) {
        .load => {
            const ptr_v = alias_mod.AliasAnalysis.instPtrOperand(func, inst_id, 0) orelse return false;
            const tl = layout_mod.layoutOf(target, &mod.types, inst.ty) catch return false;
            const loc = aa.resolveLocation(mod, func, ptr_v, tl.size);
            return isProvenSafeStackAccess(aa, mod, func, loc, memAlignBytes(func, inst_id));
        },
        .store => {
            const ptr_v = alias_mod.AliasAnalysis.instPtrOperand(func, inst_id, 0) orelse return false;
            const val_v = alias_mod.AliasAnalysis.instPtrOperand(func, inst_id, 1) orelse return false;
            const vty = func.values.items[val_v.toIndex() orelse return false].ty;
            const tl = layout_mod.layoutOf(target, &mod.types, vty) catch return false;
            const loc = aa.resolveLocation(mod, func, ptr_v, tl.size);
            return isProvenSafeStackAccess(aa, mod, func, loc, memAlignBytes(func, inst_id));
        },
        else => return false,
    }
}

/// Whether a load or store is left that the pass could remove.
fn touchesMemory(func: *const module_mod.Function) bool {
    for (func.insts.items) |inst| {
        if (!inst.alive) continue;
        const op = opcodes.fromId(inst.opcode) orelse continue;
        if (op == .load or op == .store) return true;
    }
    return false;
}

/// Runs MemorySSA-backed store-to-load forwarding, dominated redundant load elimination,
/// and conservative dead store elimination (DSE) on one function.
pub fn run(
    allocator: std.mem.Allocator,
    am: *analysis_mod.AnalysisManager,
    mod: *module_mod.Module,
    func_id: ids.FuncId,
    target: target_mod.Target,
    budget: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) error{ InvalidFunction, OutOfMemory }!bool {
    const f_idx = func_id.toIndex() orelse return error.InvalidFunction;
    const func = &mod.functions.items[f_idx];
    if (func.is_declaration or budget.exhausted or !touchesMemory(func)) return false;

    const cfg = try am.getCfg(mod, func_id);
    const ud = try am.getUseDef(mod, func_id);

    var aa = try alias_mod.AliasAnalysis.compute(allocator, mod, func_id, ud, target);
    defer aa.deinit(allocator);
    try aa.findCounters(allocator, mod, func, cfg);

    var mssa = try memory_ssa_mod.MemorySSA.compute(allocator, mod, func_id, cfg, budget);
    defer mssa.deinit(allocator);

    const num_insts = func.insts.items.len;
    const num_blocks = cfg.num_blocks;

    // Assign canonical per-block instruction position indices for fast same-block dominance check.
    const inst_pos = try allocator.alloc(u32, num_insts);
    defer allocator.free(inst_pos);
    @memset(inst_pos, 0);
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.insts.items, 0..) |iid, pos| {
            inst_pos[iid.toIndex().?] = @intCast(pos);
        }
    }

    var changed = false;

    // -------------------------------------------------------------------------
    // Pass A: Dominator-tree Store-to-Load Forwarding & Redundant Load Elimination
    // -------------------------------------------------------------------------
    const dom_child_offsets = try allocator.alloc(u32, num_blocks + 1);
    defer allocator.free(dom_child_offsets);
    @memset(dom_child_offsets, 0);
    const invalid_u32 = std.math.maxInt(u32);
    for (cfg.rpo) |b_idx| {
        if (b_idx == cfg.entry_block) continue;
        const p = cfg.idom[b_idx];
        if (p != invalid_u32 and p < num_blocks) dom_child_offsets[p + 1] += 1;
    }
    for (1..dom_child_offsets.len) |i| dom_child_offsets[i] += dom_child_offsets[i - 1];
    const dom_children = try allocator.alloc(u32, dom_child_offsets[num_blocks]);
    defer allocator.free(dom_children);
    const child_cursor = try allocator.alloc(u32, num_blocks);
    defer allocator.free(child_cursor);
    @memcpy(child_cursor, dom_child_offsets[0..num_blocks]);
    for (cfg.rpo) |b_idx| {
        if (b_idx == cfg.entry_block) continue;
        const p = cfg.idom[b_idx];
        if (p != invalid_u32 and p < num_blocks) {
            dom_children[child_cursor[p]] = b_idx;
            child_cursor[p] += 1;
        }
    }

    var scoped_loads: std.ArrayList(ScopedLoad) = .empty;
    defer scoped_loads.deinit(allocator);

    const Frame = struct {
        block: u32,
        next_child: u32,
        end_child: u32,
        scope_mark: usize,
    };
    var dfs: std.ArrayList(Frame) = .empty;
    defer dfs.deinit(allocator);

    const visitBlock = struct {
        fn process(
            mod_p: *module_mod.Module,
            func_p: *module_mod.Function,
            f_id: ids.FuncId,
            cfg_p: *const cfg_mod.CfgAnalysis,
            aa_p: *const alias_mod.AliasAnalysis,
            mssa_p: *const memory_ssa_mod.MemorySSA,
            pos_arr: []const u32,
            tgt: target_mod.Target,
            bgt: *budget_mod.WorkBudget,
            rmk: ?*budget_mod.RemarkLog,
            loads_list: *std.ArrayList(ScopedLoad),
            alloc: std.mem.Allocator,
            b: u32,
            d_offsets: []const u32,
            stack: *std.ArrayList(Frame),
            did_change: *bool,
        ) error{OutOfMemory}!void {
            const mark = loads_list.items.len;
            const depth: u32 = @intCast(stack.items.len);
            const bid: ids.BlockId = @fromBackingInt(b);
            const blk = &func_p.blocks.items[b];

            if (blk.alive) {
                for (blk.insts.items) |iid| {
                    if (!bgt.consumeVisit(1)) break;
                    const i_idx = iid.toIndex().?;
                    const inst = func_p.insts.items[i_idx];
                    if (!inst.alive) continue;
                    const hop = opcodes.fromId(inst.opcode) orelse continue;
                    if (hop != .load) continue;

                    const eff = effects_mod.classifyInst(func_p, iid);
                    if (eff.is_volatile) continue;

                    const res = func_p.instResults(iid) orelse continue;
                    if (res.len != 1) continue;
                    const load_val = res[0];
                    const ptr_v = alias_mod.AliasAnalysis.instPtrOperand(func_p, iid, 0) orelse continue;
                    const tl = layout_mod.layoutOf(tgt, &mod_p.types, inst.ty) catch continue;
                    if (tl.size == 0) continue;

                    const load_align = memAlignBytes(func_p, iid);
                    const loc = aa_p.resolveLocation(mod_p, func_p, ptr_v, tl.size);
                    const load_node = mssa_p.nodeForInst(iid) orelse continue;
                    const clobber = mssa_p.getClobberingAccess(aa_p, mod_p, func_p, load_node, loc, 64) orelse continue;

                    // 1. Try Store-to-Load Forwarding from clobbering dominating store.
                    var eliminated = false;
                    const cn = mssa_p.nodes[clobber];
                    if (cn.kind == .def) {
                        if (cn.inst) |store_iid| {
                            const s_idx = store_iid.toIndex().?;
                            const s_inst = func_p.insts.items[s_idx];
                            if (s_inst.alive and opcodes.fromId(s_inst.opcode) == .store) {
                                const s_eff = effects_mod.classifyInst(func_p, store_iid);
                                if (!s_eff.is_volatile) {
                                    const s_ptr = alias_mod.AliasAnalysis.instPtrOperand(func_p, store_iid, 0);
                                    const s_val = alias_mod.AliasAnalysis.instPtrOperand(func_p, store_iid, 1);
                                    if (s_ptr != null and s_val != null) {
                                        const s_val_ty = func_p.values.items[s_val.?.toIndex().?].ty;
                                        const s_align = memAlignBytes(func_p, store_iid);
                                        if (ids.TypeId.eql(s_val_ty, inst.ty) and load_align <= s_align) {
                                            const dominates_load = cfg_p.strictlyDominates(cn.block, bid) or
                                                (ids.BlockId.eql(cn.block, bid) and pos_arr[s_idx] < pos_arr[i_idx]);
                                            if (dominates_load) {
                                                const s_loc = aa_p.resolveLocation(mod_p, func_p, s_ptr.?, tl.size);
                                                if (aa_p.alias(loc, s_loc) == .must_alias) {
                                                    if (bgt.consumeRewrite(1)) {
                                                        _ = use_def_mod.replaceAllUses(func_p, load_val, s_val.?);
                                                        func_p.insts.items[i_idx].alive = false;
                                                        did_change.* = true;
                                                        eliminated = true;
                                                        if (rmk) |rl| try rl.record(.{
                                                            .pass_id = "O1-MEM",
                                                            .func = f_id,
                                                            .kind = .applied,
                                                            .reason = "store-to-load forwarded",
                                                        });
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if (eliminated) continue;

                    // 2. Try Dominated Redundant Load Elimination (RLE).
                    var k = loads_list.items.len;
                    while (k > 0) {
                        k -= 1;
                        const prev = loads_list.items[k];
                        if (prev.clobber != clobber) continue;
                        if (!ids.TypeId.eql(prev.ty, inst.ty)) continue;
                        if (load_align > prev.align_bytes) continue;
                        if (aa_p.alias(loc, prev.loc) == .must_alias) {
                            if (bgt.consumeRewrite(1)) {
                                _ = use_def_mod.replaceAllUses(func_p, load_val, prev.val);
                                func_p.insts.items[i_idx].alive = false;
                                did_change.* = true;
                                eliminated = true;
                                if (rmk) |rl| try rl.record(.{
                                    .pass_id = "O1-MEM",
                                    .func = f_id,
                                    .kind = .applied,
                                    .reason = "redundant load eliminated",
                                });
                            }
                            break;
                        }
                    }

                    if (!eliminated) {
                        try loads_list.append(alloc, .{
                            .scope_depth = depth,
                            .inst = iid,
                            .val = load_val,
                            .ty = inst.ty,
                            .align_bytes = load_align,
                            .clobber = clobber,
                            .loc = loc,
                        });
                    }
                }
            }

            try stack.append(alloc, .{
                .block = b,
                .next_child = d_offsets[b],
                .end_child = d_offsets[b + 1],
                .scope_mark = mark,
            });
        }
    }.process;

    if (num_blocks > 0 and cfg.reachable[cfg.entry_block] and !budget.exhausted) {
        try visitBlock(mod, func, func_id, cfg, &aa, &mssa, inst_pos, target, budget, remarks, &scoped_loads, allocator, cfg.entry_block, dom_child_offsets, &dfs, &changed);
        while (dfs.items.len > 0) {
            const top = &dfs.items[dfs.items.len - 1];
            if (top.next_child < top.end_child and !budget.exhausted) {
                const ch = dom_children[top.next_child];
                top.next_child += 1;
                try visitBlock(mod, func, func_id, cfg, &aa, &mssa, inst_pos, target, budget, remarks, &scoped_loads, allocator, ch, dom_child_offsets, &dfs, &changed);
            } else {
                scoped_loads.shrinkRetainingCapacity(top.scope_mark);
                _ = dfs.pop();
            }
        }
    }

    // Recompute AliasAnalysis if Pass A deleted loads (an unread store may now exist!), else reuse `aa`.
    var aa_dse_owned: ?alias_mod.AliasAnalysis = null;
    defer if (aa_dse_owned) |*owned| owned.deinit(allocator);
    const aa_dse: *const alias_mod.AliasAnalysis = if (changed) blk_recompute: {
        var ud2 = try use_def_mod.UseDefAnalysis.compute(allocator, func);
        defer ud2.deinit(allocator);
        aa_dse_owned = try alias_mod.AliasAnalysis.compute(allocator, mod, func_id, &ud2, target);
        break :blk_recompute &aa_dse_owned.?;
    } else &aa;

    // -------------------------------------------------------------------------
    // Pass B: Conservative Dead Store Elimination (DSE)
    // -------------------------------------------------------------------------
    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        const insts = blk.insts.items;

        for (insts, 0..) |iid1, pos1| {
            if (!budget.consumeVisit(1)) break;
            const i1_idx = iid1.toIndex().?;
            const s1 = func.insts.items[i1_idx];
            if (!s1.alive or opcodes.fromId(s1.opcode) != .store) continue;
            const eff1 = effects_mod.classifyInst(func, iid1);
            if (eff1.is_volatile) continue;

            const ptr1 = alias_mod.AliasAnalysis.instPtrOperand(func, iid1, 0) orelse continue;
            const val1 = alias_mod.AliasAnalysis.instPtrOperand(func, iid1, 1) orelse continue;
            const vty1 = func.values.items[val1.toIndex().?].ty;
            const tl1 = layout_mod.layoutOf(target, &mod.types, vty1) catch continue;
            if (tl1.size == 0) continue;
            const align1 = memAlignBytes(func, iid1);
            const loc1 = aa_dse.resolveLocation(mod, func, ptr1, tl1.size);

            // B1. Store to non-escaping unread stackalloc with proven valid offset & alignment -> dead!
            if (loc1.base == .stackalloc) {
                if (aa_dse.getStackAllocInfo(loc1.base.stackalloc)) |info| {
                    if (!info.escaped and !info.has_reader and isProvenSafeStackAccess(aa_dse, mod, func, loc1, align1)) {
                        if (budget.consumeRewrite(1)) {
                            func.insts.items[i1_idx].alive = false;
                            changed = true;
                            if (remarks) |rl| try rl.record(.{
                                .pass_id = "O1-MEM",
                                .func = func_id,
                                .kind = .applied,
                                .reason = "dead unread stackalloc store eliminated",
                            });
                            continue;
                        }
                    }
                }
            }

            // B2. Same-block overwritten store (`store1` before `store2` with no intervening reader/trap/barrier).
            var j = pos1 + 1;
            while (j < insts.len) : (j += 1) {
                const iid2 = insts[j];
                const i2_idx = iid2.toIndex().?;
                const s2 = func.insts.items[i2_idx];
                if (!s2.alive) continue;

                if (opcodes.fromId(s2.opcode) == .store) {
                    const eff2 = effects_mod.classifyInst(func, iid2);
                    if (!eff2.is_volatile) {
                        if (alias_mod.AliasAnalysis.instPtrOperand(func, iid2, 0)) |ptr2| {
                            if (alias_mod.AliasAnalysis.instPtrOperand(func, iid2, 1)) |val2| {
                                const vty2 = func.values.items[val2.toIndex().?].ty;
                                const tl2 = layout_mod.layoutOf(target, &mod.types, vty2) catch null;
                                if (tl2) |t2| {
                                    const align2 = memAlignBytes(func, iid2);
                                    const loc2 = aa_dse.resolveLocation(mod, func, ptr2, t2.size);
                                    if (align1 <= align2 and aa_dse.alias(loc1, loc2) == .must_alias) {
                                        if (budget.consumeRewrite(1)) {
                                            func.insts.items[i1_idx].alive = false;
                                            changed = true;
                                            if (remarks) |rl| try rl.record(.{
                                                .pass_id = "O1-MEM",
                                                .func = func_id,
                                                .kind = .applied,
                                                .reason = "overwritten store eliminated",
                                            });
                                        }
                                        break;
                                    }
                                }
                            }
                        }
                    }
                }

                // Check whether intermediate instruction blocks overwriting DSE.
                const eff_mid = effects_mod.classifyInst(func, iid2);
                if (eff_mid.is_volatile or eff_mid.is_atomic or eff_mid.may_not_terminate) break;
                if (!instProvenNonTrapping(aa_dse, mod, func, iid2, target)) break;
                if (aa_dse.instModRef(mod, func, iid2, loc1).reads()) break;
            }
        }
    }

    if (changed) am.bumpKeepingCfg(mod, func_id);
    return changed;
}

test "mem_opt forwards stores, eliminates redundant loads and dead stores, and preserves volatiles/traps/escaping aliasing" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @mem_opt_test
        \\extern func @ext(%x: i64) -> i64 [cc(c)]
        \\func @forward_and_dse(%x: i64, %y: i64) -> i64 {
        \\entry:
        \\    %slot = stackalloc.i64 1 [align(8)]
        \\    %other = stackalloc.i64 1 [align(8)]
        \\    store %slot, %x [align(8)]
        \\    store %slot, %y [align(8)]
        \\    store %other, %x [align(8)]
        \\    %c = call @ext(%x)
        \\    %ld1 = load.i64 %slot [align(8)]
        \\    %ld2 = load.i64 %slot [align(8)]
        \\    %s0 = add %ld1, %ld2
        \\    %s1 = add %s0, %c
        \\    ret %s1
        \\}
        \\func @rle_dominated(%cond: bool, %p: ptr<generic>) -> i64 {
        \\entry:
        \\    %v0 = load.i64 %p [align(8)]
        \\    branch %cond, t_blk, f_blk
        \\t_blk:
        \\    %v1 = load.i64 %p [align(8)]
        \\    %sum_t = add %v0, %v1
        \\    jump done(%sum_t)
        \\f_blk:
        \\    jump done(%v0)
        \\done(%out: i64):
        \\    ret %out
        \\}
        \\func @negative_preserve(%p: ptr<generic>, %q: ptr<generic>, %a: i64, %b: i64) -> i64 {
        \\entry:
        \\    %vol_slot = stackalloc.i64 1 [align(8)]
        \\    store %vol_slot, %a [align(8), volatile]
        \\    %vl = load.i64 %vol_slot [align(8), volatile]
        \\    store %p, %a [align(8)]
        \\    %tr = sdiv %a, %b
        \\    store %p, %b [align(8)]
        \\    store %p, %vl [align(8)]
        \\    store %q, %b [align(8)]
        \\    %lp = load.i64 %p [align(8)]
        \\    %r0 = add %lp, %tr
        \\    ret %r0
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    var am = analysis_mod.AnalysisManager.init(std.testing.allocator);
    defer am.deinit();
    var budget = budget_mod.WorkBudget.forOptLevel(1);
    const tgt = target_mod.Target.aarch64_macos;

    // Function 1: @forward_and_dse
    // insts: 0=slot, 1=other, 2=store(slot,x), 3=store(slot,y), 4=store(other,x), 5=call, 6=ld1, 7=ld2
    const c1 = try run(std.testing.allocator, &am, &mod, @fromBackingInt(1), tgt, &budget, null);
    try std.testing.expect(c1);
    const f1 = &mod.functions.items[1];
    try std.testing.expect(!f1.insts.items[2].alive); // overwritten same-block store deleted
    try std.testing.expect(!f1.insts.items[3].alive); // store(slot, y) becomes unread after loads forward to %y -> deleted by DSE!
    try std.testing.expect(!f1.insts.items[4].alive); // unread non-escaping store(other, x) deleted!
    try std.testing.expect(!f1.insts.items[6].alive); // ld1 forwarded to %y
    try std.testing.expect(!f1.insts.items[7].alive); // ld2 forwarded to %y
    try std.testing.expect(f1.insts.items[5].alive); // call preserved

    // Function 2: @rle_dominated
    const c2 = try run(std.testing.allocator, &am, &mod, @fromBackingInt(2), tgt, &budget, null);
    try std.testing.expect(c2);
    const f2 = &mod.functions.items[2];
    try std.testing.expect(f2.insts.items[0].alive); // %v0 in entry preserved
    const v1_iid = f2.blocks.items[1].insts.items[0];
    try std.testing.expect(!f2.insts.items[v1_iid.toIndex().?].alive); // %v1 eliminated by RLE!

    // Function 3: @negative_preserve
    // - volatile store (1) & volatile load (2) MUST stay alive
    // - store %p, %a (3) before trapping `sdiv` (4) MUST NOT be deleted by store %p, %b (5)!
    // - store %p, %b (5) and store %p, %vl (6) without intervening trap -> 5 CAN be overwritten by 6,
    //   wait: after store %p, %vl (6), store %q, %b (7) may alias %p, so %lp = load %p (8) MUST stay alive!
    const c3 = try run(std.testing.allocator, &am, &mod, @fromBackingInt(3), tgt, &budget, null);
    _ = c3;
    const f3 = &mod.functions.items[3];
    try std.testing.expect(f3.insts.items[1].alive); // volatile store
    try std.testing.expect(f3.insts.items[2].alive); // volatile load
    try std.testing.expect(f3.insts.items[3].alive); // store before trapping sdiv preserved
    try std.testing.expect(f3.insts.items[8].alive); // %lp after potentially aliasing store %q preserved!

    try verifier.verify(&mod, &diags, .{});
}

test "stores through a selected or merged stack address reach the loads of the slot" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    const pipeline = @import("pipeline.zig");
    const gpa = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @m
        \\func @pick(%c: bool, %x: i64) -> i64 {
        \\entry:
        \\    %a = stackalloc.i64 1
        \\    %b = stackalloc.i64 1
        \\    store %a, %x
        \\    store %b, %x
        \\    %p = select %c, %a, %b
        \\    %y = add %x, 1
        \\    store %p, %y
        \\    %r = load.i64 %a
        \\    ret %r
        \\}
        \\func @merge(%c: bool, %x: i64) -> i64 {
        \\entry:
        \\    %a = stackalloc.i64 1
        \\    %b = stackalloc.i64 1
        \\    store %a, %x
        \\    store %b, %x
        \\    branch %c, join(%a), join(%b)
        \\join(%p: ptr):
        \\    %y = add %x, 1
        \\    store %p, %y
        \\    %r = load.i64 %a
        \\    ret %r
        \\}
    ;
    var ctx = context.Context.init(gpa, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(gpa, 8);
    defer diags.deinit();
    for ([_]pipeline.OptLevel{ .o1, .o2, .o3, .os }) |level| {
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        const target = target_mod.Target.aarch64_macos;
        _ = try pipeline.runWithFeatures(gpa, &mod, target, @import("../target/features.zig").TargetFeatures.baselineFor(target), level, null);
        for ([_][]const u8{ "pick", "merge" }) |name| for ([_]bool{ true, false }) |c| {
            var r = try interp.runFunction(gpa, &mod, name, &.{ .{ .bool_val = c }, .{ .i64_val = 7 } }, .{ .target = target });
            defer r.deinit();
            try std.testing.expectEqual(@as(u64, if (c) 8 else 7), r.status.returned[0].i64_val);
        };
    }
}
