const std = @import("std");
const mir = @import("../../mir/mir.zig");
const regalloc = @import("../../mir/regalloc.zig");
const abi = @import("abi.zig");
const encoder = @import("encoder.zig");
const unwind = @import("../../codegen/unwind.zig");

pub const FrameError = error{
    FrameOverflow,
};

pub const FrameLayout = struct {
    frame_size: u32 = 0,
    outgoing_arg_bytes: u32 = 0,
    locals_offset: u32 = 0,
    locals_size: u32 = 0,
    fp_save_offset: u32 = 0,
    gpr_save_offset: u32 = 0,
    fp_lr_offset: u32 = 0,
    needs_frame_record: bool = false,
    saved_gprs: [abi.callee_saved_gpr_indices.len]u8 = @splat(0),
    saved_gpr_len: u8 = 0,
    saved_fps: [abi.callee_saved_fp_indices.len]u8 = @splat(0),
    saved_fp_len: u8 = 0,
};

fn checkedAlignUp(val: u32, alignment: u32) FrameError!u32 {
    const a = @max(@as(u32, 1), alignment);
    if (!std.math.isPowerOfTwo(a)) return error.FrameOverflow;
    const added = std.math.add(u32, val, a - 1) catch return error.FrameOverflow;
    return added & ~(a - 1);
}

fn checkedAdd(a: u32, b: u32) FrameError!u32 {
    return std.math.add(u32, a, b) catch return error.FrameOverflow;
}

/// Computes 16-byte aligned AArch64 stack frame layout from `sp + 0` upward and
/// assigns finalized stack offsets to every `mfunc.frame_slots` entry.
pub fn buildFrameLayout(
    mfunc: *mir.MFunction,
    alloc_res: regalloc.RegAllocResult,
    preserve_fp: bool,
) FrameError!FrameLayout {
    var layout: FrameLayout = .{
        .outgoing_arg_bytes = mfunc.outgoing_arg_bytes,
    };

    var cursor: u32 = layout.outgoing_arg_bytes;
    layout.locals_offset = cursor;

    for (mfunc.frame_slots.items) |*slot| {
        cursor = try checkedAlignUp(cursor, slot.@"align");
        if (cursor > std.math.maxInt(i32)) return error.FrameOverflow;
        slot.offset = @intCast(cursor);
        cursor = try checkedAdd(cursor, slot.size);
    }
    layout.locals_size = cursor - layout.locals_offset;

    for (abi.callee_saved_fp_indices) |idx| {
        if ((alloc_res.used_callee_saved_fp_mask & (@as(u32, 1) << @intCast(idx))) != 0) {
            layout.saved_fps[layout.saved_fp_len] = idx;
            layout.saved_fp_len += 1;
        }
    }
    if (layout.saved_fp_len > 0) {
        cursor = try checkedAlignUp(cursor, 8);
        layout.fp_save_offset = cursor;
        cursor = try checkedAdd(cursor, @as(u32, layout.saved_fp_len) * 8);
    }

    for (abi.callee_saved_gpr_indices) |idx| {
        if ((alloc_res.used_callee_saved_gpr_mask & (@as(u32, 1) << @intCast(idx))) != 0) {
            layout.saved_gprs[layout.saved_gpr_len] = idx;
            layout.saved_gpr_len += 1;
        }
    }
    if (layout.saved_gpr_len > 0) {
        cursor = try checkedAlignUp(cursor, 8);
        layout.gpr_save_offset = cursor;
        cursor = try checkedAdd(cursor, @as(u32, layout.saved_gpr_len) * 8);
    }

    layout.needs_frame_record = mfunc.has_calls or preserve_fp or cursor > 0;
    if (!layout.needs_frame_record) {
        layout.frame_size = 0;
        return layout;
    }

    cursor = try checkedAlignUp(cursor, 16);
    layout.fp_lr_offset = cursor;
    layout.frame_size = try checkedAdd(cursor, 16);
    return layout;
}

