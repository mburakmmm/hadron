const std = @import("std");
const builtin = @import("builtin");
const ids = @import("../../core/ids.zig");
const types = @import("../../hir/types.zig");
const opcodes = @import("../../hir/opcodes.zig");
const module_mod = @import("../../hir/module.zig");
const target_mod = @import("../../target/target.zig");
const layout_mod = @import("../../target/layout.zig");
const mir = @import("../../mir/mir.zig");
const parallel_copy = @import("../../mir/parallel_copy.zig");
const abi = @import("abi.zig");
const encoder = @import("encoder.zig");

pub const EmittedX64Function = struct {
    allocator: std.mem.Allocator,
    code: []u8,
    fixups: []encoder.SymFixup,

    pub fn deinit(self: *EmittedX64Function) void {
        self.allocator.free(self.code);
        self.allocator.free(self.fixups);
    }
};

pub const CodegenError = error{
    ModuleNotVerified,
    UnsupportedTarget,
    UnsupportedInstruction,
    UnsupportedAbiSignature,
    FunctionIsDeclaration,
    LayoutOverflow,
    OutOfMemory,
};

fn isGpScalar(data: types.TypeData) bool {
    return switch (data) {
        .bool, .i8, .i16, .i32, .i64, .isize, .ptr, .fnptr => true,
        else => false,
    };
}

fn isFpScalar(data: types.TypeData) bool {
    return switch (data) {
        .f32, .f64 => true,
        else => false,
    };
}

fn intBitWidth(pool: *const types.TypePool, ty_id: ids.TypeId, target: target_mod.Target) u8 {
    const data = pool.get(ty_id) orelse return 64;
    return switch (data) {
        .bool => 1,
        .i8 => 8,
        .i16 => 16,
        .i32 => 32,
        .i64 => 64,
        .isize, .ptr, .fnptr => @intCast(target.pointer_bits),
        else => 64,
    };
}

fn widthForBits(bits: u8) encoder.Width {
    return if (bits == 64) .w64 else .w32;
}

fn memSizeForType(pool: *const types.TypePool, ty_id: ids.TypeId, target: target_mod.Target) ?encoder.MemSize {
    const data = pool.get(ty_id) orelse return null;
    return switch (data) {
        .bool, .i8 => .b8,
        .i16 => .b16,
        .i32 => .b32,
        .i64 => .b64,
        .isize, .ptr, .fnptr => if (target.pointer_bits == 64) .b64 else .b32,
        else => null,
    };
}

fn alignUpU32(val: u32, alignment: u32) u32 {
    const a = @max(@as(u32, 1), alignment);
    return (val + (a - 1)) & ~(a - 1);
}

fn literalBits(lit: module_mod.Literal, ty_data: types.TypeData) u64 {
    return switch (lit) {
        .boolean => |b| if (b) 1 else 0,
        .null_ptr => 0,
        .int => |v| blk: {
            var raw: u64 = @truncate(@as(u128, @bitCast(v)));
            if (ty_data == .i8) raw &= 0xff else if (ty_data == .i16) raw &= 0xffff;
            break :blk raw;
        },
        .float_f64 => |f| if (ty_data == .f32) blk: {
            const f32v: f32 = @floatCast(f);
            break :blk @as(u32, @bitCast(f32v));
        } else @bitCast(f),
        .float_bits => |fb| fb.bits,
    };
}

fn loadGprOperand(
    xb: *encoder.X64Buffer,
    mod: *const module_mod.Module,
    slot_off: []const i32,
    op: module_mod.Operand,
    expected_ty: ids.TypeId,
    dst: abi.Gpr,
    bits: u8,
) !void {
    const w = widthForBits(bits);
    switch (op) {
        .value => |v| {
            const off = slot_off[v.toIndex().?];
            try xb.loadGpr(if (w == .w64) .b64 else .b32, dst, .rbp, -off);
        },
        .literal => |lit| {
            const data = mod.types.get(expected_ty).?;
            const raw = literalBits(lit, data);
            try xb.movImm64(dst, raw);
        },
    }
}

fn loadXmmOperand(
    xb: *encoder.X64Buffer,
    mod: *const module_mod.Module,
    slot_off: []const i32,
    op: module_mod.Operand,
    expected_ty: ids.TypeId,
    dst: abi.Xmm,
) !void {
    const data = mod.types.get(expected_ty).?;
    const fw: encoder.FpWidth = if (data == .f64) .f64 else .f32;
    switch (op) {
        .value => |v| {
            const off = slot_off[v.toIndex().?];
            try xb.loadXmm(fw, dst, .rbp, -off);
        },
        .literal => |lit| {
            const bits = literalBits(lit, data);
            try xb.movImm64(.r10, bits);
            try xb.movGprToXmm(if (fw == .f64) .w64 else .w32, dst, .r10);
        },
    }
}

fn storeGprResult(xb: *encoder.X64Buffer, slot_off: []const i32, res_val: ids.ValueId, bits: u8, src: abi.Gpr) !void {
    const off = slot_off[res_val.toIndex().?];
    if (bits == 8) {
        try xb.movzx8(src, src);
    } else if (bits == 16) {
        try xb.movzx16(src, src);
    }
    try xb.storeGpr(if (bits == 64) .b64 else .b32, .rbp, -off, src);
}

fn storeXmmResult(xb: *encoder.X64Buffer, mod: *const module_mod.Module, func: *const module_mod.Function, slot_off: []const i32, res_val: ids.ValueId, src: abi.Xmm) !void {
    const ty_data = mod.types.get(func.values.items[res_val.toIndex().?].ty).?;
    const fw: encoder.FpWidth = if (ty_data == .f64) .f64 else .f32;
    const off = slot_off[res_val.toIndex().?];
    try xb.storeXmm(fw, .rbp, -off, src);
}

