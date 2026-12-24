const std = @import("std");
const ids = @import("../core/ids.zig");
const module_mod = @import("../hir/module.zig");
const cfg_mod = @import("cfg.zig");
const use_def_mod = @import("use_def.zig");
const effects_mod = @import("effects.zig");

/// Set of cached function analyses preserved by a pass mutation.
pub const PreservedAnalyses = struct {
    cfg: bool = false,
    use_def: bool = false,

    pub fn none() PreservedAnalyses {
        return .{};
    }

    pub fn all() PreservedAnalyses {
        return .{ .cfg = true, .use_def = true };
    }

    pub fn cfgOnly() PreservedAnalyses {
        return .{ .cfg = true, .use_def = false };
    }
};

const CachedFuncAnalyses = struct {
    cfg_rev: ?ids.Revision = null,
    cfg: ?cfg_mod.CfgAnalysis = null,
    use_def_rev: ?ids.Revision = null,
    use_def: ?use_def_mod.UseDefAnalysis = null,

    fn deinit(self: *CachedFuncAnalyses, allocator: std.mem.Allocator) void {
        if (self.cfg) |*c| c.deinit(allocator);
        if (self.use_def) |*u| u.deinit(allocator);
        self.* = .{};
    }
};

/// Revision-aware analysis manager caching per-function CFG and UseDef analyses and auto-invalidating on module edits.
pub const AnalysisManager = struct {
    allocator: std.mem.Allocator,
    entries: std.ArrayList(CachedFuncAnalyses) = .empty,
    cfg_computes: u64 = 0,
    cfg_cache_hits: u64 = 0,
    use_def_computes: u64 = 0,
    use_def_cache_hits: u64 = 0,

    pub fn init(allocator: std.mem.Allocator) AnalysisManager {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *AnalysisManager) void {
        for (self.entries.items) |*e| e.deinit(self.allocator);
        self.entries.deinit(self.allocator);
    }

    fn ensureSlot(self: *AnalysisManager, func_idx: usize) error{OutOfMemory}!*CachedFuncAnalyses {
        while (self.entries.items.len <= func_idx) {
            try self.entries.append(self.allocator, .{});
        }
        return &self.entries.items[func_idx];
    }

    /// Returns cached `CfgAnalysis` for `func_id` if its cached revision equals `mod.revision`, else recomputes cleanly.
    pub fn getCfg(
        self: *AnalysisManager,
        mod: *const module_mod.Module,
        func_id: ids.FuncId,
    ) error{ InvalidFunction, OutOfMemory }!*const cfg_mod.CfgAnalysis {
        const f_idx = func_id.toIndex() orelse return error.InvalidFunction;
        if (f_idx >= mod.functions.items.len) return error.InvalidFunction;
        const slot = try self.ensureSlot(f_idx);
        if (slot.cfg != null and slot.cfg_rev != null and slot.cfg_rev.?.raw() == mod.revision.raw()) {
            self.cfg_cache_hits += 1;
            return &slot.cfg.?;
        }
        if (slot.cfg) |*old| {
            old.deinit(self.allocator);
            slot.cfg = null;
        }
        slot.cfg = try cfg_mod.CfgAnalysis.compute(self.allocator, &mod.functions.items[f_idx]);
        slot.cfg_rev = mod.revision;
        self.cfg_computes += 1;
        return &slot.cfg.?;
    }

    /// Returns cached `UseDefAnalysis` for `func_id` if its cached revision equals `mod.revision`, else recomputes cleanly.
    pub fn getUseDef(
        self: *AnalysisManager,
        mod: *const module_mod.Module,
        func_id: ids.FuncId,
    ) error{ InvalidFunction, OutOfMemory }!*const use_def_mod.UseDefAnalysis {
        const f_idx = func_id.toIndex() orelse return error.InvalidFunction;
        if (f_idx >= mod.functions.items.len) return error.InvalidFunction;
        const slot = try self.ensureSlot(f_idx);
        if (slot.use_def != null and slot.use_def_rev != null and slot.use_def_rev.?.raw() == mod.revision.raw()) {
            self.use_def_cache_hits += 1;
            return &slot.use_def.?;
        }
        if (slot.use_def) |*old| {
            old.deinit(self.allocator);
            slot.use_def = null;
        }
        slot.use_def = try use_def_mod.UseDefAnalysis.compute(self.allocator, &mod.functions.items[f_idx]);
        slot.use_def_rev = mod.revision;
        self.use_def_computes += 1;
        return &slot.use_def.?;
    }

    pub fn invalidateFunc(self: *AnalysisManager, func_id: ids.FuncId, preserved: PreservedAnalyses) void {
        const f_idx = func_id.toIndex() orelse return;
        if (f_idx >= self.entries.items.len) return;
        const slot = &self.entries.items[f_idx];
        if (!preserved.cfg) {
            if (slot.cfg) |*old| old.deinit(self.allocator);
            slot.cfg = null;
            slot.cfg_rev = null;
        }
        if (!preserved.use_def) {
            if (slot.use_def) |*old| old.deinit(self.allocator);
            slot.use_def = null;
            slot.use_def_rev = null;
        }
    }

    pub fn invalidateAll(self: *AnalysisManager) void {
        for (self.entries.items) |*slot| slot.deinit(self.allocator);
    }

    /// Bumps the module revision for a change of `func_id` that leaves its blocks and edges as they
    /// are: a CFG that was current stays current.
    pub fn bumpKeepingCfg(self: *AnalysisManager, mod: *module_mod.Module, func_id: ids.FuncId) void {
        const before = mod.revision;
        const after = mod.bumpRevision();
        const f_idx = func_id.toIndex() orelse return;
        if (f_idx >= self.entries.items.len) return;
        const slot = &self.entries.items[f_idx];
        const rev = slot.cfg_rev orelse return;
        if (rev.raw() == before.raw()) slot.cfg_rev = after;
    }

    /// Re-stamps preserved analyses after a controlled revision bump so passes need not drop valid CFG/use-def data.
    pub fn carryOverRevision(self: *AnalysisManager, func_id: ids.FuncId, new_rev: ids.Revision, preserved: PreservedAnalyses) void {
        const f_idx = func_id.toIndex() orelse return;
        if (f_idx >= self.entries.items.len) return;
        const slot = &self.entries.items[f_idx];
        if (preserved.cfg and slot.cfg != null) slot.cfg_rev = new_rev else if (!preserved.cfg) {
            if (slot.cfg) |*old| old.deinit(self.allocator);
            slot.cfg = null;
            slot.cfg_rev = null;
        }
        if (preserved.use_def and slot.use_def != null) slot.use_def_rev = new_rev else if (!preserved.use_def) {
            if (slot.use_def) |*old| old.deinit(self.allocator);
            slot.use_def = null;
            slot.use_def_rev = null;
        }
    }
};

