const std = @import("std");
const ids = @import("../core/ids.zig");

/// Deterministic count-based optimization work budget (no wall-clock nondeterminism).
pub const WorkBudget = struct {
    max_visits: u64,
    max_rewrites: u64,
    max_analysis_steps: u64,
    max_ir_growth: u64,

    visits: u64 = 0,
    rewrites: u64 = 0,
    analysis_steps: u64 = 0,
    ir_growth: u64 = 0,
    exhausted: bool = false,

    pub fn forOptLevel(opt_level: u32) WorkBudget {
        return switch (opt_level) {
            0 => .{ .max_visits = 0, .max_rewrites = 0, .max_analysis_steps = 0, .max_ir_growth = 0 },
            1 => .{ .max_visits = 16_384, .max_rewrites = 4_096, .max_analysis_steps = 65_536, .max_ir_growth = 1_024 },
            2 => .{ .max_visits = 65_536, .max_rewrites = 16_384, .max_analysis_steps = 262_144, .max_ir_growth = 8_192 },
            else => .{ .max_visits = 262_144, .max_rewrites = 65_536, .max_analysis_steps = 1_048_576, .max_ir_growth = 32_768 },
        };
    }

    /// The same limits with nothing used: work is bounded per function (P6.C3), so what one function
    /// costs never takes optimizations from the functions after it.
    pub fn renewed(self: WorkBudget) WorkBudget {
        return .{ .max_visits = self.max_visits, .max_rewrites = self.max_rewrites, .max_analysis_steps = self.max_analysis_steps, .max_ir_growth = self.max_ir_growth };
    }

    /// Adds what a function's own budget used to a total.
    pub fn record(self: *WorkBudget, own: WorkBudget) void {
        self.visits += own.visits;
        self.rewrites += own.rewrites;
        self.analysis_steps += own.analysis_steps;
        self.ir_growth += own.ir_growth;
        self.exhausted = self.exhausted or own.exhausted;
    }

    pub fn consumeVisit(self: *WorkBudget, count: u64) bool {
        if (self.exhausted or self.visits + count > self.max_visits) {
            self.exhausted = true;
            return false;
        }
        self.visits += count;
        return true;
    }

    pub fn consumeRewrite(self: *WorkBudget, count: u64) bool {
        if (self.exhausted or self.rewrites + count > self.max_rewrites) {
            self.exhausted = true;
            return false;
        }
        self.rewrites += count;
        return true;
    }

    pub fn consumeAnalysisStep(self: *WorkBudget, count: u64) bool {
        if (self.exhausted or self.analysis_steps + count > self.max_analysis_steps) {
            self.exhausted = true;
            return false;
        }
        self.analysis_steps += count;
        return true;
    }

    pub fn consumeGrowth(self: *WorkBudget, nodes: u64) bool {
        if (self.exhausted or self.ir_growth + nodes > self.max_ir_growth) {
            self.exhausted = true;
            return false;
        }
        self.ir_growth += nodes;
        return true;
    }
};

pub const RemarkKind = enum {
    applied,
    missed,
    budget_exhausted,
};

pub const PassRemark = struct {
    pass_id: []const u8,
    func: ids.FuncId,
    kind: RemarkKind,
    reason: []const u8,
};

/// Bounded optimization remark collector with fixed max capacity.
pub const RemarkLog = struct {
    allocator: std.mem.Allocator,
    max_remarks: u32,
    items: std.ArrayList(PassRemark) = .empty,
    dropped: u32 = 0,
    /// P5.3: source index of every function, once some were removed (empty = none was). Remarks name
    /// functions by it.
    source_index: std.ArrayList(u32) = .empty,

    pub fn init(allocator: std.mem.Allocator, max_remarks: u32) RemarkLog {
        return .{ .allocator = allocator, .max_remarks = max_remarks };
    }

    pub fn deinit(self: *RemarkLog) void {
        self.items.deinit(self.allocator);
        self.source_index.deinit(self.allocator);
    }

    /// The functions whose entry in `state` is `gone` are about to leave the module.
    pub fn functionsRemoved(self: *RemarkLog, state: []const u32, gone: u32) error{OutOfMemory}!void {
        const first = self.source_index.items.len == 0;
        if (first) try self.source_index.ensureTotalCapacity(self.allocator, state.len);
        var kept: usize = 0;
        for (state, 0..) |s, i| {
            if (s == gone) continue;
            if (first) self.source_index.appendAssumeCapacity(@intCast(i)) else self.source_index.items[kept] = self.source_index.items[i];
            kept += 1;
        }
        self.source_index.shrinkRetainingCapacity(kept);
    }

    pub fn record(self: *RemarkLog, remark_in: PassRemark) error{OutOfMemory}!void {
        var remark = remark_in;
        if (remark.func.toIndex()) |i| {
            if (i < self.source_index.items.len) remark.func = @fromBackingInt(self.source_index.items[i]);
        }
        if (self.items.items.len >= self.max_remarks) {
            self.dropped += 1;
            return;
        }
        try self.items.append(self.allocator, remark);
    }
};

test "WorkBudget and RemarkLog enforce deterministic caps" {
    var b = WorkBudget{
        .max_visits = 5,
        .max_rewrites = 2,
        .max_analysis_steps = 10,
        .max_ir_growth = 4,
    };
    try std.testing.expect(b.consumeVisit(3));
    try std.testing.expect(b.consumeRewrite(2));
    try std.testing.expect(!b.consumeRewrite(1));
    try std.testing.expect(b.exhausted);
    try std.testing.expect(!b.consumeVisit(1));

    var log = RemarkLog.init(std.testing.allocator, 2);
    defer log.deinit();
    const fid: ids.FuncId = @fromBackingInt(0);
    try log.record(.{ .pass_id = "OPT-FOLD", .func = fid, .kind = .applied, .reason = "const folded" });
    try log.record(.{ .pass_id = "OPT-DCE", .func = fid, .kind = .missed, .reason = "may_trap preserved" });
    try log.record(.{ .pass_id = "OPT-DCE", .func = fid, .kind = .budget_exhausted, .reason = "overflow" });
    try std.testing.expectEqual(@as(usize, 2), log.items.items.len);
    try std.testing.expectEqual(@as(u32, 1), log.dropped);
}