/// The frame as `emitPrologue` leaves it.
pub fn describe(layout: *const FrameLayout, t: *unwind.Table) void {
    if (layout.frame_size == 0) return;
    const top = layout.frame_size;
    t.addSave(29, top - layout.fp_lr_offset);
    t.addSave(30, top - layout.fp_lr_offset - 8);
    for (layout.saved_gprs[0..layout.saved_gpr_len], 0..) |r, i| t.addSave(r, top - layout.gpr_save_offset - 8 * @as(u32, @intCast(i)));
    for (layout.saved_fps[0..layout.saved_fp_len], 0..) |r, i| t.addSave(unwind.fp_base + r, top - layout.fp_save_offset - 8 * @as(u32, @intCast(i)));
    t.framed.off = top;
    t.framed.saves = t.n_saves;
}

fn emitAddSpImm(buf: *encoder.CodeBuffer, dst: abi.PReg, src: abi.PReg, imm: u32, comptime is_sub: bool) !void {
    if (imm == 0) {
        if (!abi.PReg.eql(dst, src)) {
            _ = try buf.emit(try encoder.movSp(dst, src));
        }
        return;
    }

    var rem = imm;
    var cur_src = src;
    while (rem > 0) {
        if (rem >= 4096) {
            const chunks: u32 = @min(rem >> 12, 0xfff);
            const word = if (is_sub)
                try encoder.subImm(.x64, dst, cur_src, chunks, true)
            else
                try encoder.addImm(.x64, dst, cur_src, chunks, true);
            _ = try buf.emit(word);
            if (dst.eql(abi.PReg.sp)) try if (is_sub) buf.movedSp(chunks << 12) else buf.leftFrame(chunks << 12);
            rem -= chunks << 12;
        } else {
            const word = if (is_sub)
                try encoder.subImm(.x64, dst, cur_src, rem, false)
            else
                try encoder.addImm(.x64, dst, cur_src, rem, false);
            _ = try buf.emit(word);
            if (dst.eql(abi.PReg.sp)) try if (is_sub) buf.movedSp(rem) else buf.leftFrame(rem);
            rem = 0;
        }
        cur_src = dst;
    }
}

fn emitSaveGprPair(buf: *encoder.CodeBuffer, r1: abi.PReg, r2: abi.PReg, off: u32) !void {
    if (off <= 504) {
        _ = try buf.emit(try encoder.stpOff(r1, r2, abi.PReg.sp, @intCast(off)));
    } else {
        try emitAddSpImm(buf, abi.PReg.ip0, abi.PReg.sp, off, false);
        _ = try buf.emit(try encoder.stpOff(r1, r2, abi.PReg.ip0, 0));
    }
}

fn emitRestoreGprPair(buf: *encoder.CodeBuffer, r1: abi.PReg, r2: abi.PReg, off: u32) !void {
    if (off <= 504) {
        _ = try buf.emit(try encoder.ldpOff(r1, r2, abi.PReg.sp, @intCast(off)));
    } else {
        try emitAddSpImm(buf, abi.PReg.ip0, abi.PReg.sp, off, false);
        _ = try buf.emit(try encoder.ldpOff(r1, r2, abi.PReg.ip0, 0));
    }
}

fn emitSaveFpPair(buf: *encoder.CodeBuffer, v1: abi.PReg, v2: abi.PReg, off: u32) !void {
    if (off <= 504) {
        _ = try buf.emit(try encoder.stpFpOff(v1, v2, abi.PReg.sp, @intCast(off)));
    } else {
        try emitAddSpImm(buf, abi.PReg.ip0, abi.PReg.sp, off, false);
        _ = try buf.emit(try encoder.stpFpOff(v1, v2, abi.PReg.ip0, 0));
    }
}

fn emitRestoreFpPair(buf: *encoder.CodeBuffer, v1: abi.PReg, v2: abi.PReg, off: u32) !void {
    if (off <= 504) {
        _ = try buf.emit(try encoder.ldpFpOff(v1, v2, abi.PReg.sp, @intCast(off)));
    } else {
        try emitAddSpImm(buf, abi.PReg.ip0, abi.PReg.sp, off, false);
        _ = try buf.emit(try encoder.ldpFpOff(v1, v2, abi.PReg.ip0, 0));
    }
}

