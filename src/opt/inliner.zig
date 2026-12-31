const std = @import("std");
const ids = @import("../core/ids.zig");
const types = @import("../hir/types.zig");
const opcodes = @import("../hir/opcodes.zig");
const module_mod = @import("../hir/module.zig");
const cfg_mod = @import("cfg.zig");
const use_def_mod = @import("use_def.zig");
const budget_mod = @import("budget.zig");
const call_graph_mod = @import("call_graph.zig");

pub const InlineConfig = struct {
    max_callee_insts: u32 = 32,
    max_callee_blocks: u32 = 8,
    single_site_bonus_insts: u32 = 16,
    max_caller_growth_insts: u32 = 128,
    max_inlines_per_caller: u32 = 32,
    /// P6.R16c: more instructions, and twice the blocks, for a callee that calls the function a
    /// constant argument names (a sort with its comparison): the copy calls it directly, and a
    /// small one is inlined in turn.
    callback_bonus_insts: u32 = 128,
    /// P6.X: a callee this small costs about as much as the call; the growth of the caller does not
    /// keep it out (`max_inlines_per_caller` still holds).
    tiny_callee_insts: u32 = 8,
    /// Os/Oz (H07): size-driven decision. A copy shrinks code only when it is no larger than the
    /// call sequence it replaces: one instruction per argument, the call and the result. The
    /// single-call-site bonus does not apply, but `last_call_insts` does.
    size_mode: bool = false,
    /// P5.3: largest module-local callee whose only reference is this call. Its body moves instead of
    /// being copied, so it does not count as growth of the caller (0 = no such rule).
    last_call_insts: u32 = 0,
    last_call_blocks: u32 = 32,
    /// P6.VX: calls of `Module.div_step` stay. x86-64 replaces such a call by one `div`; the body is
    /// what the other targets run.
    keep_div_step: bool = false,
};

/// Instructions a direct call site costs: argument setup, the call, and result handling.
pub fn callSequenceInsts(n_args: usize) u32 {
    return @as(u32, @intCast(@min(n_args, 64))) + 2;
}

fn cloneOperand(op: module_mod.Operand, val_map: []const ids.ValueId) module_mod.Operand {
    return switch (op) {
        .value => |v| blk: {
            const mapped = val_map[v.toIndex().?];
            std.debug.assert(mapped.isValid());
            break :blk .{ .value = mapped };
        },
        .literal => |lit| .{ .literal = lit },
    };
}

fn cloneEdge(
    allocator: std.mem.Allocator,
    caller: *module_mod.Function,
    callee: *const module_mod.Function,
    edge: module_mod.Edge,
    block_map: []const ids.BlockId,
    val_map: []const ids.ValueId,
) module_mod.ModuleError!module_mod.Edge {
    const target_bid = block_map[edge.target.toIndex().?];
    std.debug.assert(target_bid.isValid());

    const old_args = edge.args.slice(module_mod.Operand, callee.edge_arg_pool.items);
    if (old_args.len == 0) return .{ .target = target_bid, .args = .empty };
    if (caller.edge_arg_pool.items.len + old_args.len > std.math.maxInt(u32)) return error.IdOverflow;

    const start: u32 = @intCast(caller.edge_arg_pool.items.len);
    try caller.edge_arg_pool.ensureUnusedCapacity(allocator, old_args.len);
    for (old_args) |arg| {
        caller.edge_arg_pool.appendAssumeCapacity(cloneOperand(arg, val_map));
    }
    return .{
        .target = target_bid,
        .args = .{ .start = start, .len = @intCast(old_args.len) },
    };
}