fn emitEdgeMoves(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    xb: *encoder.X64Buffer,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
    slot_off: []const i32,
    edge: module_mod.Edge,
) !void {
    const scratch_xmm0: abi.Xmm = if (target.abi == .win64) .xmm4 else .xmm14;
    const scratch_xmm1: abi.Xmm = if (target.abi == .win64) .xmm5 else .xmm15;
    const dst_blk = &func.blocks.items[edge.target.toIndex().?];
    const edge_ops = edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);
    if (edge_ops.len == 0) return;

    var gpr_moves: std.ArrayList(parallel_copy.ParallelMove) = .empty;
    defer gpr_moves.deinit(allocator);
    var fp_moves: std.ArrayList(parallel_copy.ParallelMove) = .empty;
    defer fp_moves.deinit(allocator);

    for (edge_ops, dst_blk.params.items) |eo, bp| {
        if (eo != .value) continue;
        const dst_off: u32 = @intCast(slot_off[bp.toIndex().?]);
        const src_off: u32 = @intCast(slot_off[eo.value.toIndex().?]);
        const bp_ty = func.values.items[bp.toIndex().?].ty;
        const data = mod.types.get(bp_ty).?;
        if (isFpScalar(data)) {
            const rc: mir.RegClass = if (data == .f64) .fp64 else .fp32;
            try fp_moves.append(allocator, .{ .dst = .{ .stack = dst_off }, .src = .{ .stack = src_off }, .class = rc });
        } else {
            const rc: mir.RegClass = if (data == .i64 or data == .isize or data == .ptr or data == .fnptr) .gpr64 else .gpr32;
            try gpr_moves.append(allocator, .{ .dst = .{ .stack = dst_off }, .src = .{ .stack = src_off }, .class = rc });
        }
    }

    const gpr_seq = try parallel_copy.resolveParallelMoves(allocator, gpr_moves.items, .{ .reg = .{ .vreg = @fromBackingInt(@intCast(0)) } });
    defer allocator.free(gpr_seq);
    // Note: stack->stack direct cycles use r10/xmm14 via direct [rbp - off] transfers.
    for (gpr_seq) |mv| {
        const dst_loc = mv.dst;
        const src_loc = mv.src;
        switch (dst_loc) {
            .stack => |ds| switch (src_loc) {
                .stack => |ss| {
                    if (ds == ss) continue;
                    try xb.loadGpr(.b64, .r10, .rbp, -@as(i32, @intCast(ss)));
                    try xb.storeGpr(.b64, .rbp, -@as(i32, @intCast(ds)), .r10);
                },
                .reg => try xb.storeGpr(.b64, .rbp, -@as(i32, @intCast(ds)), .r11),
                .imm => unreachable,
            },
            .reg => switch (src_loc) {
                .stack => |ss| try xb.loadGpr(.b64, .r11, .rbp, -@as(i32, @intCast(ss))),
                else => unreachable,
            },
            .imm => unreachable,
        }
    }

    const fp_seq = try parallel_copy.resolveParallelMoves(allocator, fp_moves.items, .{ .reg = .{ .vreg = @fromBackingInt(@intCast(1)) } });
    defer allocator.free(fp_seq);
    for (fp_seq) |mv| {
        const fw: encoder.FpWidth = if (mv.class == .fp64) .f64 else .f32;
        switch (mv.dst) {
            .stack => |ds| switch (mv.src) {
                .stack => |ss| {
                    if (ds == ss) continue;
                    try xb.loadXmm(fw, scratch_xmm0, .rbp, -@as(i32, @intCast(ss)));
                    try xb.storeXmm(fw, .rbp, -@as(i32, @intCast(ds)), scratch_xmm0);
                },
                .reg => try xb.storeXmm(fw, .rbp, -@as(i32, @intCast(ds)), scratch_xmm1),
                .imm => unreachable,
            },
            .reg => switch (mv.src) {
                .stack => |ss| try xb.loadXmm(fw, scratch_xmm1, .rbp, -@as(i32, @intCast(ss))),
                else => unreachable,
            },
            .imm => unreachable,
        }
    }

    // Materialize literal edge arguments AFTER parallel value copies complete.
    for (edge_ops, dst_blk.params.items) |eo, bp| {
        if (eo != .literal) continue;
        const dst_off = slot_off[bp.toIndex().?];
        const bp_ty = func.values.items[bp.toIndex().?].ty;
        const data = mod.types.get(bp_ty).?;
        const bits = literalBits(eo.literal, data);
        if (isFpScalar(data)) {
            const fw: encoder.FpWidth = if (data == .f64) .f64 else .f32;
            try xb.movImm64(.r10, bits);
            try xb.movGprToXmm(if (fw == .f64) .w64 else .w32, scratch_xmm0, .r10);
            try xb.storeXmm(fw, .rbp, -dst_off, scratch_xmm0);
        } else {
            try xb.movImm64(.r10, bits);
            try xb.storeGpr(.b64, .rbp, -dst_off, .r10);
        }
    }
}

fn icmpToCond(op: opcodes.Opcode) encoder.Cond {
    return switch (op) {
        .icmp_eq, .ptrcmp_eq => .e,
        .icmp_ne, .ptrcmp_ne => .ne,
        .icmp_slt => .l,
        .icmp_sle => .le,
        .icmp_sgt => .g,
        .icmp_sge => .ge,
        .icmp_ult, .ptrcmp_lt => .b,
        .icmp_ule, .ptrcmp_le => .be,
        .icmp_ugt, .ptrcmp_gt => .a,
        .icmp_uge, .ptrcmp_ge => .ae,
        else => unreachable,
    };
}

