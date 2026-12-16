const std = @import("std");
const ids = @import("../core/ids.zig");
const diag_mod = @import("../core/diag.zig");
const module_mod = @import("../hir/module.zig");
const verifier_mod = @import("../hir/verifier.zig");
const target_mod = @import("../target/target.zig");
const budget_mod = @import("budget.zig");
const o1_mod = @import("o1.zig");
const egraph_mod = @import("egraph.zig");

pub const OptLevel = enum(u8) {
    o0 = 0,
    o1 = 1,
    o2_scalar = 2,

    pub fn label(self: OptLevel) []const u8 {
        return switch (self) {
            .o0 => "o0",
            .o1 => "o1",
            .o2_scalar => "o2-scalar",
        };
    }

    pub fn fromU32(level: u32) ?OptLevel {
        return switch (level) {
            0 => .o0,
            1 => .o1,
            2 => .o2_scalar,
            else => null,
        };
    }
};

pub const PassMetrics = struct {
    opt_level: OptLevel,
    rounds_executed: u32 = 0,
    any_changed: bool = false,
    budget_exhausted: bool = false,
    total_rewrites: u64 = 0,
    egraph_applied: u32 = 0,
    remarks_applied: u32 = 0,
    remarks_missed: u32 = 0,
};

/// Unified scalar optimizer driver supporting `o0`, `o1`, and the explicitly labeled `o2-scalar`
/// subset (`O1 + bounded EGraph + O1 cleanup`). Returns `ModuleNotVerified` / `PostOptVerifyFailed`
/// on invariant violations.
pub fn run(
    allocator: std.mem.Allocator,
    mod: *module_mod.Module,
    target: target_mod.Target,
    level: OptLevel,
    remarks: ?*budget_mod.RemarkLog,
) o1_mod.O1Error!PassMetrics {
    if (!mod.isVerified()) return error.ModuleNotVerified;

    var metrics: PassMetrics = .{ .opt_level = level };
    if (level == .o0) return metrics;

    const start_remark_idx = if (remarks) |rl| rl.items.items.len else 0;

    const s1 = try o1_mod.runO1(allocator, mod, target, .{ .max_rounds = 2 }, remarks);
    metrics.rounds_executed += s1.rounds_executed;
    metrics.any_changed = s1.any_changed;
    metrics.budget_exhausted = s1.budget_exhausted;
    metrics.total_rewrites += s1.rewrites;

    if (level == .o2_scalar) {
        var eg_budget = budget_mod.WorkBudget.forOptLevel(2);
        var eg_changed = false;
        for (mod.functions.items, 0..) |*func, f_idx| {
            if (func.is_declaration or eg_budget.exhausted) continue;
            const fid: ids.FuncId = @fromBackingInt(@intCast(f_idx));
            if (try egraph_mod.run(allocator, mod, fid, target, .{}, &eg_budget, remarks)) {
                eg_changed = true;
                metrics.egraph_applied += 1;
            }
        }
        metrics.total_rewrites += eg_budget.rewrites;
        if (eg_budget.exhausted) metrics.budget_exhausted = true;

        if (eg_changed) {
            metrics.any_changed = true;
            var diags = diag_mod.DiagnosticBag.init(allocator, mod.ctx.limits.max_diagnostics);
            defer diags.deinit();
            verifier_mod.verify(mod, &diags, .{}) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                else => return error.PostOptVerifyFailed,
            };
            const s2 = try o1_mod.runO1(allocator, mod, target, .{ .max_rounds = 1 }, remarks);
            metrics.rounds_executed += s2.rounds_executed;
            metrics.total_rewrites += s2.rewrites;
            if (s2.budget_exhausted) metrics.budget_exhausted = true;
        }
    }

    if (!mod.isVerified()) {
        var diags = diag_mod.DiagnosticBag.init(allocator, mod.ctx.limits.max_diagnostics);
        defer diags.deinit();
        verifier_mod.verify(mod, &diags, .{}) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return error.PostOptVerifyFailed,
        };
    }

    if (remarks) |rl| {
        for (rl.items.items[start_remark_idx..]) |entry| {
            switch (entry.kind) {
                .applied => metrics.remarks_applied += 1,
                .missed, .budget_exhausted => metrics.remarks_missed += 1,
            }
        }
    }

    return metrics;
}

test "pipeline runs o1 and o2_scalar cleanly with remarks and interpreter equivalence" {
    const context = @import("../core/context.zig");
    const parser = @import("../hir/parser.zig");
    const interp = @import("../interp/interp.zig");

    const src =
        \\hir 0.1
        \\module @pipe_test
        \\func @f(%x: i64) -> i64 {
        \\entry:
        \\    %m3 = mul %x, 3
        \\    %m5 = mul %x, 5
        \\    %sum = add %m3, %m5
        \\    ret %sum
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag_mod.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod0 = try parser.parse(&ctx, src, &diags);
    defer mod0.deinit();
    try verifier_mod.verify(&mod0, &diags, .{});

    var mod2 = try parser.parse(&ctx, src, &diags);
    defer mod2.deinit();
    try verifier_mod.verify(&mod2, &diags, .{});

    const tgt = target_mod.Target.aarch64_macos;
    var rl = budget_mod.RemarkLog.init(std.testing.allocator, 64);
    defer rl.deinit();

    const m = try run(std.testing.allocator, &mod2, tgt, .o2_scalar, &rl);
    try std.testing.expectEqual(OptLevel.o2_scalar, m.opt_level);
    try std.testing.expect(m.any_changed);
    try std.testing.expect(m.egraph_applied >= 1);
    try std.testing.expect(m.remarks_applied >= 1);
    try std.testing.expect(mod2.isVerified());

    var r0 = try interp.runFunction(std.testing.allocator, &mod0, "f", &.{.{ .i64_val = 9 }}, .{ .target = tgt });
    defer r0.deinit();
    var r2 = try interp.runFunction(std.testing.allocator, &mod2, "f", &.{.{ .i64_val = 9 }}, .{ .target = tgt });
    defer r2.deinit();
    try std.testing.expectEqual(@as(u64, 72), r0.status.returned[0].i64_val);
    try std.testing.expectEqual(r0.status.returned[0].i64_val, r2.status.returned[0].i64_val);
}