pub fn inlineCallSite(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    caller_idx: usize,
    caller_bid: ids.BlockId,
    call_pos: usize,
    call_iid: ids.InstId,
    callee_idx: usize,
) module_mod.ModuleError!void {
    const caller = &mod.functions.items[caller_idx];
    const callee = &mod.functions.items[callee_idx];
    const caller_b_idx = caller_bid.toIndex().?;

    var callee_cfg = try cfg_mod.CfgAnalysis.compute(allocator, callee);
    defer callee_cfg.deinit(allocator);

    // Copy call operands and result IDs/types before mutating caller pools.
    var call_ops_buf: std.ArrayList(module_mod.Operand) = .empty;
    defer call_ops_buf.deinit(allocator);
    if (caller.instRichOperands(call_iid)) |rich| {
        try call_ops_buf.appendSlice(allocator, rich);
    } else if (caller.instOperands(call_iid)) |ops| {
        for (ops) |v| try call_ops_buf.append(allocator, .{ .value = v });
    }

    const n_roots = mod.types.rootCount(caller.insts.items[call_iid.toIndex().?].ty);

    var call_res_buf: std.ArrayList(ids.ValueId) = .empty;
    defer call_res_buf.deinit(allocator);
    if (caller.instResults(call_iid)) |res| {
        try call_res_buf.appendSlice(allocator, res);
    }

    // 1. Create continuation block and move instructions strictly after `call_iid` into it.
    const cont_blk = try caller.createBlock(allocator, mod.ctx.limits);
    for (call_res_buf.items) |old_r| {
        const r_ty = caller.values.items[old_r.toIndex().?].ty;
        const cp = try caller.addBlockParam(allocator, cont_blk, r_ty, &mod.types, mod.ctx.limits);
        _ = use_def_mod.replaceAllUses(caller, old_r, cp);
    }

    const tail_slice = caller.blocks.items[caller_b_idx].insts.items[call_pos + 1 ..];
    try caller.blocks.items[cont_blk.toIndex().?].insts.ensureUnusedCapacity(allocator, tail_slice.len);
    for (tail_slice) |tail_iid| {
        const ti = tail_iid.toIndex().?;
        if (!caller.insts.items[ti].alive) continue;
        caller.insts.items[ti].block = cont_blk;
        caller.blocks.items[cont_blk.toIndex().?].insts.appendAssumeCapacity(tail_iid);
    }
    caller.blocks.items[caller_b_idx].insts.shrinkRetainingCapacity(call_pos);
    caller.insts.items[call_iid.toIndex().?].alive = false;

    // 2. Allocate value & block remapping tables for callee.
    const val_map = try allocator.alloc(ids.ValueId, callee.values.items.len);
    defer allocator.free(val_map);
    @memset(val_map, .invalid);

    const block_map = try allocator.alloc(ids.BlockId, callee.blocks.items.len);
    defer allocator.free(block_map);
    @memset(block_map, .invalid);

    // Map callee function parameters to caller arguments (materializing literals in caller_blk if needed).
    for (callee.params.items, 0..) |cp, pi| {
        const arg_op = call_ops_buf.items[pi];
        switch (arg_op) {
            .value => |v| val_map[cp.toIndex().?] = v,
            .literal => |lit| {
                const p_ty = callee.values.items[cp.toIndex().?].ty;
                const c_inst = try caller.appendRichInst(
                    allocator,
                    caller_bid,
                    opcodes.info(.const_op).id,
                    p_ty,
                    &.{.{ .literal = lit }},
                    &.{p_ty},
                    &.{},
                    .none,
                    caller.spanOf(call_iid),
                    false,
                    &mod.types,
                    mod.ctx.limits,
                );
                val_map[cp.toIndex().?] = caller.instResults(c_inst).?[0];
            },
        }
    }

    // Create cloned blocks and their non-entry block parameters in callee RPO order.
    for (callee_cfg.rpo) |cb_idx| {
        const c_blk = &callee.blocks.items[cb_idx];
        if (!c_blk.alive) continue;
        const cloned_bid = try caller.createBlock(allocator, mod.ctx.limits);
        block_map[cb_idx] = cloned_bid;
        for (c_blk.params.items) |bp| {
            const bp_ty = callee.values.items[bp.toIndex().?].ty;
            const cloned_bp = try caller.addBlockParam(allocator, cloned_bid, bp_ty, &mod.types, mod.ctx.limits);
            val_map[bp.toIndex().?] = cloned_bp;
        }
    }

    // Append `jump cloned_entry` terminator to caller_blk.
    const callee_entry_cloned = block_map[callee_cfg.entry_block];
    _ = try caller.appendRichInst(
        allocator,
        caller_bid,
        opcodes.info(.jump).id,
        types.TypePool.void_id,
        &.{},
        &.{},
        &.{},
        .{ .jump = .{ .target = callee_entry_cloned } },
        caller.spanOf(call_iid),
        false,
        &mod.types,
        mod.ctx.limits,
    );

    // 3. Clone instructions in callee RPO order (every def strictly dominates uses in RPO).
    var remapped_ops: std.ArrayList(module_mod.Operand) = .empty;
    defer remapped_ops.deinit(allocator);
    var res_types: std.ArrayList(ids.TypeId) = .empty;
    defer res_types.deinit(allocator);

    for (callee_cfg.rpo) |cb_idx| {
        const c_blk = &callee.blocks.items[cb_idx];
        if (!c_blk.alive) continue;
        const dst_bid = block_map[cb_idx];

        for (c_blk.insts.items) |old_iid| {
            const old_idx = old_iid.toIndex().?;
            const old_inst = callee.insts.items[old_idx];
            if (!old_inst.alive) continue;
            const old_hop = opcodes.fromId(old_inst.opcode) orelse continue;

            remapped_ops.clearRetainingCapacity();
            if (callee.instRichOperands(old_iid)) |rich| {
                for (rich) |op| try remapped_ops.append(allocator, cloneOperand(op, val_map));
            } else if (callee.instOperands(old_iid)) |ops| {
                for (ops) |v| {
                    const mapped = val_map[v.toIndex().?];
                    std.debug.assert(mapped.isValid());
                    try remapped_ops.append(allocator, .{ .value = mapped });
                }
            }

            if (old_hop == .ret) {
                // Nothing moved the references of the caller: `run` keeps the call if the callee has safepoints.
                try remapped_ops.appendSlice(allocator, call_ops_buf.items[call_ops_buf.items.len - n_roots ..]);
                var ret_edge: module_mod.Edge = .{ .target = cont_blk, .args = .empty };
                if (remapped_ops.items.len > 0) {
                    if (caller.edge_arg_pool.items.len + remapped_ops.items.len > std.math.maxInt(u32)) {
                        return error.IdOverflow;
                    }
                    const start: u32 = @intCast(caller.edge_arg_pool.items.len);
                    try caller.edge_arg_pool.appendSlice(allocator, remapped_ops.items);
                    ret_edge.args = .{ .start = start, .len = @intCast(remapped_ops.items.len) };
                }
                _ = try caller.appendRichInst(
                    allocator,
                    dst_bid,
                    opcodes.info(.jump).id,
                    types.TypePool.void_id,
                    &.{},
                    &.{},
                    &.{},
                    .{ .jump = ret_edge },
                    callee.spanAt(old_idx),
                    false,
                    &mod.types,
                    mod.ctx.limits,
                );
                continue;
            }

            const old_extra = callee.instExtra(old_iid) orelse .none;
            const new_extra: module_mod.InstExtra = switch (old_extra) {
                .none => .none,
                .symbol => |s| .{ .symbol = s },
                .field_index => |fi| .{ .field_index = fi },
                .trap_code => |tc| .{ .trap_code = tc },
                .mem_attrs => |ma| .{ .mem_attrs = ma },
                .atomic_attrs => |aa| .{ .atomic_attrs = aa },
                .shuffle_mask => |sm| blk_sm: {
                    const old_idxs = sm.slice(u32, callee.shuffle_indices.items);
                    if (caller.shuffle_indices.items.len + old_idxs.len > std.math.maxInt(u32)) {
                        return error.IdOverflow;
                    }
                    const sm_start: u32 = @intCast(caller.shuffle_indices.items.len);
                    try caller.shuffle_indices.appendSlice(allocator, old_idxs);
                    break :blk_sm .{ .shuffle_mask = .{ .start = sm_start, .len = @intCast(old_idxs.len) } };
                },
                .jump => |e| .{ .jump = try cloneEdge(allocator, caller, callee, e, block_map, val_map) },
                .branch => |br| .{ .branch = .{
                    .then_edge = try cloneEdge(allocator, caller, callee, br.then_edge, block_map, val_map),
                    .else_edge = try cloneEdge(allocator, caller, callee, br.else_edge, block_map, val_map),
                } },
                .switch_data => |sw| blk_sw: {
                    const def_e = try cloneEdge(allocator, caller, callee, sw.default_edge, block_map, val_map);
                    const old_cases = sw.cases.slice(module_mod.SwitchCase, callee.switch_cases.items);
                    if (caller.switch_cases.items.len + old_cases.len > std.math.maxInt(u32)) {
                        return error.IdOverflow;
                    }
                    const sc_start: u32 = @intCast(caller.switch_cases.items.len);
                    try caller.switch_cases.ensureUnusedCapacity(allocator, old_cases.len);
                    for (old_cases) |sc| {
                        const c_edge = try cloneEdge(allocator, caller, callee, sc.edge, block_map, val_map);
                        caller.switch_cases.appendAssumeCapacity(.{ .value = sc.value, .edge = c_edge });
                    }
                    break :blk_sw .{ .switch_data = .{
                        .default_edge = def_e,
                        .cases = .{ .start = sc_start, .len = @intCast(old_cases.len) },
                    } };
                },
            };

            res_types.clearRetainingCapacity();
            const old_res = callee.instResults(old_iid) orelse &.{};
            for (old_res) |rv| {
                try res_types.append(allocator, callee.values.items[rv.toIndex().?].ty);
            }

            const new_iid = try caller.appendRichInst(
                allocator,
                dst_bid,
                old_inst.opcode,
                old_inst.ty,
                remapped_ops.items,
                res_types.items,
                &.{},
                new_extra,
                callee.spanAt(old_idx),
                false,
                &mod.types,
                mod.ctx.limits,
            );
            const new_res = caller.instResults(new_iid) orelse &.{};
            for (old_res, new_res) |ov, nv| {
                val_map[ov.toIndex().?] = nv;
            }
        }
    }
}

/// The symbol an indirect call reaches when its pointer is `addr @f` in the same function. Inlining
/// maps parameters to the caller's values, so a callback passed as `@f` is seen here too.
fn knownCallee(func: *const module_mod.Function, iid: ids.InstId) ?ids.SymbolId {
    return addressOf(func, calledPointer(func, iid) orelse return null);
}

fn calledPointer(func: *const module_mod.Function, iid: ids.InstId) ?ids.ValueId {
    if (func.instRichOperands(iid)) |rich| return if (rich.len > 0 and rich[0] == .value) rich[0].value else null;
    const ops = func.instOperands(iid) orelse return null;
    return if (ops.len > 0) ops[0] else null;
}

