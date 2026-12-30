//! Target register-file description consumed by the shared MIR register allocator.
//!
//! The allocator works on `PReg { bank, index }`; everything that differs between targets
//! (allocatable set, callee-saved set, call clobbers, reserved scratch registers for spill
//! reloads and parallel-copy cycles) is described here instead of being hardwired to AArch64.
const std = @import("std");
const target_mod = @import("../target/target.zig");
const a64 = @import("../targets/aarch64/abi.zig");

pub const PReg = a64.PReg;

pub const RegInfo = struct {
    /// Bit i set = register index i of the bank may hold an allocated virtual register.
    alloc_gpr: u32,
    alloc_fp: u32,
    /// Bit i set = preserved across calls by the callee (must be saved if the function uses it).
    callee_gpr: u32,
    callee_fp: u32,
    /// Registers a call may clobber.
    caller_saved_gpr: u32,
    caller_saved_fp: u32,
    /// Reserved, never allocated: spill reloads/defs use them in order; index 0 also breaks
    /// parallel-copy cycles.
    gpr_scratch: [5]PReg,
    /// How many of `gpr_scratch` are reserved; the rest may be allocated.
    n_gpr_scratch: u8 = 3,
    fp_scratch: [3]PReg,
    n_fp_scratch: u8 = 3,
    /// P6.V2: a value takes a register that another one waits for, to save its copy, only when no other
    /// of the same kind is free (`regalloc.wantedByMove`).
    leave_wanted: bool = false,

    pub fn forTarget(target: target_mod.Target) RegInfo {
        return switch (target.arch) {
            .aarch64 => switch (target.abi) {
                inline else => |abi_tag| comptime aarch64(abi_tag),
            },
            .x86_64 => x86_64(target),
        };
    }

    /// The third spill scratch is allocated too: `rbx` on x86-64 (P6.R3), `x15` on AArch64 (P5.3,
    /// a leaf function with 16 values then needs no callee-saved register and no frame). An
    /// instruction with three spilled general-purpose operands fails with `ScratchExhausted`; its
    /// function is compiled again with `forTarget`.
    pub fn forTargetTwoScratch(target: target_mod.Target) RegInfo {
        var ri = forTarget(target);
        ri.n_gpr_scratch = 2;
        ri.alloc_gpr |= @as(u32, 1) << @intCast(ri.gpr_scratch[2].index);
        return ri;
    }

    /// Reserves two more registers, for instructions with up to five spilled general-purpose
    /// operands (checked arithmetic and lane moves under high pressure).
    pub fn forTargetManyScratch(target: target_mod.Target) RegInfo {
        var ri = forTarget(target);
        ri.n_gpr_scratch = 5;
        for (ri.gpr_scratch[3..]) |r| ri.alloc_gpr &= ~(@as(u32, 1) << @intCast(r.index));
        return ri;
    }

    /// P6.R8: the set in which `bank` keeps no spill scratch. Good for functions whose values of the
    /// bank all get a register; the allocator tries it first where `lendsScratch` holds.
    pub fn withoutScratch(self: RegInfo, bank: a64.RegBank) RegInfo {
        var ri = self;
        if (bank == .gpr) {
            for (self.gprScratch()) |r| ri.alloc_gpr |= @as(u32, 1) << @intCast(r.index);
            ri.n_gpr_scratch = 0;
        } else {
            for (self.fpScratch()) |r| ri.alloc_fp |= @as(u32, 1) << @intCast(r.index);
            ri.n_fp_scratch = 0;
        }
        return ri;
    }

    /// The scratch registers have no other fixed use: not on AArch64 (linker veneers, the emitter).
    pub fn lendsScratch(self: *const RegInfo) bool {
        return self.gpr_scratch[0].index == 11 and self.n_gpr_scratch == 2;
    }

    pub fn fpScratch(self: *const RegInfo) []const PReg {
        return self.fp_scratch[0..self.n_fp_scratch];
    }

    pub fn gprScratch(self: *const RegInfo) []const PReg {
        return self.gpr_scratch[0..self.n_gpr_scratch];
    }

    pub fn isAllocatable(self: *const RegInfo, bank: a64.RegBank, idx: u8) bool {
        if (idx >= 32) return false;
        const bit = @as(u32, 1) << @intCast(idx);
        return switch (bank) {
            .gpr => self.alloc_gpr & bit != 0,
            .fp => self.alloc_fp & bit != 0,
            .flags => false,
        };
    }

    pub fn isCalleeSaved(self: *const RegInfo, bank: a64.RegBank, idx: u8) bool {
        if (idx >= 32) return false;
        const bit = @as(u32, 1) << @intCast(idx);
        return switch (bank) {
            .gpr => self.callee_gpr & bit != 0,
            .fp => self.callee_fp & bit != 0,
            .flags => false,
        };
    }
};