/// Emits the AArch64 function prologue into `buf`.
pub fn emitPrologue(buf: *encoder.CodeBuffer, layout: *const FrameLayout) !void {
    if (layout.frame_size == 0) return;

    // M05P/P3.3: fold `sub sp, sp, #fs` into the first offset-0 pair save via pre-index `stp`.
    // Guard MUST be <= 504 (not 512) so the matching epilogue `ldpPost` (+imm7 * 8) stays in range.
    const fold_fp_lr = layout.frame_size <= 504 and layout.needs_frame_record and layout.fp_lr_offset == 0;
    const fold_gpr0 = !fold_fp_lr and layout.frame_size <= 504 and layout.saved_gpr_len >= 2 and layout.gpr_save_offset == 0;
    const fold_fp0 = !fold_fp_lr and !fold_gpr0 and layout.frame_size <= 504 and layout.saved_fp_len >= 2 and layout.fp_save_offset == 0;

    if (fold_fp_lr) {
        _ = try buf.emit(try encoder.stpPre(abi.PReg.fp_reg, abi.PReg.lr_reg, abi.PReg.sp, -@as(i32, @intCast(layout.frame_size))));
        try buf.movedSp(layout.frame_size);
        try emitAddSpImm(buf, abi.PReg.fp_reg, abi.PReg.sp, 0, false);
        if (buf.unwind) |t| try t.set(buf.currentOffset(), t.framed);
        return;
    }

    var gi: usize = 0;
    var fi: usize = 0;
    if (fold_gpr0) {
        _ = try buf.emit(try encoder.stpPre(
            abi.PReg.gpr(layout.saved_gprs[0]),
            abi.PReg.gpr(layout.saved_gprs[1]),
            abi.PReg.sp,
            -@as(i32, @intCast(layout.frame_size)),
        ));
        try buf.movedSp(layout.frame_size);
        gi = 2;
    } else if (fold_fp0) {
        _ = try buf.emit(try encoder.stpFpPre(
            abi.PReg.fp(layout.saved_fps[0]),
            abi.PReg.fp(layout.saved_fps[1]),
            abi.PReg.sp,
            -@as(i32, @intCast(layout.frame_size)),
        ));
        try buf.movedSp(layout.frame_size);
        fi = 2;
    } else {
        try emitAddSpImm(buf, abi.PReg.sp, abi.PReg.sp, layout.frame_size, true);
    }

    if (layout.needs_frame_record) {
        try emitSaveGprPair(buf, abi.PReg.fp_reg, abi.PReg.lr_reg, layout.fp_lr_offset);
        // x29 is the first register to lose the caller's value.
        if (buf.unwind) |t| try t.set(buf.currentOffset(), .{ .base = t.framed.base, .off = t.framed.off, .saves = 2 });
        try emitAddSpImm(buf, abi.PReg.fp_reg, abi.PReg.sp, layout.fp_lr_offset, false);
    }

    while (gi < layout.saved_gpr_len) {
        const off = layout.gpr_save_offset + @as(u32, @intCast(gi)) * 8;
        if (gi + 1 < layout.saved_gpr_len) {
            try emitSaveGprPair(
                buf,
                abi.PReg.gpr(layout.saved_gprs[gi]),
                abi.PReg.gpr(layout.saved_gprs[gi + 1]),
                off,
            );
            gi += 2;
        } else {
            const r = abi.PReg.gpr(layout.saved_gprs[gi]);
            if (off <= 32760) {
                _ = try buf.emit(try encoder.strUOff(.x64, r, abi.PReg.sp, off));
            } else {
                try emitAddSpImm(buf, abi.PReg.ip0, abi.PReg.sp, off, false);
                _ = try buf.emit(try encoder.strUOff(.x64, r, abi.PReg.ip0, 0));
            }
            gi += 1;
        }
    }

    while (fi < layout.saved_fp_len) {
        const off = layout.fp_save_offset + @as(u32, @intCast(fi)) * 8;
        if (fi + 1 < layout.saved_fp_len) {
            try emitSaveFpPair(
                buf,
                abi.PReg.fp(layout.saved_fps[fi]),
                abi.PReg.fp(layout.saved_fps[fi + 1]),
                off,
            );
            fi += 2;
        } else {
            const v = abi.PReg.fp(layout.saved_fps[fi]);
            if (off <= 32760) {
                _ = try buf.emit(try encoder.strFpUOff(.d64, v, abi.PReg.sp, off));
            } else {
                try emitAddSpImm(buf, abi.PReg.ip0, abi.PReg.sp, off, false);
                _ = try buf.emit(try encoder.strFpUOff(.d64, v, abi.PReg.ip0, 0));
            }
            fi += 1;
        }
    }
    // The other registers still have the caller's values, so one entry behind the last store is exact.
    if (buf.unwind) |t| try t.set(buf.currentOffset(), t.framed);
}