/// The function whose address `ptr` is.
fn addressOf(func: *const module_mod.Function, ptr: ids.ValueId) ?ids.SymbolId {
    const def = func.values.items[ptr.toIndex().?].def;
    if (def != .inst_result) return null;
    const di = def.inst_result.inst.toIndex().?;
    if (!func.insts.items[di].alive or opcodes.fromId(func.insts.items[di].opcode) != .addr) return null;
    const extra = func.instExtra(def.inst_result.inst) orelse return null;
    return if (extra == .symbol) extra.symbol else null;
}

/// Turns `call.indirect %p(args)` into `call @sym(args)`. The type of `addr @sym` is the signature of
/// `@sym`, so arguments and results fit as they are.
fn makeDirect(func: *module_mod.Function, iid: ids.InstId, sym: ids.SymbolId) void {
    const inst = &func.insts.items[iid.toIndex().?];
    inst.opcode = opcodes.info(.call).id;
    inst.operands = .{ .start = inst.operands.start + 1, .len = inst.operands.len - 1 };
    func.inst_extras.items[iid.toIndex().?] = .{ .symbol = sym };
}

/// Whether `callee` calls through a parameter that the call `iid` of `caller` gives as `addr @f`.
fn passesCallback(caller: *const module_mod.Function, iid: ids.InstId, callee: *const module_mod.Function) bool {
    const rich = caller.instRichOperands(iid);
    const n = if (rich) |r| r.len else if (caller.instOperands(iid)) |o| o.len else return false;
    for (0..@min(n, callee.params.items.len)) |k| {
        const v: ids.ValueId = if (rich) |r| (if (r[k] == .value) r[k].value else continue) else caller.instOperands(iid).?[k];
        if (addressOf(caller, v) == null) continue;
        const p = callee.params.items[k];
        for (callee.block_order.items) |b| for (callee.blocks.items[b.toIndex().?].insts.items) |c| {
            const inst = callee.insts.items[c.toIndex().?];
            if (!inst.alive or opcodes.fromId(inst.opcode) != .call_indirect) continue;
            const ptr = calledPointer(callee, c) orelse continue;
            if (ids.ValueId.eql(ptr, p)) return true;
        };
    }
    return false;
}

/// Performs bottom-up, cost-bounded direct call inlining over `mod`, skipping recursive,
/// external, `stackalloc`-bearing, and oversized callees cleanly.
pub fn run(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    cfg_opts: InlineConfig,
    total: *budget_mod.WorkBudget,
    remarks: ?*budget_mod.RemarkLog,
) module_mod.ModuleError!bool {
    return runTracked(allocator, mod, cfg_opts, total, null, remarks);
}

/// `run` for a caller that keeps one number per function in `tracked`.
pub fn runTracked(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    cfg_opts: InlineConfig,
    total: *budget_mod.WorkBudget,
    tracked: ?*[]usize,
    remarks: ?*budget_mod.RemarkLog,
) module_mod.ModuleError!bool {
    if (total.max_visits == 0 or mod.functions.items.len <= 1) return false;

    var cg = try call_graph_mod.CallGraph.compute(allocator, mod);
    defer cg.deinit(allocator);

    var sym_to_func = std.AutoHashMap(u32, usize).init(allocator);
    defer sym_to_func.deinit();
    for (mod.functions.items, 0..) |f, fi| {
        try sym_to_func.put(f.name.raw(), fi);
    }

    var any_changed = false;
    const refs = try countReferences(allocator, mod, &sym_to_func);
    defer allocator.free(refs);
    const inlined = try allocator.alloc(bool, mod.functions.items.len);
    defer allocator.free(inlined);
    @memset(inlined, false);

    for (cg.scc_order) |caller_u32| {
        const caller_idx: usize = caller_u32;
        if (mod.functions.items[caller_idx].is_declaration) continue;
        const caller_fid: ids.FuncId = @fromBackingInt(caller_u32);

        var own = total.renewed();
        defer total.record(own);
        const budget = &own;
        var caller_growth: u32 = 0;
        var inlines: u32 = 0;
        {
            const caller = &mod.functions.items[caller_idx];

            // One walk: the cloned blocks and the rest of a split block go to the end of the order, and
            // a call refused once stays refused, because growth only rises.
            var bi: usize = 0;
            outer_blk: while (bi < caller.block_order.items.len and inlines < cfg_opts.max_inlines_per_caller) : (bi += 1) {
                const bid = caller.block_order.items[bi];
                const b_idx = bid.toIndex().?;
                const blk = &caller.blocks.items[b_idx];
                if (!blk.alive) continue;

                var pi: usize = 0;
                while (pi < blk.insts.items.len) : (pi += 1) {
                    if (!budget.consumeVisit(1)) break :outer_blk;
                    const iid = blk.insts.items[pi];
                    const inst = caller.insts.items[iid.toIndex().?];
                    if (!inst.alive) continue;
                    const was_indirect = opcodes.fromId(inst.opcode) == .call_indirect;
                    if (was_indirect) {
                        const known = knownCallee(caller, iid) orelse continue;
                        const target_idx = sym_to_func.get(known.raw()) orelse continue;
                        if (!budget.consumeRewrite(1)) break :outer_blk;
                        makeDirect(caller, iid, known);
                        cg.summaries[target_idx].direct_call_sites += 1;
                        refs[target_idx] += 1;
                        if (target_idx == caller_idx) cg.summaries[caller_idx].is_recursive = true;
                        any_changed = true;
                        _ = mod.bumpRevision();
                        if (remarks) |rl| try rl.record(.{ .pass_id = "O1-INLINE", .func = caller_fid, .kind = .applied, .reason = "indirect call of a known function made direct" });
                    } else if (opcodes.fromId(inst.opcode) != .call) continue;

                    const extra = caller.instExtra(iid) orelse .none;
                    if (extra != .symbol) continue;
                    const callee_idx = sym_to_func.get(extra.symbol.raw()) orelse continue;
                    if (callee_idx == caller_idx) continue;

                    const callee = &mod.functions.items[callee_idx];
                    if (callee.is_declaration) continue;
                    if (cfg_opts.keep_div_step and mod.div_step.isValid() and ids.SymbolId.eql(extra.symbol, mod.div_step)) continue;

                    const callee_sum = cg.summaries[callee_idx];
                    const callback = !cfg_opts.size_mode and cfg_opts.callback_bonus_insts > 0 and passesCallback(caller, iid, callee);
                    const last_call = refs[callee_idx] == 1 and !callee.attrs.is_export and callee_sum.inst_count <= cfg_opts.last_call_insts;
                    if (callee_sum.is_recursive or callee_sum.has_stackalloc or callee_sum.has_tail_call or
                        callee_sum.block_count == 0 or callee_sum.block_count > @max(cfg_opts.max_callee_blocks * @as(u32, if (callback) 2 else 1), if (last_call) cfg_opts.last_call_blocks else 0))
                    {
                        if (remarks) |rl| try rl.record(.{ .pass_id = "O1-INLINE", .func = caller_fid, .kind = .missed, .reason = "recursive, stackalloc, or multi-block limit" });
                        continue;
                    }

                    // M06/R02e: the references of the caller live in its frame while the callee is at a
                    // safepoint; a copy of the callee would have to add them to its own.
                    if (callee_sum.has_safepoint and mod.types.rootCount(caller.insts.items[iid.toIndex().?].ty) > 0) {
                        if (remarks) |rl| try rl.record(.{ .pass_id = "O1-INLINE", .func = caller_fid, .kind = .missed, .reason = "call with roots of a callee with safepoints" });
                        continue;
                    }

                    if (cfg_opts.size_mode and !last_call) {
                        const n_args = if (caller.instRichOperands(iid)) |r| r.len else if (caller.instOperands(iid)) |o| o.len else 0;
                        if (callee_sum.inst_count > callSequenceInsts(n_args)) {
                            if (remarks) |rl| try rl.record(.{ .pass_id = "O1-INLINE", .func = caller_fid, .kind = .missed, .reason = "size: callee body larger than its call sequence" });
                            continue;
                        }
                    }
                    const single_bonus: u32 = if (!cfg_opts.size_mode and callee_sum.direct_call_sites == 1 and !callee.attrs.is_export)
                        cfg_opts.single_site_bonus_insts
                    else
                        0;
                    const callback_bonus: u32 = if (callback) cfg_opts.callback_bonus_insts else 0;
                    const limit = cfg_opts.max_callee_insts + @max(single_bonus, callback_bonus);
                    // P6.Z6: the callback itself was the reason for the copy around it.
                    const growth_bonus = if (was_indirect and !cfg_opts.size_mode) cfg_opts.callback_bonus_insts else callback_bonus;
                    if (!last_call and (callee_sum.inst_count > limit or (callee_sum.inst_count > cfg_opts.tiny_callee_insts or cfg_opts.size_mode) and caller_growth + callee_sum.inst_count > cfg_opts.max_caller_growth_insts + 2 * growth_bonus)) {
                        if (remarks) |rl| try rl.record(.{ .pass_id = "O1-INLINE", .func = caller_fid, .kind = .missed, .reason = "inline cost budget exceeded" });
                        continue;
                    }

                    if (!budget.consumeGrowth(callee_sum.inst_count) or !budget.consumeRewrite(1)) {
                        if (remarks) |rl| try rl.record(.{ .pass_id = "O1-INLINE", .func = caller_fid, .kind = .budget_exhausted, .reason = "work budget exhausted" });
                        break :outer_blk;
                    }

                    try inlineCallSite(allocator, mod, caller_idx, bid, pi, iid, callee_idx);
                    refs[callee_idx] -|= 1;
                    addReferences(&mod.functions.items[callee_idx], &sym_to_func, refs, 1);
                    inlined[callee_idx] = true;
                    // P5.4: that was the last use. The body goes now, not after the pass, so that the
                    // module never holds the functions and all their copies at the same time.
                    if (refs[callee_idx] == 0 and !mod.functions.items[callee_idx].attrs.is_export) {
                        const f = &mod.functions.items[callee_idx];
                        addReferences(f, &sym_to_func, refs, -1);
                        f.dropBody(mod.ctx.allocator);
                        refs[callee_idx] = gone;
                    }
                    if (!last_call) caller_growth += callee_sum.inst_count;
                    // P6.0b (bench-scale): keep the caller's instruction count live. Callers are
                    // visited bottom-up, so a later caller of this function must see its size after
                    // this inline, not the size computed before the pass; with the stale count a
                    // call chain f_k -> f_{k-1} -> ... passed every size check and grew
                    // exponentially. Upper bound: the cloned body (the call itself is gone). With
                    // live counts `max_caller_growth_insts` bounds every function's growth, so the
                    // module grows at most linearly. `block_count` (the `max_callee_blocks` shape
                    // limit) deliberately stays the callee's own pre-pass CFG size.
                    cg.summaries[caller_idx].inst_count += callee_sum.inst_count;
                    if (callee_sum.has_safepoint) cg.summaries[caller_idx].has_safepoint = true;
                    inlines += 1;
                    any_changed = true;
                    _ = mod.bumpRevision();
                    if (remarks) |rl| try rl.record(.{ .pass_id = "O1-INLINE", .func = caller_fid, .kind = .applied, .reason = "inlined direct call" });
                    continue :outer_blk;
                }
            }
        }
        if (inlines > 0) {
            try mod.functions.items[caller_idx].compact(mod.ctx.allocator);
            try mod.functions.items[caller_idx].trimSlack(mod.ctx.allocator);
            // The caller changed, also when it holds as many instructions as before.
            if (tracked) |t| if (t.*[caller_idx] == mod.functions.items[caller_idx].insts.items.len) {
                t.*[caller_idx] += 1;
            };
        }
    }

    try removeInlined(mod, &sym_to_func, refs, inlined, tracked, remarks);
    return any_changed;
}