fn aarch64(abi_tag: target_mod.Abi) RegInfo {
    var alloc_gpr: u32 = 0;
    var callee_gpr: u32 = 0;
    var alloc_fp: u32 = 0;
    var callee_fp: u32 = 0;
    var i: u8 = 0;
    while (i < 32) : (i += 1) {
        const bit = @as(u32, 1) << @intCast(i);
        if (i <= 30 and a64.isAllocatableGpr(abi_tag, i)) alloc_gpr |= bit;
        if (a64.isCalleeSavedGpr(i)) callee_gpr |= bit;
        if (a64.isAllocatableFp(i)) alloc_fp |= bit;
        if (a64.isCalleeSavedFp(i)) callee_fp |= bit;
    }
    return .{
        .alloc_gpr = alloc_gpr,
        .alloc_fp = alloc_fp,
        .callee_gpr = callee_gpr,
        .callee_fp = callee_fp,
        .caller_saved_gpr = a64.caller_saved_gpr_mask,
        .caller_saved_fp = a64.caller_saved_fp_mask,
        .gpr_scratch = a64.gpr_scratch_regs ++ [_]PReg{ PReg.gpr(14), PReg.gpr(13) },
        .fp_scratch = a64.fp_scratch_regs,
    };
}

fn mask(comptime idxs: []const u8) u32 {
    var m: u32 = 0;
    inline for (idxs) |i| m |= @as(u32, 1) << i;
    return m;
}

/// x86-64 hardware numbering: rax=0 rcx=1 rdx=2 rbx=3 rsp=4 rbp=5 rsi=6 rdi=7 r8..r15; xmm0..15.
/// Reserved: rsp, rbp (frame pointer), scratch r11/r10/rbx (see `forTargetTwoScratch`) and xmm15/xmm14/xmm13. Scratch
/// registers that are callee-saved under the ABI (rbx; xmm13-15 on Win64) are saved by the
/// x86-64 frame whenever they appear in the allocated MIR.
fn x86_64(target: target_mod.Target) RegInfo {
    const win = target.abi == .win64;
    const all_gpr = mask(&.{ 0, 1, 2, 3, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 });
    const scratch_gpr = mask(&.{ 3, 10, 11 });
    const callee_gpr = if (win) mask(&.{ 3, 5, 6, 7, 12, 13, 14, 15 }) else mask(&.{ 3, 5, 12, 13, 14, 15 });
    const caller_gpr = if (win) mask(&.{ 0, 1, 2, 8, 9, 10, 11 }) else mask(&.{ 0, 1, 2, 6, 7, 8, 9, 10, 11 });
    const all_fp: u32 = 0xffff;
    const scratch_fp = mask(&.{ 13, 14, 15 });
    const callee_fp: u32 = if (win) mask(&.{ 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 }) else 0;
    return .{
        .alloc_gpr = all_gpr & ~scratch_gpr,
        .alloc_fp = all_fp & ~scratch_fp,
        .callee_gpr = callee_gpr,
        .callee_fp = callee_fp,
        .caller_saved_gpr = caller_gpr,
        .caller_saved_fp = all_fp & ~callee_fp,
        .gpr_scratch = .{ .{ .bank = .gpr, .index = 11 }, .{ .bank = .gpr, .index = 10 }, .{ .bank = .gpr, .index = 3 }, .{ .bank = .gpr, .index = 12 }, .{ .bank = .gpr, .index = 13 } },
        .fp_scratch = .{ .{ .bank = .fp, .index = 15 }, .{ .bank = .fp, .index = 14 }, .{ .bank = .fp, .index = 13 } },
    };
}