/// Emits the AArch64 function epilogue (callee-save restores and SP deallocation) into `buf`.
pub fn emitEpilogue(buf: *encoder.CodeBuffer, layout: *const FrameLayout) !void {
    if (layout.frame_size == 0) return;

    const fold_fp_lr = layout.frame_size <= 504 and layout.needs_frame_record and layout.fp_lr_offset == 0;
    const fold_gpr0 = !fold_fp_lr and layout.frame_size <= 504 and layout.saved_gpr_len >= 2 and layout.gpr_save_offset == 0;
    const fold_fp0 = !fold_fp_lr and !fold_gpr0 and layout.frame_size <= 504 and layout.saved_fp_len >= 2 and layout.fp_save_offset == 0;

    if (fold_fp_lr) {
        _ = try buf.emit(try encoder.ldpPost(abi.PReg.fp_reg, abi.PReg.lr_reg, abi.PReg.sp, @intCast(layout.frame_size)));
        try buf.leftFrame(layout.frame_size);
        return;
    }

    var fi: usize = if (fold_fp0) 2 else 0;
    while (fi < layout.saved_fp_len) {
        const off = layout.fp_save_offset + @as(u32, @intCast(fi)) * 8;
        if (fi + 1 < layout.saved_fp_len) {
            try emitRestoreFpPair(
                buf,
                abi.PReg.fp(layout.saved_fps[fi]),
                abi.PReg.fp(layout.saved_fps[fi + 1]),
                off,
            );
            fi += 2;
        } else {
            const v = abi.PReg.fp(layout.saved_fps[fi]);
            if (off <= 32760) {
                _ = try buf.emit(try encoder.ldrFpUOff(.d64, v, abi.PReg.sp, off));
            } else {
                try emitAddSpImm(buf, abi.PReg.ip0, abi.PReg.sp, off, false);
                _ = try buf.emit(try encoder.ldrFpUOff(.d64, v, abi.PReg.ip0, 0));
            }
            fi += 1;
        }
    }

    var gi: usize = if (fold_gpr0) 2 else 0;
    while (gi < layout.saved_gpr_len) {
        const off = layout.gpr_save_offset + @as(u32, @intCast(gi)) * 8;
        if (gi + 1 < layout.saved_gpr_len) {
            try emitRestoreGprPair(
                buf,
                abi.PReg.gpr(layout.saved_gprs[gi]),
                abi.PReg.gpr(layout.saved_gprs[gi + 1]),
                off,
            );
            gi += 2;
        } else {
            const r = abi.PReg.gpr(layout.saved_gprs[gi]);
            if (off <= 32760) {
                _ = try buf.emit(try encoder.ldrUOff(.x64, r, abi.PReg.sp, off));
            } else {
                try emitAddSpImm(buf, abi.PReg.ip0, abi.PReg.sp, off, false);
                _ = try buf.emit(try encoder.ldrUOff(.x64, r, abi.PReg.ip0, 0));
            }
            gi += 1;
        }
    }

    if (layout.needs_frame_record) {
        try emitRestoreGprPair(buf, abi.PReg.fp_reg, abi.PReg.lr_reg, layout.fp_lr_offset);
    }

    if (fold_gpr0) {
        _ = try buf.emit(try encoder.ldpPost(
            abi.PReg.gpr(layout.saved_gprs[0]),
            abi.PReg.gpr(layout.saved_gprs[1]),
            abi.PReg.sp,
            @intCast(layout.frame_size),
        ));
        try buf.leftFrame(layout.frame_size);
    } else if (fold_fp0) {
        _ = try buf.emit(try encoder.ldpFpPost(
            abi.PReg.fp(layout.saved_fps[0]),
            abi.PReg.fp(layout.saved_fps[1]),
            abi.PReg.sp,
            @intCast(layout.frame_size),
        ));
        try buf.leftFrame(layout.frame_size);
    } else {
        try emitAddSpImm(buf, abi.PReg.sp, abi.PReg.sp, layout.frame_size, false);
    }
}