const FuncMap = std.AutoHashMap(u32, usize);

/// The reference count of a function that is to be removed.
const gone: u32 = std.math.maxInt(u32);

/// How often calls, addresses and global initializers name each function.
fn countReferences(allocator: std.mem.Allocator, mod: *const module_mod.Module, by_name: *const FuncMap) error{OutOfMemory}![]u32 {
    const refs = try allocator.alloc(u32, mod.functions.items.len);
    @memset(refs, 0);
    for (mod.functions.items) |*f| if (!f.is_declaration) addReferences(f, by_name, refs, 1);
    for (mod.globals.items) |g| if (g.init) |i| if (i == .addr_sym) {
        if (by_name.get(i.addr_sym.sym.raw())) |t| refs[t] += 1;
    };
    for (mod.global_init_pool.items) |i| if (i == .addr_sym) {
        if (by_name.get(i.addr_sym.sym.raw())) |t| refs[t] += 1;
    };
    return refs;
}

fn addReferences(f: *const module_mod.Function, by_name: *const FuncMap, refs: []u32, sign: i2) void {
    for (f.blocks.items) |*blk| {
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            if (!f.insts.items[iid.toIndex().?].alive) continue;
            const extra = f.instExtra(iid) orelse continue;
            if (extra != .symbol) continue;
            const t = by_name.get(extra.symbol.raw()) orelse continue;
            if (sign > 0) refs[t] += 1 else refs[t] -|= 1;
        }
    }
}

/// P5.3: removes the module-local functions (HIR.md section 2) that were inlined and that nothing
/// names any more. A function nobody ever called stays. `tracked` holds one entry per function and
/// follows the removal.
fn removeInlined(mod: *module_mod.Module, by_name: *const FuncMap, refs: []u32, inlined: []const bool, tracked: ?*[]usize, remarks: ?*budget_mod.RemarkLog) error{OutOfMemory}!void {
    const n = mod.functions.items.len;
    var any = std.mem.indexOfScalar(u32, refs, gone) != null;
    var changed = true;
    while (changed) {
        changed = false;
        for (mod.functions.items, 0..) |*f, i| {
            if (!inlined[i] or f.attrs.is_export or refs[i] != 0) continue;
            addReferences(f, by_name, refs, -1);
            refs[i] = gone;
            any = true;
            changed = true;
        }
    }
    if (!any) return;
    if (remarks) |rl| try rl.functionsRemoved(refs, gone);
    var kept: usize = 0;
    for (0..n) |i| {
        if (refs[i] == gone) {
            mod.functions.items[i].deinit(mod.ctx.allocator);
            continue;
        }
        if (kept != i) {
            mod.functions.items[kept] = mod.functions.items[i];
            if (tracked) |t| t.*[kept] = t.*[i];
        }
        kept += 1;
    }
    mod.functions.shrinkRetainingCapacity(kept);
    if (tracked) |t| t.len = kept;
    _ = mod.bumpRevision();
}