/// Compiles one verified HIR function into SysV or Win64 x86-64 baseline machine code.
pub fn compileFunction(
    allocator: std.mem.Allocator,
    target: target_mod.Target,
    features: abi.X86_64Features,
    mod: *const module_mod.Module,
    func: *const module_mod.Function,
) CodegenError!EmittedX64Function {
    if (!mod.isVerified()) return error.ModuleNotVerified;
    if (target.arch != .x86_64 or (target.abi != .sysv and target.abi != .win64)) return error.UnsupportedTarget;
    if (func.is_declaration) return error.FunctionIsDeclaration;
    _ = features;

    // 1. Validate all value types and assign 8-byte home slots under [rbp - off].
    const slot_off = try allocator.alloc(i32, func.values.items.len);
    defer allocator.free(slot_off);
    var frame_cursor: u32 = 0;

    for (func.values.items, 0..) |val, v_idx| {
        const data = mod.types.get(val.ty) orelse return error.UnsupportedInstruction;
        if (!isGpScalar(data) and !isFpScalar(data)) return error.UnsupportedInstruction;
        frame_cursor += 8;
        slot_off[v_idx] = @intCast(frame_cursor);
    }

    // Reserve frame space for `stackalloc` instructions and track max outgoing call stack bytes.
    const stackalloc_off = try allocator.alloc(i32, func.insts.items.len);
    defer allocator.free(stackalloc_off);
    @memset(stackalloc_off, 0);

    var max_out_stack: u32 = 0;
    var scratch_ops: std.ArrayList(module_mod.Operand) = .empty;
    defer scratch_ops.deinit(allocator);

    for (func.block_order.items) |bid| {
        const blk = &func.blocks.items[bid.toIndex().?];
        if (!blk.alive) continue;
        for (blk.insts.items) |iid| {
            const inst = func.insts.items[iid.toIndex().?];
            if (!inst.alive) continue;
            const hop = opcodes.fromId(inst.opcode).?;
            if (hop == .fpconvert) return error.UnsupportedInstruction;

            scratch_ops.clearRetainingCapacity();
            const ops: []const module_mod.Operand = if (func.instRichOperands(iid)) |rich|
                rich
            else blk2: {
                const v_ops = func.instOperands(iid) orelse &.{};
                try scratch_ops.ensureUnusedCapacity(allocator, v_ops.len);
                for (v_ops) |v| scratch_ops.appendAssumeCapacity(.{ .value = v });
                break :blk2 scratch_ops.items;
            };

            if (hop == .stackalloc) {
                if (ops[0] != .literal) return error.UnsupportedInstruction;
                const count: u64 = @intCast(ops[0].literal.int);
                const tl = layout_mod.layoutOf(target, &mod.types, inst.ty) catch return error.LayoutOverflow;
                const total = std.math.mul(u64, tl.size, count) catch return error.LayoutOverflow;
                const sz = std.math.cast(u32, @max(@as(u64, 1), total)) orelse return error.LayoutOverflow;
                const extra = func.instExtra(iid) orelse .none;
                const algn: u32 = if (extra == .mem_attrs and extra.mem_attrs.align_bytes != null) extra.mem_attrs.align_bytes.? else tl.@"align";
                frame_cursor = alignUpU32(frame_cursor, @max(@as(u32, 8), algn));
                frame_cursor += alignUpU32(sz, 8);
                stackalloc_off[iid.toIndex().?] = @intCast(frame_cursor);
            } else if (hop == .call or hop == .call_indirect) {
                var p_tys: std.ArrayList(ids.TypeId) = .empty;
                defer p_tys.deinit(allocator);
                var r_tys: std.ArrayList(ids.TypeId) = .empty;
                defer r_tys.deinit(allocator);
                var cc: types.CallingConv = .internal;
                if (hop == .call_indirect) {
                    const fn_ty = mod.types.get(func.values.items[ops[0].value.toIndex().?].ty).?.fnptr;
                    cc = fn_ty.cc;
                    try p_tys.appendSlice(allocator, mod.types.listSlice(fn_ty.params));
                    try r_tys.appendSlice(allocator, mod.types.listSlice(fn_ty.results));
                } else {
                    const extra = func.instExtra(iid).?;
                    for (mod.functions.items) |*f| {
                        if (ids.SymbolId.eql(f.name, extra.symbol)) {
                            cc = f.cc;
                            for (f.params.items) |pv| try p_tys.append(allocator, f.values.items[pv.toIndex().?].ty);
                            try r_tys.appendSlice(allocator, f.result_types.items);
                            break;
                        }
                    }
                }
                var csig = abi.classifySignature(allocator, target, &mod.types, p_tys.items, r_tys.items, cc) catch return error.UnsupportedAbiSignature;
                defer csig.deinit();
                max_out_stack = @max(max_out_stack, csig.stack_bytes);
            } else if ((hop == .memcpy or hop == .memmove or hop == .memset) and target.abi == .win64) {
                max_out_stack = @max(max_out_stack, 32);
            }
        }
    }

    const total_frame = alignUpU32(frame_cursor + max_out_stack, 16);

    var xb = encoder.X64Buffer.init(allocator);
    errdefer xb.deinit();

    // 2. Emit prologue (push rbp keeps rsp 16-byte aligned; Win64 touches guard pages >= 4096B).
    try xb.pushGpr(.rbp);
    try xb.movGpr(.w64, .rbp, .rsp);
    if (total_frame > 0) {
        if (target.abi == .win64 and total_frame >= 4096) {
            const pages = total_frame / 4096;
            const rem = total_frame % 4096;
            try xb.movImm32(.r10, pages);
            const probe_lp = xb.currentOffset();
            try xb.subImm32(.w64, .rsp, 4096);
            try xb.storeGpr(.b32, .rsp, 0, .rax);
            try xb.subImm32(.w32, .r10, 1);
            const jnz_probe = try xb.jccRel32LocalPlaceholder(.ne);
            xb.patchRel32At(jnz_probe, probe_lp);
            if (rem > 0) {
                try xb.subImm32(.w64, .rsp, @intCast(rem));
            }
        } else {
            try xb.subImm32(.w64, .rsp, @intCast(total_frame));
        }
    }

    // 3. Spill incoming SysV parameters into their home slots.
    var fn_p_tys: std.ArrayList(ids.TypeId) = .empty;
    defer fn_p_tys.deinit(allocator);
    for (func.params.items) |pv| try fn_p_tys.append(allocator, func.values.items[pv.toIndex().?].ty);
    var fn_sig = abi.classifySignature(allocator, target, &mod.types, fn_p_tys.items, func.result_types.items, func.cc) catch return error.UnsupportedAbiSignature;
    defer fn_sig.deinit();

    for (func.params.items, fn_p_tys.items, fn_sig.params) |pv, p_ty, loc| {
        const off = slot_off[pv.toIndex().?];
        const data = mod.types.get(p_ty).?;
        switch (loc) {
            .gpr => |gpr| {
                const bits = intBitWidth(&mod.types, p_ty, target);
                try xb.movGpr(.w64, .rax, gpr);
                if (bits == 8) try xb.movzx8(.rax, .rax) else if (bits == 16) try xb.movzx16(.rax, .rax);
                try xb.storeGpr(.b64, .rbp, -off, .rax);
            },
            .xmm => |xmm| {
                const fw: encoder.FpWidth = if (data == .f64) .f64 else .f32;
                try xb.storeXmm(fw, .rbp, -off, xmm);
            },
            .stack => |st| {
                const caller_off: i32 = 16 + @as(i32, @intCast(st.offset));
                if (isFpScalar(data)) {
                    const fw: encoder.FpWidth = if (data == .f64) .f64 else .f32;
                    try xb.loadXmm(fw, .xmm0, .rbp, caller_off);
                    try xb.storeXmm(fw, .rbp, -off, .xmm0);
                } else {
                    const ms = memSizeForType(&mod.types, p_ty, target).?;
                    try xb.loadGpr(ms, .rax, .rbp, caller_off);
                    try xb.storeGpr(.b64, .rbp, -off, .rax);
                }
            },
        }
    }

    const block_offsets = try allocator.alloc(u32, func.blocks.items.len);
    defer allocator.free(block_offsets);
    @memset(block_offsets, 0);

    // 4. Lower blocks and instructions.
    for (func.block_order.items, 0..) |hir_blk_id, ord_idx| {
        const b_idx = hir_blk_id.toIndex().?;
        const hir_blk = &func.blocks.items[b_idx];
        if (!hir_blk.alive) continue;

        block_offsets[b_idx] = xb.currentOffset();

        const next_live_blk: ?ids.BlockId = blk: {
            var k = ord_idx + 1;
            while (k < func.block_order.items.len) : (k += 1) {
                const nb = func.block_order.items[k];
                if (func.blocks.items[nb.toIndex().?].alive) break :blk nb;
            }
            break :blk null;
        };

        for (hir_blk.insts.items) |inst_id| {
            const inst = func.insts.items[inst_id.toIndex().?];
            if (!inst.alive) continue;
            const hop = opcodes.fromId(inst.opcode).?;
            const results = func.instResults(inst_id) orelse &.{};
            const extra = func.instExtra(inst_id) orelse .none;

            scratch_ops.clearRetainingCapacity();
            const ops: []const module_mod.Operand = if (func.instRichOperands(inst_id)) |rich|
                rich
            else blk2: {
                const v_ops = func.instOperands(inst_id) orelse &.{};
                try scratch_ops.ensureUnusedCapacity(allocator, v_ops.len);
                for (v_ops) |v| scratch_ops.appendAssumeCapacity(.{ .value = v });
                break :blk2 scratch_ops.items;
            };

            switch (hop) {
                .const_op => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const data = mod.types.get(res_ty).?;
                    if (isFpScalar(data)) {
                        try loadXmmOperand(&xb, mod, slot_off, ops[0], res_ty, .xmm0);
                        try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                    } else {
                        const bits = intBitWidth(&mod.types, res_ty, target);
                        try loadGprOperand(&xb, mod, slot_off, ops[0], res_ty, .rax, bits);
                        try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                    }
                },

                .add, .sub, .mul, .bit_and, .bit_or, .bit_xor => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const w = widthForBits(bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], res_ty, .rax, bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], res_ty, .rcx, bits);
                    switch (hop) {
                        .add => try xb.addGpr(w, .rax, .rcx),
                        .sub => try xb.subGpr(w, .rax, .rcx),
                        .mul => try xb.imulGpr(w, .rax, .rcx),
                        .bit_and => try xb.andGpr(w, .rax, .rcx),
                        .bit_or => try xb.orGpr(w, .rax, .rcx),
                        .bit_xor => try xb.xorGpr(w, .rax, .rcx),
                        else => unreachable,
                    }
                    try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                },

                .sdiv, .udiv, .srem, .urem => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const is_signed = (hop == .sdiv or hop == .srem);
                    const is_rem = (hop == .srem or hop == .urem);
                    const w = widthForBits(bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], res_ty, .rax, bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], res_ty, .rcx, bits);

                    if (is_signed and (bits == 8 or bits == 16)) {
                        if (bits == 8) {
                            try xb.movsx8(.w32, .rax, .rax);
                            try xb.movsx8(.w32, .rcx, .rcx);
                        } else {
                            try xb.movsx16(.w32, .rax, .rax);
                            try xb.movsx16(.w32, .rcx, .rcx);
                        }
                    }

                    // Div-by-zero trap -> ud2
                    try xb.testGpr(w, .rcx, .rcx);
                    const jnz_ok = try xb.jccRel32LocalPlaceholder(.ne);
                    try xb.ud2();
                    xb.patchRel32At(jnz_ok, xb.currentOffset());

                    if (is_signed) {
                        // Signed INT_MIN / -1 trap
                        try xb.cmpImm32(w, .rcx, -1);
                        const jne_ok = try xb.jccRel32LocalPlaceholder(.ne);
                        const min_u: u64 = switch (bits) {
                            8 => @bitCast(@as(i64, std.math.minInt(i8))),
                            16 => @bitCast(@as(i64, std.math.minInt(i16))),
                            32 => @as(u32, @bitCast(@as(i32, std.math.minInt(i32)))),
                            64 => @bitCast(@as(i64, std.math.minInt(i64))),
                            else => unreachable,
                        };
                        try xb.movImm64(.rdx, min_u);
                        try xb.cmpGpr(w, .rax, .rdx);
                        const jne_ok2 = try xb.jccRel32LocalPlaceholder(.ne);
                        try xb.ud2();
                        const ok_off = xb.currentOffset();
                        xb.patchRel32At(jne_ok, ok_off);
                        xb.patchRel32At(jne_ok2, ok_off);

                        if (w == .w64) try xb.cqo() else try xb.cdq();
                        try xb.idivGpr(w, .rcx);
                    } else {
                        try xb.movImm32(.rdx, 0);
                        try xb.divGpr(w, .rcx);
                    }
                    try storeGprResult(&xb, slot_off, dst_val, bits, if (is_rem) .rdx else .rax);
                },

                .neg, .bit_not, .bswap => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const w = widthForBits(bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], res_ty, .rax, bits);
                    switch (hop) {
                        .neg => try xb.negGpr(w, .rax),
                        .bit_not => try xb.notGpr(w, .rax),
                        .bswap => {
                            if (bits == 16) {
                                try xb.bswap(.w32, .rax);
                                try xb.movImm32(.rcx, 16);
                                try xb.shrCl(.w32, .rax);
                            } else {
                                try xb.bswap(w, .rax);
                            }
                        },
                        else => unreachable,
                    }
                    try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                },

                .shl, .lshr, .ashr, .rotl, .rotr => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const w = widthForBits(bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], res_ty, .rax, bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], res_ty, .rcx, bits);

                    if (hop == .shl or hop == .lshr or hop == .ashr) {
                        try xb.cmpImm32(w, .rcx, bits);
                        const jb_ok = try xb.jccRel32LocalPlaceholder(.b);
                        try xb.ud2();
                        xb.patchRel32At(jb_ok, xb.currentOffset());
                    }

                    if (hop == .ashr and (bits == 8 or bits == 16)) {
                        if (bits == 8) try xb.movsx8(.w32, .rax, .rax) else try xb.movsx16(.w32, .rax, .rax);
                    }

                    switch (hop) {
                        .shl => try xb.shlCl(w, .rax),
                        .lshr => try xb.shrCl(w, .rax),
                        .ashr => try xb.sarCl(w, .rax),
                        .rotl => try xb.rolCl(w, .rax),
                        .rotr => try xb.rorCl(w, .rax),
                        else => unreachable,
                    }
                    try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                },

                .clz, .ctz, .popcnt, .bitrev => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const w = widthForBits(bits);
                    // Use volatile `r10` (avoid `rsi` which is callee-saved on Win64).
                    try loadGprOperand(&xb, mod, slot_off, ops[0], res_ty, .r10, bits);
                    switch (hop) {
                        .clz => try xb.lzcnt(w, .rax, .r10),
                        .ctz => try xb.tzcnt(w, .rax, .r10),
                        .popcnt => try xb.popcnt(w, .rax, .r10),
                        .bitrev => {
                            // Software bit-reverse loop over `bits` iterations (`r9` = counter, `rcx` = 1).
                            try xb.movImm32(.rax, 0);
                            try xb.movImm32(.r9, bits);
                            try xb.movImm32(.rcx, 1);
                            const lp_off = xb.currentOffset();
                            try xb.shlCl(.w64, .rax);
                            try xb.movGpr(.w64, .rdx, .r10);
                            try xb.andGpr(.w64, .rdx, .rcx);
                            try xb.orGpr(.w64, .rax, .rdx);
                            try xb.shrCl(.w64, .r10);
                            try xb.subImm32(.w32, .r9, 1);
                            const jnz_lp = try xb.jccRel32LocalPlaceholder(.ne);
                            xb.patchRel32At(jnz_lp, lp_off);
                        },
                        else => unreachable,
                    }
                    try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                },

                .icmp_eq, .icmp_ne, .icmp_slt, .icmp_sle, .icmp_sgt, .icmp_sge, .icmp_ult, .icmp_ule, .icmp_ugt, .icmp_uge, .ptrcmp_eq, .ptrcmp_ne, .ptrcmp_lt, .ptrcmp_le, .ptrcmp_gt, .ptrcmp_ge => {
                    const dst_val = results[0];
                    const cmp_ty = if (ops[0] == .value)
                        func.values.items[ops[0].value.toIndex().?].ty
                    else
                        func.values.items[ops[1].value.toIndex().?].ty;
                    const bits = intBitWidth(&mod.types, cmp_ty, target);
                    const w = widthForBits(bits);
                    const is_signed_cmp = (hop == .icmp_slt or hop == .icmp_sle or hop == .icmp_sgt or hop == .icmp_sge);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], cmp_ty, .rax, bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], cmp_ty, .rcx, bits);
                    if (is_signed_cmp and (bits == 8 or bits == 16)) {
                        if (bits == 8) {
                            try xb.movsx8(.w32, .rax, .rax);
                            try xb.movsx8(.w32, .rcx, .rcx);
                        } else {
                            try xb.movsx16(.w32, .rax, .rax);
                            try xb.movsx16(.w32, .rcx, .rcx);
                        }
                    }
                    try xb.cmpGpr(w, .rax, .rcx);
                    try xb.setcc(icmpToCond(hop), .rax);
                    try xb.movzx8(.rax, .rax);
                    try storeGprResult(&xb, slot_off, dst_val, 32, .rax);
                },

                .select => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const data = mod.types.get(res_ty).?;
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.bool_id, .rcx, 8);
                    try xb.testGpr(.w32, .rcx, .rcx);
                    if (isFpScalar(data)) {
                        const fw: encoder.FpWidth = if (data == .f64) .f64 else .f32;
                        try loadXmmOperand(&xb, mod, slot_off, ops[1], res_ty, .xmm0);
                        try loadXmmOperand(&xb, mod, slot_off, ops[2], res_ty, .xmm1);
                        const jnz_t = try xb.jccRel32LocalPlaceholder(.ne);
                        try xb.movFp(fw, .xmm0, .xmm1);
                        xb.patchRel32At(jnz_t, xb.currentOffset());
                        try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                    } else {
                        const bits = intBitWidth(&mod.types, res_ty, target);
                        const w = widthForBits(bits);
                        try loadGprOperand(&xb, mod, slot_off, ops[2], res_ty, .rax, bits);
                        try loadGprOperand(&xb, mod, slot_off, ops[1], res_ty, .rdx, bits);
                        try xb.testGpr(.w32, .rcx, .rcx);
                        try xb.cmovcc(w, .ne, .rax, .rdx);
                        try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                    }
                },

                .guard => {
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.bool_id, .rax, 8);
                    try xb.testGpr(.w32, .rax, .rax);
                    const jnz_ok = try xb.jccRel32LocalPlaceholder(.ne);
                    try xb.ud2();
                    xb.patchRel32At(jnz_ok, xb.currentOffset());
                },

                .add_checked_s, .add_checked_u, .sub_checked_s, .sub_checked_u => {
                    const dst_val = results[0];
                    const dst_ovf = results[1];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const w = widthForBits(bits);
                    const is_add = (hop == .add_checked_s or hop == .add_checked_u);
                    const is_signed = (hop == .add_checked_s or hop == .sub_checked_s);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], res_ty, .rax, bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], res_ty, .rcx, bits);
                    if (is_add) try xb.addGpr(w, .rax, .rcx) else try xb.subGpr(w, .rax, .rcx);
                    try xb.setcc(if (is_signed) .o else .b, .rdx);
                    try xb.movzx8(.rdx, .rdx);
                    try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                    try storeGprResult(&xb, slot_off, dst_ovf, 8, .rdx);
                },

                .add_trap_s, .add_trap_u, .sub_trap_s, .sub_trap_u, .mul_trap_s, .mul_trap_u => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const bits = intBitWidth(&mod.types, res_ty, target);
                    const w = widthForBits(bits);
                    const is_signed = (hop == .add_trap_s or hop == .sub_trap_s or hop == .mul_trap_s);
                    try loadGprOperand(&xb, mod, slot_off, ops[0], res_ty, .rax, bits);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], res_ty, .rcx, bits);
                    switch (hop) {
                        .add_trap_s, .add_trap_u => try xb.addGpr(w, .rax, .rcx),
                        .sub_trap_s, .sub_trap_u => try xb.subGpr(w, .rax, .rcx),
                        .mul_trap_s, .mul_trap_u => try xb.imulGpr(w, .rax, .rcx),
                        else => unreachable,
                    }
                    const ok_cond: encoder.Cond = if (is_signed) .no else .ae;
                    const jok = try xb.jccRel32LocalPlaceholder(ok_cond);
                    try xb.ud2();
                    xb.patchRel32At(jok, xb.currentOffset());
                    try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                },

                .fadd, .fsub, .fmul, .fdiv => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const fw: encoder.FpWidth = if (mod.types.get(res_ty).? == .f64) .f64 else .f32;
                    try loadXmmOperand(&xb, mod, slot_off, ops[0], res_ty, .xmm0);
                    try loadXmmOperand(&xb, mod, slot_off, ops[1], res_ty, .xmm1);
                    switch (hop) {
                        .fadd => try xb.addFp(fw, .xmm0, .xmm1),
                        .fsub => try xb.subFp(fw, .xmm0, .xmm1),
                        .fmul => try xb.mulFp(fw, .xmm0, .xmm1),
                        .fdiv => try xb.divFp(fw, .xmm0, .xmm1),
                        else => unreachable,
                    }
                    try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                },

                .fsqrt, .fneg, .fabs => {
                    const dst_val = results[0];
                    const res_ty = func.values.items[dst_val.toIndex().?].ty;
                    const fw: encoder.FpWidth = if (mod.types.get(res_ty).? == .f64) .f64 else .f32;
                    try loadXmmOperand(&xb, mod, slot_off, ops[0], res_ty, .xmm0);
                    switch (hop) {
                        .fsqrt => try xb.sqrtFp(fw, .xmm0, .xmm0),
                        .fneg => {
                            try xb.movImm64(.r10, if (fw == .f64) 0x8000_0000_0000_0000 else 0x8000_0000);
                            try xb.movGprToXmm(if (fw == .f64) .w64 else .w32, .xmm1, .r10);
                            try xb.xorFp(fw, .xmm0, .xmm1);
                        },
                        .fabs => {
                            try xb.movImm64(.r10, if (fw == .f64) 0x7fff_ffff_ffff_ffff else 0x7fff_ffff);
                            try xb.movGprToXmm(if (fw == .f64) .w64 else .w32, .xmm1, .r10);
                            // bitwise AND via GPR cleanly on scalar bit representation
                            try xb.movXmmToGpr(if (fw == .f64) .w64 else .w32, .rax, .xmm0);
                            try xb.andGpr(if (fw == .f64) .w64 else .w32, .rax, .r10);
                            try xb.movGprToXmm(if (fw == .f64) .w64 else .w32, .xmm0, .rax);
                        },
                        else => unreachable,
                    }
                    try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                },

                .fcmp_oeq, .fcmp_one, .fcmp_olt, .fcmp_ole, .fcmp_ogt, .fcmp_oge, .fcmp_ord, .fcmp_ueq, .fcmp_une, .fcmp_ult, .fcmp_ule, .fcmp_ugt, .fcmp_uge, .fcmp_uno => {
                    const dst_val = results[0];
                    const cmp_ty = func.values.items[ops[0].value.toIndex().?].ty;
                    const fw: encoder.FpWidth = if (mod.types.get(cmp_ty).? == .f64) .f64 else .f32;
                    try loadXmmOperand(&xb, mod, slot_off, ops[0], cmp_ty, .xmm0);
                    try loadXmmOperand(&xb, mod, slot_off, ops[1], cmp_ty, .xmm1);
                    try xb.ucomis(fw, .xmm0, .xmm1);
                    switch (hop) {
                        .fcmp_uno => try xb.setcc(.p, .rax),
                        .fcmp_ord => try xb.setcc(.np, .rax),
                        .fcmp_ogt => try xb.setcc(.a, .rax),
                        .fcmp_oge => try xb.setcc(.ae, .rax),
                        .fcmp_ult => try xb.setcc(.b, .rax),
                        .fcmp_ule => try xb.setcc(.be, .rax),
                        .fcmp_oeq => {
                            try xb.setcc(.e, .rax);
                            try xb.setcc(.np, .rcx);
                            try xb.andGpr(.w32, .rax, .rcx);
                        },
                        .fcmp_une => {
                            try xb.setcc(.ne, .rax);
                            try xb.setcc(.p, .rcx);
                            try xb.orGpr(.w32, .rax, .rcx);
                        },
                        .fcmp_one => try xb.setcc(.ne, .rax), // true if != and checks unordered below:
                        .fcmp_ueq => try xb.setcc(.e, .rax),
                        else => {
                            // Swap operands for ordered < / <= and unordered > / >= cleanly.
                            try xb.ucomis(fw, .xmm1, .xmm0);
                            const cc: encoder.Cond = switch (hop) {
                                .fcmp_olt => .a,
                                .fcmp_ole => .ae,
                                .fcmp_ugt => .b,
                                .fcmp_uge => .be,
                                else => unreachable,
                            };
                            try xb.setcc(cc, .rax);
                        },
                    }
                    if (hop == .fcmp_one) {
                        try xb.setcc(.np, .rcx);
                        try xb.andGpr(.w32, .rax, .rcx);
                    }
                    try xb.movzx8(.rax, .rax);
                    try storeGprResult(&xb, slot_off, dst_val, 32, .rax);
                },

                .trunc, .zext, .sext, .booltoint, .inttobool, .sitofp, .uitofp, .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating, .fpext, .fptrunc, .bitcast, .ptrtoint, .inttoptr, .addrspacecast => {
                    const dst_val = results[0];
                    const dst_ty = func.values.items[dst_val.toIndex().?].ty;
                    const dst_data = mod.types.get(dst_ty).?;
                    const dst_bits = intBitWidth(&mod.types, dst_ty, target);
                    const src_val = ops[0].value;
                    const src_ty = func.values.items[src_val.toIndex().?].ty;
                    const src_data = mod.types.get(src_ty).?;
                    const src_bits = intBitWidth(&mod.types, src_ty, target);

                    switch (hop) {
                        .trunc, .ptrtoint, .inttoptr, .addrspacecast, .booltoint, .zext => {
                            try loadGprOperand(&xb, mod, slot_off, ops[0], src_ty, .rax, src_bits);
                            try storeGprResult(&xb, slot_off, dst_val, dst_bits, .rax);
                        },
                        .inttobool => {
                            try loadGprOperand(&xb, mod, slot_off, ops[0], src_ty, .rax, src_bits);
                            try xb.testGpr(widthForBits(src_bits), .rax, .rax);
                            try xb.setcc(.ne, .rax);
                            try xb.movzx8(.rax, .rax);
                            try storeGprResult(&xb, slot_off, dst_val, 32, .rax);
                        },
                        .sext => {
                            try loadGprOperand(&xb, mod, slot_off, ops[0], src_ty, .rax, src_bits);
                            switch (src_data) {
                                .i8 => try xb.movsx8(widthForBits(dst_bits), .rax, .rax),
                                .i16 => try xb.movsx16(widthForBits(dst_bits), .rax, .rax),
                                .i32 => try xb.movsxd(.rax, .rax),
                                else => return error.UnsupportedInstruction,
                            }
                            try storeGprResult(&xb, slot_off, dst_val, dst_bits, .rax);
                        },
                        .sitofp, .uitofp => {
                            try loadGprOperand(&xb, mod, slot_off, ops[0], src_ty, .rax, src_bits);
                            if (hop == .sitofp) {
                                if (src_bits == 8) try xb.movsx8(.w64, .rax, .rax) else if (src_bits == 16) try xb.movsx16(.w64, .rax, .rax) else if (src_bits == 32) try xb.movsxd(.rax, .rax);
                            }
                            const fw: encoder.FpWidth = if (dst_data == .f64) .f64 else .f32;
                            try xb.cvtsi2s(fw, .w64, .xmm0, .rax);
                            try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                        },
                        .fptosi, .fptoui, .fptosi_saturating, .fptoui_saturating => {
                            const fw: encoder.FpWidth = if (src_data == .f64) .f64 else .f32;
                            try loadXmmOperand(&xb, mod, slot_off, ops[0], src_ty, .xmm0);
                            try xb.cvttfp2si(.w64, fw, .rax, .xmm0);
                            try storeGprResult(&xb, slot_off, dst_val, dst_bits, .rax);
                        },
                        .fpext => {
                            try loadXmmOperand(&xb, mod, slot_off, ops[0], src_ty, .xmm0);
                            try xb.cvtss2sd(.xmm0, .xmm0);
                            try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                        },
                        .fptrunc => {
                            try loadXmmOperand(&xb, mod, slot_off, ops[0], src_ty, .xmm0);
                            try xb.cvtsd2ss(.xmm0, .xmm0);
                            try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                        },
                        .bitcast => {
                            if (isFpScalar(src_data) and isGpScalar(dst_data)) {
                                const fw: encoder.FpWidth = if (src_data == .f64) .f64 else .f32;
                                try loadXmmOperand(&xb, mod, slot_off, ops[0], src_ty, .xmm0);
                                try xb.movXmmToGpr(if (fw == .f64) .w64 else .w32, .rax, .xmm0);
                                try storeGprResult(&xb, slot_off, dst_val, dst_bits, .rax);
                            } else if (isGpScalar(src_data) and isFpScalar(dst_data)) {
                                const fw: encoder.FpWidth = if (dst_data == .f64) .f64 else .f32;
                                try loadGprOperand(&xb, mod, slot_off, ops[0], src_ty, .rax, src_bits);
                                try xb.movGprToXmm(if (fw == .f64) .w64 else .w32, .xmm0, .rax);
                                try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                            } else {
                                try loadGprOperand(&xb, mod, slot_off, ops[0], src_ty, .rax, src_bits);
                                try storeGprResult(&xb, slot_off, dst_val, dst_bits, .rax);
                            }
                        },
                        else => unreachable,
                    }
                },

                .addr => {
                    const dst_val = results[0];
                    const sym_name = mod.symbols.resolve(extra.symbol).?;
                    try xb.leaRipRel(.rax, sym_name);
                    try storeGprResult(&xb, slot_off, dst_val, 64, .rax);
                },

                .stackalloc => {
                    const dst_val = results[0];
                    const sa_off = stackalloc_off[inst_id.toIndex().?];
                    try xb.leaDisp(.rax, .rbp, -sa_off);
                    try storeGprResult(&xb, slot_off, dst_val, 64, .rax);
                },

                .ptradd => {
                    const dst_val = results[0];
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.ptr_host_id, .rax, 64);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], types.TypePool.isize_id, .rcx, 64);
                    try xb.addGpr(.w64, .rax, .rcx);
                    try storeGprResult(&xb, slot_off, dst_val, 64, .rax);
                },

                .ptrindex => {
                    const dst_val = results[0];
                    const tl = layout_mod.layoutOf(target, &mod.types, inst.ty) catch return error.LayoutOverflow;
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.ptr_host_id, .rax, 64);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], types.TypePool.isize_id, .rcx, 64);
                    try xb.movImm64(.rdx, tl.size);
                    try xb.imulGpr(.w64, .rcx, .rdx);
                    try xb.addGpr(.w64, .rax, .rcx);
                    try storeGprResult(&xb, slot_off, dst_val, 64, .rax);
                },

                .fieldaddr => {
                    const dst_val = results[0];
                    const f_off = layout_mod.fieldOffset(target, &mod.types, inst.ty, extra.field_index) catch return error.LayoutOverflow;
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.ptr_host_id, .rax, 64);
                    try xb.movImm64(.rcx, f_off);
                    try xb.addGpr(.w64, .rax, .rcx);
                    try storeGprResult(&xb, slot_off, dst_val, 64, .rax);
                },

                .load => {
                    const dst_val = results[0];
                    const ty_data = mod.types.get(inst.ty).?;
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.ptr_host_id, .r10, 64);
                    if (isFpScalar(ty_data)) {
                        const fw: encoder.FpWidth = if (ty_data == .f64) .f64 else .f32;
                        try xb.loadXmm(fw, .xmm0, .r10, 0);
                        try storeXmmResult(&xb, mod, func, slot_off, dst_val, .xmm0);
                    } else {
                        const ms = memSizeForType(&mod.types, inst.ty, target) orelse return error.UnsupportedInstruction;
                        const bits = intBitWidth(&mod.types, inst.ty, target);
                        try xb.loadGpr(ms, .rax, .r10, 0);
                        try storeGprResult(&xb, slot_off, dst_val, bits, .rax);
                    }
                },

                .store => {
                    const val_id = ops[1].value;
                    const val_ty = func.values.items[val_id.toIndex().?].ty;
                    const val_data = mod.types.get(val_ty).?;
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.ptr_host_id, .r10, 64);
                    if (isFpScalar(val_data)) {
                        const fw: encoder.FpWidth = if (val_data == .f64) .f64 else .f32;
                        try loadXmmOperand(&xb, mod, slot_off, ops[1], val_ty, .xmm0);
                        try xb.storeXmm(fw, .r10, 0, .xmm0);
                    } else {
                        const ms = memSizeForType(&mod.types, val_ty, target) orelse return error.UnsupportedInstruction;
                        const bits = intBitWidth(&mod.types, val_ty, target);
                        try loadGprOperand(&xb, mod, slot_off, ops[1], val_ty, .rax, bits);
                        try xb.storeGpr(ms, .r10, 0, .rax);
                    }
                },

                .memcpy, .memmove, .memset => {
                    const helper: []const u8 = switch (hop) {
                        .memcpy => "memcpy",
                        .memmove => "memmove",
                        .memset => "memset",
                        else => unreachable,
                    };
                    const a1_ty = if (hop == .memset) types.TypePool.i8_id else types.TypePool.ptr_host_id;
                    const r0: abi.Gpr = if (target.abi == .win64) .rcx else .rdi;
                    const r1: abi.Gpr = if (target.abi == .win64) .rdx else .rsi;
                    const r2: abi.Gpr = if (target.abi == .win64) .r8 else .rdx;
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.ptr_host_id, r0, 64);
                    try loadGprOperand(&xb, mod, slot_off, ops[1], a1_ty, r1, if (hop == .memset) 8 else 64);
                    try loadGprOperand(&xb, mod, slot_off, ops[2], types.TypePool.isize_id, r2, 64);
                    try xb.callRel32(helper);
                },

                .call, .call_indirect => {
                    const is_indirect = (hop == .call_indirect);
                    var p_tys: std.ArrayList(ids.TypeId) = .empty;
                    defer p_tys.deinit(allocator);
                    var r_tys: std.ArrayList(ids.TypeId) = .empty;
                    defer r_tys.deinit(allocator);
                    var cc: types.CallingConv = .internal;
                    var sym_name: []const u8 = "";

                    if (is_indirect) {
                        const fn_ty = mod.types.get(func.values.items[ops[0].value.toIndex().?].ty).?.fnptr;
                        cc = fn_ty.cc;
                        try p_tys.appendSlice(allocator, mod.types.listSlice(fn_ty.params));
                        try r_tys.appendSlice(allocator, mod.types.listSlice(fn_ty.results));
                    } else {
                        sym_name = mod.symbols.resolve(extra.symbol).?;
                        for (mod.functions.items) |*f| {
                            if (ids.SymbolId.eql(f.name, extra.symbol)) {
                                cc = f.cc;
                                for (f.params.items) |pv| try p_tys.append(allocator, f.values.items[pv.toIndex().?].ty);
                                try r_tys.appendSlice(allocator, f.result_types.items);
                                break;
                            }
                        }
                    }

                    var csig = abi.classifySignature(allocator, target, &mod.types, p_tys.items, r_tys.items, cc) catch return error.UnsupportedAbiSignature;
                    defer csig.deinit();

                    const arg_ops = if (is_indirect) ops[1..] else ops;
                    const call_scratch_xmm: abi.Xmm = if (target.abi == .win64) .xmm4 else .xmm14;
                    // Materialize stack args first, then GPR & XMM register args (no register aliasing because values live in [rbp - off]).
                    for (arg_ops, p_tys.items, csig.params) |ao, p_ty, loc| {
                        if (loc != .stack) continue;
                        const data = mod.types.get(p_ty).?;
                        const sp_off: i32 = @intCast(loc.stack.offset);
                        if (isFpScalar(data)) {
                            const fw: encoder.FpWidth = if (data == .f64) .f64 else .f32;
                            try loadXmmOperand(&xb, mod, slot_off, ao, p_ty, call_scratch_xmm);
                            try xb.storeXmm(fw, .rsp, sp_off, call_scratch_xmm);
                        } else {
                            const bits = intBitWidth(&mod.types, p_ty, target);
                            try loadGprOperand(&xb, mod, slot_off, ao, p_ty, .r10, bits);
                            try xb.storeGpr(.b64, .rsp, sp_off, .r10);
                        }
                    }

                    for (arg_ops, p_tys.items, csig.params) |ao, p_ty, loc| {
                        const data = mod.types.get(p_ty).?;
                        switch (loc) {
                            .gpr => |gpr| try loadGprOperand(&xb, mod, slot_off, ao, p_ty, gpr, intBitWidth(&mod.types, p_ty, target)),
                            .xmm => |xmm| try loadXmmOperand(&xb, mod, slot_off, ao, p_ty, xmm),
                            .stack => {},
                        }
                        _ = data;
                    }

                    if (csig.needs_varargs_al) {
                        try xb.movImm32(.rax, 0);
                    }
                    if (is_indirect) {
                        try loadGprOperand(&xb, mod, slot_off, ops[0], func.values.items[ops[0].value.toIndex().?].ty, .r11, 64);
                        try xb.callReg(.r11);
                    } else {
                        try xb.callRel32(sym_name);
                    }

                    for (results, csig.results) |rv, loc| {
                        const r_ty = func.values.items[rv.toIndex().?].ty;
                        switch (loc) {
                            .gpr => |gpr| try storeGprResult(&xb, slot_off, rv, intBitWidth(&mod.types, r_ty, target), gpr),
                            .xmm => |xmm| try storeXmmResult(&xb, mod, func, slot_off, rv, xmm),
                            .stack => unreachable,
                        }
                    }
                },

                .jump => {
                    try emitEdgeMoves(allocator, target, &xb, mod, func, slot_off, extra.jump);
                    if (next_live_blk == null or !ids.BlockId.eql(extra.jump.target, next_live_blk.?)) {
                        try xb.jmpRel32(@intCast(extra.jump.target.toIndex().?));
                    }
                },

                .branch => {
                    try loadGprOperand(&xb, mod, slot_off, ops[0], types.TypePool.bool_id, .rax, 8);
                    try xb.testGpr(.w32, .rax, .rax);
                    const else_edge = extra.branch.else_edge;
                    const then_edge = extra.branch.then_edge;

                    const then_args = then_edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);
                    const else_args = else_edge.args.slice(module_mod.Operand, func.edge_arg_pool.items);

                    if (then_args.len == 0 and else_args.len == 0) {
                        try xb.jccRel32(.ne, @intCast(then_edge.target.toIndex().?));
                        if (next_live_blk == null or !ids.BlockId.eql(else_edge.target, next_live_blk.?)) {
                            try xb.jmpRel32(@intCast(else_edge.target.toIndex().?));
                        }
                    } else {
                        const jz_else = try xb.jccRel32LocalPlaceholder(.e);
                        try emitEdgeMoves(allocator, target, &xb, mod, func, slot_off, then_edge);
                        try xb.jmpRel32(@intCast(then_edge.target.toIndex().?));
                        xb.patchRel32At(jz_else, xb.currentOffset());
                        try emitEdgeMoves(allocator, target, &xb, mod, func, slot_off, else_edge);
                        if (next_live_blk == null or !ids.BlockId.eql(else_edge.target, next_live_blk.?)) {
                            try xb.jmpRel32(@intCast(else_edge.target.toIndex().?));
                        }
                    }
                },

                .switch_term => {
                    const scr_ty = func.values.items[ops[0].value.toIndex().?].ty;
                    const scr_bits = intBitWidth(&mod.types, scr_ty, target);
                    const w = widthForBits(scr_bits);
                    const cases = extra.switch_data.cases.slice(module_mod.SwitchCase, func.switch_cases.items);
                    for (cases) |c| {
                        try loadGprOperand(&xb, mod, slot_off, ops[0], scr_ty, .rax, scr_bits);
                        try loadGprOperand(&xb, mod, slot_off, .{ .literal = c.value }, scr_ty, .rcx, scr_bits);
                        try xb.cmpGpr(w, .rax, .rcx);
                        const jne_skip = try xb.jccRel32LocalPlaceholder(.ne);
                        try emitEdgeMoves(allocator, target, &xb, mod, func, slot_off, c.edge);
                        try xb.jmpRel32(@intCast(c.edge.target.toIndex().?));
                        xb.patchRel32At(jne_skip, xb.currentOffset());
                    }
                    try emitEdgeMoves(allocator, target, &xb, mod, func, slot_off, extra.switch_data.default_edge);
                    if (next_live_blk == null or !ids.BlockId.eql(extra.switch_data.default_edge.target, next_live_blk.?)) {
                        try xb.jmpRel32(@intCast(extra.switch_data.default_edge.target.toIndex().?));
                    }
                },

                .ret => {
                    for (ops, func.result_types.items, fn_sig.results) |rv_op, r_ty, loc| {
                        switch (loc) {
                            .gpr => |gpr| try loadGprOperand(&xb, mod, slot_off, rv_op, r_ty, gpr, intBitWidth(&mod.types, r_ty, target)),
                            .xmm => |xmm| try loadXmmOperand(&xb, mod, slot_off, rv_op, r_ty, xmm),
                            .stack => unreachable,
                        }
                    }
                    if (total_frame > 0) {
                        try xb.addImm32(.w64, .rsp, @intCast(total_frame));
                    }
                    try xb.popGpr(.rbp);
                    try xb.ret();
                },

                .trap => try xb.ud2(),

                else => return error.UnsupportedInstruction,
            }
        }
    }

    xb.patchBranches(block_offsets);

    const code = try xb.bytes.toOwnedSlice(allocator);
    const fixups = try xb.sym_fixups.toOwnedSlice(allocator);
    xb.deinit();
    return .{
        .allocator = allocator,
        .code = code,
        .fixups = fixups,
    };
}