/// Returns `true` if `func` may fail to terminate due to CFG cycles or conservative external/indirect calls.
pub fn functionMayNotTerminate(func: *const module_mod.Function, cfg: *const cfg_mod.CfgAnalysis) bool {
    if (cfg.has_cycle) return true;
    for (cfg.rpo) |b_idx| {
        const blk = &func.blocks.items[b_idx];
        for (blk.insts.items) |iid| {
            if (!func.insts.items[iid.toIndex().?].alive) continue;
            if (effects_mod.classifyInst(func, iid).may_not_terminate) return true;
        }
    }
    return false;
}

test "AnalysisManager caches by revision, auto-invalidates on mutation, and detects nontermination" {
    const context = @import("../core/context.zig");
    const diag = @import("../core/diag.zig");
    const parser = @import("../hir/parser.zig");
    const verifier = @import("../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @am_test
        \\func @leaf(%x: i64) -> i64 {
        \\entry:
        \\    %r = add %x, 1
        \\    ret %r
        \\}
        \\func @spin(%n: i64) -> i64 {
        \\entry:
        \\    jump lp(%n)
        \\lp(%k: i64):
        \\    %c = icmp.ugt %k, 0
        \\    branch %c, step, done
        \\step:
        \\    %nk = sub %k, 1
        \\    jump lp(%nk)
        \\done:
        \\    ret 0
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    var am = AnalysisManager.init(std.testing.allocator);
    defer am.deinit();

    const f_leaf: ids.FuncId = @fromBackingInt(0);
    const f_spin: ids.FuncId = @fromBackingInt(1);

    const cfg_leaf = try am.getCfg(&mod, f_leaf);
    try std.testing.expect(!functionMayNotTerminate(&mod.functions.items[0], cfg_leaf));
    const cfg_spin = try am.getCfg(&mod, f_spin);
    try std.testing.expect(functionMayNotTerminate(&mod.functions.items[1], cfg_spin));
    try std.testing.expectEqual(@as(u64, 2), am.cfg_computes);
    try std.testing.expectEqual(@as(u64, 0), am.cfg_cache_hits);

    // Same revision hits cache.
    _ = try am.getCfg(&mod, f_leaf);
    _ = try am.getUseDef(&mod, f_leaf);
    _ = try am.getUseDef(&mod, f_leaf);
    try std.testing.expectEqual(@as(u64, 1), am.cfg_cache_hits);
    try std.testing.expectEqual(@as(u64, 1), am.use_def_computes);
    try std.testing.expectEqual(@as(u64, 1), am.use_def_cache_hits);

    // Bumping revision auto-invalidates unless carried over with PreservedAnalyses.
    const rev2 = mod.bumpRevision();
    am.carryOverRevision(f_leaf, rev2, PreservedAnalyses.cfgOnly());
    _ = try am.getCfg(&mod, f_leaf);
    _ = try am.getUseDef(&mod, f_leaf);
    try std.testing.expectEqual(@as(u64, 2), am.cfg_cache_hits);
    try std.testing.expectEqual(@as(u64, 2), am.use_def_computes);

    // Uncarried bump forces CFG recompute too.
    _ = mod.bumpRevision();
    _ = try am.getCfg(&mod, f_leaf);
    try std.testing.expectEqual(@as(u64, 3), am.cfg_computes);
}