test "inliner clones single-block and diamond helpers accurately and skips recursive/oversized callees" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const target_mod = @import("../target/target.zig");
    const interp = @import("../interp/interp.zig");

    const src =
        \\hir 0.1
        \\module @inline_test
        \\func @helper(%a: i64, %b: i64) -> i64 {
        \\entry:
        \\    %c = icmp.sgt %a, %b
        \\    branch %c, take_a, take_b
        \\take_a:
        \\    %sa = add %a, 10
        \\    ret %sa
        \\take_b:
        \\    %sb = mul %b, 2
        \\    ret %sb
        \\}
        \\func @rec(%n: i64) -> i64 {
        \\entry:
        \\    %c = icmp.sle %n, 0
        \\    branch %c, z, nz
        \\z:
        \\    ret 0
        \\nz:
        \\    %m = sub %n, 1
        \\    %r = call @rec(%m)
        \\    %out = add %r, 1
        \\    ret %out
        \\}
        \\func @top(%x: i64) -> i64 {
        \\entry:
        \\    %h0 = call @helper(%x, 5)
        \\    %r0 = call @rec(3)
        \\    %sum = add %h0, %r0
        \\    ret %sum
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod_base = try parser.parse(&ctx, src, &diags);
    defer mod_base.deinit();
    try verifier.verify(&mod_base, &diags, .{});

    var mod_opt = try parser.parse(&ctx, src, &diags);
    defer mod_opt.deinit();
    try verifier.verify(&mod_opt, &diags, .{});

    var budget = budget_mod.WorkBudget.forOptLevel(1);
    var rl = budget_mod.RemarkLog.init(std.testing.allocator, 32);
    defer rl.deinit();

    const changed = try run(std.testing.allocator, &mod_opt, .{}, &budget, &rl);
    try std.testing.expect(changed);
    try verifier.verify(&mod_opt, &diags, .{});

    // `@top` should have inlined `@helper` (no call to @helper remaining) while keeping `call @rec(3)`.
    // `@helper` left the module with its only call; `@rec` is still called.
    try std.testing.expectEqual(@as(usize, 2), mod_opt.functions.items.len);
    const top = &mod_opt.functions.items[1];
    var call_count: usize = 0;
    for (top.blocks.items) |blk| {
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            const inst = top.insts.items[iid.toIndex().?];
            if (inst.alive and opcodes.fromId(inst.opcode) == .call) call_count += 1;
        }
    }
    try std.testing.expectEqual(@as(usize, 1), call_count);

    // Differential check vs interpreter on both branches of `@helper`.
    const tgt = target_mod.Target.aarch64_macos;
    for ([_]i64{ 2, 9 }) |xv| {
        var r_b = try interp.runFunction(std.testing.allocator, &mod_base, "top", &.{.{ .i64_val = @bitCast(xv) }}, .{ .target = tgt });
        defer r_b.deinit();
        var r_o = try interp.runFunction(std.testing.allocator, &mod_opt, "top", &.{.{ .i64_val = @bitCast(xv) }}, .{ .target = tgt });
        defer r_o.deinit();
        try std.testing.expectEqual(r_b.status.returned[0].i64_val, r_o.status.returned[0].i64_val);
    }
}

test "H07 size mode inlines only callees no larger than their call sequence; default mode still inlines the larger single-site helper" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const target_mod = @import("../target/target.zig");
    const interp = @import("../interp/interp.zig");
    const src =
        \\hir 0.1
        \\module @size_inline
        \\func @tiny(%x: i64, %y: i64) -> i64 {
        \\entry:
        \\    %s = add %x, %y
        \\    ret %s
        \\}
        \\func @big(%x: i64, %y: i64) -> i64 {
        \\entry:
        \\    %a = mul %x, 31
        \\    %b = xor %a, %y
        \\    %c = add %b, 17
        \\    %d = mul %c, %x
        \\    %e = sub %d, %y
        \\    ret %e
        \\}
        \\func @main(%p: i64, %q: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %r1 = call @tiny(%p, %q)
        \\    %r2 = call @big(%r1, %q)
        \\    ret %r2
        \\}
    ;
    try std.testing.expectEqual(@as(u32, 4), callSequenceInsts(2));
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;

    for ([_]bool{ true, false }) |size_mode| {
        var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
        defer diags.deinit();
        var base = try parser.parse(&ctx, src, &diags);
        defer base.deinit();
        try verifier.verify(&base, &diags, .{});
        var m = try parser.parse(&ctx, src, &diags);
        defer m.deinit();
        try verifier.verify(&m, &diags, .{});
        var budget = budget_mod.WorkBudget.forOptLevel(2);
        var rl = budget_mod.RemarkLog.init(std.testing.allocator, 64);
        defer rl.deinit();
        try std.testing.expect(try run(std.testing.allocator, &m, .{ .size_mode = size_mode }, &budget, &rl));

        var applied: u32 = 0;
        var size_missed: u32 = 0;
        for (rl.items.items) |e| {
            if (e.kind == .applied) applied += 1;
            if (e.kind == .missed and std.mem.eql(u8, e.reason, "size: callee body larger than its call sequence")) size_missed += 1;
        }
        // size mode: `tiny` (2 insts <= 4) inlined, `big` (6 insts > 4) kept as a call.
        try std.testing.expectEqual(@as(u32, if (size_mode) 1 else 2), applied);
        try std.testing.expectEqual(@as(u32, if (size_mode) 1 else 0), size_missed);
        try verifier.verify(&m, &diags, .{});

        for ([_][2]i64{ .{ 0, 0 }, .{ 3, -5 }, .{ std.math.maxInt(i64), 9 }, .{ -77, std.math.minInt(i64) } }) |pq| {
            const args = [_]interp.RuntimeValue{ .{ .i64_val = @bitCast(pq[0]) }, .{ .i64_val = @bitCast(pq[1]) } };
            var rb = try interp.runFunction(std.testing.allocator, &base, "main", &args, .{ .target = target_mod.Target.aarch64_macos });
            defer rb.deinit();
            var ro = try interp.runFunction(std.testing.allocator, &m, "main", &args, .{ .target = target_mod.Target.aarch64_macos });
            defer ro.deinit();
            try std.testing.expectEqual(rb.status.returned[0].i64_val, ro.status.returned[0].i64_val);
        }
    }
}