test "frame layout leaf vs non-leaf, large frame (>4096B), and 16B alignment" {
    // 1. Leaf function with zero locals/spills/calls -> 0B frame.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(0)));
        defer mf.deinit();
        const layout = try buildFrameLayout(&mf, .{}, false);
        try std.testing.expectEqual(@as(u32, 0), layout.frame_size);
        try std.testing.expect(!layout.needs_frame_record);

        var cb = encoder.CodeBuffer.init(std.testing.allocator);
        defer cb.deinit();
        try emitPrologue(&cb, &layout);
        try emitEpilogue(&cb, &layout);
        try std.testing.expectEqual(@as(usize, 0), cb.bytes.items.len);
    }

    // 2. Non-leaf function with calls, outgoing args, locals, and callee-saved GPR+FP regs.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(1)));
        defer mf.deinit();
        mf.has_calls = true;
        mf.outgoing_arg_bytes = 32;
        const s0 = try mf.addFrameSlot(12, 8);
        const s1 = try mf.addSpillSlot(8, 8);

        const alloc_res: regalloc.RegAllocResult = .{
            .used_callee_saved_gpr_mask = (@as(u32, 1) << 19) | (@as(u32, 1) << 20) | (@as(u32, 1) << 21),
            .used_callee_saved_fp_mask = (@as(u32, 1) << 8) | (@as(u32, 1) << 9),
        };
        const layout = try buildFrameLayout(&mf, alloc_res, false);
        try std.testing.expectEqual(@as(u32, 0), layout.frame_size % 16);
        try std.testing.expect(layout.needs_frame_record);
        try std.testing.expectEqual(@as(u8, 3), layout.saved_gpr_len);
        try std.testing.expectEqual(@as(u8, 2), layout.saved_fp_len);
        try std.testing.expect(mf.frame_slots.items[s0].offset >= 32);
        try std.testing.expect(mf.frame_slots.items[s1].offset > mf.frame_slots.items[s0].offset);
        try std.testing.expect(layout.fp_lr_offset >= layout.gpr_save_offset + 24);
        try std.testing.expectEqual(layout.frame_size - 16, layout.fp_lr_offset);

        var cb = encoder.CodeBuffer.init(std.testing.allocator);
        defer cb.deinit();
        try emitPrologue(&cb, &layout);
        try emitEpilogue(&cb, &layout);
        try std.testing.expect(cb.bytes.items.len > 0);
        try std.testing.expectEqual(@as(usize, 0), cb.bytes.items.len % 4);
    }

    // 3. Huge frame (>4096 bytes) uses chunked SP arithmetic and x16 offset materialization.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(2)));
        defer mf.deinit();
        _ = try mf.addFrameSlot(8192, 16);
        const alloc_res: regalloc.RegAllocResult = .{
            .used_callee_saved_gpr_mask = (@as(u32, 1) << 19) | (@as(u32, 1) << 20),
        };
        const layout = try buildFrameLayout(&mf, alloc_res, true);
        try std.testing.expect(layout.frame_size >= 8192 + 32);
        try std.testing.expectEqual(@as(u32, 0), layout.frame_size % 16);

        var cb = encoder.CodeBuffer.init(std.testing.allocator);
        defer cb.deinit();
        try emitPrologue(&cb, &layout);
        try emitEpilogue(&cb, &layout);
        try std.testing.expect(cb.bytes.items.len > 0);
    }
}