test "x86-64 scalar O0 compilation -> ELF64 verified with /usr/bin/objdump" {
    const context = @import("../../core/context.zig");
    const diag = @import("../../core/diag.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");
    const image = @import("../../object/image.zig");
    const elf = @import("../../object/elf.zig");

    const src =
        \\hir 0.1
        \\module @x64_test
        \\global @g_c: i64 [readonly] = 11
        \\extern func @ext_fn(%x: i64) -> i64 [cc(c)]
        \\func @sum(%n: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    jump loop(0, 0)
        \\loop(%i: i64, %acc: i64):
        \\    %more = icmp.ult %i, %n
        \\    branch %more, body, exit(%acc)
        \\body:
        \\    %next = add %i, 1
        \\    %total = add %acc, %i
        \\    jump loop(%next, %total)
        \\exit(%res: i64):
        \\    ret %res
        \\}
        \\func @arith_fp(%a: f64, %b: f64, %x: i64) -> f64 [cc(c), export] {
        \\entry:
        \\    %xf = sitofp.f64 %x
        \\    %s = fadd %a, %b
        \\    %o = fmul %s, %xf
        \\    ret %o
        \\}
        \\func @caller(%a: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %p = addr @g_c
        \\    %cv = load.i64 %p [align(8)]
        \\    %e = call @ext_fn(%cv)
        \\    %s = call @sum(%a)
        \\    %out = add %e, %s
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

    var img = image.EncodedImage.init(std.testing.allocator, target_mod.Target.x86_64_linux);
    defer img.deinit();

    const s_ro = try img.addSection(.rodata, ".rodata", 8);
    var c_bytes: [8]u8 = undefined;
    std.mem.writeInt(u64, &c_bytes, 11, .little);
    try img.sections.items[s_ro].bytes.appendSlice(std.testing.allocator, &c_bytes);
    const sym_gc = try img.addSymbol(.{ .name = "g_c", .binding = .local, .section_index = s_ro, .offset = 0, .size = 8 });
    const sym_ext = try img.addSymbol(.{ .name = "ext_fn", .binding = .extern_undef });

    const s_text = try img.addSection(.text, ".text", 16);
    var fn_syms: std.StringHashMap(u32) = std.StringHashMap(u32).init(std.testing.allocator);
    defer fn_syms.deinit();
    try fn_syms.put("g_c", sym_gc);
    try fn_syms.put("ext_fn", sym_ext);

    var emitted_fixups: std.ArrayList(encoder.SymFixup) = .empty;
    defer emitted_fixups.deinit(std.testing.allocator);

    for (mod.functions.items) |*f| {
        if (f.is_declaration) continue;
        var ef = try compileFunction(std.testing.allocator, target_mod.Target.x86_64_linux, abi.X86_64Features.baseline(), &mod, f);
        defer ef.deinit();
        const off = img.sections.items[s_text].bytes.items.len;
        try img.sections.items[s_text].bytes.appendSlice(std.testing.allocator, ef.code);
        const fname = mod.symbols.resolve(f.name).?;
        const sidx = try img.addSymbol(.{ .name = fname, .binding = .global, .section_index = s_text, .offset = off, .size = ef.code.len });
        try fn_syms.put(fname, sidx);
        for (ef.fixups) |fx| {
            try emitted_fixups.append(std.testing.allocator, .{
                .offset = @as(u32, @intCast(off)) + fx.offset,
                .kind = fx.kind,
                .symbol_name = fx.symbol_name,
                .addend = fx.addend,
            });
        }
    }
    for (emitted_fixups.items) |fx| {
        try img.addFixup(.{
            .section_index = s_text,
            .offset = fx.offset,
            .kind = fx.kind,
            .target_symbol = fn_syms.get(fx.symbol_name).?,
            .addend = fx.addend,
        });
    }

    const obj = try elf.writeObject(std.testing.allocator, &img);
    defer std.testing.allocator.free(obj);

    if (builtin.os.tag == .macos) {
        var tmp = std.testing.tmpDir(.{});
        defer tmp.cleanup();
        try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "x64_mod.o", .data = obj });
        const od = try std.process.run(std.testing.allocator, std.testing.io, .{
            .argv = &.{ "/usr/bin/objdump", "-h", "-t", "-r", "-d", "x64_mod.o" },
            .cwd = .{ .dir = tmp.dir },
        });
        defer std.testing.allocator.free(od.stdout);
        defer std.testing.allocator.free(od.stderr);
        try std.testing.expect(od.term == .exited and od.term.exited == 0);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "elf64-x86-64") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "R_X86_64_PLT32") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "R_X86_64_PC32") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "arith_fp") != null);
    }
}