test "P6.0b inliner: a call chain sees callee sizes after earlier inlines (no exponential growth)" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const target_mod = @import("../target/target.zig");
    const interp = @import("../interp/interp.zig");

    // @c0..@c11: single-block functions, each calls its predecessor twice; 6 own instructions.
    // With a stale count every callee looks 6 instructions large, every site is inlined and @c11
    // grows to ~2^11 bodies.
    var buf: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer buf.deinit();
    const w = &buf.writer;
    try w.writeAll("hir 0.1\nmodule @chain\nfunc @c0(%x: i64) -> i64 {\nentry:\n    %a = mul %x, 3\n    %b = add %a, 1\n    ret %b\n}\n");
    for (1..12) |k| try w.print("func @c{d}(%x: i64) -> i64 {{\nentry:\n    %p = call @c{d}(%x)\n    %q = xor %x, {d}\n    %r = call @c{d}(%q)\n    %s = add %p, %r\n    %t = mul %s, 5\n    ret %t\n}}\n", .{ k, k - 1, k, k - 1 });

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();
    var mod_base = try parser.parse(&ctx, buf.written(), &diags);
    defer mod_base.deinit();
    try verifier.verify(&mod_base, &diags, .{});
    var mod_opt = try parser.parse(&ctx, buf.written(), &diags);
    defer mod_opt.deinit();
    try verifier.verify(&mod_opt, &diags, .{});

    // O3 configuration and budget.
    const cfg: InlineConfig = .{ .max_callee_insts = 64, .max_callee_blocks = 16, .single_site_bonus_insts = 32, .max_caller_growth_insts = 512, .max_inlines_per_caller = 128 };
    var budget = budget_mod.WorkBudget.forOptLevel(3);
    _ = try run(std.testing.allocator, &mod_opt, cfg, &budget, null);
    try verifier.verify(&mod_opt, &diags, .{});

    // Every function stays within its own size + the caller growth limit (+ continuation jumps).
    for (mod_opt.functions.items) |f| {
        var n: usize = 0;
        for (f.blocks.items) |blk| {
            if (!blk.alive) continue;
            for (blk.insts.items) |iid| {
                if (f.insts.items[iid.toIndex().?].alive) n += 1;
            }
        }
        try std.testing.expect(n <= 6 + cfg.max_caller_growth_insts + 64);
    }
    const tgt = target_mod.Target.aarch64_macos;
    for ([_]i64{ 0, 7, -3 }) |xv| {
        var r_b = try interp.runFunction(std.testing.allocator, &mod_base, "c11", &.{.{ .i64_val = @bitCast(xv) }}, .{ .target = tgt });
        defer r_b.deinit();
        var r_o = try interp.runFunction(std.testing.allocator, &mod_opt, "c11", &.{.{ .i64_val = @bitCast(xv) }}, .{ .target = tgt });
        defer r_o.deinit();
        try std.testing.expectEqual(r_b.status.returned[0].i64_val, r_o.status.returned[0].i64_val);
    }
}

test "P6.0b inliner: per-caller growth stays within max_caller_growth_insts" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    // @top calls a 20-instruction helper 40 times (800 instructions if all were inlined).
    var buf: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer buf.deinit();
    const w = &buf.writer;
    try w.writeAll("hir 0.1\nmodule @growth\nfunc @h(%x: i64) -> i64 {\nentry:\n    %v0 = add %x, 1\n");
    for (1..19) |i| try w.print("    %v{d} = mul %v{d}, {d}\n", .{ i, i - 1, i + 2 });
    try w.writeAll("    ret %v18\n}\nfunc @top(%x: i64) -> i64 [export] {\nentry:\n    %a0 = call @h(%x)\n");
    for (1..40) |i| try w.print("    %a{d} = call @h(%a{d})\n", .{ i, i - 1 });
    try w.writeAll("    ret %a39\n}\n");

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, buf.written(), &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    const cfg: InlineConfig = .{ .max_callee_insts = 64, .max_callee_blocks = 16, .single_site_bonus_insts = 32, .max_caller_growth_insts = 512, .max_inlines_per_caller = 128 };
    var budget = budget_mod.WorkBudget.forOptLevel(3);
    try std.testing.expect(try run(std.testing.allocator, &mod, cfg, &budget, null));
    try verifier.verify(&mod, &diags, .{});
    const top = &mod.functions.items[1];
    var n: usize = 0;
    var calls: usize = 0;
    for (top.blocks.items) |blk| {
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            const inst = top.insts.items[iid.toIndex().?];
            if (!inst.alive) continue;
            n += 1;
            if (opcodes.fromId(inst.opcode) == .call) calls += 1;
        }
    }
    try std.testing.expect(n <= 41 + cfg.max_caller_growth_insts);
    try std.testing.expect(calls > 0 and calls < 40);
}

test "P6.X inliner: a callee as small as its call goes into a caller that has used up its growth, but not in size mode" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    const src =
        \\hir 0.1
        \\module @tiny
        \\func @small(%x: i64) -> i64 {
        \\entry:
        \\    %a = mul %x, 3
        \\    %b = add %a, 1
        \\    ret %b
        \\}
        \\func @large(%x: i64) -> i64 {
        \\entry:
        \\    %a = mul %x, 3
        \\    %b = add %a, 1
        \\    %c = mul %b, 5
        \\    %d = add %c, 1
        \\    %e = mul %d, 7
        \\    %f = add %e, 1
        \\    %g = mul %f, 9
        \\    %h = add %g, 1
        \\    ret %h
        \\}
        \\func @top(%x: i64) -> i64 [export] {
        \\entry:
        \\    %a = call @large(%x)
        \\    %b = call @small(%a)
        \\    %c = call @small(%b)
        \\    %d = call @large(%c)
        \\    ret %d
        \\}
    ;
    for ([_]bool{ false, true }) |size| {
        var ctx = context.Context.init(alloc, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(alloc, 16);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, src, &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var budget = budget_mod.WorkBudget.forOptLevel(3);
        _ = try run(alloc, &mod, .{ .max_callee_insts = 64, .max_callee_blocks = 16, .single_site_bonus_insts = 0, .max_caller_growth_insts = 0, .max_inlines_per_caller = 128, .size_mode = size }, &budget, null);
        try verifier.verify(&mod, &diags, .{});
        const top = &mod.functions.items[mod.functions.items.len - 1]; // helpers without a call left are gone
        var calls: usize = 0;
        for (top.blocks.items) |blk| if (blk.alive) for (blk.insts.items) |iid| {
            const inst = top.insts.items[iid.toIndex().?];
            if (inst.alive and opcodes.fromId(inst.opcode) == .call) calls += 1;
        };
        try std.testing.expectEqual(@as(usize, if (size) 4 else 2), calls);
    }
}

test "P6.R13 a call through a known function pointer becomes direct and is inlined" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @known_pointer
        \\func @twice(%x: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %r = add %x, %x
        \\    ret %r
        \\}
        \\func @apply(%f: fnptr<(i64)->i64, c>, %x: i64) -> i64 [export] {
        \\entry:
        \\    %r = call.indirect %f(%x)
        \\    ret %r
        \\}
        \\func @known(%x: i64) -> i64 [cc(c)] {
        \\entry:
        \\    %p = addr @twice
        \\    %r = call @apply(%p, %x)
        \\    ret %r
        \\}
        \\func @itself(%x: i64) -> i64 [cc(c)] {
        \\entry:
        \\    %p = addr @itself
        \\    %c = icmp.sle %x, 0
        \\    branch %c, z, nz
        \\z:
        \\    ret 0
        \\nz:
        \\    %m = sub %x, 1
        \\    %r = call.indirect %p(%m)
        \\    ret %r
        \\}
    ;
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    var budget = budget_mod.WorkBudget.forOptLevel(2);
    try std.testing.expect(try run(std.testing.allocator, &mod, .{}, &budget, null));
    try verifier.verify(&mod, &diags, .{});

    var counts: [4][2]u32 = @splat(@splat(0));
    for (mod.functions.items, &counts) |*f, *n| for (f.insts.items) |inst| {
        if (!inst.alive) continue;
        if (opcodes.fromId(inst.opcode) == .call) n.*[0] += 1;
        if (opcodes.fromId(inst.opcode) == .call_indirect) n.*[1] += 1;
    };
    // An unknown pointer stays indirect; a known one is inlined; a function reaching itself calls itself.
    try std.testing.expectEqual([4][2]u32{ .{ 0, 0 }, .{ 0, 1 }, .{ 0, 0 }, .{ 1, 0 } }, counts);
}