test "end-to-end N02+N03 pipeline: HIR select -> regalloc -> frame layout -> prologue/epilogue" {
    const context = @import("../../core/context.zig");
    const diag = @import("../../core/diag.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");
    const target_mod = @import("../../target/target.zig");
    const features_mod = @import("../../target/features.zig");
    const selector = @import("selector.zig");

    const src =
        \\hir 0.1
        \\module @n03_e2e
        \\func @leaf_add(%a: i64, %b: i64) -> i64 {
        \\entry:
        \\    %r = add %a, %b
        \\    ret %r
        \\}
        \\func @sum(%n: i64) -> i64 {
        \\entry:
        \\    jump loop(0, 0)
        \\loop(%i: i64, %acc: i64):
        \\    %more = icmp.ult %i, %n
        \\    branch %more, body, exit(%acc)
        \\body:
        \\    %next = add %i, 1
        \\    %total = add %acc, %i
        \\    jump loop(%next, %total)
        \\exit(%result: i64):
        \\    ret %result
        \\}
        \\func @callee10(%a0: i64, %a1: i64, %a2: i64, %a3: i64, %a4: i64, %a5: i64, %a6: i64, %a7: i64, %a8: i64, %a9: i64) -> i64 {
        \\entry:
        \\    %s = add %a8, %a9
        \\    ret %s
        \\}
        \\func @caller(%x: i64) -> i64 {
        \\entry:
        \\    %y = add %x, 1
        \\    %r = call @callee10(%x, %y, 1, 2, 3, 4, 5, 6, 7, 8)
        \\    %out = add %r, %x
        \\    ret %out
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 32);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    const t = target_mod.Target.aarch64_macos;
    const f = features_mod.AArch64Features.appleBaseline();

    for (mod.functions.items, 0..) |*func, idx| {
        var mf = try selector.selectFunction(std.testing.allocator, t, f, &mod, func);
        defer mf.deinit();
        const alloc_res = try regalloc.allocateLinearScan(std.testing.allocator, t, &mf);
        const layout = try buildFrameLayout(&mf, alloc_res, false);
        try std.testing.expectEqual(@as(u32, 0), layout.frame_size % 16);

        if (idx == 0) try std.testing.expectEqual(@as(u32, 0), layout.frame_size); // @leaf_add
        if (idx == 3) {
            try std.testing.expect(mf.has_calls);
            try std.testing.expect(mf.outgoing_arg_bytes == 16);
            try std.testing.expect(alloc_res.used_callee_saved_gpr_mask != 0);
        }

        var cb = encoder.CodeBuffer.init(std.testing.allocator);
        defer cb.deinit();
        try emitPrologue(&cb, &layout);
        try emitEpilogue(&cb, &layout);
    }
}