test "register info keeps AArch64 sets and describes SysV/Win64 x86-64" {
    const mac = RegInfo.forTarget(target_mod.Target.aarch64_macos);
    try std.testing.expect(!mac.isAllocatable(.gpr, 18)); // Apple reserves x18
    try std.testing.expect(mac.isAllocatable(.gpr, 19) and mac.isCalleeSaved(.gpr, 19));
    try std.testing.expect(!mac.isAllocatable(.gpr, 16) and !mac.isAllocatable(.fp, 30));
    try std.testing.expect(PReg.eql(mac.gpr_scratch[0], PReg.ip0));

    const sysv = RegInfo.forTarget(target_mod.Target.x86_64_linux);
    const win = RegInfo.forTarget(target_mod.Target.x86_64_windows);
    for ([_]u8{ 4, 5, 3, 10, 11 }) |r| try std.testing.expect(!sysv.isAllocatable(.gpr, r));
    const two = RegInfo.forTargetTwoScratch(target_mod.Target.x86_64_linux);
    try std.testing.expect(two.isAllocatable(.gpr, 3) and two.isCalleeSaved(.gpr, 3) and two.gprScratch().len == 2);
    for ([_]u8{ 4, 5, 10, 11 }) |r| try std.testing.expect(!two.isAllocatable(.gpr, r));
    try std.testing.expect(two.lendsScratch() and !sysv.lendsScratch() and !RegInfo.forTargetTwoScratch(target_mod.Target.aarch64_macos).lendsScratch());
    const lent = two.withoutScratch(.gpr).withoutScratch(.fp);
    for ([_]u8{ 3, 10, 11 }) |r| try std.testing.expect(lent.isAllocatable(.gpr, r));
    try std.testing.expect(lent.isAllocatable(.fp, 15) and lent.gprScratch().len == 0 and lent.fpScratch().len == 0);
    for ([_]u8{ 4, 5 }) |r| try std.testing.expect(!lent.isAllocatable(.gpr, r));
    const many = RegInfo.forTargetManyScratch(target_mod.Target.x86_64_linux);
    for (many.gprScratch()) |r| try std.testing.expect(!many.isAllocatable(.gpr, r.index));
    try std.testing.expectEqual(5, many.gprScratch().len);
    // AArch64 gives x15 back; the two others stay reserved (veneers, the emitter).
    const mac_two = RegInfo.forTargetTwoScratch(target_mod.Target.aarch64_macos);
    try std.testing.expect(!mac.isAllocatable(.gpr, 15) and mac_two.isAllocatable(.gpr, 15) and !mac_two.isCalleeSaved(.gpr, 15));
    for ([_]u8{ 16, 17, 18, 29, 30 }) |r| try std.testing.expect(!mac_two.isAllocatable(.gpr, r));
    try std.testing.expectEqual(2, mac_two.gprScratch().len);
    try std.testing.expectEqual(mac.alloc_gpr | 1 << 15, mac_two.alloc_gpr);
    try std.testing.expect(sysv.isAllocatable(.gpr, 0) and sysv.isAllocatable(.gpr, 15));
    try std.testing.expect(!sysv.isCalleeSaved(.gpr, 6) and win.isCalleeSaved(.gpr, 6)); // rsi
    try std.testing.expect(!sysv.isCalleeSaved(.fp, 6) and win.isCalleeSaved(.fp, 6)); // xmm6
    try std.testing.expect(!sysv.isAllocatable(.fp, 15) and sysv.isAllocatable(.fp, 12));
    try std.testing.expect(win.caller_saved_fp == 0x3f and sysv.caller_saved_fp == 0xffff);
}

test "every allocatable register is either preserved by a callee or clobbered by a call" {
    const targets = [_]target_mod.Target{ .aarch64_macos, .aarch64_linux, .x86_64_linux, .x86_64_windows };
    for (targets) |t| {
        for ([_]RegInfo{ RegInfo.forTarget(t), RegInfo.forTargetTwoScratch(t), RegInfo.forTargetManyScratch(t) }) |ri| {
            try std.testing.expectEqual(@as(u32, 0), ri.alloc_gpr & ~(ri.callee_gpr | ri.caller_saved_gpr));
            try std.testing.expectEqual(@as(u32, 0), ri.alloc_fp & ~(ri.callee_fp | ri.caller_saved_fp));
            try std.testing.expectEqual(@as(u32, 0), ri.callee_gpr & ri.caller_saved_gpr);
            try std.testing.expectEqual(@as(u32, 0), ri.callee_fp & ri.caller_saved_fp);
        }
    }
}