test "P6.R16c a larger callee is inlined where a constant argument names the function it calls" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    var src: std.ArrayList(u8) = .empty;
    defer src.deinit(alloc);
    try src.appendSlice(alloc,
        \\hir 0.1
        \\module @callback
        \\func @twice(%x: i64) -> i64 [cc(c)] {
        \\entry:
        \\    %r = add %x, %x
        \\    ret %r
        \\}
        \\func @apply(%f: fnptr<(i64)->i64, c>, %v0: i64) -> i64 {
        \\entry:
        \\
    );
    // Too long for an ordinary call.
    for (1..80) |i| {
        var line: [64]u8 = undefined;
        try src.appendSlice(alloc, try std.fmt.bufPrint(&line, "    %v{d} = mul %v{d}, 31\n", .{ i, i - 1 }));
    }
    try src.appendSlice(alloc,
        \\    %r = call.indirect %f(%v79)
        \\    ret %r
        \\}
        \\func @known(%x: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %p = addr @twice
        \\    %r = call @apply(%p, %x)
        \\    ret %r
        \\}
        \\func @unknown(%p: fnptr<(i64)->i64, c>, %x: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %r = call @apply(%p, %x)
        \\    ret %r
        \\}
        \\
    );
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src.items, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    var budget = budget_mod.WorkBudget.forOptLevel(2);
    try std.testing.expect(try run(alloc, &mod, .{}, &budget, null));
    try verifier.verify(&mod, &diags, .{});
    var calls: [2]u32 = .{ 0, 0 };
    for (mod.functions.items[2..], &calls) |*f, *n| for (f.insts.items) |inst| {
        if (inst.alive and (opcodes.fromId(inst.opcode) == .call or opcodes.fromId(inst.opcode) == .call_indirect)) n.* += 1;
    };
    try std.testing.expectEqual([2]u32{ 0, 1 }, calls);
}

test "P6.Z6 every call through a known pointer is inlined, although the copy around it used up the growth" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const alloc = std.testing.allocator;
    var src: std.Io.Writer.Allocating = .init(alloc);
    defer src.deinit();
    const w = &src.writer;
    try w.writeAll("hir 0.1\nmodule @callback\nfunc @pick(%v0: i64) -> i64 [cc(c)] {\nentry:\n");
    for (1..20) |i| try w.print("    %v{d} = mul %v{d}, 7\n", .{ i, i - 1 });
    try w.writeAll("    ret %v19\n}\nfunc @apply(%f: fnptr<(i64)->i64, c>, %v0: i64) -> i64 {\nentry:\n");
    for (1..80) |i| try w.print("    %v{d} = mul %v{d}, 31\n", .{ i, i - 1 });
    try w.writeAll(
        \\    %a = call.indirect %f(%v79)
        \\    %b = call.indirect %f(%a)
        \\    %c = call.indirect %f(%b)
        \\    %d = call.indirect %f(%c)
        \\    ret %d
        \\}
        \\func @known(%x: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %p = addr @pick
        \\    %r = call @apply(%p, %x)
        \\    ret %r
        \\}
        \\
    );
    // Without a pointer the growth still counts: six copies of 20 instructions, not eight.
    try w.writeAll("func @plain(%r0: i64) -> i64 [cc(c), export] {\nentry:\n");
    for (1..9) |i| try w.print("    %r{d} = call @pick(%r{d})\n", .{ i, i - 1 });
    try w.writeAll("    ret %r8\n}\n");
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src.written(), &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    var budget = budget_mod.WorkBudget.forOptLevel(2);
    try std.testing.expect(try run(alloc, &mod, .{}, &budget, null));
    try verifier.verify(&mod, &diags, .{});
    for (mod.functions.items) |*f| {
        const name = mod.symbols.resolve(f.name).?;
        const want: u32 = if (std.mem.eql(u8, name, "known")) 0 else if (std.mem.eql(u8, name, "plain")) 2 else continue;
        var calls: u32 = 0;
        for (f.insts.items) |inst| calls += @intFromBool(inst.alive and (opcodes.fromId(inst.opcode) == .call or opcodes.fromId(inst.opcode) == .call_indirect));
        try std.testing.expectEqual(want, calls);
    }
}

test "P5.3 inlined module-local functions leave the module, whatever names them stays" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const interp = @import("../interp/interp.zig");
    const alloc = std.testing.allocator;
    // `once` has one call, `inner` is only called by `once`, `kept` is exported, `named` is in a global,
    // `taken` has its address stored, `idle` is never called.
    const body = "(%x: i64) -> i64 {s}{{\nentry:\n    %a = mul %x, {d}\n    %b = xor %a, 5\n    %c = add %b, %x\n    %d = mul %c, %a\n    ret %d\n}}\n";
    var text: std.Io.Writer.Allocating = .init(alloc);
    defer text.deinit();
    const w = &text.writer;
    try w.writeAll("hir 0.1\nmodule @gone\nglobal @table: fnptr<(i64)->i64, c> [readonly] = addr(@named)\nfunc @inner");
    try w.print(body, .{ "", 3 });
    try w.writeAll("func @once(%x: i64) -> i64 {\nentry:\n    %r = call @inner(%x)\n    %s = add %r, 9\n    ret %s\n}\nfunc @kept");
    try w.print(body, .{ "[export] ", 5 });
    try w.writeAll("func @named");
    try w.print(body, .{ "[cc(c)] ", 7 });
    try w.writeAll("func @taken");
    try w.print(body, .{ "[cc(c)] ", 11 });
    try w.writeAll("func @idle");
    try w.print(body, .{ "", 13 });
    try w.writeAll(
        \\func @top(%x: i64, %out: ptr<host>) -> i64 [export] {
        \\entry:
        \\    %p = addr @taken
        \\    store %out, %p [align(8)]
        \\    %a = call @once(%x)
        \\    %b = call @kept(%a)
        \\    %c = call @named(%b)
        \\    %d = call @taken(%c)
        \\    ret %d
        \\}
        \\func @use(%x: i64) -> i64 [export] {
        \\entry:
        \\    %m = stackalloc.i64 1 [align(8)]
        \\    %r = call @top(%x, %m)
        \\    ret %r
        \\}
        \\
    );
    var ctx = context.Context.init(alloc, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(alloc, 16);
    defer diags.deinit();
    var base = try parser.parse(&ctx, text.written(), &diags);
    defer base.deinit();
    try verifier.verify(&base, &diags, .{});
    for ([_]bool{ false, true }) |size_mode| {
        var mod = try parser.parse(&ctx, text.written(), &diags);
        defer mod.deinit();
        try verifier.verify(&mod, &diags, .{});
        var budget = budget_mod.WorkBudget.forOptLevel(2);
        var log = budget_mod.RemarkLog.init(alloc, 32);
        defer log.deinit();
        const numbers = try alloc.alloc(usize, mod.functions.items.len);
        defer alloc.free(numbers);
        for (numbers, 0..) |*n, i| n.* = i;
        var tracked = numbers;
        const cfg: InlineConfig = if (size_mode) .{ .size_mode = true, .last_call_insts = 400 } else .{};
        try std.testing.expect(try runTracked(alloc, &mod, cfg, &budget, &tracked, &log));
        try verifier.verify(&mod, &diags, .{});
        const want = [_][]const u8{ "kept", "named", "taken", "idle", "top", "use" };
        try std.testing.expectEqual(want.len, mod.functions.items.len);
        try std.testing.expectEqualSlices(usize, &.{ 2, 3, 4, 5, 6, 7 }, tracked);
        for (want, mod.functions.items) |name, f| try std.testing.expectEqualStrings(name, mod.symbols.resolve(f.name).?);
        // Remarks keep naming the functions of the source.
        try log.record(.{ .pass_id = "T", .func = @fromBackingInt(4), .kind = .applied, .reason = "top" });
        try std.testing.expectEqual(@as(u32, 6), log.items.items[log.items.items.len - 1].func.toIndex().?);
        for ([_]u64{ 0, 7, 0x8000_0000_0000_0001 }) |x| {
            var a = try interp.runFunction(alloc, &base, "use", &.{.{ .i64_val = x }}, .{});
            defer a.deinit();
            var b = try interp.runFunction(alloc, &mod, "use", &.{.{ .i64_val = x }}, .{});
            defer b.deinit();
            try std.testing.expectEqual(a.status.returned[0].i64_val, b.status.returned[0].i64_val);
        }
    }
}