test "M05P/P3.3 prologue/epilogue pre/post-index stp/ldp folding and range guard" {
    const readWord = struct {
        fn at(bytes: []const u8, idx: usize) u32 {
            return std.mem.readInt(u32, bytes[idx * 4 ..][0..4], .little);
        }
    }.at;

    // 1. `fold_fp_lr`: calls only, frame_size = 16 -> stp pre + mov fp, sp; epilogue = ldp post.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(10)));
        defer mf.deinit();
        mf.has_calls = true;
        const layout = try buildFrameLayout(&mf, .{}, false);
        try std.testing.expectEqual(@as(u32, 16), layout.frame_size);

        var cb = encoder.CodeBuffer.init(std.testing.allocator);
        defer cb.deinit();
        try emitPrologue(&cb, &layout);
        try std.testing.expectEqual(@as(usize, 8), cb.bytes.items.len);
        try std.testing.expectEqual(try encoder.stpPre(abi.PReg.fp_reg, abi.PReg.lr_reg, abi.PReg.sp, -16), readWord(cb.bytes.items, 0));
        try std.testing.expectEqual(try encoder.movSp(abi.PReg.fp_reg, abi.PReg.sp), readWord(cb.bytes.items, 1));

        cb.bytes.clearRetainingCapacity();
        try emitEpilogue(&cb, &layout);
        try std.testing.expectEqual(@as(usize, 4), cb.bytes.items.len);
        try std.testing.expectEqual(try encoder.ldpPost(abi.PReg.fp_reg, abi.PReg.lr_reg, abi.PReg.sp, 16), readWord(cb.bytes.items, 0));
    }

    // 2. `fold_gpr0`: saved x19, x20, x21 + fp/lr, frame_size = 48.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(11)));
        defer mf.deinit();
        mf.has_calls = true;
        const layout = try buildFrameLayout(&mf, .{
            .used_callee_saved_gpr_mask = (@as(u32, 1) << 19) | (@as(u32, 1) << 20) | (@as(u32, 1) << 21),
        }, false);
        try std.testing.expectEqual(@as(u32, 48), layout.frame_size);

        var cb = encoder.CodeBuffer.init(std.testing.allocator);
        defer cb.deinit();
        try emitPrologue(&cb, &layout);
        try std.testing.expectEqual(try encoder.stpPre(abi.PReg.gpr(19), abi.PReg.gpr(20), abi.PReg.sp, -48), readWord(cb.bytes.items, 0));
        try std.testing.expectEqual(@as(usize, 16), cb.bytes.items.len);

        cb.bytes.clearRetainingCapacity();
        try emitEpilogue(&cb, &layout);
        try std.testing.expectEqual(@as(usize, 12), cb.bytes.items.len);
        try std.testing.expectEqual(try encoder.ldpPost(abi.PReg.gpr(19), abi.PReg.gpr(20), abi.PReg.sp, 48), readWord(cb.bytes.items, 2));
    }

    // 3. `fold_fp0`: saved d8, d9 + fp/lr, frame_size = 32.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(12)));
        defer mf.deinit();
        mf.has_calls = true;
        const layout = try buildFrameLayout(&mf, .{
            .used_callee_saved_fp_mask = (@as(u32, 1) << 8) | (@as(u32, 1) << 9),
        }, false);
        try std.testing.expectEqual(@as(u32, 32), layout.frame_size);

        var cb = encoder.CodeBuffer.init(std.testing.allocator);
        defer cb.deinit();
        try emitPrologue(&cb, &layout);
        try std.testing.expectEqual(try encoder.stpFpPre(abi.PReg.fp(8), abi.PReg.fp(9), abi.PReg.sp, -32), readWord(cb.bytes.items, 0));

        cb.bytes.clearRetainingCapacity();
        try emitEpilogue(&cb, &layout);
        try std.testing.expectEqual(try encoder.ldpFpPost(abi.PReg.fp(8), abi.PReg.fp(9), abi.PReg.sp, 32), readWord(cb.bytes.items, 1));
    }

    // 4. Range guard: frame_size = 512 (> 504) MUST NOT fold into ldpPost/stpPre.
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(13)));
        defer mf.deinit();
        _ = try mf.addFrameSlot(496, 16);
        const layout = try buildFrameLayout(&mf, .{
            .used_callee_saved_gpr_mask = (@as(u32, 1) << 19) | (@as(u32, 1) << 20),
        }, false);
        try std.testing.expectEqual(@as(u32, 528), layout.frame_size);

        var cb = encoder.CodeBuffer.init(std.testing.allocator);
        defer cb.deinit();
        try emitPrologue(&cb, &layout);
        try emitEpilogue(&cb, &layout);
    }

    // 5. Boundary: locals_size > 0 with frame_size = 32 leaves offset 0 to locals (no fold).
    {
        var mf = mir.MFunction.init(std.testing.allocator, @fromBackingInt(@intCast(14)));
        defer mf.deinit();
        _ = try mf.addFrameSlot(16, 16);
        const layout = try buildFrameLayout(&mf, .{}, false);
        try std.testing.expectEqual(@as(u32, 32), layout.frame_size);
        try std.testing.expectEqual(@as(u32, 16), layout.fp_lr_offset);

        var cb = encoder.CodeBuffer.init(std.testing.allocator);
        defer cb.deinit();
        try emitPrologue(&cb, &layout);
        try std.testing.expectEqual(try encoder.subImm(.x64, abi.PReg.sp, abi.PReg.sp, 32, false), readWord(cb.bytes.items, 0));
    }

    // 6. Exact 504 -> 512 boundary: saved_gprs at offset 0 with frame_size == 512 (> 504) must NOT fold.
    {
        const layout: FrameLayout = .{
            .frame_size = 512,
            .needs_frame_record = true,
            .fp_lr_offset = 496,
            .gpr_save_offset = 0,
            .saved_gprs = .{ 19, 20, 0, 0, 0, 0, 0, 0, 0, 0 },
            .saved_gpr_len = 2,
        };
        var cb = encoder.CodeBuffer.init(std.testing.allocator);
        defer cb.deinit();
        try emitPrologue(&cb, &layout);
        try std.testing.expectEqual(try encoder.subImm(.x64, abi.PReg.sp, abi.PReg.sp, 512, false), readWord(cb.bytes.items, 0));
        cb.bytes.clearRetainingCapacity();
        try emitEpilogue(&cb, &layout);
        try std.testing.expectEqual(try encoder.addImm(.x64, abi.PReg.sp, abi.PReg.sp, 512, false), readWord(cb.bytes.items, cb.bytes.items.len / 4 - 1));
    }
}