test "x86_64 bitrev uses r9 loop counter and constant rcx=1 shift count" {
    const context = @import("../../core/context.zig");
    const diag = @import("../../core/diag.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");

    const src =
        \\hir 0.1
        \\module @bitrev_reg
        \\func @rev64(%x: i64) -> i64 [cc(c), export] {
        \\entry:
        \\    %r = bitrev %x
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

    var ef = try compileFunction(std.testing.allocator, target_mod.Target.x86_64_linux, abi.X86_64Features.baseline(), &mod, &mod.functions.items[0]);
    defer ef.deinit();

    // Expect `mov r9d, 64; mov ecx, 1` (`41 b9 40 00 00 00 b9 01 00 00 00`) immediately followed by `shl rax, cl` (`48 d3 e0`).
    const seq = [_]u8{ 0x41, 0xb9, 0x40, 0x00, 0x00, 0x00, 0xb9, 0x01, 0x00, 0x00, 0x00, 0x48, 0xd3, 0xe0 };
    try std.testing.expect(std.mem.indexOf(u8, ef.code, &seq) != null);
}

test "x86-64 Win64 O0 compilation -> COFF verified with /usr/bin/objdump" {
    const context = @import("../../core/context.zig");
    const diag = @import("../../core/diag.zig");
    const parser = @import("../../hir/parser.zig");
    const verifier = @import("../../hir/verifier.zig");
    const image = @import("../../object/image.zig");
    const coff = @import("../../object/coff.zig");

    const src =
        \\hir 0.1
        \\module @win64_test
        \\global @win_bias: i64 [readonly] = 17
        \\extern func @ext_win(%a: i64, %b: f64, %c: i64, %d: f64, %e: i64) -> i64 [cc(c)]
        \\func @caller_win(%x: i64, %y: f64) -> i64 [cc(c), export] {
        \\entry:
        \\    %r = call @ext_win(%x, %y, 3, 2.5, 9)
        \\    %p = addr @win_bias
        \\    %b = load.i64 %p [align(8)]
        \\    %out = add %r, %b
        \\    ret %out
        \\}
    ;

    var ctx = context.Context.init(std.testing.allocator, .{});
    defer ctx.deinit() catch unreachable;
    var diags = diag.DiagnosticBag.init(std.testing.allocator, 16);
    defer diags.deinit();

    var mod = try parser.parse(&ctx, src, &diags);
    defer mod.deinit();
    try verifier.verify(&mod, &diags, .{});

    var img = image.EncodedImage.init(std.testing.allocator, target_mod.Target.x86_64_windows);
    defer img.deinit();
    const s_ro = try img.addSection(.rodata, ".rdata", 8);
    var c_bytes: [8]u8 = undefined;
    std.mem.writeInt(u64, &c_bytes, 17, .little);
    try img.sections.items[s_ro].bytes.appendSlice(std.testing.allocator, &c_bytes);
    const sym_bias = try img.addSymbol(.{ .name = "win_bias", .binding = .local, .section_index = s_ro, .offset = 0, .size = 8 });
    const sym_ext = try img.addSymbol(.{ .name = "ext_win", .binding = .extern_undef });

    const s_text = try img.addSection(.text, ".text", 16);
    var ef = try compileFunction(std.testing.allocator, target_mod.Target.x86_64_windows, abi.X86_64Features.baseline(), &mod, &mod.functions.items[1]);
    defer ef.deinit();
    try img.sections.items[s_text].bytes.appendSlice(std.testing.allocator, ef.code);
    _ = try img.addSymbol(.{ .name = "caller_win", .binding = .global, .section_index = s_text, .offset = 0, .size = ef.code.len });

    for (ef.fixups) |fx| {
        const tgt_sym = if (std.mem.eql(u8, fx.symbol_name, "win_bias")) sym_bias else sym_ext;
        try img.addFixup(.{
            .section_index = s_text,
            .offset = fx.offset,
            .kind = fx.kind,
            .target_symbol = tgt_sym,
            .addend = fx.addend,
        });
    }

    const obj = try coff.writeObject(std.testing.allocator, &img);
    defer std.testing.allocator.free(obj);

    if (builtin.os.tag == .macos) {
        var tmp = std.testing.tmpDir(.{});
        defer tmp.cleanup();
        try tmp.dir.writeFile(std.testing.io, .{ .sub_path = "win64_mod.obj", .data = obj });
        const od = try std.process.run(std.testing.allocator, std.testing.io, .{
            .argv = &.{ "/usr/bin/objdump", "-h", "-t", "-r", "-d", "win64_mod.obj" },
            .cwd = .{ .dir = tmp.dir },
        });
        defer std.testing.allocator.free(od.stdout);
        defer std.testing.allocator.free(od.stderr);
        try std.testing.expect(od.term == .exited and od.term.exited == 0);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "coff-x86-64") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "IMAGE_REL_AMD64_REL32") != null);
        try std.testing.expect(std.mem.indexOf(u8, od.stdout, "caller_win") != null);
    }
}