test "P5.4 a function whose last call was inlined is freed at once: the peak stays near the module" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const Peak = struct {
        child: std.mem.Allocator,
        live: usize = 0,
        peak: usize = 0,
        fn add(s: *@This(), old: usize, new: usize) void {
            s.live = s.live - old + new;
            s.peak = @max(s.peak, s.live);
        }
        fn alloc(c: *anyopaque, len: usize, a: std.mem.Alignment, ra: usize) ?[*]u8 {
            const s: *@This() = @ptrCast(@alignCast(c));
            const p = s.child.rawAlloc(len, a, ra) orelse return null;
            s.add(0, len);
            return p;
        }
        fn resize(c: *anyopaque, m: []u8, a: std.mem.Alignment, len: usize, ra: usize) bool {
            const s: *@This() = @ptrCast(@alignCast(c));
            if (!s.child.rawResize(m, a, len, ra)) return false;
            s.add(m.len, len);
            return true;
        }
        fn remap(c: *anyopaque, m: []u8, a: std.mem.Alignment, len: usize, ra: usize) ?[*]u8 {
            const s: *@This() = @ptrCast(@alignCast(c));
            const p = s.child.rawRemap(m, a, len, ra) orelse return null;
            s.add(m.len, len);
            return p;
        }
        fn free(c: *anyopaque, m: []u8, a: std.mem.Alignment, ra: usize) void {
            const s: *@This() = @ptrCast(@alignCast(c));
            s.child.rawFree(m, a, ra);
            s.live -= m.len;
        }
    };
    const gpa = std.testing.allocator;
    var src: std.Io.Writer.Allocating = .init(gpa);
    defer src.deinit();
    const w = &src.writer;
    // Sixty exported functions, each with a local helper of forty instructions that only it calls.
    try w.writeAll("hir 0.1\nmodule @m\n");
    for (0..60) |i| {
        try w.print("func @h{d}(%v0: i64) -> i64 {{\nentry:\n", .{i});
        for (0..40) |k| try w.print("    %v{d} = mul %v{d}, {d}\n", .{ k + 1, k, 3 + 2 * k });
        try w.print("    ret %v40\n}}\nfunc @f{d}(%x: i64) -> i64 [cc(c), export] {{\nentry:\n    %r = call @h{d}(%x)\n    ret %r\n}}\n", .{ i, i });
    }
    var counter: Peak = .{ .child = gpa };
    const al: std.mem.Allocator = .{ .ptr = &counter, .vtable = &.{ .alloc = Peak.alloc, .resize = Peak.resize, .remap = Peak.remap, .free = Peak.free } };
    var ctx = context.Context.init(al, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(gpa, 8);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src.written(), &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    const before = counter.live;
    counter.peak = before;
    var budget = budget_mod.WorkBudget.forOptLevel(4);
    try std.testing.expect(try run(al, &mod, .{ .size_mode = true, .last_call_insts = 400 }, &budget, null));
    try std.testing.expectEqual(60, mod.functions.items.len);
    try verifier.verify(&mod, &diags, .{});
    // With the bodies kept to the end it is 1.8 times.
    try std.testing.expect(counter.peak * 10 < before * 12);
}

test "P6.V2 a local function used once moves to its call, one used twice stays" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const al = std.testing.allocator;
    for ([_]bool{ true, false }) |once| {
        var text: std.ArrayList(u8) = .empty;
        defer text.deinit(al);
        try text.appendSlice(al, "hir 0.1\nmodule @m\nfunc @big(%x: i64) -> i64 {\nentry:\n    %v0 = add %x, 1\n");
        for (1..90) |i| try text.print(al, "    %v{d} = {s} %v{d}, {d}\n", .{ i, if (i % 2 == 0) "add" else "xor", i - 1, i + 3 });
        try text.appendSlice(al, "    ret %v89\n}\nfunc @f(%x: i64) -> i64 [cc(c), export] {\nentry:\n    %r = call @big(%x)\n");
        try text.appendSlice(al, if (once) "    ret %r\n}\n" else "    %q = call @big(%r)\n    ret %q\n}\n");
        var ctx = context.Context.init(al, .{});
        defer ctx.deinit() catch unreachable;
        var diags = diag.DiagnosticBag.init(al, 4);
        defer diags.deinit();
        var mod = try parser.parse(&ctx, text.items, &diags);
        defer mod.deinit();
        var budget = budget_mod.WorkBudget.forOptLevel(2);
        try std.testing.expectEqual(once, try run(al, &mod, .{ .last_call_insts = 256 }, &budget, null));
        try std.testing.expectEqual(@as(usize, if (once) 1 else 2), mod.functions.items.len);
        try verifier.verify(&mod, &diags, .{});
    }
}

test "M06/R02 a call with roots is inlined unless a collection could start in the callee" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");
    const src =
        \\hir 0.1
        \\module @t
        \\extern func @alloc(%n: i64) -> ptr [cc(c)]
        \\func @leaf(%x: i64) -> i64 {
        \\entry:
        \\    %r = add %x, 1
        \\    ret %r
        \\}
        \\func @safe(%x: i64) -> ptr {
        \\entry:
        \\    %r = call @alloc(%x) [roots()]
        \\    ret %r
        \\}
        \\func @through(%x: i64) -> ptr {
        \\entry:
        \\    %r = call @safe(%x) [roots()]
        \\    ret %r
        \\}
        \\func @a(%x: i64, %p: ptr) -> (i64, ptr) [export] {
        \\entry:
        \\    %r, %q = call @leaf(%x) [roots(%p)]
        \\    ret %r, %q
        \\}
        \\func @b(%x: i64, %p: ptr) -> (ptr, ptr) [export] {
        \\entry:
        \\    %r, %q = call @safe(%x) [roots(%p)]
        \\    ret %r, %q
        \\}
        \\func @c(%x: i64, %p: ptr) -> (ptr, ptr) [export] {
        \\entry:
        \\    %r, %q = call @through(%x) [roots(%p)]
        \\    ret %r, %q
        \\}
    ;
    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();
    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});
    var budget = budget_mod.WorkBudget.forOptLevel(2);
    try std.testing.expect(try run(std.testing.allocator, &mod, .{}, &budget, null));
    try verifier.verify(&mod, &diags, .{});
    for ([_][]const u8{ "a", "b", "c" }, [_]?usize{ null, 1, 1 }) |name, want| {
        var roots: ?usize = null;
        for (mod.functions.items) |*f| if (std.mem.eql(u8, mod.symbols.resolve(f.name).?, name)) for (f.insts.items) |inst| {
            if (inst.alive and opcodes.fromId(inst.opcode) == .call) roots = mod.types.rootCount(inst.ty);
        };
        try std.testing.expectEqual(want, roots);
    }
}
