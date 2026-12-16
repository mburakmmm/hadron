const std = @import("std");
const target_mod = @import("target.zig");

/// Baseline per-target scalar instruction and spill cost weights for optimizer/regalloc decisions.
pub const TargetCostModel = struct {
    alu_cost: u32,
    mul_cost: u32,
    div_cost: u32,
    fp_alu_cost: u32,
    fp_div_cost: u32,
    load_cost: u32,
    store_cost: u32,
    call_cost: u32,
    branch_cost: u32,
    spill_cost: u32,
    loop_weight_factor: u32,

    pub fn forTarget(target: target_mod.Target) TargetCostModel {
        return switch (target.arch) {
            .aarch64 => .{
                .alu_cost = 1,
                .mul_cost = 3,
                .div_cost = 12,
                .fp_alu_cost = 2,
                .fp_div_cost = 10,
                .load_cost = 4,
                .store_cost = 2,
                .call_cost = 8,
                .branch_cost = 2,
                .spill_cost = 5,
                .loop_weight_factor = 10,
            },
            .x86_64 => .{
                .alu_cost = 1,
                .mul_cost = 3,
                .div_cost = 16,
                .fp_alu_cost = 2,
                .fp_div_cost = 12,
                .load_cost = 4,
                .store_cost = 2,
                .call_cost = 10,
                .branch_cost = 2,
                .spill_cost = 6,
                .loop_weight_factor = 10,
            },
        };
    }
};

test "TargetCostModel returns distinct baseline costs for aarch64 and x86_64" {
    const arm = TargetCostModel.forTarget(target_mod.Target.aarch64_macos);
    const x64 = TargetCostModel.forTarget(target_mod.Target.x86_64_linux);

    try std.testing.expectEqual(@as(u32, 1), arm.alu_cost);
    try std.testing.expectEqual(@as(u32, 3), arm.mul_cost);
    try std.testing.expect(arm.div_cost > arm.mul_cost);
    try std.testing.expect(arm.spill_cost > arm.alu_cost);
    try std.testing.expect(x64.div_cost > arm.div_cost);
    try std.testing.expect(x64.call_cost >= arm.call_cost);
}
